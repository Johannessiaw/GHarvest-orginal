import 'dart:async';
import 'dart:io';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';
import 'services/ai_bridge_service.dart';
import 'services/browser_speech.dart';
import 'services/ghanaian_text_normalizer.dart';
import 'voice_loop_config.dart';
import 'voice_preferences.dart';

/// VoiceAssistantBase — abstract interface consumed by [VoiceLoopController].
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
  Future<void> playBytes(Uint8List bytes);
  Future<void> dispose();
}

class VoiceAssistant implements VoiceAssistantBase {
  VoiceAssistant._() {
    _initAudioPlayerListeners();
  }

  static final VoiceAssistant instance = VoiceAssistant._();

  final AudioPlayer _audioPlayer = AudioPlayer();
  final AudioRecorder _recorder = AudioRecorder();
  final GHarvestAiBridge _ai = GHarvestAiBridge();

  // In-memory LRU cache for instant playback of repeated screen prompts
  final Map<String, Uint8List> _ttsCache = <String, Uint8List>{};
  static const int _maxCacheEntries = 50;

  String _selectedLanguage = 'en-GH';
  String? _conversationId;
  String? _recordingPath;
  bool _muted = false;
  bool _recording = false;
  bool _ttsPlaying = false;
  bool _bargeInMonitoring = false;
  String? _bargeInPath;
  VoicePreferences _voicePrefs = const VoicePreferences();

  // Incremented whenever playback is stopped/interrupted to abort queued chunks
  int _speakGeneration = 0;

  @override
  void Function()? onTtsComplete;

  bool get muted => _muted;

  @override
  bool get isRecording => _recording;

  @override
  bool get isPlaying => _ttsPlaying;

  @override
  String get selectedLanguage => _selectedLanguage;

  @override
  VoicePreferences get voicePrefs => _voicePrefs;

  bool get supportsTwi => true;

  @override
  Stream<double> get amplitudeStream => _recorder
      .onAmplitudeChanged(
        const Duration(
          milliseconds: VoiceLoopConfig.amplitudePollingIntervalMs,
        ),
      )
      .map((amp) => amp.current)
      .handleError((_) {});

  void _initAudioPlayerListeners() {
    _audioPlayer.onPlayerStateChanged.listen((playerState) {
      if (playerState == PlayerState.playing) {
        _ttsPlaying = true;
      }
    });
  }

  Future<void> setLanguage(String language) async {
    _selectedLanguage = language;
  }

  Future<AiReply> askTextWithNavigation(
    String prompt, {
    bool shouldSpeak = true,
  }) async {
    final cleaned = prompt.trim();
    if (cleaned.isEmpty) {
      return const AiReply(message: '');
    }
    AiReply result;
    try {
      result = await _ai.chat(
        message: cleaned,
        language: _selectedLanguage,
        conversationId: _conversationId,
      );
      if (result.message.trim().isEmpty) {
        throw const AiBridgeException('Kofi returned an empty response.');
      }
      _conversationId = result.conversationId ?? _conversationId;
    } catch (_) {
      final fallback = localAssistantAnswer(
        cleaned,
        language: _selectedLanguage,
      );
      result = AiReply(message: fallback, language: _selectedLanguage);
    }
    if (shouldSpeak && result.message.trim().isNotEmpty) {
      await speak(result.message);
    }
    return result;
  }

