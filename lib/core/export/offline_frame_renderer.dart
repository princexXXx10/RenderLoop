import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import '../models/frequency_data.dart';
import '../models/visualizer_config.dart';
import '../../features/visualizer/visualizer_widget.dart';

/// Renders visualizer frames offline (without a widget tree)
/// at the exact target resolution for video export.
///
/// For shader-based visualizers: loads the FragmentShader and sets
/// the same uniforms as _ShaderPainter (time, resolution, bass/mids/treble/energy).
///
/// For the classic bar visualizer: uses the same BarPainter logic.
class OfflineFrameRenderer {
  final int width;
  final int height;
  final VisualizerStyle style;
  final VisualizerConfig config;

  ui.FragmentShader? _shader;
  bool _initialized = false;

  OfflineFrameRenderer({
    required this.width,
    required this.height,
    required this.style,
    required this.config,
  });

  /// Load the shader program. Must be called before renderFrame().
  Future<void> initialize() async {
    if (_initialized) return;

    if (style.isShader) {
      try {
        final program = await ui.FragmentProgram.fromAsset(style.shaderAsset);
        _shader = program.fragmentShader();
      } catch (e) {
        debugPrint('OfflineFrameRenderer: Failed to load shader: $e');
      }
    }

    _initialized = true;
  }

  /// Render a single frame to RGBA bytes.
  ///
  /// [time] — elapsed time in seconds (for shader animation)
  /// [frequencyData] — audio frequency data for this frame
  Future<Uint8List?> renderFrame(double time, FrequencyData frequencyData) async {
    if (!_initialized) {
      await initialize();
    }

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
    );
    final size = Size(width.toDouble(), height.toDouble());

    if (style.isShader && _shader != null) {
      _renderShaderFrame(canvas, size, time, frequencyData);
    } else {
      _renderBarFrame(canvas, size, frequencyData);
    }

    final picture = recorder.endRecording();
    final image = await picture.toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);

    picture.dispose();
    image.dispose();

    return byteData?.buffer.asUint8List();
  }

  /// Render using GLSL fragment shader — same uniform layout as _ShaderPainter
  void _renderShaderFrame(
    Canvas canvas,
    Size size,
    double time,
    FrequencyData frequencyData,
  ) {
    final shader = _shader!;
    final intensity = config.intensityMultiplier;

    final bass = (frequencyData.bass * intensity).clamp(0.0, 1.0);
    final mids = (frequencyData.mids * intensity).clamp(0.0, 1.0);
    final treble = (frequencyData.treble * intensity).clamp(0.0, 1.0);
    final energy = (frequencyData.energy * intensity).clamp(0.0, 1.0);

    // Set uniforms in order matching the GLSL file
    shader.setFloat(0, time * config.speedMultiplier); // u_time
    shader.setFloat(1, size.width);                     // u_resolution.x
    shader.setFloat(2, size.height);                    // u_resolution.y
    shader.setFloat(3, bass);                           // u_bass
    shader.setFloat(4, mids);                           // u_mids
    shader.setFloat(5, treble);                         // u_treble
    shader.setFloat(6, energy);                         // u_energy

    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  /// Render using classic bar visualizer — matches BarPainter logic
  void _renderBarFrame(
    Canvas canvas,
    Size size,
    FrequencyData frequencyData,
  ) {
    const int barCount = 24;
    final barWidth = size.width / barCount;
    final gap = barWidth * 0.2;
    final actualBarWidth = barWidth - gap;
    final intensity = config.intensityMultiplier;

    final primaryColor = config.colorTheme.primary;
    final secondaryColor = config.colorTheme.secondary;
    const tertiaryColor = Color(0xFF00E5FF); // RLColors.tertiary

    for (int i = 0; i < barCount; i++) {
      final fi = i / barCount;
      // Use deterministic random per bar (same seed as BarPainter)
      final barRandom = Random(42 + i);

      double barHeight;
      Color barColor;

      if (fi < 0.3) {
        barHeight = frequencyData.bass * intensity *
            (0.5 + barRandom.nextDouble() * 0.4);
        barColor = Color.lerp(secondaryColor, primaryColor, fi / 0.3)!;
      } else if (fi < 0.7) {
        barHeight = frequencyData.mids * intensity *
            (0.4 + barRandom.nextDouble() * 0.35);
        barColor = Color.lerp(
          primaryColor,
          tertiaryColor,
          (fi - 0.3) / 0.4,
        )!;
      } else {
        barHeight = frequencyData.treble * intensity *
            (0.3 + barRandom.nextDouble() * 0.3);
        barColor = Color.lerp(
          tertiaryColor,
          secondaryColor,
          (fi - 0.7) / 0.3,
        )!;
      }

      barHeight *= 0.6 + sin(i * 0.8) * 0.4;
      barHeight = barHeight.clamp(0.03, 0.95);

      final pixelBarHeight = barHeight * size.height;
      final x = i * barWidth + gap / 2;
      final y = size.height - pixelBarHeight;

      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, actualBarWidth, pixelBarHeight),
        Radius.circular(actualBarWidth / 2),
      );

      // Glow
      final glowPaint = Paint()
        ..color = barColor.withValues(alpha: 0.3 * frequencyData.energy)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);
      canvas.drawRRect(rrect, glowPaint);

      // Gradient bar
      final barPaint = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [barColor, barColor.withValues(alpha: 0.5)],
        ).createShader(Rect.fromLTWH(x, y, actualBarWidth, pixelBarHeight));
      canvas.drawRRect(rrect, barPaint);

      // Bright cap
      final capRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, actualBarWidth, 3),
        Radius.circular(actualBarWidth / 2),
      );
      canvas.drawRRect(capRect, Paint()..color = barColor.withValues(alpha: 0.9));
    }
  }

  /// Clean up resources
  void dispose() {
    _shader?.dispose();
    _shader = null;
    _initialized = false;
  }
}
