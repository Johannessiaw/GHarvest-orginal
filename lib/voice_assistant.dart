import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'services/ai_bridge_service.dart';
import 'services/ghanaian_text_normalizer.dart';
import 'voice_loop_config.dart';
import 'voice_preferences.dart';

/// VoiceAssistantBase — abstract interface consumed by [VoiceLoopController].
///
/// Separating the interface from the concrete [VoiceAssistant] implementation
/// allows [VoiceLoopController] to be fully unit-tested with a fake that does
/// not touch any platform channels (FlutterTts, AudioPlayer, AudioRecorder).
abstract class VoiceAssistantBase {
  Stream<double> get amplitudeStream;
  bool get isRecording;
  bool get isPlaying;
  String get selectedLanguage;
  VoicePreferences get voicePrefs;

  void Function()? onTtsComplete;

  Future<void> startListening();
  Future<VoiceReply?> stopListening({bool shouldSpeak});
  Future<void> cancelRecording();
  Future<void> startBargeInMonitor();
  Future<void> stopBargeInMonitor();
  Future<void> stop();
  Future<void> promoteBargeInToRecording();
  Future<void> stopPlayback({bool keepMicrophone = false});
  Future<void> speak(String text);
  Future<void> dispose();
}

class VoiceAssistant implements VoiceAssistantBase {
  VoiceAssistant._() {
    _tts.setLanguage('en-US');
    _tts.setSpeechRate(0.68);
    _tts.setVolume(1.0);
    _initLanguages();
    _initAudioPlayerListeners();
  }

  static final VoiceAssistant instance = VoiceAssistant._();

  final FlutterTts _tts = FlutterTts();
  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();
  final GHarvestAiBridge _ai = GHarvestAiBridge();
  List<String> _availableLanguages = [];
  String _selectedLanguage = 'en-GH';
  String? _conversationId;
  String? _recordingPath;
  bool _muted = false;
  bool _recording = false;
  bool _ttsPlaying = false;
  bool _bargeInMonitoring = false;
  String? _bargeInPath;
  VoicePreferences _voicePrefs = const VoicePreferences();

  // ── Callbacks for VoiceLoopController ────────────────────────────────────

  /// Called when TTS playback finishes naturally (not when interrupted).
  /// The [VoiceLoopController] sets this to drive automatic loop restart.
  @override
  void Function()? onTtsComplete;

  // ── Public getters ────────────────────────────────────────────────────────

  bool get muted => _muted;
  @override
  bool get isRecording => _recording;

  /// True while backend audio (AudioPlayer) or device TTS is playing.
  @override
  bool get isPlaying => _ttsPlaying;

  @override
  String get selectedLanguage => _selectedLanguage;
  @override
  VoicePreferences get voicePrefs => _voicePrefs;
  bool get supportsTwi => _availableLanguages.any((lang) {
    final value = lang.toLowerCase();
    return value.contains('tw') ||
        value.contains('ak') ||
        value.contains('twi');
  });

  // ── Amplitude stream ──────────────────────────────────────────────────────

  /// Continuous stream of microphone amplitude in dB (negative values).
  ///
  /// Backed by [AudioRecorder.onAmplitudeChanged] from the `record` package.
  /// Consumers should treat this as a best-effort stream — on some platforms
  /// amplitude may not be available while [AudioPlayer] is active.
  ///
  /// The [VoiceLoopController] subscribes to this stream for silence
  /// detection and barge-in monitoring.
  @override
  Stream<double> get amplitudeStream => _recorder
      .onAmplitudeChanged(
        const Duration(
          milliseconds: VoiceLoopConfig.amplitudePollingIntervalMs,
        ),
      )
      .map((amp) => amp.current)
      .handleError((_) {}); // amplitude errors are non-fatal

  Future<void> _initLanguages() async {
    try {
      final languages = await _tts.getLanguages;
      if (languages != null) _availableLanguages = languages.cast<String>();
    } catch (_) {}
  }

  // ── AudioPlayer + FlutterTts completion wiring ────────────────────────────

  void _initAudioPlayerListeners() {
    // Backend TTS (AudioPlayer) completion.
    _audioPlayer.onPlayerComplete.listen((_) {
      _ttsPlaying = false;
      onTtsComplete?.call();
    });

    // Device TTS (FlutterTts) completion.
    _tts.setCompletionHandler(() {
      _ttsPlaying = false;
      onTtsComplete?.call();
    });

    // Device TTS error handler — mark as not playing so the loop isn't stuck.
    _tts.setErrorHandler((_) {
      _ttsPlaying = false;
      final callback = onTtsComplete;
      onTtsComplete = null;
      callback?.call();
    });

    // AudioPlayer state changes — track playing state reliably.
    _audioPlayer.onPlayerStateChanged.listen((playerState) {
      final wasPlaying = _ttsPlaying;
      _ttsPlaying = playerState == PlayerState.playing;
      // If playback stopped and we were previously playing, fire completion
      // only if it wasn't already fired by onPlayerComplete (avoid double-fire).
      if (wasPlaying && !_ttsPlaying && playerState == PlayerState.stopped) {
        // onPlayerComplete already handles this; no-op here.
      }
    });
  }

