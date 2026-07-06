import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:media_kit/media_kit.dart' as mk;

/// Wraps audio playback — uses just_audio on mobile, media_kit on desktop.
class AudioService {
  final bool _useMediaKit;
  ja.AudioPlayer? _jaPlayer;
  mk.Player? _mkPlayer;

  // Internal stream controllers for a unified API
  final _positionCtrl = StreamController<Duration>.broadcast();
  final _durationCtrl = StreamController<Duration?>.broadcast();
  final _playingCtrl = StreamController<bool>.broadcast();

  AudioService()
      : _useMediaKit = !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
    if (_useMediaKit) {
      _initMediaKit();
    } else {
      _initJustAudio();
    }
  }

  // ── Initializers ─────────────────────────────────────────

  void _initJustAudio() {
    _jaPlayer = ja.AudioPlayer();
    _jaPlayer!.positionStream.listen((p) => _positionCtrl.add(p));
    _jaPlayer!.durationStream.listen((d) => _durationCtrl.add(d));
    _jaPlayer!.playingStream.listen((p) => _playingCtrl.add(p));
  }

  void _initMediaKit() {
    try {
      _mkPlayer = mk.Player();

      // Listen to media_kit streams
      _mkPlayer!.stream.duration.listen((d) => _durationCtrl.add(d));
      _mkPlayer!.stream.playing.listen((p) => _playingCtrl.add(p));
      _mkPlayer!.stream.position.listen((p) => _positionCtrl.add(p));
    } catch (e) {
      debugPrint('AudioService: media_kit init failed: $e');
      _mkPlayer = null;
    }
  }

  // ── Reactive streams ─────────────────────────────────────

  Stream<Duration> get positionStream => _positionCtrl.stream;
  Stream<Duration?> get durationStream => _durationCtrl.stream;
  Stream<bool> get playingStream => _playingCtrl.stream;

  Duration get position {
    if (_useMediaKit) return _mkPlayer?.state.position ?? Duration.zero;
    return _jaPlayer?.position ?? Duration.zero;
  }

  Duration? get duration {
    if (_useMediaKit) return _mkPlayer?.state.duration;
    return _jaPlayer?.duration;
  }

  bool get isPlaying {
    if (_useMediaKit) return _mkPlayer?.state.playing ?? false;
    return _jaPlayer?.playing ?? false;
  }

  /// Native audio session ID — only available on Android via just_audio.
  int? get androidAudioSessionId {
    if (_useMediaKit) return null;
    return _jaPlayer?.androidAudioSessionId;
  }

  // ── File loading ─────────────────────────────────────────

  Future<Duration?> loadFile(String filePath) async {
    try {
      if (_useMediaKit) {
        if (_mkPlayer == null) {
          throw AudioServiceException('Audio engine not available');
        }
        await _mkPlayer!.open(mk.Media(filePath), play: false);
        // Wait briefly for duration to be read
        await Future.delayed(const Duration(milliseconds: 300));
        return _mkPlayer!.state.duration;
      } else {
        return await _jaPlayer!.setFilePath(filePath);
      }
    } catch (e) {
      throw AudioServiceException('Failed to load file: $e');
    }
  }

  // ── Playback controls ────────────────────────────────────

  Future<void> play() async {
    if (_useMediaKit) {
      await _mkPlayer?.play();
    } else {
      await _jaPlayer?.play();
    }
  }

  Future<void> pause() async {
    if (_useMediaKit) {
      await _mkPlayer?.pause();
    } else {
      await _jaPlayer?.pause();
    }
  }

  Future<void> stop() async {
    if (_useMediaKit) {
      await _mkPlayer?.stop();
    } else {
      await _jaPlayer?.stop();
    }
  }

  Future<void> seek(Duration position) async {
    if (_useMediaKit) {
      await _mkPlayer?.seek(position);
    } else {
      await _jaPlayer?.seek(position);
    }
  }

  Future<void> togglePlayPause() async {
    if (isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  // ── Cleanup ──────────────────────────────────────────────

  Future<void> dispose() async {
    await _positionCtrl.close();
    await _durationCtrl.close();
    await _playingCtrl.close();
    if (_useMediaKit) {
      await _mkPlayer?.dispose();
    } else {
      await _jaPlayer?.dispose();
    }
  }
}

/// Exception thrown by [AudioService] operations
class AudioServiceException implements Exception {
  final String message;
  const AudioServiceException(this.message);

  @override
  String toString() => 'AudioServiceException: $message';
}
