import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:file_picker/file_picker.dart';
import '../../app/theme.dart';
import '../../core/audio/audio_service.dart';
import '../../core/audio/fft_bridge.dart';
import '../../core/models/frequency_data.dart';
import '../../core/models/visualizer_config.dart';
import '../visualizer/visualizer_widget.dart';
import 'export_dialog.dart';

/// Main visualizer screen — pick a song and see it visualized.
/// Load an MP3, play it, and watch the audio react in real-time.
class SandboxScreen extends StatefulWidget {
  const SandboxScreen({super.key});

  @override
  State<SandboxScreen> createState() => _SandboxScreenState();
}

class _SandboxScreenState extends State<SandboxScreen>
    with TickerProviderStateMixin {
  final AudioService _audioService = AudioService();
  final FFTBridge _fftBridge = FFTBridge();

  // State
  String? _songTitle;
  // Will be used for audio muxing in Phase 5.1
  // ignore: unused_field
  String? _audioFilePath;

  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isPlaying = false;
  bool _isLoaded = false;
  FrequencyData _currentFreq = FrequencyData.silence;
  VisualizerStyle _visualizerStyle = VisualizerStyle.energyOrb;

  // Export
  final GlobalKey _visualizerRepaintKey = GlobalKey();

  // Subscriptions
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
          _audioFilePath = path;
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

  /// Label showing whether we're receiving native or mock FFT data
  String get _fftModeLabel => _fftBridge.isMockMode ? 'MOCK' : 'NATIVE';
  Color get _fftModeColor => _fftBridge.isMockMode ? RLColors.secondary : RLColors.accent;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RLColors.surfaceGradient,
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildHeader(),
              Expanded(
                child: _isLoaded ? _buildPlayerView() : _buildEmptyState(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              gradient: RLColors.neonGradient,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.graphic_eq_rounded, size: 22, color: Colors.white),
          ),
          const SizedBox(width: 12),
          Text(
            'RenderLoop',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const Spacer(),
          if (_isLoaded)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: _fftModeColor.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: _fftModeColor.withValues(alpha: 0.3)),
              ),
              child: Text(
                _fftModeLabel,
                style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: _fftModeColor,
                  fontSize: 9,
                  letterSpacing: 1.2,
                ),
              ),
            ),
        ],
      ),
    ).animate().fadeIn(duration: 400.ms).slideY(begin: -0.3, end: 0);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Animated icon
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
              .scale(begin: const Offset(0.9, 0.9), end: const Offset(1.1, 1.1), duration: 2000.ms)
              .shimmer(duration: 2000.ms, color: RLColors.primary.withValues(alpha: 0.3)),
          const SizedBox(height: 32),
          Text(
            'Drop a beat',
            style: Theme.of(context).textTheme.displayMedium,
          ),
          const SizedBox(height: 8),
          Text(
            'Pick a song from your device to start\nthe visualization engine',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 40),
          _buildPickButton(),
        ],
      ).animate().fadeIn(duration: 600.ms).slideY(begin: 0.2, end: 0),
    );
  }

  Widget _buildPickButton() {
    return GestureDetector(
      onTap: _pickAndLoadSong,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 18),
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
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_open_rounded, color: Colors.white, size: 22),
            const SizedBox(width: 12),
            Text(
              'Select a Song',
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: Colors.white,
                fontSize: 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPlayerView() {
    return Column(
      children: [
        const SizedBox(height: 8),
        // Style selector
        VisualizerStyleSelector(
          currentStyle: _visualizerStyle,
          onStyleChanged: (style) => setState(() => _visualizerStyle = style),
        ),
        const SizedBox(height: 12),
        // Visualizer area (wrapped in RepaintBoundary for export capture)
        Expanded(
          flex: 3,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: RepaintBoundary(
              key: _visualizerRepaintKey,
              child: VisualizerWidget(
                key: ValueKey(_visualizerStyle),
                style: _visualizerStyle,
                frequencyData: _currentFreq,
              ),
            ),
          ),
        ),
        // Frequency data readout
        _buildFrequencyBars(),
        const SizedBox(height: 16),
        // Song info + controls
        _buildSongCard(),
        const SizedBox(height: 16),
        // Bottom actions row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Row(
            children: [
              // Pick another
              TextButton.icon(
                onPressed: _pickAndLoadSong,
                icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                label: const Text('Change Song'),
                style: TextButton.styleFrom(foregroundColor: RLColors.textSecondary),
              ),
              const Spacer(),
              // Export FAB
              if (Platform.isAndroid || Platform.isIOS)
                _buildExportFab(),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
  }

  Widget _buildFrequencyBars() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
      child: Row(
        children: [
          _buildFreqIndicator('BASS', _currentFreq.bass, RLColors.secondary),
          const SizedBox(width: 12),
          _buildFreqIndicator('MIDS', _currentFreq.mids, RLColors.primary),
          const SizedBox(width: 12),
          _buildFreqIndicator('TREBLE', _currentFreq.treble, RLColors.tertiary),
          const SizedBox(width: 12),
          _buildFreqIndicator('ENERGY', _currentFreq.energy, RLColors.accent),
        ],
      ),
    );
  }

  Widget _buildFreqIndicator(String label, double value, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 10,
              letterSpacing: 1.2,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 6,
              backgroundColor: RLColors.border,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            (value * 100).toInt().toString(),
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSongCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: RLColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: RLColors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          children: [
            // Song title
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    gradient: RLColors.neonGradient,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Icon(
                    Icons.music_note_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _songTitle ?? 'Unknown',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontSize: 16,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Audio Visualizer',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 12,
                          color: RLColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            // Seek slider
            SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 3,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                value: _duration.inMilliseconds > 0
                    ? (_position.inMilliseconds / _duration.inMilliseconds)
                        .clamp(0.0, 1.0)
                    : 0.0,
                onChanged: (value) {
                  final newPos = Duration(
                    milliseconds: (value * _duration.inMilliseconds).round(),
                  );
                  _audioService.seek(newPos);
                },
              ),
            ),
            // Time labels
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _formatDuration(_position),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: RLColors.textMuted,
                    ),
                  ),
                  Text(
                    _formatDuration(_duration),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontSize: 12,
                      fontFamily: 'monospace',
                      color: RLColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // Playback controls
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Rewind 10s
                IconButton(
                  onPressed: () {
                    final newPos = _position - const Duration(seconds: 10);
                    _audioService.seek(
                      newPos < Duration.zero ? Duration.zero : newPos,
                    );
                  },
                  icon: const Icon(Icons.replay_10_rounded, size: 28),
                  color: RLColors.textSecondary,
                ),
                const SizedBox(width: 16),
                // Play / Pause
                GestureDetector(
                  onTap: () => _audioService.togglePlayPause(),
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RLColors.primaryGradient,
                      boxShadow: [
                        BoxShadow(
                          color: RLColors.primary.withValues(alpha: 0.4),
                          blurRadius: 20,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Icon(
                      _isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 32,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                // Forward 10s
                IconButton(
                  onPressed: () {
                    final newPos = _position + const Duration(seconds: 10);
                    _audioService.seek(
                      newPos > _duration ? _duration : newPos,
                    );
                  },
                  icon: const Icon(Icons.forward_10_rounded, size: 28),
                  color: RLColors.textSecondary,
                ),
              ],
            ),
          ],
        ),
      ),
    ).animate().fadeIn(duration: 500.ms).slideY(begin: 0.15, end: 0);
  }

  Widget _buildExportFab() {
    return GestureDetector(
      onTap: () {
        if (_audioFilePath == null) return;
        showExportDialog(
          context,
          visualizerStyle: _visualizerStyle,
          visualizerConfig: const VisualizerConfig(),
          songDuration: _duration,
          currentPosition: _position,
          audioFilePath: _audioFilePath!,
        );
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
        decoration: BoxDecoration(
          gradient: RLColors.neonGradient,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: RLColors.primary.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.download_rounded, color: Colors.white, size: 18),
            SizedBox(width: 6),
            Text(
              'Export',
              style: TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    ).animate().fadeIn(delay: 400.ms, duration: 400.ms).scale(
      begin: const Offset(0.8, 0.8),
      end: const Offset(1, 1),
      duration: 400.ms,
      delay: 400.ms,
    );
  }
}
