import 'dart:math';
import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/models/frequency_data.dart';
import '../../core/models/visualizer_config.dart';

/// CustomPainter-based bar visualizer — no shader dependency.
/// Works on all platforms as a fallback visualization.
class BarVisualizer extends StatelessWidget {
  final FrequencyData frequencyData;
  final VisualizerConfig config;

  const BarVisualizer({
    super.key,
    required this.frequencyData,
    this.config = const VisualizerConfig(),
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: RLColors.surface,
        child: CustomPaint(
          painter: _BarPainter(
            frequencyData: frequencyData,
            config: config,
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _BarPainter extends CustomPainter {
  final FrequencyData frequencyData;
  final VisualizerConfig config;

  _BarPainter({
    required this.frequencyData,
    required this.config,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const int barCount = 24;
    final barWidth = size.width / barCount;
    final gap = barWidth * 0.2;
    final actualBarWidth = barWidth - gap;
    final random = Random(42);
    final intensity = config.intensityMultiplier;

    // Use color theme colors
    final primaryColor = config.colorTheme.primary;
    final secondaryColor = config.colorTheme.secondary;

    for (int i = 0; i < barCount; i++) {
      final fi = i / barCount;

      double height;
      Color barColor;

      if (fi < 0.3) {
        height = frequencyData.bass * intensity *
            (0.5 + random.nextDouble() * 0.4);
        barColor = Color.lerp(secondaryColor, primaryColor, fi / 0.3)!;
      } else if (fi < 0.7) {
        height = frequencyData.mids * intensity *
            (0.4 + random.nextDouble() * 0.35);
        barColor = Color.lerp(
          primaryColor,
          RLColors.tertiary,
          (fi - 0.3) / 0.4,
        )!;
      } else {
        height = frequencyData.treble * intensity *
            (0.3 + random.nextDouble() * 0.3);
        barColor = Color.lerp(
          RLColors.tertiary,
          secondaryColor,
          (fi - 0.7) / 0.3,
        )!;
      }

      height *= 0.6 + sin(i * 0.8) * 0.4;
      height = height.clamp(0.03, 0.95);

      final barHeight = height * size.height;
      final x = i * barWidth + gap / 2;
      final y = size.height - barHeight;

      final rrect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, actualBarWidth, barHeight),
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
        ).createShader(Rect.fromLTWH(x, y, actualBarWidth, barHeight));
      canvas.drawRRect(rrect, barPaint);

      // Bright cap
      final capRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, y, actualBarWidth, 3),
        Radius.circular(actualBarWidth / 2),
      );
      canvas.drawRRect(capRect, Paint()..color = barColor.withValues(alpha: 0.9));
    }

    // Bottom reflection
    final reflPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.bottomCenter,
        end: Alignment.topCenter,
        colors: [
          primaryColor.withValues(alpha: 0.05 * frequencyData.energy),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(
          0, size.height * 0.85, size.width, size.height * 0.15));
    canvas.drawRect(
      Rect.fromLTWH(0, size.height * 0.85, size.width, size.height * 0.15),
      reflPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _BarPainter oldDelegate) => true;
}
