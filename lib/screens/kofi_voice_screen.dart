import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'package:gharvest/services/kofi_service.dart';

class KofiVoiceScreen extends StatefulWidget {
  const KofiVoiceScreen({
    super.key,
    required this.onNavigate,
    required this.screenName,
  });

  final ValueChanged<String> onNavigate;
  final String screenName;

  @override
  State<KofiVoiceScreen> createState() => _KofiVoiceScreenState();
}

class _KofiMessage {
  const _KofiMessage({required this.text, required this.isUser});

  final String text;
  final bool isUser;
}

class _KofiVoiceScreenState extends State<KofiVoiceScreen> {
  final _service = KofiService();
  final _recorder = AudioRecorder();
  final _player = AudioPlayer();
  final _textController = TextEditingController();
  final _messages = <_KofiMessage>[];
  bool _isRecording = false;
  bool _isBusy = false;
  String _language = 'tw';
  String _serviceStatus = 'Checking Kofi services…';

  @override
  void initState() {
    super.initState();
    _checkServices();
  }

  @override
  void dispose() {
    _textController.dispose();
    _service.dispose();
    unawaited(_recorder.dispose());
    unawaited(_player.dispose());
    super.dispose();
  }

  Future<void> _checkServices() async {
    try {
      final health = await _service.health();
      if (!mounted) return;
      setState(() {
        final worker = health['speech_worker'] == 'available';
        final asr = health['asr_status'];
        final tts = health['tts_status'];
        _serviceStatus = worker
            ? 'Kofi AI connected · ASR $asr · Twi TTS $tts'
            : 'Kofi AI connected · speech worker unavailable';
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _serviceStatus = 'Kofi services are not reachable: $error',
      );
    }
  }

  Future<void> _sendText() async {
    final text = _textController.text.trim();
    if (text.isEmpty || _isBusy) return;
    _textController.clear();
    setState(() {
      _messages.add(_KofiMessage(text: text, isUser: true));
      _isBusy = true;
    });

    try {
      final result = await _service.chat(
        message: text,
        language: _language,
        screenName: widget.screenName,
      );
      final reply = result['reply'];
      if (reply is! String || reply.trim().isEmpty) {
        throw const KofiApiException('Kofi returned an empty reply.');
      }
      if (!mounted) return;
      setState(() => _messages.add(_KofiMessage(text: reply, isUser: false)));
      try {
        await _playAudio(
          await _service.synthesize(reply),
          waitForCompletion: result['nav_target'] is String,
        );
      } catch (error) {
        _showError('Kofi replied, but speech playback failed: $error');
      }
      _navigateForTarget(result['nav_target']);
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _toggleRecording() async {
    if (_isBusy) return;
    if (_isRecording) {
      await _finishRecording();
      return;
    }

    try {
      if (!await _recorder.hasPermission()) {
        _showError('Allow microphone access to speak with Kofi.');
        return;
      }
      final directory = await getTemporaryDirectory();
      final path =
          '${directory.path}/kofi_${DateTime.now().microsecondsSinceEpoch}.wav';
      await _recorder.start(
        const RecordConfig(
          encoder: AudioEncoder.wav,
          sampleRate: 16000,
          numChannels: 1,
        ),
        path: path,
      );
      if (mounted) setState(() => _isRecording = true);
    } catch (error) {
      _showError('Could not start microphone recording: $error');
    }
  }

  Future<void> _finishRecording() async {
    try {
      final path = await _recorder.stop();
      if (mounted) setState(() => _isRecording = false);
      if (path == null || path.isEmpty || !await File(path).exists()) {
        throw const KofiApiException('The microphone recording was not saved.');
      }
      if (!mounted) return;
      setState(() => _isBusy = true);
      final audioFile = File(path);
      try {
        final result = await _service.voiceTurn(
          audioFile: audioFile,
          language: _language,
        );
        if (!mounted) return;
        final transcript = result['transcript'];
        final reply = result['reply'];
        if (transcript is String && transcript.trim().isNotEmpty) {
          _messages.add(_KofiMessage(text: transcript, isUser: true));
        }
        if (reply is! String || reply.trim().isEmpty) {
          throw const KofiApiException('Kofi returned an empty reply.');
        }
        if (!mounted) return;
        setState(() => _messages.add(_KofiMessage(text: reply, isUser: false)));
        final audio = result['audio_base64'];
        if (audio is! String || audio.isEmpty) {
          throw const KofiApiException('Kofi did not return Twi speech audio.');
        }
        try {
          await _playAudio(
            base64Decode(audio),
            waitForCompletion: result['nav_target'] is String,
          );
        } catch (error) {
          _showError('Kofi replied, but speech playback failed: $error');
        }
        _navigateForTarget(result['nav_target']);
      } finally {
        if (await audioFile.exists()) await audioFile.delete();
      }
    } catch (error) {
      _showError(error.toString());
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _playAudio(
    Uint8List bytes, {
    bool waitForCompletion = false,
  }) async {
    if (bytes.isEmpty) {
      throw const KofiApiException('Kofi returned empty speech audio.');
    }
    final playbackComplete = waitForCompletion
        ? _player.onPlayerComplete.first
        : null;
    await _player.play(BytesSource(bytes, mimeType: 'audio/wav'));
    if (playbackComplete != null) {
      await playbackComplete.timeout(const Duration(minutes: 2));
    }
  }

  void _navigateForTarget(Object? target) {
    if (target is String && target.isNotEmpty && mounted) {
      widget.onNavigate(target);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Talk to Kofi'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Conversation language',
            initialValue: _language,
            onSelected: (language) => setState(() => _language = language),
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'tw', child: Text('Twi (default)')),
              PopupMenuItem(value: 'en-GH', child: Text('Ghanaian English')),
            ],
            icon: const Icon(Icons.translate),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Icon(
                    Icons.circle,
                    size: 10,
                    color:
                        _serviceStatus.contains('unavailable') ||
                            _serviceStatus.contains('not reachable')
                        ? colors.error
                        : colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _serviceStatus,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Check connection',
                    onPressed: _checkServices,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _messages.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.record_voice_over,
                              size: 52,
                              color: colors.primary,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              'Ka Twi anaa Ghanaian English. Kofi will reply with Twi speech by default.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge,
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _messages.length,
                      itemBuilder: (context, index) {
                        final message = _messages[index];
                        return Align(
                          alignment: message.isUser
                              ? Alignment.centerRight
                              : Alignment.centerLeft,
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 320),
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              color: message.isUser
                                  ? colors.primaryContainer
                                  : colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Text(message.text),
                          ),
                        );
                      },
                    ),
            ),
            if (_isBusy)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: LinearProgressIndicator(),
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Row(
                  children: [
                    IconButton.filled(
                      tooltip: _isRecording ? 'Stop and send voice' : 'Speak',
                      onPressed: _isBusy ? null : _toggleRecording,
                      icon: Icon(_isRecording ? Icons.stop : Icons.mic),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _textController,
                        enabled: !_isBusy && !_isRecording,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _sendText(),
                        decoration: InputDecoration(
                          hintText: _isRecording
                              ? 'Listening… tap stop to send'
                              : 'Message Kofi',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      tooltip: 'Send message',
                      onPressed: _isBusy || _isRecording ? null : _sendText,
                      icon: const Icon(Icons.send),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
