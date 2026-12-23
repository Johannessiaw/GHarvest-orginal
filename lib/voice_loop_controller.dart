/// VoiceLoopController — authoritative state machine for continuous voice
/// conversation with Kofi.
///
/// Responsibilities:
///   • Own the [VoiceLoopState] state machine and enforce valid transitions.
///   • Drive adaptive silence detection via the [record] package amplitude
///     stream (no heavyweight VAD library required).
///   • Implement barge-in / interruption: stop TTS, settle audio, re-listen.
///   • Protect against race conditions with per-request generation IDs.
///   • Expose [currentAmplitudeDb] for the waveform widget.
///   • Remain fully backward-compatible: manual mode still works through
///     [VoiceAssistant] directly; continuous mode is opt-in.
///
/// This controller does NOT own the Flutter widget tree.  It is a plain
/// [ChangeNotifier] registered in the Provider tree so that any widget can
/// listen to state changes without coupling.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';

import 'services/ai_bridge_service.dart';
import 'voice_assistant.dart';
import 'voice_loop_config.dart';

// ═══════════════════════════════════════════════════════════════════
//  Voice loop state
// ═══════════════════════════════════════════════════════════════════

/// All possible states of the continuous voice conversation loop.
///
/// Transitions are enforced by [VoiceLoopController._transition].
/// The only legal transition paths are documented on each value.
enum VoiceLoopState {
  /// Loop is inactive.  No microphone access, no network activity.
  /// → [calibrating] (start continuous), [listening] (manual start)
  idle,

  /// Microphone is open, gathering baseline amplitude samples.
  /// → [listening] (baseline established), [idle] (stopped)
  calibrating,

  /// Microphone is active and monitoring for speech above baseline.
  /// → [userSpeaking] (amplitude above threshold), [idle] (stopped)
  listening,

  /// Speech detected — recording is in progress.
  /// → [processingSTT] (silence detected / manual stop), [idle] (cancelled)
  userSpeaking,

  /// Audio has been sent to the backend for STT + AI processing.
  /// Microphone is closed.
  /// → [thinking] (STT complete, AI working), [error] (network failure)
  processingSTT,

  /// STT transcript received; waiting for AI reply from the backend.
  /// (In the current backend architecture STT and AI are one call, so this
  /// state is entered immediately after [processingSTT] and is brief unless
  /// the backend separates the two stages in future.)
  /// → [speaking] (reply received), [error] (AI failure)
  thinking,

  /// Kofi is playing TTS audio.  Barge-in monitoring is active.
  /// → [listening] (TTS ended naturally), [interrupted] (barge-in),
  ///   [idle] (stopped by user)
  speaking,

  /// A barge-in was detected.  TTS has been stopped; audio is settling.
  /// → [userSpeaking] (mic re-opened after settle delay)
  interrupted,

  /// A recoverable error occurred.  Details in [lastError].
  /// → [listening] (retry), [idle] (stopped)
  error,
}

// ═══════════════════════════════════════════════════════════════════
//  Controller
// ═══════════════════════════════════════════════════════════════════

class VoiceLoopController extends ChangeNotifier {
  VoiceLoopController({VoiceAssistantBase? assistant})
    : _assistant = assistant ?? VoiceAssistant.instance;

  final VoiceAssistantBase _assistant;

  FutureOr<void> Function(String navTarget)? onNavigationCommand;
  FutureOr<void> Function(String setting, dynamic value)? onSettingCommand;

  // ── Public state ──────────────────────────────────────────────────

  VoiceLoopState get state => _state;
  double get currentAmplitudeDb => _smoothedAmplitudeDb;
  String? get lastError => _lastError;
  String? get lastTranscript => _lastTranscript;
  String? get lastResponse => _lastResponse;

  /// True while the continuous conversation loop is running (even if
  /// temporarily in [VoiceLoopState.speaking] or [VoiceLoopState.thinking]).
  bool get isContinuousModeActive => _continuousModeActive;