  String _preferredLanguageLocale(String language) {
    switch (language) {
      case 'tw':
        return 'tw';
      case 'en-GH':
        return 'en-GH';
      default:
        return 'en-US';
    }
  }

  Future<void> setLanguage(String language) async {
    _selectedLanguage = language;
    final locale = _preferredLanguageLocale(language);
    try {
      await _tts.setLanguage(locale);
    } catch (_) {
      try {
        await _tts.setLanguage('en-US');
      } catch (_) {}
    }
  }

  Future<String> askText(String prompt, {bool shouldSpeak = false}) async {
    final cleaned = prompt.trim();
    if (cleaned.isEmpty) return '';
    String answer;
    try {
      final result = await _ai.chat(
        message: cleaned,
        language: _selectedLanguage,
        conversationId: _conversationId,
      );
      answer = result.message.trim();
      if (answer.isEmpty) {
        throw const AiBridgeException('Kofi returned an empty response.');
      }
      _conversationId = result.conversationId ?? _conversationId;
    } catch (_) {
      answer = localAssistantAnswer(cleaned, language: _selectedLanguage);
    }
    if (shouldSpeak) await speak(answer);
    return answer;
  }

  @override
  Future<void> startListening() async {
    if (_recording) return;
    if (!await _recorder.hasPermission()) {
      throw const AiBridgeException('Microphone permission was not granted.');
    }
    if (kIsWeb) {
      _recordingPath = 'gharvest_voice.wav';
    } else {
      final dir = await getTemporaryDirectory();
      _recordingPath = path.join(
        dir.path,
        'gharvest_voice_${DateTime.now().millisecondsSinceEpoch}.m4a',
      );
    }
    await _recorder.start(
      RecordConfig(
        encoder: kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc,
        sampleRate: 16000,
        numChannels: 1,
        bitRate: 64000,
      ),
      path: _recordingPath!,
    );
    _recording = true;
  }

  @override
  Future<void> startBargeInMonitor() async {
    if (_bargeInMonitoring || _recording) return;
    if (!await _recorder.hasPermission()) return;

    final dir = kIsWeb ? null : await getTemporaryDirectory();
    _bargeInPath = kIsWeb
        ? 'gharvest_bargein.wav'
        : path.join(
            dir!.path,
            'gharvest_bargein_${DateTime.now().millisecondsSinceEpoch}.m4a',
          );
    try {
      await _recorder.start(
        RecordConfig(
          encoder: kIsWeb ? AudioEncoder.wav : AudioEncoder.aacLc,
          sampleRate: 16000,
          numChannels: 1,
          bitRate: 64000,
        ),
        path: _bargeInPath!,
      );
      _bargeInMonitoring = true;
    } catch (_) {
      _bargeInMonitoring = false;
      _bargeInPath = null;
    }
  }

  @override
  Future<void> stopBargeInMonitor() async {
    if (!_bargeInMonitoring) return;
    _bargeInMonitoring = false;
    try {
      final recorded = await _recorder.stop();
      if (!kIsWeb && recorded != null && recorded.isNotEmpty) {
        try {
          await File(recorded).delete();
        } catch (_) {}
      }
    } catch (_) {}
    _bargeInPath = null;
  }

  @override
  Future<void> promoteBargeInToRecording() async {
    if (!_bargeInMonitoring || _bargeInPath == null) {
      throw const AiBridgeException('No active voice interruption is available.');
    }
    _bargeInMonitoring = false;
    _recording = true;
    _recordingPath = _bargeInPath;
    _bargeInPath = null;
    // Keep the same recorder running. This preserves the first words spoken
    // during the interruption instead of discarding them and opening a fresh mic.
  }

  @override
  Future<VoiceReply?> stopListening({bool shouldSpeak = false}) async {
    if (!_recording) return null;
    final recorded = await _recorder.stop();
    _recording = false;
    if (recorded == null || recorded.isEmpty) return null;
    if (kIsWeb) {
      final reply = await _ai.voiceFromRecordingUrl(
        recordingUrl: recorded,
        language: _selectedLanguage,
        conversationId: _conversationId,
      );
      _conversationId = reply.conversationId ?? _conversationId;
      if (reply.detectedLanguage != null && reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) await speak(reply.reply.message);
      return reply;
    }
    final file = File(recorded);
    try {
      if (!await file.exists() || await file.length() == 0) {
        throw const AiBridgeException('The recording was empty.');
      }
      final reply = await _ai.voice(
        audioFile: file,
        language: _selectedLanguage,
        conversationId: _conversationId,
      );
      _conversationId = reply.conversationId ?? _conversationId;
      if (reply.detectedLanguage != null && reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) await speak(reply.reply.message);
      return reply;
    } catch (error) {
      if (error is AiBridgeException) rethrow;
      throw AiBridgeException('Voice request failed: $error');
    } finally {
      try {
        await file.delete();
      } catch (_) {}
      _recordingPath = null;
    }
  }

