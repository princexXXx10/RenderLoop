import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_quick_video_encoder/flutter_quick_video_encoder.dart';
import 'package:path_provider/path_provider.dart';

import '../models/frequency_data.dart';
import '../models/visualizer_config.dart';
import '../../features/visualizer/visualizer_widget.dart';
import 'offline_audio_analyzer.dart';
import 'offline_frame_renderer.dart';

/// Orchestrates the video export pipeline using offline rendering:
///   1. Analyze audio file to extract per-frame frequency data
///   2. Render each frame offline using the shader/bar painter
///   3. Encode RGBA → H.264 MP4 via native MediaCodec
///   4. Mux original audio into the video
///   5. Save to device gallery
///
/// This approach does NOT require real-time audio playback. Every frame
/// is perfectly synced to its corresponding audio moment.
class ExportService {
  static const int _fps = 30;
  static const _galleryChannel = MethodChannel('com.renderloop/gallery');
  static const _muxerChannel = MethodChannel('com.renderloop/muxer');

  final _progressCtrl = StreamController<ExportProgress>.broadcast();
  bool _isCancelled = false;
  bool _isExporting = false;

  /// Stream of export progress updates
  Stream<ExportProgress> get progressStream => _progressCtrl.stream;

  /// Whether an export is currently in progress
  bool get isExporting => _isExporting;

  /// Cancel the current export
  void cancel() {
    _isCancelled = true;
  }

  /// Export the visualizer as an MP4 video with audio and save to gallery.
  ///
  /// [visualizerStyle] — which visualizer to render (shader or bars)
  /// [visualizerConfig] — intensity, speed, color theme settings
  /// [duration] — how long to export
  /// [width] / [height] — output video resolution
  /// [audioFilePath] — path to the audio file for both analysis and muxing
  /// [startPosition] — where to start in the audio file
  Future<ExportResult> export({
    required VisualizerStyle visualizerStyle,
    required VisualizerConfig visualizerConfig,
    required Duration duration,
    required int width,
    required int height,
    required String audioFilePath,
    Duration startPosition = Duration.zero,
  }) async {
    if (_isExporting) {
      return ExportResult.failure('Export already in progress');
    }

    _isExporting = true;
    _isCancelled = false;
    String? outputPath;
    OfflineFrameRenderer? renderer;

    try {
      // ── Phase 1: Analyze audio ─────────────────────────────────
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.analyzing,
        progress: 0,
      ));

      final frequencyFrames = await OfflineAudioAnalyzer.analyze(
        audioPath: audioFilePath,
        fps: _fps,
        duration: duration,
        startPosition: startPosition,
      );

      if (_isCancelled) return _handleCancel(null);

      debugPrint('ExportService: Analyzed ${frequencyFrames.length} frames');