  Future<String> askText(String prompt, {bool shouldSpeak = false}) async {
    final reply = await askTextWithNavigation(prompt, shouldSpeak: shouldSpeak);
    return reply.message;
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
        bitRate: 48000,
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
          bitRate: 48000,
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
      throw const AiBridgeException(
        'No active voice interruption is available.',
      );
    }
    _bargeInMonitoring = false;
    _recording = true;
    _recordingPath = _bargeInPath;
    _bargeInPath = null;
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
        includeTts: true,
      );
      _conversationId = reply.conversationId ?? _conversationId;
      if (reply.detectedLanguage != null &&
          reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) {
        if (reply.audioBytes != null && reply.audioBytes!.isNotEmpty) {
          await playBytes(reply.audioBytes!);
        } else {
          await speak(reply.reply.message);
        }
      }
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
        includeTts: true,
      );
      _conversationId = reply.conversationId ?? _conversationId;
      if (reply.detectedLanguage != null &&
          reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) {
        if (reply.audioBytes != null && reply.audioBytes!.isNotEmpty) {
          await playBytes(reply.audioBytes!);
        } else {
          await speak(reply.reply.message);
        }
      }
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
      _speakGeneration++;
      _ttsPlaying = false;
      if (kIsWeb) cancelBrowserSpeech();
      await _audioPlayer.stop();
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

  List<String> _splitIntoChunks(String text) {
    final sentences = text
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (sentences.length <= 1) return sentences;

    final merged = <String>[];
    var buffer = '';
    for (final sentence in sentences) {
      if (buffer.isEmpty) {
        buffer = sentence;
      } else if (buffer.length < 25) {
        buffer = '$buffer $sentence';
      } else {
        merged.add(buffer);
        buffer = sentence;
      }
    }
    if (buffer.isNotEmpty) merged.add(buffer);
    return merged;
  }

  Future _fetchOrCacheChunk({
    required String chunk,
    required String language,
    required bool isCodeSwitch,
  }) async {
    final dialect = language == 'tw' ? 'asante' : null;
    final cacheKey = '$language|${dialect ?? ''}|$isCodeSwitch|$chunk';
    final cached = _ttsCache[cacheKey];
    if (cached != null) return cached;
    final audio = await _ai.tts(
      text: chunk,
      language: language,
      mixed: isCodeSwitch,
      dialect: dialect,
      speed: 1.15,
    );
    if (_ttsCache.length >= _maxCacheEntries) {
      _ttsCache.remove(_ttsCache.keys.first);
    }
    _ttsCache[cacheKey] = audio.bytes;
    return audio.bytes;
  }

  Future _playBytesAndWait(Uint8List bytes, int generation) async {
    if (_muted || generation != _speakGeneration) return;
    await _audioPlayer.stop();
    if (_muted || generation != _speakGeneration) return;
    final completer = Completer();
    late StreamSubscription completeSub;
    late StreamSubscription stateSub;
    void finish() {
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    completeSub = _audioPlayer.onPlayerComplete.listen((_) => finish());
    stateSub = _audioPlayer.onPlayerStateChanged.listen((state) {
      if (state == PlayerState.stopped || state == PlayerState.completed) {
        finish();
      }
    });
    try {
      await _audioPlayer.play(BytesSource(bytes, mimeType: 'audio/wav'));
      await completer.future.timeout(
        const Duration(seconds: 60),
        onTimeout: () =>
            throw TimeoutException('Audio playback did not complete.'),
      );
    } finally {
      await completeSub.cancel();
      await stateSub.cancel();
    }
  }

  /// Plays pre-synthesized WAV audio returned directly from /api/v1/ai/voice.
  @override
  Future playBytes(Uint8List bytes) async {
    if (_muted || bytes.isEmpty) return;
    final generation = ++_speakGeneration;
    _ttsPlaying = true;
    try {
      await _playBytesAndWait(bytes, generation);
      if (generation == _speakGeneration) {
        _ttsPlaying = false;
        onTtsComplete?.call();
      }
    } catch (error) {
      if (generation == _speakGeneration) {
        _ttsPlaying = false;
      }
      throw AiBridgeException('Voice audio playback failed: $error');
    }
  }

  @override
  Future speak(String text) async {
    final rawText = text.trim();
    if (rawText.isEmpty || _muted) return;
    final generation = ++_speakGeneration;
    final language = _selectedLanguage;
    final normalizedText = GhanaianTextNormalizer.normalize(
      rawText,
      languageCode: language,
    );
    _ttsPlaying = true;
    final isCodeSwitch =
        _voicePrefs.mode == VoiceInteractionMode.mixed ||
        (normalizedText.contains('[') && language == 'tw');
    final chunks = _splitIntoChunks(normalizedText);
    if (chunks.isEmpty) {
      _ttsPlaying = false;
      return;
    }
    try {
      final useBrowserSpeech = kIsWeb && language != 'tw';
      Future? nextFuture = useBrowserSpeech
          ? null
          : _fetchOrCacheChunk(
              chunk: chunks[0],
              language: language,
              isCodeSwitch: isCodeSwitch,
            );
      for (var i = 0; i < chunks.length; i++) {
        if (_muted || generation != _speakGeneration) return;
        if (useBrowserSpeech) {
          await speakWithBrowserSpeech(chunks[i], language: language);
          continue;
        }
        Uint8List currentBytes;
        try {
          currentBytes = await nextFuture!;
        } catch (error) {
          if (!kIsWeb || _muted || generation != _speakGeneration) rethrow;
          await speakWithBrowserSpeech(chunks[i], language: language);
          nextFuture = i + 1 < chunks.length
              ? _fetchOrCacheChunk(
                  chunk: chunks[i + 1],
                  language: language,
                  isCodeSwitch: isCodeSwitch,
                )
              : null;
          continue;
        }
        nextFuture = i + 1 < chunks.length
            ? _fetchOrCacheChunk(
                chunk: chunks[i + 1],
                language: language,
                isCodeSwitch: isCodeSwitch,
              )
            : null;
        if (_muted || generation != _speakGeneration) return;
        try {
          await _playBytesAndWait(currentBytes, generation);
        } catch (error) {
          if (!kIsWeb || _muted || generation != _speakGeneration) rethrow;
          await _audioPlayer.stop();
          await speakWithBrowserSpeech(chunks[i], language: language);
        }
      }
      if (generation == _speakGeneration) {
        _ttsPlaying = false;
        onTtsComplete?.call();
      }
    } catch (error) {
      if (generation == _speakGeneration) {
        _ttsPlaying = false;
      }
      throw AiBridgeException('Kasa TTS failed: $error');
    }
  }

  @override
  Future stopPlayback({bool keepMicrophone = false}) async {
    _speakGeneration++;
    onTtsComplete = null;
    _ttsPlaying = false;
    if (kIsWeb) cancelBrowserSpeech();
    if (!keepMicrophone) {
      await stopBargeInMonitor();
    }
    await _audioPlayer.stop();
  }

  @override
  Future stop() async {
    await stopPlayback();
  }

  @override
  Future dispose() async {
    _speakGeneration++;
    onTtsComplete = null;
    await stopBargeInMonitor();
    await cancelRecording();
    await _audioPlayer.dispose();
    _recorder.dispose();
    _ai.dispose();
  }
}

