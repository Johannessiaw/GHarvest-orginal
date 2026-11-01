/// VoiceWaveform — amplitude-reactive voice visualisation widget.
///
/// Renders a row of animated bars whose heights are driven by the actual
/// microphone amplitude reported by [VoiceLoopController.currentAmplitudeDb].
///
/// Design principles:
///   • Honest — it never simulates activity.  If [amplitudeDb] is at the
///     floor value the bars rest at their minimum height.  If [isPlaying] is
///     false the speaking animation stops immediately.
///   • State-aware — colour, bar count behaviour and label text all change
///     depending on [state].
///   • Self-contained — accepts plain values so it can be used in tests
///     without a real [VoiceLoopController].
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../voice_loop_config.dart';
import '../voice_loop_controller.dart';

// ── Public constants ──────────────────────────────────────────────────────────

/// Human-readable status labels shown below the waveform.
const Map<VoiceLoopState, String> kVoiceStateLabel = {
  VoiceLoopState.idle: '',
  VoiceLoopState.calibrating: 'Calibrating…',
  VoiceLoopState.listening: 'Listening…',
  VoiceLoopState.userSpeaking: "I'm listening…",
  VoiceLoopState.processingSTT: 'Understanding…',
  VoiceLoopState.thinking: 'Kofi is thinking…',
  VoiceLoopState.speaking: 'Kofi is speaking…',
  VoiceLoopState.interrupted: 'Go ahead…',
  VoiceLoopState.error: 'Something went wrong. Try again.',
};

// ── Widget ────────────────────────────────────────────────────────────────────

/// Amplitude-reactive waveform + state label.
///
/// [amplitudeDb]   — current smoothed amplitude from the controller (dB,
///                   typically negative).  Pass
///                   [VoiceLoopConfig.waveformFloorDb] when silent.
/// [state]         — current [VoiceLoopState] driving colours/label.
/// [barCount]      — number of bars (defaults to [VoiceLoopConfig.waveformBarCount]).
/// [height]        — total widget height in logical pixels.
/// [showLabel]     — whether to render the status text label below the bars.
class VoiceWaveform extends StatefulWidget {
  const VoiceWaveform({
    super.key,
    required this.amplitudeDb,
    required this.state,
    this.barCount = VoiceLoopConfig.waveformBarCount,
    this.height = 64.0,
    this.showLabel = true,
  });

  final double amplitudeDb;
  final VoiceLoopState state;
  final int barCount;
  final double height;
  final bool showLabel;

  @override
  State<VoiceWaveform> createState() => _VoiceWaveformState();
}

