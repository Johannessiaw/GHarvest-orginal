import 'dart:async';

import 'package:flutter/material.dart';

import 'voice_assistant.dart';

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
  bool _isSpeaking = false;

  @override
  void initState() {
    super.initState();
    unawaited(_assistant.setLanguage('tw'));
  }

  Future<void> _toggleRecording() async {
    if (_isProcessing || _isSpeaking) return;
    if (!_assistant.isRecording) {
      setState(() {
        _transcript = '';
        _response = '';
      });
      try {
        await _assistant.startListening();
        if (mounted) setState(() {});
      } catch (error) {
        if (mounted) _showError(error);
      }
      return;
    }

    setState(() => _isProcessing = true);
    try {
      final result = await _assistant.stopListening();
      if (!mounted || result == null) return;
      setState(() {
        _transcript = result.transcript;
        _response = result.reply.message;
        _isProcessing = false;
        _isSpeaking = true;
      });
      await _assistant.speakReply(result);
    } catch (error) {
      if (mounted) _showError(error);
    } finally {
      if (mounted) {
        setState(() {
          _isProcessing = false;
          _isSpeaking = false;
        });
      }
    }
  }

  void _showError(Object error) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(error.toString())));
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
              child: SingleChildScrollView(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (_transcript.isNotEmpty) ...[
                      Text(
                        'You said',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 8),
                      SelectableText(
                        _transcript,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 24),
                    ],
                    Text(
                      _response.isEmpty
                          ? 'Twi voice assistant'
                          : 'Kofi replied',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _response.isEmpty
                          ? 'Ask Kofi about crops, prices, or transport.'
                          : _response,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ],
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _isProcessing || _isSpeaking ? null : _toggleRecording,
              icon: Icon(
                _isProcessing || _isSpeaking
                    ? Icons.hourglass_top
                    : _assistant.isRecording
                    ? Icons.stop
                    : Icons.mic,
              ),
              label: Text(
                _isProcessing
                    ? 'Transcribing…'
                    : _isSpeaking
                    ? 'Kofi is speaking…'
                    : _assistant.isRecording
                    ? 'Stop and send'
                    : 'Start talking in Twi',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
