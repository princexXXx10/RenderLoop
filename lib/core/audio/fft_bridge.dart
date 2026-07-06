import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../models/frequency_data.dart';

/// Bridge between native audio FFT analysis and Dart.
///
/// On Android: uses `android.media.audiofx.Visualizer` via platform channels.
/// On iOS: uses `AVAudioEngine` + `vDSP` FFT via platform channels.
/// On desktop/web: falls back to mock data for development.
///
/// Usage:
///   final bridge = FFTBridge();
///   bridge.start(audioSessionId: player.androidAudioSessionId);
///   bridge.frequencyStream.listen((data) => updateVisualizer(data));
class FFTBridge {
  static const _eventChannel = EventChannel('com.renderloop/fft');
  static const _methodChannel = MethodChannel('com.renderloop/fft_ctl');

  StreamSubscription? _nativeSub;
  StreamController<FrequencyData>? _controller;
  Timer? _mockTimer;
  bool _isActive = false;
  bool _useMock = false;

  /// Whether the bridge is currently streaming data
  bool get isActive => _isActive;

  /// Whether we're using mock data (desktop/web fallback)
  bool get isMockMode => _useMock;

  /// Stream of frequency data.
  /// ~20 FPS from native, interpolated to 60 FPS on the Dart side.
  Stream<FrequencyData> get frequencyStream {
    _controller ??= StreamController<FrequencyData>.broadcast();
    return _controller!.stream;
  }

  /// Start the native FFT analyzer.
  /// [audioSessionId] is required on Android (from just_audio's androidAudioSessionId).
  /// On iOS, the audio session ID is not needed (AVAudioEngine taps the system mixer).
  Future<void> start({int? audioSessionId}) async {
    if (_isActive) return;
    _isActive = true;
    _controller ??= StreamController<FrequencyData>.broadcast();

    // Check if we're on a supported mobile platform
    if (_isMobilePlatform) {
      await _startNative(audioSessionId);
    } else {
      _startMock();
    }
  }

  /// Start native platform channel FFT
  Future<void> _startNative(int? audioSessionId) async {
    try {
      // On Android, RECORD_AUDIO is a dangerous permission required by the
      // Visualizer API — must be requested at runtime, not just in the manifest.
      if (Platform.isAndroid) {
        final status = await Permission.microphone.request();
        if (!status.isGranted) {
          debugPrint('FFTBridge: RECORD_AUDIO permission denied, using mock data');
          _startMock();
          return;
        }
      }

      // Tell native side to start the audio analyzer
      await _methodChannel.invokeMethod('start', {
        'audioSessionId': audioSessionId,
      });

      // Listen to the native FFT event stream
      _nativeSub = _eventChannel
          .receiveBroadcastStream()
          .listen(_onNativeData, onError: _onNativeError);

      _useMock = false;

      // Start the interpolation timer for smooth 60 FPS
      _startInterpolation();
    } on PlatformException catch (e) {
      // If native fails, fall back to mock
      debugPrint('FFTBridge: Native init failed (${e.message}), using mock data');
      _startMock();
    } on MissingPluginException {
      // Platform channel not available — fall back to mock
      debugPrint('FFTBridge: Platform channel not available, using mock data');
      _startMock();
    }
  }

  // ── Native data handling ──────────────────────────────────────────

  // Latest values from native (arrives at ~20 FPS)
  FrequencyData _latestNative = FrequencyData.silence;
  FrequencyData _currentInterpolated = FrequencyData.silence;
  Timer? _interpTimer;

  void _onNativeData(dynamic event) {
    if (event is Map) {
      _latestNative = FrequencyData(
        bass: (event['bass'] as num?)?.toDouble() ?? 0.0,
        mids: (event['mids'] as num?)?.toDouble() ?? 0.0,
        treble: (event['treble'] as num?)?.toDouble() ?? 0.0,
        energy: (event['energy'] as num?)?.toDouble() ?? 0.0,
      );
    }
  }

  void _onNativeError(dynamic error) {
    debugPrint('FFTBridge native error: $error');
  }

  /// Interpolate between native snapshots at 60 FPS for smooth visuals.
  /// Native Visualizer fires at ~20 FPS; we lerp to fill the gaps.
  void _startInterpolation() {
    _interpTimer?.cancel();
    _interpTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      // Lerp current values toward the latest native snapshot
      const lerpSpeed = 0.3;
      _currentInterpolated = FrequencyData(
        bass: _lerp(_currentInterpolated.bass, _latestNative.bass, lerpSpeed),
        mids: _lerp(_currentInterpolated.mids, _latestNative.mids, lerpSpeed),
        treble: _lerp(
            _currentInterpolated.treble, _latestNative.treble, lerpSpeed),
        energy: _lerp(
            _currentInterpolated.energy, _latestNative.energy, lerpSpeed),
      );
      _controller?.add(_currentInterpolated);
    });
  }

  double _lerp(double a, double b, double t) => a + (b - a) * t;

  // ── Mock mode (desktop/web fallback) ──────────────────────────────

  final _random = Random();

  void _startMock() {
    _useMock = true;

    double bassPhase = 0;
    double midsPhase = 0.3;
    double treblePhase = 0.7;

    _mockTimer = Timer.periodic(const Duration(milliseconds: 16), (timer) {
      bassPhase += 0.08 + _random.nextDouble() * 0.04;
      midsPhase += 0.05 + _random.nextDouble() * 0.03;
      treblePhase += 0.12 + _random.nextDouble() * 0.05;

      final bass = (sin(bassPhase) * 0.4 + 0.5 + _random.nextDouble() * 0.1)
          .clamp(0.0, 1.0);
      final mids = (sin(midsPhase) * 0.3 + 0.4 + _random.nextDouble() * 0.15)
          .clamp(0.0, 1.0);
      final treble =
          (sin(treblePhase) * 0.35 + 0.3 + _random.nextDouble() * 0.2)
              .clamp(0.0, 1.0);
      final energy = (bass * 0.5 + mids * 0.3 + treble * 0.2).clamp(0.0, 1.0);

      _controller?.add(FrequencyData(
        bass: bass,
        mids: mids,
        treble: treble,
        energy: energy,
        timestampUs: timer.tick * 16000,
      ));
    });
  }

  // ── Lifecycle ─────────────────────────────────────────────────────

  /// Stop the frequency stream
  Future<void> stop() async {
    _interpTimer?.cancel();
    _interpTimer = null;
    _mockTimer?.cancel();
    _mockTimer = null;
    _nativeSub?.cancel();
    _nativeSub = null;
    _isActive = false;

    if (_isMobilePlatform && !_useMock) {
      try {
        await _methodChannel.invokeMethod('stop');
      } catch (_) {}
    }
  }

  /// Clean up all resources
  Future<void> dispose() async {
    await stop();
    _controller?.close();
    _controller = null;
  }

  /// Whether we're running on Android or iOS
  bool get _isMobilePlatform {
    try {
      return Platform.isAndroid || Platform.isIOS;
    } catch (_) {
      return false;
    }
  }
}