  // ── Private state ─────────────────────────────────────────────────

  VoiceLoopState _state = VoiceLoopState.idle;
  bool _continuousModeActive = false;
  String? _lastError;
  String? _lastTranscript;
  String? _lastResponse;

  // Amplitude / silence detection
  double _smoothedAmplitudeDb = VoiceLoopConfig.waveformFloorDb;
  double _baselineDb = VoiceLoopConfig.waveformFloorDb;
  int _baselineSamplesCollected = 0;
  double _baselineAccumulator = 0.0;
  int _silenceConsecutiveMs = 0;
  int _recordingElapsedMs = 0;
  bool _speechHasStarted = false;

  // Barge-in tracking
  int _bargeInConfirmationCount = 0;
  int _speakingElapsedMs = 0;

  // Race-condition protection: each logical "request turn" gets a unique ID.
  // Any async callback checks whether the ID still matches before acting.
  int _currentGeneration = 0;

  // Timers / subscriptions
  StreamSubscription<double>? _amplitudeSub;
  Timer? _maxRecordingTimer;
  Timer? _speakingTickTimer;

  // ── Public API ────────────────────────────────────────────────────

  /// Start the continuous conversation loop.
  ///
  /// 1. Transitions to [VoiceLoopState.calibrating].
  /// 2. Opens the microphone to gather a baseline.
  /// 3. After [VoiceLoopConfig.baselineSampleCount] samples transitions to
  ///    [VoiceLoopState.listening] and begins speech detection.
  Future<void> startContinuousMode() async {
    if (_continuousModeActive) return;
    _continuousModeActive = true;
    await _beginListenCycle(isFirstCycle: true);
  }

  /// Stop continuous mode and release resources.
  Future<void> stopContinuousMode() async {
    _continuousModeActive = false;
    await _fullStop();
    _transition(VoiceLoopState.idle);
  }

  /// Manually start a single voice turn (non-continuous / manual mode).
  /// Compatible with the existing [VoiceAssistant]-direct usage.
  Future<void> startManualRecording() async {
    if (_state != VoiceLoopState.idle && _state != VoiceLoopState.error) {
      return;
    }
    _incrementGeneration();
    _resetTurnTracking();
    try {
      await _assistant.startListening();
      _transition(VoiceLoopState.userSpeaking);
      _startMaxRecordingTimer();
      _startAmplitudeMonitor(forBargein: false);
    } catch (e) {
      _setError(e.toString());
    }
  }

  /// Manually stop the current recording and submit for processing.
  Future<void> stopManualRecording() async {
    if (_state != VoiceLoopState.userSpeaking &&
        _state != VoiceLoopState.listening) {
      return;
    }
    await _submitRecording();
  }

  /// Cancel whatever is happening and return to idle.
  Future<void> cancel() async {
    _continuousModeActive = false;
    await _fullStop();
    _transition(VoiceLoopState.idle);
  }

  /// Interrupt Kofi while speaking (manual barge-in trigger).
  /// Also called internally when amplitude-based barge-in is confirmed.
  Future<void> interrupt() async {
    if (_state != VoiceLoopState.speaking) return;
    await _executeBargein();
  }

  /// Retry after an error.  Restarts the listen cycle if continuous mode
  /// is still active, otherwise returns to idle.
  Future<void> retryAfterError() async {
    if (_state != VoiceLoopState.error) return;
    if (_continuousModeActive) {
      await _beginListenCycle();
    } else {
      _transition(VoiceLoopState.idle);
    }
  }

  // ── Internal cycle ────────────────────────────────────────────────

