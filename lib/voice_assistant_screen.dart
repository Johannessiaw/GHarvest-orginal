/// VoiceAssistantScreen — full-screen Kofi chat UI.
///
/// Preserves all existing functionality:
///   • Bubble conversation list
///   • Text input + send
///   • Manual mic recording (push-to-talk)
///   • Language picker
///   • Mute / unmute
///   • Per-message manual replay button
///
/// Adds continuous-mode conversation:
///   • Single toggle activates the full listen→think→speak→listen loop
///   • Waveform widget reacts to real microphone amplitude
///   • State labels follow every phase of the conversation
///   • Mic button acts as barge-in trigger when Kofi is speaking
///   • Stale responses are discarded via VoiceLoopController generation IDs
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'app_colors.dart';
import 'language_catalog.dart';
import 'services/ai_bridge_service.dart';
import 'voice_assistant.dart';
import 'voice_loop_controller.dart';
import 'widgets/voice_waveform.dart';

class VoiceAssistantScreen extends StatefulWidget {
  const VoiceAssistantScreen({super.key});

  @override
  State<VoiceAssistantScreen> createState() => _VoiceAssistantScreenState();
}

class _VoiceAssistantScreenState extends State<VoiceAssistantScreen> {
  final TextEditingController _promptController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<_ChatEntry> _conversation = [
    const _ChatEntry(
      isUser: false,
      text:
          'Akwaaba! Me yɛ Kofi. Mɛboa wo wɔ nnɔbaeɛ, gua boɔ, adetɔfo, '
          'transport ne orders ho. Ka me asɛm.',
    ),
  ];

  bool _busy = false; // used for text-send path only
  String _language = 'en-GH';

  // Manual-mode recording timeout (unchanged from original behaviour).
  Timer? _manualRecordingTimeout;

