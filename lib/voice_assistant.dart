import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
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

  // In-memory LRU cache for instant playback of repeated phrases
  final Map<String, Uint8List> _ttsCache = <String, Uint8List>{};
  static const int _maxCacheEntries = 40;

  String _selectedLanguage = 'tw';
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

  Future<AiReply> askTextWithNavigation(
    String prompt, {
    bool shouldSpeak = true,
  }) async {
    final cleaned = prompt.trim();
    if (cleaned.isEmpty) return const AiReply(message: '');
    final reply = await _ai.chat(
      message: cleaned,
      language: _selectedLanguage,
      conversationId: _conversationId,
    );
    _conversationId = reply.conversationId ?? _conversationId;
    if (shouldSpeak) await speak(reply.message);
    return reply;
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
      );
      _conversationId = reply.conversationId ?? _conversationId;
      if (reply.detectedLanguage != null &&
          reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) await speakReply(reply);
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
      if (reply.detectedLanguage != null &&
          reply.detectedLanguage!.isNotEmpty) {
        _selectedLanguage = reply.detectedLanguage!;
      }
      if (shouldSpeak) await speakReply(reply);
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

  Future<void> speakReply(VoiceReply reply) async {
    final audioBytes = reply.audioBytes;
    if (audioBytes != null && audioBytes.isNotEmpty) {
      await _playReplyAudio(audioBytes, reply.reply.message);
    } else {
      await speak(reply.reply.message);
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

  /// Splits text into short natural chunks so chunk 1 plays immediately
  /// while chunk 2+ synthesize in parallel in the background.
  List<String> _splitIntoChunks(String text) {
    final sentences = text
        .split(RegExp(r'(?<=[.!?])\s+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (sentences.length <= 1) return sentences;

    // Merge tiny fragments (< 25 chars) with the next sentence to reduce HTTP calls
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

  Future<Uint8List> _fetchOrCacheChunk({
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
      provider: language == 'tw' ? 'stable-twi-tts' : null,
      speed: 1.15,
    );

    if (_ttsCache.length >= _maxCacheEntries) {
      _ttsCache.remove(_ttsCache.keys.first);
    }
    _ttsCache[cacheKey] = audio.bytes;
    return audio.bytes;
  }

  Future<void> _playBytesAndWait(Uint8List bytes, int generation) async {
    if (_muted || generation != _speakGeneration) return;
    await _audioPlayer.stop();
    if (_muted || generation != _speakGeneration) return;

    final completer = Completer<void>();
    late StreamSubscription<void> completeSub;
    late StreamSubscription<PlayerState> stateSub;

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

  Future<void> _playReplyAudio(Uint8List bytes, String replyText) async {
    if (_muted) return;
    final generation = ++_speakGeneration;
    _ttsPlaying = true;

    try {
      try {
        await _playBytesAndWait(bytes, generation);
      } catch (error) {
        if (!kIsWeb || _muted || generation != _speakGeneration) rethrow;
        await _audioPlayer.stop();
        await speak(replyText);
        return;
      }
    } finally {
      if (generation == _speakGeneration) {
        _ttsPlaying = false;
      }
    }

    if (generation == _speakGeneration) {
      onTtsComplete?.call();
    }
  }

  @override
  Future<void> speak(String text) async {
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
      Future<Uint8List>? nextFuture = useBrowserSpeech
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
  Future<void> stopPlayback({bool keepMicrophone = false}) async {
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
  Future<void> stop() async {
    await stopPlayback();
  }

  @override
  Future<void> dispose() async {
    _speakGeneration++;
    onTtsComplete = null;
    await stopBargeInMonitor();
    await cancelRecording();
    await _audioPlayer.dispose();
    _recorder.dispose();
    _ai.dispose();
  }
}
