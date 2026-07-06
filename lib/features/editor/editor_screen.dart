import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/audio/fft_bridge.dart';
import '../../core/models/frequency_data.dart';
import '../../core/models/visualizer_config.dart';
import '../visualizer/visualizer_widget.dart';
import 'controls_panel.dart';

/// The main editor screen — full-screen visualizer with floating controls.
///
/// Layout:
///   - Full-bleed visualizer as the background
///   - Floating top bar (song info, play/pause, back button)
///   - Draggable bottom sheet for controls
///   - Export FAB in the bottom-right
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key});

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final AudioService _audioService = AudioService();
  final FFTBridge _fftBridge = FFTBridge();

  // Audio state
  String? _songTitle;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  bool _isLoaded = false;

  // Visualizer state
  FrequencyData _currentFreq = FrequencyData.silence;
  VisualizerStyle _visualizerStyle = VisualizerStyle.energyOrb;
  VisualizerConfig _config = const VisualizerConfig();

  // UI state
  bool _showControls = true;

  final List<StreamSubscription> _subs = [];

  @override
  void initState() {
    super.initState();
    _setupListeners();
  }

  void _setupListeners() {
    _subs.add(_audioService.positionStream.listen((pos) {
      if (mounted) setState(() => _position = pos);
    }));
    _subs.add(_audioService.durationStream.listen((dur) {
      if (mounted && dur != null) setState(() => _duration = dur);
    }));
    _subs.add(_audioService.playingStream.listen((playing) {
      if (mounted) setState(() => _isPlaying = playing);
    }));
    _subs.add(_fftBridge.frequencyStream.listen((freq) {
      if (mounted) setState(() => _currentFreq = freq);
    }));
  }

  Future<void> _pickAndLoadSong() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      allowMultiple: false,
    );

    if (result != null && result.files.single.path != null) {
      final file = result.files.single;
      final path = file.path!;

      try {
        await _audioService.loadFile(path);
        await _fftBridge.start(
          audioSessionId: _audioService.androidAudioSessionId,
        );
        setState(() {
          _songTitle = file.name.replaceAll(RegExp(r'\.[^.]+$'), '');
          _isLoaded = true;
        });
        await _audioService.play();
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to load: $e'),
              backgroundColor: RLColors.secondary,
            ),
          );
        }
      }
    }
  }

  String _formatDuration(Duration d) {
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  void dispose() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _fftBridge.dispose();
    _audioService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // ── Full-screen visualizer ──────────────────────
          Positioned.fill(
            child: GestureDetector(
              onTap: () => setState(() => _showControls = !_showControls),
              child: _isLoaded
                  ? VisualizerWidget(
                      style: _visualizerStyle,
                      frequencyData: _currentFreq,
                      config: _config,
                    )
                  : Container(
                      decoration: const BoxDecoration(
                        gradient: RLColors.surfaceGradient,
                      ),
                    ),
            ),
          ),

          // ── Top bar ────────────────────────────────────
          if (_showControls)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildTopBar(),
            ),

          // ── Empty state (no song loaded) ───────────────
          if (!_isLoaded)
            Center(child: _buildEmptyState()),

          // ── Bottom controls sheet ──────────────────────
          if (_isLoaded && _showControls)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomSheet(),
            ),

          // ── Export FAB ─────────────────────────────────
          if (_isLoaded && _showControls)
            Positioned(
              right: 20,
              bottom: 20,
              child: _buildExportFab(),
            ),
        ],
      ),
    );
  }

  // ── Top Bar ─────────────────────────────────────────────

  Widget _buildTopBar() {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.6),
            Colors.transparent,
          ],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              // Back button
              _buildGlassButton(
                icon: Icons.arrow_back_rounded,
                onTap: () => Navigator.of(context).pop(),
              ),
              const SizedBox(width: 12),

              // Song info
              if (_isLoaded) ...[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _songTitle ?? 'Unknown',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_formatDuration(_position)} / ${_formatDuration(_duration)}',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.6),
                          fontSize: 11,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                // Play/pause
                _buildGlassButton(
                  icon: _isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  onTap: () => _audioService.togglePlayPause(),
                  size: 44,
                ),
                const SizedBox(width: 8),
                // Pick new song
                _buildGlassButton(
                  icon: Icons.folder_open_rounded,
                  onTap: _pickAndLoadSong,
                ),
              ] else
                const Expanded(
                  child: Text(
                    'RenderLoop',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),

              // FFT mode badge
              if (_isLoaded)
                Container(
                  margin: const EdgeInsets.only(left: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: (_fftBridge.isMockMode
                            ? RLColors.secondary
                            : RLColors.accent)
                        .withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: (_fftBridge.isMockMode
                              ? RLColors.secondary
                              : RLColors.accent)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _fftBridge.isMockMode ? 'MOCK' : 'LIVE',
                    style: TextStyle(
                      fontSize: 8,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.0,
                      color: _fftBridge.isMockMode
                          ? RLColors.secondary
                          : RLColors.accent,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(duration: 300.ms).slideY(begin: -0.3, end: 0);
  }

  Widget _buildGlassButton({
    required IconData icon,
    required VoidCallback onTap,
    double size = 38,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.15),
          ),
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.5),
      ),
    );
  }

  // ── Empty State ─────────────────────────────────────────

  Widget _buildEmptyState() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              colors: [
                RLColors.primary.withValues(alpha: 0.2),
                RLColors.primary.withValues(alpha: 0.05),
                Colors.transparent,
              ],
            ),
          ),
          child: const Icon(
            Icons.music_note_rounded,
            size: 56,
            color: RLColors.primary,
          ),
        )
            .animate(onPlay: (c) => c.repeat(reverse: true))
            .scale(
                begin: const Offset(0.9, 0.9),
                end: const Offset(1.1, 1.1),
                duration: 2000.ms)
            .shimmer(
                duration: 2000.ms,
                color: RLColors.primary.withValues(alpha: 0.3)),
        const SizedBox(height: 32),
        const Text(
          'Drop a beat',
          style: TextStyle(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Pick a song to start the\nvisualization engine',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.5),
            fontSize: 14,
          ),
        ),
        const SizedBox(height: 40),
        GestureDetector(
          onTap: _pickAndLoadSong,
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
            decoration: BoxDecoration(
              gradient: RLColors.primaryGradient,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: RLColors.primary.withValues(alpha: 0.4),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.folder_open_rounded,
                    color: Colors.white, size: 22),
                SizedBox(width: 12),
                Text(
                  'Select a Song',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ).animate().fadeIn(duration: 600.ms).slideY(begin: 0.2, end: 0);
  }

  // ── Bottom Sheet ────────────────────────────────────────

  Widget _buildBottomSheet() {
    return DraggableScrollableSheet(
      initialChildSize: 0.38,
      minChildSize: 0.12,
      maxChildSize: 0.65,
      snap: true,
      snapSizes: const [0.12, 0.38, 0.65],
      builder: (context, scrollController) {
        return SingleChildScrollView(
          controller: scrollController,
          child: Column(
            children: [
              // Mini player bar (always visible)
              _buildMiniPlayer(),
              // Expanding controls
              ControlsPanel(
                config: _config,
                currentStyle: _visualizerStyle,
                onConfigChanged: (c) => setState(() => _config = c),
                onStyleChanged: (s) => setState(() => _visualizerStyle = s),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildMiniPlayer() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Column(
        children: [
          // Seek bar
          SliderTheme(
            data: SliderTheme.of(context).copyWith(
              trackHeight: 3,
              activeTrackColor: _config.colorTheme.primary,
              inactiveTrackColor:
                  _config.colorTheme.primary.withValues(alpha: 0.15),
              thumbColor: _config.colorTheme.primary,
              thumbShape:
                  const RoundSliderThumbShape(enabledThumbRadius: 5),
              overlayShape:
                  const RoundSliderOverlayShape(overlayRadius: 12),
            ),
            child: Slider(
              value: _duration.inMilliseconds > 0
                  ? (_position.inMilliseconds / _duration.inMilliseconds)
                      .clamp(0.0, 1.0)
                  : 0.0,
              onChanged: (value) {
                _audioService.seek(Duration(
                  milliseconds:
                      (value * _duration.inMilliseconds).round(),
                ));
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── Export FAB ──────────────────────────────────────────

  Widget _buildExportFab() {
    return GestureDetector(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Video export coming in Phase 5!'),
            backgroundColor: RLColors.surface,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        );
      },
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          gradient: RLColors.neonGradient,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: RLColors.primary.withValues(alpha: 0.4),
              blurRadius: 20,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(
          Icons.download_rounded,
          color: Colors.white,
          size: 26,
        ),
      ),
    )
        .animate()
        .fadeIn(delay: 400.ms, duration: 400.ms)
        .scale(begin: const Offset(0.5, 0.5), end: const Offset(1.0, 1.0));
  }
}