/// VoiceLoopController — authoritative state machine for continuous voice
/// conversation and hands-free app navigation with Kofi.

/// All possible states of the continuous voice conversation loop.
enum VoiceLoopState {
  idle,
  calibrating,
  listening,
  userSpeaking,
  processingSTT,
  thinking,
  speaking,
  interrupted,
  error,
}

class VoiceLoopController extends ChangeNotifier {
  VoiceLoopController({VoiceAssistantBase? assistant})
    : _assistant = assistant ?? VoiceAssistant.instance;

  final VoiceAssistantBase _assistant;

  /// Fired when the backend AI returns a screen navigation target
  /// (e.g., `home`, `profile`, `market`, `sell`, `map`, `transport`, `orders`, `settings`).
  void Function(String navTarget)? onNavigationCommand;

  /// Fired when the backend AI returns an app setting command
  /// (e.g., `{'setting': 'theme', 'value': true}`).
  void Function(String setting, dynamic value)? onSettingCommand;

  // ── Public state ──────────────────────────────────────────────────
  VoiceLoopState get state => _state;
  double get currentAmplitudeDb => _smoothedAmplitudeDb;
  String? get lastError => _lastError;
  String? get lastTranscript => _lastTranscript;
  String? get lastResponse => _lastResponse;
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

  // Race-condition protection
  int _currentGeneration = 0;

  // Timers / subscriptions
  StreamSubscription<double>? _amplitudeSub;
  Timer? _maxRecordingTimer;
  Timer? _speakingTickTimer;

  // ── Public API ────────────────────────────────────────────────────
  Future<void> startContinuousMode() async {
    if (_continuousModeActive) return;
    _continuousModeActive = true;
    await _beginListenCycle(isFirstCycle: true);
  }

  Future<void> stopContinuousMode() async {
    _continuousModeActive = false;
    await _fullStop();
    _transition(VoiceLoopState.idle);
  }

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

  Future<void> stopManualRecording() async {
    if (_state != VoiceLoopState.userSpeaking &&
        _state != VoiceLoopState.listening) {
      return;
    }
    await _submitRecording();
  }

