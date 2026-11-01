import 'package:shared_preferences/shared_preferences.dart';

enum VoiceInteractionMode { textOnly, mixed, voiceFirst }

class VoicePreferences {
  const VoicePreferences({
    this.mode = VoiceInteractionMode.textOnly,
    this.autoSpeak = false,
    this.manualReplayEnabled = true,
    this.defaultLanguage = 'en-GH',
    this.continuousMode = false,
  });

  final VoiceInteractionMode mode;
  final bool autoSpeak;
  final bool manualReplayEnabled;
  final String defaultLanguage;

  /// When true, Kofi automatically cycles through listen → think → speak
  /// → listen without requiring the user to press a button between turns.
  ///
  /// Continuous mode implies [shouldAutoSpeak] = true so Kofi always speaks
  /// its response aloud before returning to listening.
  /// Users who prefer manual interaction keep this false (the default).
  final bool continuousMode;

  /// True when Kofi should play its response as audio.
  /// In continuous mode this is always true — the loop depends on it.
  bool get shouldAutoSpeak =>
      continuousMode ||
      mode == VoiceInteractionMode.voiceFirst ||
      autoSpeak;

  VoicePreferences copyWith({
    VoiceInteractionMode? mode,
    bool? autoSpeak,
    bool? manualReplayEnabled,
    String? defaultLanguage,
    bool? continuousMode,
  }) {
    return VoicePreferences(
      mode: mode ?? this.mode,
      autoSpeak: autoSpeak ?? this.autoSpeak,
      manualReplayEnabled: manualReplayEnabled ?? this.manualReplayEnabled,
      defaultLanguage: defaultLanguage ?? this.defaultLanguage,
      continuousMode: continuousMode ?? this.continuousMode,
    );
  }

  // ── SharedPreferences keys ───────────────────────────────────────────────
  // Existing keys are unchanged so previous user settings are preserved.

  static const String _modeKey = 'voice_mode';
  static const String _autoSpeakKey = 'voice_auto_speak';
  static const String _manualReplayKey = 'voice_manual_replay';
  static const String _languageKey = 'voice_default_language';
  static const String _continuousModeKey = 'voice_continuous_mode'; // new

  static Future<VoicePreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    final modeName = prefs.getString(_modeKey);
    final mode = switch (modeName) {
      'voiceFirst' => VoiceInteractionMode.voiceFirst,
      'mixed' => VoiceInteractionMode.mixed,
      _ => VoiceInteractionMode.textOnly,
    };
    return VoicePreferences(
      mode: mode,
      autoSpeak: prefs.getBool(_autoSpeakKey) ?? false,
      manualReplayEnabled: prefs.getBool(_manualReplayKey) ?? true,
      defaultLanguage: prefs.getString(_languageKey) ?? 'en-GH',
      continuousMode: prefs.getBool(_continuousModeKey) ?? false,
    );
  }

  Future<void> save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_modeKey, switch (mode) {
      VoiceInteractionMode.textOnly => 'textOnly',
      VoiceInteractionMode.mixed => 'mixed',
      VoiceInteractionMode.voiceFirst => 'voiceFirst',
    });
    await prefs.setBool(_autoSpeakKey, autoSpeak);
    await prefs.setBool(_manualReplayKey, manualReplayEnabled);
    await prefs.setString(_languageKey, defaultLanguage);
    await prefs.setBool(_continuousModeKey, continuousMode);
  }
}
