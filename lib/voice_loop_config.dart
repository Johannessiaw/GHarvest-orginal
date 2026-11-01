/// VoiceLoopConfig — centralised constants for the continuous voice system.
///
/// All thresholds, durations, and tuning values live here so they can be
/// found, reviewed and adjusted in one place without hunting through the code.
library;

class VoiceLoopConfig {
  const VoiceLoopConfig._();

  // ── Amplitude / silence detection ────────────────────────────────────────

  /// Number of initial amplitude samples used to establish the ambient-noise
  /// baseline before speech detection becomes active.
  static const int baselineSampleCount = 12;

  /// dB margin added to the ambient baseline to set the speech-start
  /// threshold.  A higher value requires louder speech to trigger.
  static const double speechStartMarginDb = 8.0;

  /// Absolute minimum dB level treated as "speech", regardless of baseline.
  /// Prevents the threshold from being too low in near-silent environments.
  static const double minimumSpeechThresholdDb = -50.0;

  /// If the smoothed amplitude stays below [speechStartMarginDb] above baseline
  /// for this many consecutive milliseconds, the utterance is considered ended.
  static const int endOfSpeechSilenceMs = 650; // responsive conversational turn-taking

  /// How often the [AudioRecorder] reports an amplitude measurement (ms).
  static const int amplitudePollingIntervalMs = 80;

  /// Exponential moving-average factor for amplitude smoothing.
  /// 0 = no smoothing, 1 = no change.  0.3 gives a responsive but stable
  /// reading without jitter from breath or short pauses.
  static const double amplitudeEmaAlpha = 0.3;

  // ── Timing / delays ──────────────────────────────────────────────────────

  /// Milliseconds to wait after stopping TTS / AudioPlayer playback before
  /// re-enabling the microphone.  Allows the speaker cone to settle and
  /// reduces the chance of the mic picking up Kofi's own voice tail.
  static const int postTtsAudioSettleMs = 120;
  /// Delay after stopping speech output before promoting an interruption into the active user turn.
  static const int bargeInSettleMs = 80;

  /// Milliseconds to wait at the very start of a continuous listening session
  /// while the baseline is being established.  The UI shows "Calibrating…"
  /// during this window.
  static const int baselineCalibrationMs =
      baselineSampleCount * amplitudePollingIntervalMs; // ~1 s

  /// Maximum recording duration before a turn is automatically submitted,
  /// even if silence has not been detected.  Guards against forgotten
  /// recordings and silent-room lock-ups.
  static const int maxRecordingDurationMs = 30000; // 30 s

  /// Minimum recording duration before end-of-speech detection is allowed to
  /// fire.  Prevents the recorder from immediately stopping if the user hasn't
  /// actually started speaking yet.
  static const int minRecordingDurationMs = 600; // 0.6 s

  // ── Barge-in / interruption ──────────────────────────────────────────────

  /// Amplitude must exceed the speech threshold for at least this many
  /// consecutive samples before a barge-in is triggered.  Avoids a single
  /// noise spike falsely interrupting Kofi.
  static const int bargeInConfirmationSamples = 3;

  /// Minimum number of milliseconds Kofi must have been speaking before a
  /// barge-in can be accepted.  Prevents the TTS start-up transient from
  /// immediately re-triggering the mic.
  static const int bargeInMinSpeakingMs = 300;

  // ── Waveform UI ───────────────────────────────────────────────────────────

  /// Number of waveform bars rendered in the voice visualisation widget.
  static const int waveformBarCount = 24;

  /// Minimum bar height as a fraction of the widget height (0–1).
  static const double waveformMinHeightFraction = 0.05;

  /// Maximum bar height as a fraction of the widget height (0–1).
  static const double waveformMaxHeightFraction = 0.80;

  /// dB range over which the waveform scales from min to max height.
  /// Amplitude values below [waveformFloorDb] render at minimum height.
  static const double waveformFloorDb = -60.0;
  static const double waveformCeilDb = -10.0;
}