  /// Begin a new listen cycle (calibrating → listening).
  Future<void> _beginListenCycle({bool isFirstCycle = false}) async {
    _incrementGeneration();
    if (isFirstCycle) {
      _resetCalibration();
    } else {
      _resetTurnTracking();
    }
    _resetBargeInTracking();

    // Stop any lingering playback before opening the mic.
    await _assistant.stop();

    if (isFirstCycle) {
      _transition(VoiceLoopState.calibrating);
    } else {
      // Post-TTS settle: brief delay so the speaker cone stops vibrating and
      // any room echo dissipates before the mic is active.
      await Future<void>.delayed(
        const Duration(milliseconds: VoiceLoopConfig.postTtsAudioSettleMs),
      );
      if (!_continuousModeActive) return; // stopped during delay
    }

    try {
      await _assistant.startListening();
    } catch (e) {
      _setError('Microphone error: $e');
      return;
    }

    if (!isFirstCycle) {
      _transition(VoiceLoopState.listening);
    }

    _startAmplitudeMonitor(forBargein: false);
    _startMaxRecordingTimer();
  }

  // ── Amplitude monitor ─────────────────────────────────────────────

  /// Subscribe to the assistant's amplitude stream.
  ///
  /// [forBargein]: when true we are monitoring during TTS playback looking for
  /// the user's voice to trigger an interrupt.  When false we are in
  /// listening/userSpeaking state detecting speech and silence.
  void _startAmplitudeMonitor({required bool forBargein}) {
    _amplitudeSub?.cancel();
    _amplitudeSub = _assistant.amplitudeStream.listen(
      (db) {
        if (forBargein) {
          _onAmplitudeBargeinMode(db);
        } else {
          _onAmplitudeListenMode(db);
        }
      },
      onError: (_) {}, // amplitude errors are non-fatal
    );
  }

  void _stopAmplitudeMonitor() {
    _amplitudeSub?.cancel();
    _amplitudeSub = null;
  }

  // ── Amplitude handlers ────────────────────────────────────────────

  void _onAmplitudeListenMode(double db) {
    // Update EMA-smoothed amplitude for the waveform widget.
    _smoothedAmplitudeDb = _ema(_smoothedAmplitudeDb, db);
    notifyListeners(); // waveform reacts to every sample

    _recordingElapsedMs += VoiceLoopConfig.amplitudePollingIntervalMs;

    // Phase 1 — calibration: collect baseline samples.
    if (_state == VoiceLoopState.calibrating ||
        (_state == VoiceLoopState.listening &&
            _baselineSamplesCollected < VoiceLoopConfig.baselineSampleCount)) {
      _baselineAccumulator += db;
      _baselineSamplesCollected++;

      if (_baselineSamplesCollected >= VoiceLoopConfig.baselineSampleCount) {
        _baselineDb =
            _baselineAccumulator / VoiceLoopConfig.baselineSampleCount;
        if (_state == VoiceLoopState.calibrating) {
          _transition(VoiceLoopState.listening);
        }
      }
      return; // don't attempt speech/silence detection during calibration
    }

    final threshold = _speechThreshold();

    if (_state == VoiceLoopState.listening) {
      // Waiting for speech to start.
      if (_smoothedAmplitudeDb >= threshold) {
        _speechHasStarted = true;
        _silenceConsecutiveMs = 0;
        _transition(VoiceLoopState.userSpeaking);
      }
      return;
    }

    if (_state == VoiceLoopState.userSpeaking) {
      if (_smoothedAmplitudeDb < threshold) {
        _silenceConsecutiveMs += VoiceLoopConfig.amplitudePollingIntervalMs;
        if (_recordingElapsedMs >= VoiceLoopConfig.minRecordingDurationMs &&
            _speechHasStarted &&
            _silenceConsecutiveMs >= VoiceLoopConfig.endOfSpeechSilenceMs) {
          // Sustained silence after speech — submit the utterance.
          _maxRecordingTimer?.cancel();
          _submitRecording(); // intentionally not awaited — async fire-and-forget with generation guard
        }
      } else {
        _silenceConsecutiveMs = 0;
        _speechHasStarted = true;
      }
    }
  }