  Future<void> cancel() async {
    _continuousModeActive = false;
    await _fullStop();
    _transition(VoiceLoopState.idle);
  }

  Future<void> interrupt() async {
    if (_state != VoiceLoopState.speaking) return;
    await _executeBargein();
  }

  Future<void> retryAfterError() async {
    if (_state != VoiceLoopState.error) return;
    if (_continuousModeActive) {
      await _beginListenCycle();
    } else {
      _transition(VoiceLoopState.idle);
    }
  }

  // ── Internal cycle ────────────────────────────────────────────────
  Future<void> _beginListenCycle({bool isFirstCycle = false}) async {
    _incrementGeneration();
    if (isFirstCycle) {
      _resetCalibration();
    } else {
      _resetTurnTracking();
    }
    _resetBargeInTracking();

    await _assistant.stop();

    if (isFirstCycle) {
      _transition(VoiceLoopState.calibrating);
    } else {
      await Future<void>.delayed(
        const Duration(milliseconds: VoiceLoopConfig.postTtsAudioSettleMs),
      );
      if (!_continuousModeActive) return;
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
  void _startAmplitudeMonitor({required bool forBargein}) {
    _amplitudeSub?.cancel();
    _amplitudeSub = _assistant.amplitudeStream.listen((db) {
      if (forBargein) {
        _onAmplitudeBargeinMode(db);
      } else {
        _onAmplitudeListenMode(db);
      }
    }, onError: (_) {});
  }

  void _stopAmplitudeMonitor() {
    _amplitudeSub?.cancel();
    _amplitudeSub = null;
  }

  // ── Amplitude handlers ────────────────────────────────────────────
  void _onAmplitudeListenMode(double db) {
    _smoothedAmplitudeDb = _ema(_smoothedAmplitudeDb, db);
    notifyListeners();
    _recordingElapsedMs += VoiceLoopConfig.amplitudePollingIntervalMs;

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
      return;
    }

    final threshold = _speechThreshold();

    if (_state == VoiceLoopState.listening) {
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
          _maxRecordingTimer?.cancel();
          _submitRecording();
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
      return;
    }

    final threshold = _speechThreshold();
    if (_smoothedAmplitudeDb >= threshold) {
      _bargeInConfirmationCount++;
      if (_bargeInConfirmationCount >=
          VoiceLoopConfig.bargeInConfirmationSamples) {
        _executeBargein();
      }
    } else {
      _bargeInConfirmationCount = 0;
    }
  }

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
      reply = await _assistant.stopListening(shouldSpeak: false);
      if (!_isCurrentGeneration(generation)) return;
      if (reply == null) {
        errorMessage =
            'I could not understand the recording. Please try again.';
      }
    } on AiBridgeException catch (e) {
      if (!_isCurrentGeneration(generation)) return;
      errorMessage = e.message;
    } catch (_) {
      if (!_isCurrentGeneration(generation)) return;
      errorMessage = 'Something went wrong. Please try again.';
    }

    if (errorMessage != null) {
      _setError(errorMessage);
      if (_continuousModeActive) {
        await Future<void>.delayed(const Duration(milliseconds: 800));
        if (_isCurrentGeneration(generation) && _continuousModeActive) {
          await _beginListenCycle();
        }
      }
      return;
    }

    final resolved = reply!;
    _lastTranscript = resolved.transcript;
    _transition(VoiceLoopState.thinking);
    if (!_isCurrentGeneration(generation)) return;

    // Trigger setting changes (theme, language) before speaking
    final settingAction =
        resolved.settingAction ?? resolved.reply.settingAction;
    if (settingAction != null && settingAction['setting'] != null) {
      onSettingCommand?.call(
        settingAction['setting'].toString(),
        settingAction['value'],
      );
    }

    // Trigger screen navigation immediately while audio begins
    final navTarget = resolved.navTarget ?? resolved.reply.navTarget;
    if (navTarget != null && navTarget.isNotEmpty) {
      onNavigationCommand?.call(navTarget);
    }

    final responseText = resolved.reply.message.trim().isEmpty
        ? 'I could not get a response. Please try again.'
        : resolved.reply.message;
    _lastResponse = responseText;