  VoiceAssistant get _assistant => VoiceAssistant.instance;

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _loadVoicePreferences();
  }

  @override
  void dispose() {
    _manualRecordingTimeout?.cancel();
    _promptController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Preferences ───────────────────────────────────────────────────────────

  Future<void> _loadVoicePreferences() async {
    await _assistant.loadPreferences();
    if (!mounted) return;
    final preferred = {'en-GH', 'tw'}.contains(_assistant.selectedLanguage)
        ? _assistant.selectedLanguage
        : 'en-GH';
    setState(() => _language = preferred);
    await _assistant.setLanguage(preferred);
  }

  // ── Text chat (unchanged from original) ───────────────────────────────────

  Future<void> _ask({String? forcedText}) async {
    final prompt = (forcedText ?? _promptController.text).trim();
    if (prompt.isEmpty || _busy) return;
    _promptController.clear();
    setState(() {
      _busy = true;
      _conversation.add(_ChatEntry(isUser: true, text: prompt));
    });
    _scrollToBottom();

    final shouldSpeak = _assistant.voicePrefs.shouldAutoSpeak;
    final answer = await _assistant.askText(prompt, shouldSpeak: shouldSpeak);

    if (!mounted) return;
    setState(() {
      _conversation.add(
        _ChatEntry(
          isUser: false,
          text: answer.isEmpty
              ? 'I could not get a response. Please try again.'
              : answer,
        ),
      );
      _busy = false;
    });
    _scrollToBottom();
  }

  // ── Manual recording (push-to-talk — unchanged from original) ─────────────

  Future<void> _toggleManualRecording() async {
    final loop = context.read<VoiceLoopController>();

    // If continuous mode is running, delegate to the loop controller instead.
    if (loop.isContinuousModeActive) {
      if (loop.state == VoiceLoopState.speaking) {
        await loop.interrupt();
      }
      return;
    }

    if (_busy) return;

    if (_assistant.isRecording) {
      // Stop and submit.
      _manualRecordingTimeout?.cancel();
      setState(() => _busy = true);

      VoiceReply? reply;
      String? errorMessage;
      try {
        final shouldSpeak = _assistant.voicePrefs.shouldAutoSpeak;
        reply = await _assistant.stopListening(shouldSpeak: shouldSpeak);
      } catch (e) {
        errorMessage = e.toString();
      }

      if (!mounted) return;
      setState(() {
        if (errorMessage != null) {
          _conversation.add(_ChatEntry(isUser: false, text: errorMessage));
        } else if (reply != null) {
          if (reply.transcript.trim().isNotEmpty) {
            _conversation.add(_ChatEntry(isUser: true, text: reply.transcript));
          }
          _conversation.add(
            _ChatEntry(isUser: false, text: reply.reply.message),
          );
        } else {
          _conversation.add(
            const _ChatEntry(
              isUser: false,
              text: 'I could not understand that recording. Please try again.',
            ),
          );
        }
        _busy = false;
      });
      _scrollToBottom();
      return;
    }

    // Start recording.
    try {
      await _assistant.startListening();
      _manualRecordingTimeout?.cancel();
      _manualRecordingTimeout = Timer(const Duration(seconds: 30), () {
        if (mounted && _assistant.isRecording) _toggleManualRecording();
      });
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _cancelManualRecording() async {
    _manualRecordingTimeout?.cancel();
    await _assistant.cancelRecording();
    if (mounted) setState(() {});
  }

  // ── Continuous mode ───────────────────────────────────────────────────────

  Future<void> _toggleContinuousMode() async {
    final loop = context.read<VoiceLoopController>();
    if (loop.isContinuousModeActive) {
      await loop.stopContinuousMode();
      // Persist preference.
      await _assistant.savePreferences(
        _assistant.voicePrefs.copyWith(continuousMode: false),
      );
    } else {
      // Enable continuous mode — implies autoSpeak so the loop can work.
      await _assistant.savePreferences(
        _assistant.voicePrefs.copyWith(continuousMode: true, autoSpeak: true),
      );
      await loop.startContinuousMode();
    }
  }

  // ── Language picker (unchanged from original) ─────────────────────────────

  Future<void> _changeLanguage() async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Kofi language',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('Choose Twi or English for Kofi voice.'),
            ),
            ...gHarvestLanguages
                .where(
                  (language) =>
                      language.code == 'en-GH' || language.code == 'tw',
                )
                .map(
                  (language) => ListTile(
                    title: Text(language.name),
                    subtitle: Text(
                      language.voiceReady
                          ? '${language.nativeName} • Ghanaian voice ready'
                          : '${language.nativeName} • voice pack pending',
                    ),
                    trailing: _language == language.code
                        ? const Icon(Icons.check)
                        : null,
                    onTap: () => Navigator.pop(context, language.code),
                  ),
                ),
          ],
        ),
      ),
    );
    if (selected == null) return;
    setState(() => _language = selected);
    await _assistant.setLanguage(selected);
    await _assistant.savePreferences(
      _assistant.voicePrefs.copyWith(defaultLanguage: selected),
    );
  }

  // ── Conversation listener (picks up loop controller turns) ────────────────

  /// Called by the Consumer whenever the loop controller changes state.
  /// Appends transcripts and responses to the chat list.
  void _onLoopStateChanged(VoiceLoopController loop, VoiceLoopState prev) {
    // When the controller moves from processingSTT → thinking, the transcript
    // is available.
    if (prev == VoiceLoopState.processingSTT &&
        loop.state == VoiceLoopState.thinking) {
      final transcript = loop.lastTranscript;
      if (transcript != null && transcript.trim().isNotEmpty) {
        setState(() {
          _conversation.add(_ChatEntry(isUser: true, text: transcript.trim()));
        });
        _scrollToBottom();
      }
    }

    // When the controller moves to speaking, the response is available.
    if (loop.state == VoiceLoopState.speaking) {
      final response = loop.lastResponse;
      if (response != null && response.trim().isNotEmpty) {
        // Avoid duplicate if already appended.
        final lastKofi = _conversation.lastWhere(
          (e) => !e.isUser,
          orElse: () => const _ChatEntry(isUser: false, text: ''),
        );
        if (lastKofi.text != response.trim()) {
          setState(() {
            _conversation.add(_ChatEntry(isUser: false, text: response.trim()));
          });
          _scrollToBottom();
        }
      }
    }
  }

  // ── Scroll helper ─────────────────────────────────────────────────────────

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return Consumer<VoiceLoopController>(
      builder: (context, loop, _) {
        return _VoiceAssistantView(
          conversation: _conversation,
          scrollController: _scrollController,
          promptController: _promptController,
          busy: _busy,
          language: _language,
          loop: loop,
          assistant: _assistant,
          onAsk: _ask,
          onToggleManualRecording: _toggleManualRecording,
          onCancelManualRecording: _cancelManualRecording,
          onToggleContinuousMode: _toggleContinuousMode,
          onChangeLanguage: _changeLanguage,
          onLoopStateChanged: _onLoopStateChanged,
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  Stateless view — keeps build logic separated from state logic
// ═══════════════════════════════════════════════════════════════════

class _VoiceAssistantView extends StatefulWidget {
  const _VoiceAssistantView({
    required this.conversation,
    required this.scrollController,
    required this.promptController,
    required this.busy,
    required this.language,
    required this.loop,
    required this.assistant,
    required this.onAsk,
    required this.onToggleManualRecording,
    required this.onCancelManualRecording,
    required this.onToggleContinuousMode,
    required this.onChangeLanguage,
    required this.onLoopStateChanged,
  });

  final List<_ChatEntry> conversation;
  final ScrollController scrollController;
  final TextEditingController promptController;
  final bool busy;
  final String language;
  final VoiceLoopController loop;
  final VoiceAssistant assistant;
  final VoidCallback onAsk;
  final VoidCallback onToggleManualRecording;
  final VoidCallback onCancelManualRecording;
  final VoidCallback onToggleContinuousMode;
  final VoidCallback onChangeLanguage;
  final void Function(VoiceLoopController, VoiceLoopState) onLoopStateChanged;

  @override
  State<_VoiceAssistantView> createState() => _VoiceAssistantViewState();
}

class _VoiceAssistantViewState extends State<_VoiceAssistantView> {
  VoiceLoopState _prevLoopState = VoiceLoopState.idle;

  Future<void> _playResponse(String text) async {
    try {
      await VoiceAssistant.instance.speak(text);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Kofi could not play this response: $error')),
      );
    }
  }

  @override
  void didUpdateWidget(_VoiceAssistantView old) {
    super.didUpdateWidget(old);
    if (widget.loop.state != _prevLoopState) {
      widget.onLoopStateChanged(widget.loop, _prevLoopState);
      _prevLoopState = widget.loop.state;
    }
  }

  @override
  Widget build(BuildContext context) {
    final loop = widget.loop;
    final assistant = widget.assistant;
    final isRecordingManually =
        assistant.isRecording && !loop.isContinuousModeActive;
    final isContinuous = loop.isContinuousModeActive;
    final loopState = loop.state;

    // Mic button behaviour depends on mode.
    final micActive =
        isRecordingManually ||
        loopState == VoiceLoopState.listening ||
        loopState == VoiceLoopState.userSpeaking ||
        loopState == VoiceLoopState.calibrating;

    final kofiSpeaking = loopState == VoiceLoopState.speaking;

    // Show waveform panel whenever the loop is active or manually recording.
    final showWaveform =
        isContinuous || isRecordingManually || loopState != VoiceLoopState.idle;

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Kofi'),
            Text(
              'GHarvest AI',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w400),
            ),
          ],
        ),
        backgroundColor: AppColors.primary,
        actions: [
          // Continuous mode toggle.
          Tooltip(
            message: isContinuous
                ? 'Stop continuous conversation'
                : 'Start continuous conversation',
            child: IconButton(
              onPressed: widget.onToggleContinuousMode,
              icon: Icon(
                isContinuous
                    ? Icons.record_voice_over
                    : Icons.voice_over_off_outlined,
              ),
              color: isContinuous ? AppColors.accent : Colors.white,
            ),
          ),
          IconButton(
            onPressed: widget.onChangeLanguage,
            icon: const Icon(Icons.language),
            tooltip: 'Language',
          ),
          IconButton(
            onPressed: assistant.toggleMute,
            icon: Icon(
              assistant.muted
                  ? Icons.volume_off_outlined
                  : Icons.volume_up_outlined,
            ),
            tooltip: assistant.muted ? 'Unmute' : 'Mute',
          ),
        ],
      ),
      body: Column(
        children: [
          // ── Waveform / status panel ─────────────────────────────────
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeInOut,
            child: showWaveform
                ? _buildVoicePanel(context, loop, loopState, kofiSpeaking)
                : const SizedBox.shrink(),
          ),

          // ── Chat bubble list ────────────────────────────────────────
          Expanded(
            child: ListView.builder(
              controller: widget.scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: widget.conversation.length,
              itemBuilder: (context, index) {
                final item = widget.conversation[index];
                return _buildBubble(context, item, assistant);
              },
            ),
          ),

          // ── Thinking / processing indicator ────────────────────────
          if (widget.busy ||
              loopState == VoiceLoopState.processingSTT ||
              loopState == VoiceLoopState.thinking)
            const Padding(
              padding: EdgeInsets.only(bottom: 4),
              child: _ThinkingIndicator(),
            ),

          // ── Input bar ───────────────────────────────────────────────
          _buildInputBar(
            context,
            isRecordingManually: isRecordingManually,
            micActive: micActive,
            kofiSpeaking: kofiSpeaking,
            isContinuous: isContinuous,
            loop: loop,
          ),
        ],
      ),
    );
  }

  // ── Voice panel ───────────────────────────────────────────────────────────

  Widget _buildVoicePanel(
    BuildContext context,
    VoiceLoopController loop,
    VoiceLoopState loopState,
    bool kofiSpeaking,
  ) {
    final isContinuous = loop.isContinuousModeActive;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        border: Border(
          bottom: BorderSide(color: Theme.of(context).dividerColor, width: 0.5),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          VoiceWaveform(
            amplitudeDb: loop.currentAmplitudeDb,
            state: loopState,
            height: 72,
            showLabel: true,
          ),
          if (isContinuous && kofiSpeaking) ...[
            const SizedBox(height: 6),
            TextButton.icon(
              onPressed: () => loop.interrupt(),
              icon: const Icon(Icons.front_hand_outlined, size: 16),
              label: const Text('Interrupt Kofi'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.accent,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(fontSize: 12),
              ),
            ),
          ],
          if (loop.state == VoiceLoopState.error && loop.lastError != null) ...[
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  size: 14,
                  color: Colors.redAccent,
                ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    loop.lastError!,
                    style: const TextStyle(
                      fontSize: 11,
                      color: Colors.redAccent,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: loop.retryAfterError,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(fontSize: 11),
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── Chat bubble ───────────────────────────────────────────────────────────

  Widget _buildBubble(
    BuildContext context,
    _ChatEntry item,
    VoiceAssistant assistant,
  ) {
    return Align(
      alignment: item.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.80,
        ),
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: item.isUser
              ? AppColors.primary
              : Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(17),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                item.text,
                style: TextStyle(
                  color: item.isUser ? Colors.white : null,
                  height: 1.35,
                ),
              ),
            ),
            if (!item.isUser && assistant.voicePrefs.manualReplayEnabled)
              Padding(
                padding: const EdgeInsets.only(left: 6),
                child: IconButton(
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _playResponse(item.text),
                  icon: const Icon(Icons.volume_up_rounded, size: 18),
                  tooltip: 'Play response audio',
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Input bar ─────────────────────────────────────────────────────────────

  Widget _buildInputBar(
    BuildContext context, {
    required bool isRecordingManually,
    required bool micActive,
    required bool kofiSpeaking,
    required bool isContinuous,
    required VoiceLoopController loop,
  }) {
    final inputDisabled =
        widget.busy ||
        loop.state == VoiceLoopState.processingSTT ||
        loop.state == VoiceLoopState.thinking;

    // Mic button:
    //  • In continuous mode while speaking → barge-in (interrupt) button
    //  • In continuous mode otherwise → no-op (loop manages mic)
    //  • In manual mode → push-to-talk toggle
    IconData micIcon;
    Color? micColor;
    String micTooltip;
    VoidCallback? micAction;

    if (isContinuous && kofiSpeaking) {
      micIcon = Icons.front_hand_outlined;
      micColor = AppColors.accent;
      micTooltip = 'Interrupt Kofi';
      micAction = () => loop.interrupt();
    } else if (isContinuous) {
      // Mic is managed by the loop; show status icon but disable manual tap
      // unless it's an error state where user might want to restart.
      if (loop.state == VoiceLoopState.error) {
        micIcon = Icons.refresh_rounded;
        micColor = Colors.redAccent;
        micTooltip = 'Retry';
        micAction = loop.retryAfterError;
      } else {
        micIcon = micActive ? Icons.graphic_eq_rounded : Icons.mic_none_rounded;
        micColor = micActive ? AppColors.primary : null;
        micTooltip = 'Continuous mode active';
        micAction = null; // disabled in continuous mode
      }
    } else {
      // Manual mode.
      micIcon = isRecordingManually ? Icons.stop_rounded : Icons.mic_rounded;
      micColor = isRecordingManually ? Colors.red : null;
      micTooltip = isRecordingManually ? 'Stop recording' : 'Speak';
      micAction = inputDisabled ? null : widget.onToggleManualRecording;
    }

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            // Text input.
            Expanded(
              child: TextField(
                controller: widget.promptController,
                enabled: !inputDisabled && !isContinuous,
                minLines: 1,
                maxLines: 4,
                onSubmitted: (_) => widget.onAsk(),
                decoration: InputDecoration(
                  hintText: isContinuous
                      ? 'Continuous mode active…'
                      : 'Ask Kofi…',
                ),
              ),
            ),
            const SizedBox(width: 8),

            // Cancel button (manual recording only).
            if (isRecordingManually)
              IconButton(
                onPressed: widget.onCancelManualRecording,
                icon: const Icon(Icons.close_rounded),
                tooltip: 'Cancel recording',
              ),

            // Mic / barge-in button.
            IconButton.filled(
              onPressed: micAction,
              icon: Icon(micIcon),
              tooltip: micTooltip,
              style: IconButton.styleFrom(
                backgroundColor:
                    micColor ?? Theme.of(context).colorScheme.primary,
                foregroundColor: Colors.white,
              ),
            ),

            const SizedBox(width: 4),

            // Send button (disabled in continuous mode).
            if (!isContinuous)
              IconButton.filledTonal(
                onPressed: inputDisabled ? null : widget.onAsk,
                icon: const Icon(Icons.send_rounded),
                tooltip: 'Send',
              ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  Thinking indicator
// ═══════════════════════════════════════════════════════════════════

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..repeat(reverse: true);
    _fade = CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fade,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.more_horiz_rounded,
              size: 18,
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.7),
            ),
            const SizedBox(width: 6),
            Text(
              'Kofi is working…',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
//  Data model
// ═══════════════════════════════════════════════════════════════════

class _ChatEntry {
  const _ChatEntry({required this.isUser, required this.text});
  final bool isUser;
  final String text;
}