      // ── Phase 2: Setup encoder ─────────────────────────────────
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.preparing,
        progress: 0,
      ));

      final tempDir = await getTemporaryDirectory();
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final hasAudio = Platform.isAndroid;
      final videoOnlyPath = '${tempDir.path}/renderloop_video_$timestamp.mp4';
      outputPath = '${tempDir.path}/renderloop_$timestamp.mp4';
      final encoderOutputPath = hasAudio ? videoOnlyPath : outputPath;

      // Use higher bitrate for 1080p
      final videoBitrate = width >= 1080 ? 8000000 : 4000000;

      await FlutterQuickVideoEncoder.setup(
        width: width,
        height: height,
        fps: _fps,
        videoBitrate: videoBitrate,
        profileLevel: ProfileLevel.any,
        audioBitrate: 0,
        audioChannels: 0,
        sampleRate: 0,
        filepath: encoderOutputPath,
      );

      // ── Phase 3: Initialize offline renderer ───────────────────
      renderer = OfflineFrameRenderer(
        width: width,
        height: height,
        style: visualizerStyle,
        config: visualizerConfig,
      );
      await renderer.initialize();

      if (_isCancelled) return _handleCancel(outputPath);

      // ── Phase 4: Render & encode frames ────────────────────────
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.rendering,
        progress: 0,
      ));

      final totalFrames = frequencyFrames.length;

      Completer<void> readyForMore = Completer<void>();
      readyForMore.complete();

      for (int i = 0; i < totalFrames; i++) {
        if (_isCancelled) return _handleCancel(outputPath);

        // Compute time for this frame (seconds from export start)
        final time = i / _fps;

        // Render the frame offline using pre-computed frequency data
        final frameData = await renderer.renderFrame(
          time,
          frequencyFrames[i],
        );

        if (frameData == null) continue;

        // Wait for previous frame to finish encoding
        await readyForMore.future;
        readyForMore = Completer<void>();

        // Append frame (pipelined encoding)
        FlutterQuickVideoEncoder.appendVideoFrame(frameData)
            .then((_) => readyForMore.complete())
            .catchError((e) => readyForMore.completeError(e));

        // Update progress
        final progress = (i + 1) / totalFrames;
        _progressCtrl.add(ExportProgress(
          phase: ExportPhase.rendering,
          progress: progress,
        ));
      }

      // Wait for last frame to finish
      await readyForMore.future;

      // ── Phase 5: Finalize video ────────────────────────────────
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.saving,
        progress: 0.90,
      ));
      await FlutterQuickVideoEncoder.finish();

      // ── Phase 6: Mux audio ─────────────────────────────────────
      if (hasAudio) {
        _progressCtrl.add(ExportProgress(
          phase: ExportPhase.muxing,
          progress: 0.93,
        ));
        await _muxerChannel.invokeMethod('muxAudioVideo', {
          'videoPath': videoOnlyPath,
          'audioPath': audioFilePath,
          'outputPath': outputPath,
          'durationMs': duration.inMilliseconds,
        });
      }

      // ── Phase 7: Save to gallery ───────────────────────────────
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.saving,
        progress: 0.98,
      ));
      if (Platform.isAndroid || Platform.isIOS) {
        await _galleryChannel.invokeMethod('saveVideoToGallery', {
          'filePath': outputPath,
          'album': 'RenderLoop',
        });
      }

      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.done,
        progress: 1.0,
      ));
      return ExportResult.success(outputPath);
    } catch (e) {
      debugPrint('ExportService error: $e');
      _progressCtrl.add(ExportProgress(
        phase: ExportPhase.error,
        progress: 0,
      ));
      if (outputPath != null) await _cleanup(outputPath);
      return ExportResult.failure(e.toString());
    } finally {
      renderer?.dispose();
      _isExporting = false;
    }
  }

  ExportResult _handleCancel(String? outputPath) {
    _progressCtrl.add(ExportProgress(
      phase: ExportPhase.cancelled,
      progress: 0,
    ));
    if (outputPath != null) _cleanup(outputPath);
    return ExportResult.cancelled();
  }

  /// Delete the temp output file
  Future<void> _cleanup(String path) async {
    try {
      final file = File(path);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }

  void dispose() {
    _isCancelled = true;
    _progressCtrl.close();
  }
}

// ── Data Models ──────────────────────────────────────────────────

enum ExportPhase {
  analyzing,
  preparing,
  rendering,
  muxing,
  saving,
  done,
  cancelled,
  error,
}

class ExportProgress {
  final ExportPhase phase;
  final double progress; // 0.0 – 1.0

  const ExportProgress({
    required this.phase,
    required this.progress,
  });

  String get label {
    switch (phase) {
      case ExportPhase.analyzing:
        return 'Analyzing audio...';
      case ExportPhase.preparing:
        return 'Preparing encoder...';
      case ExportPhase.rendering:
        return 'Rendering frames... ${(progress * 100).toInt()}%';
      case ExportPhase.muxing:
        return 'Adding audio...';
      case ExportPhase.saving:
        return 'Saving to gallery...';
      case ExportPhase.done:
        return 'Saved!';
      case ExportPhase.cancelled:
        return 'Cancelled';
      case ExportPhase.error:
        return 'Export failed';
    }
  }
}

class ExportResult {
  final bool isSuccess;
  final bool isCancelled;
  final String? filePath;
  final String? error;

  const ExportResult._({
    required this.isSuccess,
    this.isCancelled = false,
    this.filePath,
    this.error,
  });

  factory ExportResult.success(String path) =>
      ExportResult._(isSuccess: true, filePath: path);

  factory ExportResult.failure(String error) =>
      ExportResult._(isSuccess: false, error: error);

  factory ExportResult.cancelled() =>
      ExportResult._(isSuccess: false, isCancelled: true);
}