    // Play inline pre-synthesized WAV immediately to avoid a second HTTP call
    if (resolved.audioBytes != null && resolved.audioBytes!.isNotEmpty) {
      await _speakPreloadedBytes(resolved.audioBytes!, generation: generation);
    } else {
      await _speakResponse(responseText, generation: generation);
    }
  }

  // ── TTS ───────────────────────────────────────────────────────────
  Future _speakPreloadedBytes(
    Uint8List bytes, {
    required int generation,
  }) async {
    if (!_isCurrentGeneration(generation)) return;
    _transition(VoiceLoopState.speaking);
    _resetBargeInTracking();
    _startSpeakingTicker();
    await _assistant.startBargeInMonitor();
    _startAmplitudeMonitor(forBargein: true);
    _assistant.onTtsComplete = () {
      if (!_isCurrentGeneration(generation)) return;
      if (_state != VoiceLoopState.speaking) return;
      _onTtsCompleted(generation);
    };
    try {
      await _assistant.playBytes(bytes);
    } catch (error) {
      _stopAmplitudeMonitor();
      await _assistant.stopBargeInMonitor();
      _assistant.onTtsComplete = null;
      if (_isCurrentGeneration(generation)) {
        _setError('Voice playback failed: $error');
      }
    }
  }

  Future _speakResponse(String text, {required int generation}) async {
    if (!_isCurrentGeneration(generation)) return;
    _transition(VoiceLoopState.speaking);
    _resetBargeInTracking();
    _startSpeakingTicker();
    await _assistant.startBargeInMonitor();
    _startAmplitudeMonitor(forBargein: true);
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
    }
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
      _beginListenCycle();
    } else {
      _transition(VoiceLoopState.idle);
    }
  }

  // ── Barge-in ──────────────────────────────────────────────────────
  Future _executeBargein() async {
    if (_state != VoiceLoopState.speaking) return;
    _stopAmplitudeMonitor();
    _stopSpeakingTicker();
    _assistant.onTtsComplete = null;
    _incrementGeneration();
    _transition(VoiceLoopState.interrupted);
    await _assistant.stopPlayback(keepMicrophone: true);
    await Future.delayed(
      const Duration(milliseconds: VoiceLoopConfig.bargeInSettleMs),
    );
    if (!_continuousModeActive && _state == VoiceLoopState.interrupted) {
      try {
        await _assistant.stopBargeInMonitor();
      } catch (error) {
        debugPrint('Could not stop barge-in monitor: $error');
      }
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
    } catch (error) {
      debugPrint('Could not promote barge-in recording: $error');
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
  Future _fullStop() async {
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

  double _ema(double previous, double current) =>
      VoiceLoopConfig.amplitudeEmaAlpha * current +
      (1.0 - VoiceLoopConfig.amplitudeEmaAlpha) * previous;
  @override
  Future dispose() async {
    await _fullStop();
    super.dispose();
  }

  // ── Test helpers ──────────────────────────────────────────────────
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
  void injectAmplitudeSample(double db) => _onAmplitudeListenMode(db);
  @visibleForTesting
  void injectBargeinSample(double db) => _onAmplitudeBargeinMode(db);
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

class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({super.key});

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  final VoiceAssistant _assistant = VoiceAssistant.instance;
  String _transcript = '';
  String _response = '';
  bool _isProcessing = false;

  Future<void> _toggleRecording() async {
    if (_isProcessing) return;
    if (!_assistant.isRecording) {
      await _assistant.startListening();
      if (mounted) setState(() {});
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final result = await _assistant.stopListening(shouldSpeak: true);
      if (!mounted || result == null) return;
      setState(() {
        _transcript = result.transcript;
        _response = result.reply.message;
      });
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Talk to Kofi')),
      body: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Center(
                child: Text(
                  _response.isEmpty
                      ? 'Ask Kofi about crops, prices, or transport.'
                      : _response,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
            if (_transcript.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text('You said: $_transcript'),
              ),
            FilledButton.icon(
              onPressed: _isProcessing ? null : _toggleRecording,
              icon: Icon(
                _isProcessing
                    ? Icons.hourglass_top
                    : _assistant.isRecording
                    ? Icons.stop
                    : Icons.mic,
              ),
              label: Text(
                _isProcessing
                    ? 'Thinking…'
                    : _assistant.isRecording
                    ? 'Stop listening'
                    : 'Start talking',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
