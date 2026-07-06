import 'package:flutter/services.dart';
import '../models/frequency_data.dart';

/// Dart wrapper for the native OfflineAudioAnalyzer.
///
/// Decodes an audio file and computes per-frame FFT frequency data
/// offline — no real-time playback needed.
class OfflineAudioAnalyzer {
  static const _channel = MethodChannel('com.renderloop/offline_analyzer');

  /// Analyze an audio file and return per-frame frequency data.
  ///
  /// [audioPath] — path to the audio file to analyze
  /// [fps] — target frame rate (must match video export FPS)
  /// [duration] — how long to analyze
  /// [startPosition] — where to start in the audio file
  ///
  /// Returns a list of [FrequencyData], one per video frame.
  static Future<List<FrequencyData>> analyze({
    required String audioPath,
    required int fps,
    required Duration duration,
    Duration startPosition = Duration.zero,
  }) async {
    final result = await _channel.invokeMethod('analyzeAudio', {
      'audioPath': audioPath,
      'fps': fps,
      'durationMs': duration.inMilliseconds,
      'startPositionMs': startPosition.inMilliseconds,
    });

    final List<dynamic> frames = result as List<dynamic>;
    return frames.map((frame) {
      final map = frame as Map;
      return FrequencyData(
        bass: (map['bass'] as num?)?.toDouble() ?? 0.0,
        mids: (map['mids'] as num?)?.toDouble() ?? 0.0,
        treble: (map['treble'] as num?)?.toDouble() ?? 0.0,
        energy: (map['energy'] as num?)?.toDouble() ?? 0.0,
      );
    }).toList();
  }
}