  void _onAmplitudeBargeinMode(double db) {
    _smoothedAmplitudeDb = _ema(_smoothedAmplitudeDb, db);
    notifyListeners();

    _speakingElapsedMs += VoiceLoopConfig.amplitudePollingIntervalMs;

    if (_speakingElapsedMs < VoiceLoopConfig.bargeInMinSpeakingMs) {
      return; // too early — ignore TTS start-up transient
    }

    final threshold = _speechThreshold();
    if (_smoothedAmplitudeDb >= threshold) {
      _bargeInConfirmationCount++;
      if (_bargeInConfirmationCount >=
          VoiceLoopConfig.bargeInConfirmationSamples) {
        _executeBargein(); // intentionally not awaited
      }
    } else {
      _bargeInConfirmationCount = 0;
    }
  }

  // ── Speech threshold ──────────────────────────────────────────────

  double _speechThreshold() {
    final adaptive = _baselineDb + VoiceLoopConfig.speechStartMarginDb;
    return adaptive > VoiceLoopConfig.minimumSpeechThresholdDb
        ? adaptive
        : VoiceLoopConfig.minimumSpeechThresholdDb;
  }

  // ── Submit recording ──────────────────────────────────────────────

  Future<void> _submitRecording() async {
    final generation = _currentGeneration;

    _stopAmplitudeMonitor();
    _maxRecordingTimer?.cancel();

    if (_state != VoiceLoopState.userSpeaking &&
        _state != VoiceLoopState.listening) {
      return;
    }

    _transition(VoiceLoopState.processingSTT);

    VoiceReply? reply;
    String? errorMessage;

    try {
      // stopListening returns the transcript + AI reply in one call.
      // We do NOT pass shouldSpeak=true here because we manage TTS ourselves
      // to handle state transitions correctly after the reply arrives.
      reply = await _assistant.stopListening(shouldSpeak: false);

      if (!_isCurrentGeneration(generation)) return; // stale — discard

      if (reply == null) {
        errorMessage =
            'I could not understand the recording. Please try again.';
      }
    } on AiBridgeException catch (e) {
      if (!_isCurrentGeneration(generation)) return;
      errorMessage = e.message;
    } catch (e) {
      if (!_isCurrentGeneration(generation)) return;
      errorMessage = 'Something went wrong. Please try again.';
    }

    if (errorMessage != null) {
      _setError(errorMessage);
      // Keep the error visible briefly, then resume quickly in hands-free mode.
      if (_continuousModeActive) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (_isCurrentGeneration(generation) && _continuousModeActive) {
          await _beginListenCycle();
        }
      }
      return;
    }

    // STT succeeded — move to thinking state while we wait for any additional
    // AI processing.  In the current backend the full reply is already in
    // [reply], so we transition quickly.
    _lastTranscript = reply!.transcript;
    _transition(VoiceLoopState.thinking);

    if (!_isCurrentGeneration(generation)) return;
    final settingAction = reply.settingAction ?? reply.reply.settingAction;
    if (settingAction case {'setting': final setting}) {
      await onSettingCommand?.call(setting.toString(), settingAction['value']);
    }
    final navTarget = reply.navTarget ?? reply.reply.navTarget;
    if (navTarget != null && navTarget.isNotEmpty) {
      await onNavigationCommand?.call(navTarget);
    }

    final responseText = reply.reply.message.trim().isEmpty
        ? 'I could not get a response. Please try again.'
        : reply.reply.message;

    _lastResponse = responseText;

