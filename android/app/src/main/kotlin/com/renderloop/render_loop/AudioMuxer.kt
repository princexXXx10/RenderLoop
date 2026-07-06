package com.renderloop.render_loop

import android.media.MediaCodec
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.nio.ByteBuffer

/**
 * Muxes an audio file into a video-only MP4 using Android's MediaMuxer.
 *
 * Flow:
 *   1. Extract the video track from the silent MP4
 *   2. Extract & decode the audio track from the original audio file (MP3/M4A/etc)
 *   3. Re-encode audio to AAC if needed
 *   4. Mux both tracks into a new MP4
 *
 * Uses only Android system APIs — zero external dependencies.
 */
class AudioMuxer : MethodChannel.MethodCallHandler {

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "muxAudioVideo" -> {
                val videoPath = call.argument<String>("videoPath")
                val audioPath = call.argument<String>("audioPath")
                val outputPath = call.argument<String>("outputPath")
                val durationMs = call.argument<Number>("durationMs")?.toLong()

                if (videoPath == null || audioPath == null || outputPath == null) {
                    result.error("INVALID_ARG", "videoPath, audioPath, and outputPath are required", null)
                    return
                }

                Thread {
                    try {
                        mux(videoPath, audioPath, outputPath, durationMs)
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.success(true)
                        }
                    } catch (e: Exception) {
                        android.os.Handler(android.os.Looper.getMainLooper()).post {
                            result.error("MUX_FAILED", e.message, e.stackTraceToString())
                        }
                    }
                }.start()
            }
            else -> result.notImplemented()
        }
    }

    private fun mux(videoPath: String, audioPath: String, outputPath: String, durationMs: Long?) {
        // ── Extract video track ──────────────────────────────────
        val videoExtractor = MediaExtractor()
        videoExtractor.setDataSource(videoPath)

        var videoTrackIndex = -1
        var videoFormat: MediaFormat? = null

        for (i in 0 until videoExtractor.trackCount) {
            val format = videoExtractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("video/")) {
                videoTrackIndex = i
                videoFormat = format
                break
            }
        }

        if (videoTrackIndex < 0 || videoFormat == null) {
            videoExtractor.release()
            throw IllegalArgumentException("No video track found in $videoPath")
        }

        videoExtractor.selectTrack(videoTrackIndex)

        // ── Extract audio track ──────────────────────────────────
        val audioExtractor = MediaExtractor()
        audioExtractor.setDataSource(audioPath)

        var audioTrackIndex = -1
        var audioFormat: MediaFormat? = null

        for (i in 0 until audioExtractor.trackCount) {
            val format = audioExtractor.getTrackFormat(i)
            val mime = format.getString(MediaFormat.KEY_MIME) ?: continue
            if (mime.startsWith("audio/")) {
                audioTrackIndex = i
                audioFormat = format
                break
            }
        }

        if (audioTrackIndex < 0 || audioFormat == null) {
            videoExtractor.release()
            audioExtractor.release()
            throw IllegalArgumentException("No audio track found in $audioPath")
        }

        audioExtractor.selectTrack(audioTrackIndex)

        // ── Check if audio needs transcoding ─────────────────────
        val audioMime = audioFormat.getString(MediaFormat.KEY_MIME) ?: "audio/mp4a-latm"
        val needsTranscode = !audioMime.contains("mp4a") && !audioMime.contains("aac")

        // If the source audio is MP3 or another non-AAC format, we need to
        // transcode it to AAC for MP4 container compatibility.
        // For simplicity in V1, we'll attempt direct copy first and fall back
        // to a transcode path if needed.

        // ── Setup muxer ──────────────────────────────────────────
        val muxer = MediaMuxer(outputPath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)

        val muxerVideoTrack = muxer.addTrack(videoFormat)

        // For audio: if it's already AAC/M4A, direct copy. If MP3, transcode.
        val muxerAudioTrack: Int
        val transcoder: AudioTranscoder?

        if (needsTranscode) {
            // Create AAC output format
            val sampleRate = audioFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            val channelCount = audioFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            val aacFormat = MediaFormat.createAudioFormat("audio/mp4a-latm", sampleRate, channelCount)
            aacFormat.setInteger(MediaFormat.KEY_BIT_RATE, 128000)
            aacFormat.setInteger(MediaFormat.KEY_AAC_PROFILE,
                android.media.MediaCodecInfo.CodecProfileLevel.AACObjectLC)

            transcoder = AudioTranscoder(audioFormat, aacFormat)
            muxerAudioTrack = muxer.addTrack(transcoder.outputFormat)
        } else {
            transcoder = null
            muxerAudioTrack = muxer.addTrack(audioFormat)
        }

        muxer.start()

        // ── Copy video track ─────────────────────────────────────
        val buffer = ByteBuffer.allocate(1024 * 1024) // 1 MB buffer
        val bufferInfo = MediaCodec.BufferInfo()

        while (true) {
            bufferInfo.offset = 0
            bufferInfo.size = videoExtractor.readSampleData(buffer, 0)
            if (bufferInfo.size < 0) break

            bufferInfo.presentationTimeUs = videoExtractor.sampleTime
            bufferInfo.flags = videoExtractor.sampleFlags
            muxer.writeSampleData(muxerVideoTrack, buffer, bufferInfo)
            videoExtractor.advance()
        }

        // ── Copy/transcode audio track ───────────────────────────
        // Get video duration to limit audio length
        val videoDurationUs = if (durationMs != null) {
            durationMs * 1000L
        } else {
            videoFormat.getLong(MediaFormat.KEY_DURATION)
        }

        if (transcoder != null) {
            // Transcode MP3 → AAC
            transcoder.transcode(audioExtractor, muxer, muxerAudioTrack, videoDurationUs)
            transcoder.release()
        } else {
            // Direct copy (AAC/M4A)
            while (true) {
                bufferInfo.offset = 0
                bufferInfo.size = audioExtractor.readSampleData(buffer, 0)
                if (bufferInfo.size < 0) break

                bufferInfo.presentationTimeUs = audioExtractor.sampleTime
                if (bufferInfo.presentationTimeUs > videoDurationUs) break

                bufferInfo.flags = audioExtractor.sampleFlags
                muxer.writeSampleData(muxerAudioTrack, buffer, bufferInfo)
                audioExtractor.advance()
            }
        }

        // ── Cleanup ──────────────────────────────────────────────
        muxer.stop()
        muxer.release()
        videoExtractor.release()
        audioExtractor.release()

        // Delete the silent video file (no longer needed)
        File(videoPath).delete()
    }
}

