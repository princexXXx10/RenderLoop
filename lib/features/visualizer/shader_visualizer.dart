import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import '../../core/models/frequency_data.dart';
import '../../core/models/visualizer_config.dart';

/// Renders a GLSL fragment shader that reacts to audio frequency data.
///
/// Loads a compiled shader from assets, then on each frame sets
/// the uniform values (time, resolution, bass/mids/treble/energy,
/// intensity, speed, and color theme) and paints a full-bleed rect.
class ShaderVisualizer extends StatefulWidget {
  final String shaderAsset;
  final FrequencyData frequencyData;
  final VisualizerConfig config;

  const ShaderVisualizer({
    super.key,
    required this.shaderAsset,
    required this.frequencyData,
    this.config = const VisualizerConfig(),
  });

  @override
  State<ShaderVisualizer> createState() => _ShaderVisualizerState();
}

class _ShaderVisualizerState extends State<ShaderVisualizer>
    with SingleTickerProviderStateMixin {
  ui.FragmentShader? _shader;
  late Ticker _ticker;
  double _time = 0;
  bool _shaderFailed = false;

  @override
  void initState() {
    super.initState();
    _loadShader();
    _ticker = createTicker(_onTick);
    _ticker.start();
  }

  Future<void> _loadShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(widget.shaderAsset);
      if (mounted) {
        setState(() {
          _shader = program.fragmentShader();
        });
      }
    } catch (e) {
      debugPrint('ShaderVisualizer: Failed to load ${widget.shaderAsset}: $e');
      if (mounted) setState(() => _shaderFailed = true);
    }
  }

  void _onTick(Duration elapsed) {
    setState(() {
      _time = elapsed.inMicroseconds / 1000000.0;
    });
  }

  @override
  void didUpdateWidget(covariant ShaderVisualizer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.shaderAsset != widget.shaderAsset) {
      _shader?.dispose();
      _shader = null;
      _shaderFailed = false;
      _loadShader();
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_shaderFailed) {
      return const Center(
        child: Text(
          'Shader not available',
          style: TextStyle(color: Colors.white38),
        ),
      );
    }

    if (_shader == null) {
      return const Center(
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: CustomPaint(
        painter: _ShaderPainter(
          shader: _shader!,
          time: _time * widget.config.speedMultiplier,
          frequencyData: widget.frequencyData,
          intensityMultiplier: widget.config.intensityMultiplier,
          colorTheme: widget.config.colorTheme,
        ),
        child: const SizedBox.expand(),
      ),
    );
  }
}

/// CustomPainter that sets GLSL uniforms and paints the shader.
///
/// Uniform layout (must match the .frag file order):
///   0: u_time       (float)
///   1: u_resolution (vec2 → 2 floats)
///   3: u_bass       (float)
///   4: u_mids       (float)
///   5: u_treble     (float)
///   6: u_energy     (float)
class _ShaderPainter extends CustomPainter {
  final ui.FragmentShader shader;
  final double time;
  final FrequencyData frequencyData;
  final double intensityMultiplier;
  final ColorTheme colorTheme;

  _ShaderPainter({
    required this.shader,
    required this.time,
    required this.frequencyData,
    required this.intensityMultiplier,
    required this.colorTheme,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Apply intensity multiplier to frequency values
    final bass = (frequencyData.bass * intensityMultiplier).clamp(0.0, 1.0);
    final mids = (frequencyData.mids * intensityMultiplier).clamp(0.0, 1.0);
    final treble = (frequencyData.treble * intensityMultiplier).clamp(0.0, 1.0);
    final energy = (frequencyData.energy * intensityMultiplier).clamp(0.0, 1.0);

    // Set uniforms in order matching the GLSL file
    shader.setFloat(0, time);          // u_time (already speed-adjusted)
    shader.setFloat(1, size.width);    // u_resolution.x
    shader.setFloat(2, size.height);   // u_resolution.y
    shader.setFloat(3, bass);          // u_bass
    shader.setFloat(4, mids);          // u_mids
    shader.setFloat(5, treble);        // u_treble
    shader.setFloat(6, energy);        // u_energy

    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _ShaderPainter oldDelegate) => true;
}