    await _speakResponse(responseText, generation: generation);
  }

  // ── TTS ───────────────────────────────────────────────────────────

  Future<void> _speakResponse(String text, {required int generation}) async {
    if (!_isCurrentGeneration(generation)) return;

    _transition(VoiceLoopState.speaking);
    _resetBargeInTracking();

    // Keep the microphone open in a dedicated capture stream while Kofi speaks.
    // The amplitude stream can then detect an actual user voice onset rather
    // than guessing from playback state.
    _startSpeakingTicker();
    try {
      await _assistant.startBargeInMonitor();
      _startAmplitudeMonitor(forBargein: true);
    } catch (_) {
      // Barge-in is best effort; manual interrupt remains available.
    }

    // Register for TTS completion so we know when to restart listening.
    _assistant.onTtsComplete = () {
      if (!_isCurrentGeneration(generation)) return;
      if (_state != VoiceLoopState.speaking) return;
      _onTtsCompleted(generation);
    };

    try {
      await _assistant.speak(text);
    } catch (error) {
      _stopAmplitudeMonitor();
      await _assistant.stopBargeInMonitor();
      _assistant.onTtsComplete = null;
      if (_isCurrentGeneration(generation)) {
        _setError('Voice playback failed: $error');
      }
      return;
    }

    // speak() returns immediately on some platforms (device TTS is async).
    // _onTtsComplete callback handles the listening restart.
    // However, if speak() throws or returns without scheduling the callback,
    // we need to handle that here.
  }

  void _onTtsCompleted(int generation) {
    _stopSpeakingTicker();
    _stopAmplitudeMonitor();
    _assistant.stopBargeInMonitor();
    _assistant.onTtsComplete = null;

    if (!_isCurrentGeneration(generation)) return;
    if (_state != VoiceLoopState.speaking) return;

    notifyListeners();

    if (_continuousModeActive) {
      // Return to listening automatically.
      _beginListenCycle(); // fire-and-forget with generation guard
    } else {
      _transition(VoiceLoopState.idle);
    }
  }

  // ── Barge-in ──────────────────────────────────────────────────────

  Future<void> _executeBargein() async {
    if (_state != VoiceLoopState.speaking) return;

    _stopAmplitudeMonitor();
    _stopSpeakingTicker();
    _assistant.onTtsComplete = null;
    _incrementGeneration(); // invalidate any pending speak callbacks

    _transition(VoiceLoopState.interrupted);

    // Stop only the speaker. Keep the microphone recorder alive so the words
    // spoken during the interruption remain in the same audio turn.
    await _assistant.stopPlayback(keepMicrophone: true);

    // Give the room a very short settle window without throwing away the
    // beginning of the user's turn.
    await Future<void>.delayed(
      const Duration(milliseconds: VoiceLoopConfig.bargeInSettleMs),
    );

    if (!_continuousModeActive && _state == VoiceLoopState.interrupted) {
      try {
        await _assistant.stopBargeInMonitor();
      } catch (_) {}
      _transition(VoiceLoopState.idle);
      return;
    }

    _resetTurnTracking();
    try {
      await _assistant.promoteBargeInToRecording();
      _transition(VoiceLoopState.userSpeaking);
      _startAmplitudeMonitor(forBargein: false);
      _startMaxRecordingTimer();
      return;
    } catch (_) {
      // If the platform cannot promote the existing capture, fall back to a
      // fresh recording rather than leaving the conversation broken.
    }

    try {
      await _assistant.stopBargeInMonitor();
      await _assistant.startListening();
    } catch (e) {
      _setError('Microphone error after interrupt: $e');
      return;
    }
    _transition(VoiceLoopState.userSpeaking);
    _startAmplitudeMonitor(forBargein: false);
    _startMaxRecordingTimer();
  }

  // ── Full stop ─────────────────────────────────────────────────────

  Future<void> _fullStop() async {
    _incrementGeneration();
    _stopAmplitudeMonitor();
    _stopSpeakingTicker();
    _maxRecordingTimer?.cancel();
    _assistant.onTtsComplete = null;
    await _assistant.stop();
    await _assistant.cancelRecording();
  }

  // ── Timers ────────────────────────────────────────────────────────

  void _startMaxRecordingTimer() {
    _maxRecordingTimer?.cancel();
    _maxRecordingTimer = Timer(
      const Duration(milliseconds: VoiceLoopConfig.maxRecordingDurationMs),
      () {
        if (_state == VoiceLoopState.userSpeaking ||
            _state == VoiceLoopState.listening) {
          _submitRecording();
        }
      },
    );
  }

  void _startSpeakingTicker() {
    _speakingElapsedMs = 0;
    _speakingTickTimer?.cancel();
    _speakingTickTimer = Timer.periodic(
      const Duration(milliseconds: VoiceLoopConfig.amplitudePollingIntervalMs),
      (_) {
        if (_state == VoiceLoopState.speaking) {
          _speakingElapsedMs += VoiceLoopConfig.amplitudePollingIntervalMs;
        } else {
          _speakingTickTimer?.cancel();
        }
      },
    );
  }

  void _stopSpeakingTicker() {
    _speakingTickTimer?.cancel();
    _speakingTickTimer = null;
  }

  // ── State transitions ─────────────────────────────────────────────

  /// Transition to [next] if it is different from [_state].
  /// All state changes go through here so notifications are consistent.
  void _transition(VoiceLoopState next) {
    if (_state == next) return;
    _state = next;
    if (next != VoiceLoopState.error) _lastError = null;
    notifyListeners();
  }

  void _setError(String message) {
    _lastError = message;
    _transition(VoiceLoopState.error);
  }

  // ── Generation / race-condition protection ────────────────────────

  void _incrementGeneration() {
    _currentGeneration++;
  }

  bool _isCurrentGeneration(int generation) => generation == _currentGeneration;

  // ── Reset helpers ─────────────────────────────────────────────────

  void _resetCalibration() {
    _smoothedAmplitudeDb = VoiceLoopConfig.waveformFloorDb;
    _baselineDb = VoiceLoopConfig.waveformFloorDb;
    _baselineSamplesCollected = 0;
    _baselineAccumulator = 0.0;
    _silenceConsecutiveMs = 0;
    _recordingElapsedMs = 0;
    _speechHasStarted = false;
  }

  void _resetTurnTracking() {
    _smoothedAmplitudeDb = VoiceLoopConfig.waveformFloorDb;
    _silenceConsecutiveMs = 0;
    _recordingElapsedMs = 0;
    _speechHasStarted = false;
  }

  void _resetBargeInTracking() {
    _bargeInConfirmationCount = 0;
    _speakingElapsedMs = 0;
  }

  // ── Math helpers ──────────────────────────────────────────────────

  double _ema(double previous, double current) =>
      VoiceLoopConfig.amplitudeEmaAlpha * current +
      (1.0 - VoiceLoopConfig.amplitudeEmaAlpha) * previous;

  // ── ChangeNotifier dispose ────────────────────────────────────────

  @override
  Future<void> dispose() async {
    await _fullStop();
    super.dispose();
  }

  // ── Test helpers (package-private) ───────────────────────────────

  @visibleForTesting
  double get baselineDb => _baselineDb;

  @visibleForTesting
  int get baselineSamplesCollected => _baselineSamplesCollected;

  @visibleForTesting
  int get silenceConsecutiveMs => _silenceConsecutiveMs;

  @visibleForTesting
  bool get speechHasStarted => _speechHasStarted;

  @visibleForTesting
  int get currentGeneration => _currentGeneration;

  @visibleForTesting
  int get bargeInConfirmationCount => _bargeInConfirmationCount;

  @visibleForTesting
  // ignore: use_setters_to_change_properties
  void injectAmplitudeSample(double db) {
    _onAmplitudeListenMode(db);
  }

  @visibleForTesting
  // ignore: use_setters_to_change_properties
  void injectBargeinSample(double db) {
    _onAmplitudeBargeinMode(db);
  }

  @visibleForTesting
  void forceState(VoiceLoopState s) => _transition(s);

  @visibleForTesting
  void forceSpeakingElapsed(int ms) => _speakingElapsedMs = ms;

  @visibleForTesting
  void forceRecordingElapsed(int ms) => _recordingElapsedMs = ms;

  @visibleForTesting
  void forceBaselineEstablished(double db) {
    _baselineDb = db;
    _baselineSamplesCollected = VoiceLoopConfig.baselineSampleCount;
  }
}