/**
 * Transcodes audio from one format (e.g. MP3) to AAC for MP4 compatibility.
 */
private class AudioTranscoder(
    private val inputFormat: MediaFormat,
    private val targetFormat: MediaFormat
) {
    private val decoder: MediaCodec
    private val encoder: MediaCodec
    val outputFormat: MediaFormat

    init {
        val inputMime = inputFormat.getString(MediaFormat.KEY_MIME)!!
        decoder = MediaCodec.createDecoderByType(inputMime)
        decoder.configure(inputFormat, null, null, 0)
        decoder.start()

        encoder = MediaCodec.createEncoderByType("audio/mp4a-latm")
        encoder.configure(targetFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
        encoder.start()

        outputFormat = targetFormat
    }

    fun transcode(
        extractor: MediaExtractor,
        muxer: MediaMuxer,
        muxerTrackIndex: Int,
        maxDurationUs: Long
    ) {
        val timeoutUs = 10_000L
        val bufferInfo = MediaCodec.BufferInfo()
        var inputDone = false
        var encoderDone = false
        var decoderDone = false

        // Residual buffer for decoded PCM data that didn't fit in the encoder's input buffer.
        // The decoder can output chunks larger than the encoder accepts, so we accumulate
        // leftover bytes here and feed them in subsequent iterations.
        var residual = ByteBuffer.allocate(0)
        residual.flip() // mark as empty (position == limit)

        // Track presentation time for encoder input (in microseconds).
        // We compute it from the number of PCM samples fed so far.
        val sampleRate = inputFormat.getInteger(MediaFormat.KEY_SAMPLE_RATE)
        val channelCount = inputFormat.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
        val bytesPerSample = 2 // 16-bit PCM
        val bytesPerFrame = channelCount * bytesPerSample
        var totalPcmBytesQueued = 0L

        while (!encoderDone) {
            // ── Feed decoder from extractor ──
            if (!inputDone) {
                val inIdx = decoder.dequeueInputBuffer(timeoutUs)
                if (inIdx >= 0) {
                    val inputBuffer = decoder.getInputBuffer(inIdx)!!
                    val sampleSize = extractor.readSampleData(inputBuffer, 0)
                    if (sampleSize < 0 || extractor.sampleTime > maxDurationUs) {
                        decoder.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        decoder.queueInputBuffer(inIdx, 0, sampleSize, extractor.sampleTime, 0)
                        extractor.advance()
                    }
                }
            }

            // ── Drain decoder → accumulate into residual ──
            if (!decoderDone) {
                val decOutIdx = decoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
                if (decOutIdx >= 0) {
                    val isEos = bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0
                    if (isEos) {
                        decoderDone = true
                    } else {
                        val decodedBuffer = decoder.getOutputBuffer(decOutIdx)!!
                        decodedBuffer.position(bufferInfo.offset)
                        decodedBuffer.limit(bufferInfo.offset + bufferInfo.size)

                        // Append decoded PCM to residual
                        val remaining = residual.remaining()
                        val newData = bufferInfo.size
                        val combined = ByteBuffer.allocate(remaining + newData)
                        combined.put(residual)
                        combined.put(decodedBuffer)
                        combined.flip()
                        residual = combined
                    }
                    decoder.releaseOutputBuffer(decOutIdx, false)
                }
            }

            // ── Feed encoder from residual buffer (in chunks that fit) ──
            if (residual.hasRemaining() || decoderDone) {
                val encInIdx = encoder.dequeueInputBuffer(timeoutUs)
                if (encInIdx >= 0) {
                    val encInputBuffer = encoder.getInputBuffer(encInIdx)!!
                    encInputBuffer.clear()

                    if (!residual.hasRemaining() && decoderDone) {
                        // No more data — signal end of stream to encoder
                        encoder.queueInputBuffer(encInIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                    } else {
                        val capacity = encInputBuffer.capacity()
                        val bytesToCopy = minOf(residual.remaining(), capacity)
                        // Ensure we copy whole frames (avoid splitting a multi-byte sample)
                        val alignedBytes = bytesToCopy - (bytesToCopy % bytesPerFrame)

                        if (alignedBytes > 0) {
                            val oldLimit = residual.limit()
                            residual.limit(residual.position() + alignedBytes)
                            encInputBuffer.put(residual)
                            residual.limit(oldLimit)

                            val pts = totalPcmBytesQueued * 1_000_000L / (sampleRate.toLong() * bytesPerFrame)
                            encoder.queueInputBuffer(encInIdx, 0, alignedBytes, pts, 0)
                            totalPcmBytesQueued += alignedBytes
                        } else if (decoderDone) {
                            // Remaining bytes don't form a full frame — signal EOS
                            encoder.queueInputBuffer(encInIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        }
                    }
                }
            }

            // ── Drain encoder → write to muxer ──
            val encOutIdx = encoder.dequeueOutputBuffer(bufferInfo, timeoutUs)
            if (encOutIdx >= 0) {
                if (bufferInfo.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) {
                    encoderDone = true
                } else if (bufferInfo.size > 0) {
                    val encodedBuffer = encoder.getOutputBuffer(encOutIdx)!!
                    muxer.writeSampleData(muxerTrackIndex, encodedBuffer, bufferInfo)
                }
                encoder.releaseOutputBuffer(encOutIdx, false)
            }
        }
    }

    fun release() {
        decoder.stop()
        decoder.release()
        encoder.stop()
        encoder.release()
    }
}
