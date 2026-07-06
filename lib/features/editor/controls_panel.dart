import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../core/models/visualizer_config.dart';
import '../visualizer/visualizer_widget.dart';

/// Glassmorphism controls panel for adjusting the visualizer in real-time.
class ControlsPanel extends StatelessWidget {
  final VisualizerConfig config;
  final VisualizerStyle currentStyle;
  final ValueChanged<VisualizerConfig> onConfigChanged;
  final ValueChanged<VisualizerStyle> onStyleChanged;

  const ControlsPanel({
    super.key,
    required this.config,
    required this.currentStyle,
    required this.onConfigChanged,
    required this.onStyleChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RLColors.surface.withValues(alpha: 0.85),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: RLColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 30,
            offset: const Offset(0, -8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: RLColors.textMuted.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 20),

          // Section: Visualizer Style
          _buildSectionLabel(context, 'VISUALIZER'),
          const SizedBox(height: 10),
          VisualizerStyleSelector(
            currentStyle: currentStyle,
            onStyleChanged: onStyleChanged,
          ),
          const SizedBox(height: 24),

          // Section: Intensity
          _buildSectionLabel(context, 'INTENSITY'),
          const SizedBox(height: 4),
          _buildSlider(
            context,
            value: config.intensity,
            icon: Icons.flash_on_rounded,
            activeColor: RLColors.primary,
            onChanged: (v) =>
                onConfigChanged(config.copyWith(intensity: v)),
          ),
          const SizedBox(height: 16),

          // Section: Speed
          _buildSectionLabel(context, 'SPEED'),
          const SizedBox(height: 4),
          _buildSlider(
            context,
            value: config.speed,
            icon: Icons.speed_rounded,
            activeColor: RLColors.secondary,
            onChanged: (v) =>
                onConfigChanged(config.copyWith(speed: v)),
          ),
          const SizedBox(height: 24),

          // Section: Color Theme
          _buildSectionLabel(context, 'COLOR THEME'),
          const SizedBox(height: 12),
          _buildColorThemeGrid(context),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelLarge?.copyWith(
                fontSize: 10,
                letterSpacing: 1.8,
                color: RLColors.textMuted,
              ),
        ),
      ),
    );
  }

  Widget _buildSlider(
    BuildContext context, {
    required double value,
    required IconData icon,
    required Color activeColor,
    required ValueChanged<double> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: activeColor.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: activeColor),
          ),
          Expanded(
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                activeTrackColor: activeColor,
                inactiveTrackColor: RLColors.border,
                thumbColor: activeColor,
                thumbShape:
                    const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape:
                    const RoundSliderOverlayShape(overlayRadius: 16),
                overlayColor: activeColor.withValues(alpha: 0.15),
              ),
              child: Slider(
                value: value,
                onChanged: onChanged,
              ),
            ),
          ),
          SizedBox(
            width: 36,
            child: Text(
              '${(value * 100).round()}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: activeColor,
                fontFamily: 'monospace',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildColorThemeGrid(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Row(
        children: ColorTheme.values.map((theme) {
          final isSelected = theme == config.colorTheme;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: GestureDetector(
                onTap: () =>
                    onConfigChanged(config.copyWith(colorTheme: theme)),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  curve: Curves.easeOut,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: isSelected
                          ? theme.primary
                          : RLColors.border,
                      width: isSelected ? 2 : 1,
                    ),
                    color: isSelected
                        ? theme.primary.withValues(alpha: 0.12)
                        : RLColors.surface,
                    boxShadow: isSelected
                        ? [
                            BoxShadow(
                              color: theme.primary.withValues(alpha: 0.25),
                              blurRadius: 12,
                            )
                          ]
                        : null,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Color swatch
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: theme.primary,
                              boxShadow: [
                                BoxShadow(
                                  color:
                                      theme.primary.withValues(alpha: 0.4),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 14,
                            height: 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: theme.secondary,
                              boxShadow: [
                                BoxShadow(
                                  color: theme.secondary
                                      .withValues(alpha: 0.4),
                                  blurRadius: 6,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        theme.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: isSelected
                              ? theme.primary
                              : RLColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
