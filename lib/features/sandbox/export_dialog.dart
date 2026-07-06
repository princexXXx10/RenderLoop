import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../../app/theme.dart';
import '../../core/export/export_service.dart';
import '../../core/models/visualizer_config.dart';
import '../visualizer/visualizer_widget.dart';

/// Modal bottom sheet for video export.
///
/// States:
///   1. Options — pick duration, resolution, tap Export
///   2. Recording — progress bar + cancel
///   3. Done — success message + gallery link
///   4. Error — retry button
void showExportDialog(
  BuildContext context, {
  required VisualizerStyle visualizerStyle,
  required VisualizerConfig visualizerConfig,
  required Duration songDuration,
  required Duration currentPosition,
  required String audioFilePath,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ExportSheet(
      visualizerStyle: visualizerStyle,
      visualizerConfig: visualizerConfig,
      songDuration: songDuration,
      currentPosition: currentPosition,
      audioFilePath: audioFilePath,
    ),
  );
}

class _ExportSheet extends StatefulWidget {
  final VisualizerStyle visualizerStyle;
  final VisualizerConfig visualizerConfig;
  final Duration songDuration;
  final Duration currentPosition;
  final String audioFilePath;

  const _ExportSheet({
    required this.visualizerStyle,
    required this.visualizerConfig,
    required this.songDuration,
    required this.currentPosition,
    required this.audioFilePath,
  });

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  final ExportService _exportService = ExportService();
  StreamSubscription<ExportProgress>? _progressSub;

  // Options
  _DurationOption _selectedDuration = _DurationOption.tenSeconds;
  _ResolutionOption _selectedResolution = _ResolutionOption.hd720;

