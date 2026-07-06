package com.renderloop.render_loop

import android.content.ContentValues
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream

/**
 * Saves video files to the device gallery using MediaStore API.
 *
 * Works on Android 10+ (API 29+) via MediaStore.Video.
 * Falls back to direct file copy on older versions.
 */
class GallerySaver : MethodChannel.MethodCallHandler {

    var activity: android.app.Activity? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveVideoToGallery" -> {
                val filePath = call.argument<String>("filePath")
                val album = call.argument<String>("album") ?: "RenderLoop"

                if (filePath == null) {
                    result.error("INVALID_ARG", "filePath is required", null)
                    return
                }

                try {
                    saveVideo(filePath, album)
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SAVE_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun saveVideo(filePath: String, album: String) {
        val context = activity ?: throw IllegalStateException("Activity not set")
        val sourceFile = File(filePath)

        if (!sourceFile.exists()) {
            throw IllegalArgumentException("Source file does not exist: $filePath")
        }

        val resolver = context.contentResolver
        val fileName = sourceFile.name

        val contentValues = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.DATE_ADDED, System.currentTimeMillis() / 1000)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                put(MediaStore.Video.Media.RELATIVE_PATH,
                    "${Environment.DIRECTORY_MOVIES}/$album")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
        }

        val uri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, contentValues)
            ?: throw Exception("Failed to create MediaStore entry")

        // Copy file contents to gallery
        resolver.openOutputStream(uri)?.use { outputStream ->
            FileInputStream(sourceFile).use { inputStream ->
                inputStream.copyTo(outputStream)
            }
        } ?: throw Exception("Failed to open output stream")

        // Mark as complete (Android 10+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            contentValues.clear()
            contentValues.put(MediaStore.Video.Media.IS_PENDING, 0)
            resolver.update(uri, contentValues, null, null)
        }
    }
}