class _VoiceWaveformState extends State<VoiceWaveform>
    with SingleTickerProviderStateMixin {
  late AnimationController _idleBreathController;

  // Per-bar height fractions, seeded with a gentle spread so bars look natural
  // even before any amplitude arrives.
  late List<double> _barHeights;
  final math.Random _rng = math.Random(42);

  @override
  void initState() {
    super.initState();
    _barHeights = _buildInitialHeights();

    // A slow breathing animation used during idle/calibrating/listening states
    // to show the widget is alive without pretending audio is happening.
    _idleBreathController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
      lowerBound: 0.0,
      upperBound: 1.0,
    )..repeat(reverse: true);

    _idleBreathController.addListener(_onBreathTick);
  }

  @override
  void didUpdateWidget(VoiceWaveform old) {
    super.didUpdateWidget(old);
    // When amplitude or state changes, recompute bar heights.
    _updateBarHeights();
  }

  @override
  void dispose() {
    _idleBreathController.removeListener(_onBreathTick);
    _idleBreathController.dispose();
    super.dispose();
  }

  // ── Height computation ────────────────────────────────────────────────────

  List<double> _buildInitialHeights() {
    return List.generate(widget.barCount, (i) {
      // Natural-looking resting position: bars gently spread around the middle.
      final phase = i / widget.barCount * math.pi;
      return VoiceLoopConfig.waveformMinHeightFraction +
          (math.sin(phase) * 0.08);
    });
  }

  void _updateBarHeights() {
    final amp = widget.amplitudeDb;
    final state = widget.state;

    // Normalise amplitude to 0–1 over the configured dB window.
    final norm = ((amp - VoiceLoopConfig.waveformFloorDb) /
            (VoiceLoopConfig.waveformCeilDb - VoiceLoopConfig.waveformFloorDb))
        .clamp(0.0, 1.0);

    final max = VoiceLoopConfig.waveformMaxHeightFraction;
    final min = VoiceLoopConfig.waveformMinHeightFraction;

    switch (state) {
      case VoiceLoopState.userSpeaking:
      case VoiceLoopState.speaking:
        // Bars track real amplitude with per-bar randomness to look organic.
        for (var i = 0; i < _barHeights.length; i++) {
          final jitter = (_rng.nextDouble() - 0.5) * 0.18 * norm;
          final target = min + (max - min) * (norm + jitter).clamp(0.0, 1.0);
          // Smooth towards target (EMA-style per frame).
          _barHeights[i] = _ema(_barHeights[i], target);
        }

      case VoiceLoopState.processingSTT:
      case VoiceLoopState.thinking:
        // Thinking — bars do a slow travelling wave to show processing.
        final t = DateTime.now().millisecondsSinceEpoch / 600.0;
        for (var i = 0; i < _barHeights.length; i++) {
          final phase = i / _barHeights.length * 2 * math.pi;
          final wave = (math.sin(t + phase) + 1.0) / 2.0;
          _barHeights[i] = min + (max * 0.45 - min) * wave + min;
        }

      case VoiceLoopState.interrupted:
        // Brief flash — bars snap up then breathe down.
        for (var i = 0; i < _barHeights.length; i++) {
          final phase = i / _barHeights.length * math.pi;
          _barHeights[i] = min + (max * 0.5) * math.sin(phase).abs();
        }

      case VoiceLoopState.error:
        // Flat low bars — nothing is happening.
        for (var i = 0; i < _barHeights.length; i++) {
          _barHeights[i] = _ema(_barHeights[i], min);
        }

      case VoiceLoopState.idle:
        // Resting — all bars at minimum.
        for (var i = 0; i < _barHeights.length; i++) {
          _barHeights[i] = _ema(_barHeights[i], min);
        }

      case VoiceLoopState.calibrating:
      case VoiceLoopState.listening:
        // Idle breath driven by _idleBreathController; handled in _onBreathTick.
        break;
    }
  }

  void _onBreathTick() {
    if (!mounted) return;
    final state = widget.state;
    if (state != VoiceLoopState.calibrating &&
        state != VoiceLoopState.listening) {
      return;
    }
    final breath = _idleBreathController.value; // 0–1
    final min = VoiceLoopConfig.waveformMinHeightFraction;
    final max = VoiceLoopConfig.waveformMinHeightFraction + 0.06;
    for (var i = 0; i < _barHeights.length; i++) {
      final phase = i / _barHeights.length * math.pi;
      _barHeights[i] = min + (max - min) * (math.sin(phase).abs() * breath);
    }
    setState(() {});
  }

  // ── Colour ────────────────────────────────────────────────────────────────

  Color _barColor(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (widget.state) {
      case VoiceLoopState.userSpeaking:
        return isDark ? AppColors.darkAccent : AppColors.accent;
      case VoiceLoopState.speaking:
        return isDark ? AppColors.darkPrimary : AppColors.primary;
      case VoiceLoopState.processingSTT:
      case VoiceLoopState.thinking:
        return (isDark ? AppColors.darkPrimary : AppColors.primary)
            .withValues(alpha: 0.7);
      case VoiceLoopState.error:
        return Colors.redAccent;
      case VoiceLoopState.interrupted:
        return isDark ? AppColors.darkAccent : AppColors.accent;
      case VoiceLoopState.calibrating:
      case VoiceLoopState.listening:
      case VoiceLoopState.idle:
        return (isDark ? AppColors.darkPrimary : AppColors.primary)
            .withValues(alpha: 0.35);
    }
  }

  Color _labelColor(BuildContext context) {
    if (widget.state == VoiceLoopState.error) return Colors.redAccent;
    return Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final label = kVoiceStateLabel[widget.state] ?? '';
    final barColor = _barColor(context);
    final barAreaHeight =
        widget.showLabel && label.isNotEmpty ? widget.height - 20.0 : widget.height;

    return SizedBox(
      height: widget.height,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Waveform bars ───────────────────────────────────────────────
          SizedBox(
            height: barAreaHeight,
            child: AnimatedBuilder(
              animation: _idleBreathController,
              builder: (context, _) {
                // Force a recompute on every animation tick for thinking/speaking.
                if (widget.state == VoiceLoopState.processingSTT ||
                    widget.state == VoiceLoopState.thinking ||
                    widget.state == VoiceLoopState.interrupted) {
                  _updateBarHeights();
                }
                return Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: List.generate(widget.barCount, (i) {
                    final fraction =
                        _barHeights[i].clamp(
                          VoiceLoopConfig.waveformMinHeightFraction,
                          VoiceLoopConfig.waveformMaxHeightFraction,
                        );
                    return _WaveBar(
                      heightFraction: fraction,
                      maxHeight: barAreaHeight,
                      color: barColor,
                      barCount: widget.barCount,
                    );
                  }),
                );
              },
            ),
          ),

          // ── Status label ────────────────────────────────────────────────
          if (widget.showLabel && label.isNotEmpty)
            Text(
              label,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: _labelColor(context),
                fontWeight: FontWeight.w500,
                height: 1.2,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
        ],
      ),
    );
  }

  // ── Math helpers ──────────────────────────────────────────────────────────

  static double _ema(double prev, double next) =>
      VoiceLoopConfig.amplitudeEmaAlpha * next +
      (1.0 - VoiceLoopConfig.amplitudeEmaAlpha) * prev;
}

// ── Single bar ────────────────────────────────────────────────────────────────

class _WaveBar extends StatelessWidget {
  const _WaveBar({
    required this.heightFraction,
    required this.maxHeight,
    required this.color,
    required this.barCount,
  });

  final double heightFraction;
  final double maxHeight;
  final Color color;
  final int barCount;

  @override
  Widget build(BuildContext context) {
    // Bar width adapts to the available horizontal space.
    const totalHorizontalPadding = 32.0; // widget side padding
    final screenWidth = MediaQuery.of(context).size.width;
    final availableWidth = screenWidth - totalHorizontalPadding;
    final barWidth = ((availableWidth / barCount) - 2.0).clamp(2.0, 8.0);

    final barHeight = (maxHeight * heightFraction).clamp(2.0, maxHeight);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 80),
      curve: Curves.easeOut,
      width: barWidth,
      height: barHeight,
      margin: const EdgeInsets.symmetric(horizontal: 1.0),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(barWidth / 2),
      ),
    );
  }
}
