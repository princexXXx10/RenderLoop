import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/models/frequency_data.dart';
import '../../core/models/visualizer_config.dart';
import 'shader_visualizer.dart';
import 'bar_visualizer.dart';

/// Available visualizer styles
enum VisualizerStyle {
  energyOrb('Energy Orb', Icons.circle_outlined, 'shaders/energy_orb.frag'),
  neonBars('Neon Bars', Icons.equalizer_rounded, 'shaders/neon_bars.frag'),
  waveformRing(
      'Waveform Ring', Icons.donut_large_rounded, 'shaders/waveform_ring.frag'),
  classicBars('Classic Bars', Icons.bar_chart_rounded, '');

  final String label;
  final IconData icon;
  final String shaderAsset;

  const VisualizerStyle(this.label, this.icon, this.shaderAsset);

  bool get isShader => shaderAsset.isNotEmpty;
}

/// Switcher widget that renders the selected visualizer style.
class VisualizerWidget extends StatelessWidget {
  final VisualizerStyle style;
  final FrequencyData frequencyData;
  final VisualizerConfig config;

  const VisualizerWidget({
    super.key,
    required this.style,
    required this.frequencyData,
    this.config = const VisualizerConfig(),
  });

  @override
  Widget build(BuildContext context) {
    if (style.isShader) {
      return ShaderVisualizer(
        shaderAsset: style.shaderAsset,
        frequencyData: frequencyData,
        config: config,
      );
    } else {
      return BarVisualizer(
        frequencyData: frequencyData,
        config: config,
      );
    }
  }
}

/// Horizontal row of style selector buttons
class VisualizerStyleSelector extends StatelessWidget {
  final VisualizerStyle currentStyle;
  final ValueChanged<VisualizerStyle> onStyleChanged;

  const VisualizerStyleSelector({
    super.key,
    required this.currentStyle,
    required this.onStyleChanged,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: VisualizerStyle.values.map((style) {
          final isSelected = style == currentStyle;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () => onStyleChanged(style),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOut,
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected
                      ? RLColors.primary.withValues(alpha: 0.2)
                      : RLColors.surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? RLColors.primary : RLColors.border,
                    width: isSelected ? 1.5 : 1.0,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: RLColors.primary.withValues(alpha: 0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          )
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      style.icon,
                      size: 16,
                      color:
                          isSelected ? RLColors.primary : RLColors.textMuted,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      style.label,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight:
                            isSelected ? FontWeight.w600 : FontWeight.w400,
                        color: isSelected
                            ? RLColors.primary
                            : RLColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