  // Export state
  _ExportState _state = _ExportState.options;
  double _progress = 0;
  String _statusLabel = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _progressSub = _exportService.progressStream.listen(_onProgress);
  }

  void _onProgress(ExportProgress progress) {
    if (!mounted) return;
    setState(() {
      _progress = progress.progress;
      _statusLabel = progress.label;

      switch (progress.phase) {
        case ExportPhase.done:
          _state = _ExportState.done;
          break;
        case ExportPhase.error:
          _state = _ExportState.error;
          _errorMessage = 'Export failed. Please try again.';
          break;
        case ExportPhase.cancelled:
          Navigator.of(context).pop();
          break;
        default:
          break;
      }
    });
  }

  Future<void> _startExport() async {
    setState(() => _state = _ExportState.recording);

    final duration = _selectedDuration.toDuration(widget.songDuration);
    final width = _selectedResolution.width;
    final height = _selectedResolution.height;

    final result = await _exportService.export(
      visualizerStyle: widget.visualizerStyle,
      visualizerConfig: widget.visualizerConfig,
      duration: duration,
      width: width,
      height: height,
      audioFilePath: widget.audioFilePath,
      startPosition: widget.currentPosition,
    );

    if (!mounted) return;

    if (result.isSuccess) {
      setState(() => _state = _ExportState.done);
    } else if (!result.isCancelled) {
      setState(() {
        _state = _ExportState.error;
        _errorMessage = result.error ?? 'Unknown error';
      });
    }
  }

  @override
  void dispose() {
    _progressSub?.cancel();
    _exportService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: RLColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        border: Border.all(color: RLColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 30,
            offset: const Offset(0, -10),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(context).viewInsets.bottom,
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
                color: RLColors.textMuted.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),

            // Title
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  _state == _ExportState.done
                      ? Icons.check_circle_rounded
                      : Icons.download_rounded,
                  color: _state == _ExportState.done
                      ? RLColors.accent
                      : RLColors.primary,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  _state == _ExportState.done
                      ? 'Export Complete'
                      : 'Export Video',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),

            // Content based on state
            _buildContent(),

            const SizedBox(height: 24),
          ],
        ),
      ),
    ).animate().slideY(begin: 0.3, end: 0, duration: 300.ms, curve: Curves.easeOut);
  }

  Widget _buildContent() {
    switch (_state) {
      case _ExportState.options:
        return _buildOptions();
      case _ExportState.recording:
        return _buildRecording();
      case _ExportState.done:
        return _buildDone();
      case _ExportState.error:
        return _buildError();
    }
  }

  // ── Options State ─────────────────────────────────────────

  Widget _buildOptions() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Duration selector
          Text(
            'DURATION',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 11,
              letterSpacing: 1.5,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: _DurationOption.values.map((opt) {
              final isSelected = opt == _selectedDuration;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: opt != _DurationOption.values.last ? 8 : 0,
                  ),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedDuration = opt),
                    child: AnimatedContainer(
                      duration: 200.ms,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? RLColors.primary.withValues(alpha: 0.15)
                            : RLColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? RLColors.primary : RLColors.border,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        opt.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? RLColors.primary : RLColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 20),

          // Resolution selector
          Text(
            'RESOLUTION',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontSize: 11,
              letterSpacing: 1.5,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: _ResolutionOption.values.map((opt) {
              final isSelected = opt == _selectedResolution;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    right: opt != _ResolutionOption.values.last ? 8 : 0,
                  ),
                  child: GestureDetector(
                    onTap: () => setState(() => _selectedResolution = opt),
                    child: AnimatedContainer(
                      duration: 200.ms,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? RLColors.primary.withValues(alpha: 0.15)
                            : RLColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? RLColors.primary : RLColors.border,
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Text(
                        opt.label,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                          color: isSelected ? RLColors.primary : RLColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),

          const SizedBox(height: 12),

          // Info note
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: RLColors.background,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: RLColors.textMuted),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'The visualizer will be recorded in real-time. Keep the app in the foreground during export.',
                    style: TextStyle(
                      fontSize: 11,
                      color: RLColors.textMuted,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Export button
          GestureDetector(
            onTap: _startExport,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                gradient: RLColors.primaryGradient,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: RLColors.primary.withValues(alpha: 0.4),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.videocam_rounded, color: Colors.white, size: 22),
                  SizedBox(width: 10),
                  Text(
                    'Export Video',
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
      ),
    );
  }

  // ── Recording State ───────────────────────────────────────

  Widget _buildRecording() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          // Circular progress
          SizedBox(
            width: 100,
            height: 100,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: CircularProgressIndicator(
                    value: _progress,
                    strokeWidth: 6,
                    backgroundColor: RLColors.border,
                    valueColor: const AlwaysStoppedAnimation(RLColors.primary),
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Text(
                  '${(_progress * 100).toInt()}%',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _statusLabel,
            style: TextStyle(
              fontSize: 14,
              color: RLColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Keep the app open',
            style: TextStyle(
              fontSize: 11,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 24),

          // Cancel button
          GestureDetector(
            onTap: () => _exportService.cancel(),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 12),
              decoration: BoxDecoration(
                color: RLColors.secondary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: RLColors.secondary.withValues(alpha: 0.3)),
              ),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  color: RLColors.secondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Done State ────────────────────────────────────────────

  Widget _buildDone() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          // Success checkmark
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: RLColors.accent.withValues(alpha: 0.1),
            ),
            child: const Icon(
              Icons.check_rounded,
              color: RLColors.accent,
              size: 44,
            ),
          ).animate().scale(
            begin: const Offset(0.5, 0.5),
            end: const Offset(1, 1),
            duration: 400.ms,
            curve: Curves.elasticOut,
          ),
          const SizedBox(height: 16),
          const Text(
            'Video saved to gallery!',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Check your Photos app → RenderLoop album',
            style: TextStyle(
              fontSize: 12,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 24),

          // Done button
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                gradient: RLColors.primaryGradient,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text(
                'Done',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Error State ───────────────────────────────────────────

  Widget _buildError() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: RLColors.secondary.withValues(alpha: 0.1),
            ),
            child: const Icon(
              Icons.error_outline_rounded,
              color: RLColors.secondary,
              size: 44,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Export Failed',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            _errorMessage ?? 'Unknown error',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: RLColors.textMuted,
            ),
          ),
          const SizedBox(height: 24),

          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: RLColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: RLColors.border),
                    ),
                    child: const Text(
                      'Close',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: RLColors.textSecondary,
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    setState(() => _state = _ExportState.options);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      gradient: RLColors.primaryGradient,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Retry',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Enums ──────────────────────────────────────────────────

enum _ExportState { options, recording, done, error }

enum _DurationOption {
  tenSeconds('10s'),
  thirtySeconds('30s'),
  fullSong('Full Song');

  final String label;
  const _DurationOption(this.label);

  Duration toDuration(Duration songDuration) {
    switch (this) {
      case tenSeconds:
        return const Duration(seconds: 10);
      case thirtySeconds:
        return const Duration(seconds: 30);
      case fullSong:
        return songDuration;
    }
  }
}

enum _ResolutionOption {
  hd720('720p', 720, 1280),
  hd1080('1080p', 1080, 1920);

  final String label;
  final int width;
  final int height;

  const _ResolutionOption(this.label, this.width, this.height);
}
