import 'package:flutter/material.dart';

/// Color themes for the visualizer
enum ColorTheme {
  neon(
    'Neon',
    Color(0xFF00E5FF),
    Color(0xFFFF006E),
    Icons.auto_awesome,
  ),
  sunset(
    'Sunset',
    Color(0xFFFF6B35),
    Color(0xFFFF1493),
    Icons.wb_twilight_rounded,
  ),
  arctic(
    'Arctic',
    Color(0xFF88D4FF),
    Color(0xFFE8EAFF),
    Icons.ac_unit_rounded,
  ),
  toxic(
    'Toxic',
    Color(0xFF39FF14),
    Color(0xFFCCFF00),
    Icons.science_rounded,
  );

  final String label;
  final Color primary;
  final Color secondary;
  final IconData icon;

  const ColorTheme(this.label, this.primary, this.secondary, this.icon);
}

/// Configuration for the visualizer — adjustable via the editor controls.
class VisualizerConfig {
  /// How strongly the visualizer reacts to audio (0.0–1.0)
  final double intensity;

  /// Animation speed multiplier (0.0–1.0 mapped to 0.2x–2.0x)
  final double speed;

  /// Active color theme
  final ColorTheme colorTheme;

  const VisualizerConfig({
    this.intensity = 0.7,
    this.speed = 0.5,
    this.colorTheme = ColorTheme.neon,
  });

  /// Speed value mapped to a usable multiplier (0.2x to 2.0x)
  double get speedMultiplier => 0.2 + speed * 1.8;

  /// Intensity value mapped to a usable multiplier (0.3x to 1.5x)
  double get intensityMultiplier => 0.3 + intensity * 1.2;

  VisualizerConfig copyWith({
    double? intensity,
    double? speed,
    ColorTheme? colorTheme,
  }) {
    return VisualizerConfig(
      intensity: intensity ?? this.intensity,
      speed: speed ?? this.speed,
      colorTheme: colorTheme ?? this.colorTheme,
    );
  }
}