  @override
  Future<void> cancelRecording() async {
    if (!_recording) return;
    try {
      await _recorder.stop();
    } catch (_) {}
    _recording = false;
    final recorded = _recordingPath;
    _recordingPath = null;
    if (recorded != null) {
      try {
        await File(recorded).delete();
      } catch (_) {}
    }
  }

  Future<void> setMuted(bool value) async {
    _muted = value;
    if (value) {
      _ttsPlaying = false;
      await _tts.stop();
      await _audioPlayer.stop();
    } else {
      await _tts.setVolume(1.0);
    }
  }

  Future<void> loadPreferences() async {
    _voicePrefs = await VoicePreferences.load();
    if (_voicePrefs.defaultLanguage.isNotEmpty) {
      _selectedLanguage = _voicePrefs.defaultLanguage;
    }
  }

  Future<void> savePreferences(VoicePreferences prefs) async {
    _voicePrefs = prefs;
    await prefs.save();
    if (prefs.defaultLanguage.isNotEmpty) {
      _selectedLanguage = prefs.defaultLanguage;
      await setLanguage(prefs.defaultLanguage);
    }
  }

  Future<void> toggleMute() => setMuted(!_muted);

  @override
  Future<void> speak(String text) async {
    final rawText = text.trim();
    if (rawText.isEmpty || _muted) return;

    // Normalize text for Ghanaian TTS before sending to the backend.
    // This handles: currency (GHS → words), numbers, units, code-switch brackets.
    final normalizedText = GhanaianTextNormalizer.normalize(
      rawText,
      languageCode: _selectedLanguage,
    );

    // Mark as playing before the async call so isPlaying is immediately true.
    _ttsPlaying = true;

    // Determine if we're in code-switch mode (mixed Twi-English).
    final isCodeSwitch = _voicePrefs.mode == VoiceInteractionMode.mixed ||
        (normalizedText.contains('[') && _selectedLanguage == 'tw');

    // Provider + voice routing: select the best available Ghanaian voice.
    // stable-twi-tts: local/developer provider hint. Verify its license before commercial use.
    // Ghanaian English uses the backend voice configured for the deployment.
    String? providerHint;
    String? voiceHint;
    String? dialectHint;
    switch (_selectedLanguage) {
      case 'tw':
        providerHint = 'stable-twi-tts';
        voiceHint = isCodeSwitch ? 'twi-1' : 'twi-6';
        dialectHint = 'asante';
      case 'ak':
        providerHint = 'stable-twi-tts';
        voiceHint = isCodeSwitch ? 'twi-1' : 'twi-6';
        dialectHint = 'akuapem';
      case 'en-GH':
        providerHint = 'poto-tts';
        voiceHint = null;
        dialectHint = null;
      default:
        providerHint = null;
        voiceHint = null;
        dialectHint = null;
    }

    try {
      final audio = await _ai.tts(
        text: normalizedText,
        language: _selectedLanguage,
        mixed: isCodeSwitch,
        dialect: dialectHint,
        provider: providerHint,
        voice: voiceHint,
        speed: 1.10,
      );
      await _audioPlayer.stop();
      await _audioPlayer.play(BytesSource(audio.bytes));
      // Completion handled by _audioPlayer.onPlayerComplete listener.
      return;
    } catch (_) {
      // Device TTS fallback — reset playing flag and let FlutterTts handle it.
    }

    try {
      final language = _preferredLanguageLocale(_selectedLanguage);
      if (kIsWeb && language != 'en-US') {
        await _tts.setLanguage('en-US');
      } else {
        await _tts.setLanguage(language);
      }
      await _tts.setVolume(1.0);
      await _tts.setSpeechRate(0.68);
    } catch (_) {}

    try {
      await _tts.stop();
      await _tts.speak(normalizedText);
      // Completion handled by _tts.setCompletionHandler listener.
    } catch (_) {
      _ttsPlaying = false;
      if (kIsWeb) {
        try {
          await _tts.setLanguage('en-US');
          await _tts.setVolume(1.0);
          await _tts.speak(normalizedText);
          // Completion handled by listener.
        } catch (_) {
          _ttsPlaying = false;
          onTtsComplete?.call();
        }
      } else {
        onTtsComplete?.call();
      }
    }
  }

  /// Stop ALL audio output immediately.
  ///
  /// Safe to call from any state — used for barge-in and cancel operations.
  /// Does NOT fire [onTtsComplete]; callers that need to chain to listening
  /// must handle that themselves.
  @override
  Future<void> stopPlayback({bool keepMicrophone = false}) async {
    onTtsComplete = null;
    _ttsPlaying = false;
    if (!keepMicrophone) {
      await stopBargeInMonitor();
    }
    await _tts.stop();
    await _audioPlayer.stop();
  }

  @override
  Future<void> stop() async {
    await stopPlayback();
  }

  @override
  Future<void> dispose() async {
    onTtsComplete = null;
    await stopBargeInMonitor();
    await cancelRecording();
    await _tts.stop();
    await _audioPlayer.dispose();
    _recorder.dispose();
    _ai.dispose();
  }
}
