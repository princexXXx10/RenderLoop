package com.renderloop.render_loop

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val audioAnalyzer = AudioAnalyzer()
    private val gallerySaver = GallerySaver()
    private val audioMuxer = AudioMuxer()
    private val offlineAudioAnalyzer = OfflineAudioAnalyzer()

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // EventChannel: streams real-time FFT frequency data to Dart
        EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.renderloop/fft"
        ).setStreamHandler(audioAnalyzer)

        // MethodChannel: start/stop the analyzer from Dart
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.renderloop/fft_ctl"
        ).setMethodCallHandler(audioAnalyzer)

        // MethodChannel: save exported videos to gallery
        gallerySaver.activity = this
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.renderloop/gallery"
        ).setMethodCallHandler(gallerySaver)

        // MethodChannel: mux audio + video into final MP4
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.renderloop/muxer"
        ).setMethodCallHandler(audioMuxer)

        // MethodChannel: offline audio FFT analysis for export
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.renderloop/offline_analyzer"
        ).setMethodCallHandler(offlineAudioAnalyzer)
    }

    override fun onDestroy() {
        audioAnalyzer.dispose()
        super.onDestroy()
    }
}

