import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../state/theme_controller.dart';
import '../voice_assistant.dart';

/// A persistent, collapsible AI navigation panel that slides in from the right.
/// Designed with visual icons and spoken feedback for non-literate users.
class AINavigationPanel extends StatefulWidget {
  const AINavigationPanel({
    super.key,
    required this.onNavigate,
    required this.onControlSetting,
    this.initialExpanded = false,
  });

  /// Called when the AI should navigate to a specific screen/tab
  final Future<void> Function(AppNavigationTarget target) onNavigate;

  /// Called when the AI should control a setting
  final Future<void> Function(AppSetting setting, dynamic value)
  onControlSetting;

  /// Whether the panel starts expanded
  final bool initialExpanded;

  @override
  State<AINavigationPanel> createState() => _AINavigationPanelState();
}

class _AINavigationPanelState extends State<AINavigationPanel>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animationController;
  late final Animation<double> _widthAnimation;
  late final Animation<double> _opacityAnimation;

  bool _isExpanded = false;
  bool _isAnimating = false;
  bool _autoSpeak = true;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<AIMessage> _messages = [];
  String _statusText = 'Ready';
  bool _isProcessing = false;

  static const List<QuickAction> _quickActions = [
    QuickAction(
      icon: Icons.dashboard_rounded,
      label: 'Home',
      target: AppNavigationTarget.home,
      tooltip: 'Go to Home dashboard',
    ),
    QuickAction(
      icon: Icons.storefront_rounded,
      label: 'Market',
      target: AppNavigationTarget.market,
      tooltip: 'Browse marketplace',
    ),
    QuickAction(
      icon: Icons.sell_rounded,
      label: 'Sell',
      target: AppNavigationTarget.sell,
      tooltip: 'Sell your produce',
    ),
    QuickAction(
      icon: Icons.local_shipping_rounded,
      label: 'Transport',
      target: AppNavigationTarget.transport,
      tooltip: 'Find transport',
    ),
    QuickAction(
      icon: Icons.map_rounded,
      label: 'Map',
      target: AppNavigationTarget.map,
      tooltip: 'Open map view',
    ),
    QuickAction(
      icon: Icons.receipt_long_rounded,
      label: 'Orders',
      target: AppNavigationTarget.orders,
      tooltip: 'View orders',
    ),
    QuickAction(
      icon: Icons.person_rounded,
      label: 'Profile',
      target: AppNavigationTarget.profile,
      tooltip: 'View your profile',
    ),
    QuickAction(
      icon: Icons.settings_rounded,
      label: 'Settings',
      target: AppNavigationTarget.settings,
      tooltip: 'Open settings',
    ),
  ];

  @override
  void initState() {
    super.initState();
    _isExpanded = widget.initialExpanded;
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _widthAnimation = Tween<double>(begin: 64.0, end: 340.0).animate(
      CurvedAnimation(parent: _animationController, curve: Curves.easeOutCubic),
    );
    _opacityAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _animationController,
        curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
      ),
    );
    if (_isExpanded) {
      _animationController.value = 1.0;
    }
    _addWelcomeMessage();
  }

  void _addWelcomeMessage() {
    _messages.add(
      AIMessage(
        id: 'welcome',
        text: 'Kofi AI Navigator — Tap a picture or speak to move around.',
        isUser: false,
        timestamp: DateTime.now(),
        type: AIMessageType.system,
      ),
    );
  }

  @override
  void dispose() {
    _animationController.dispose();
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _toggleExpanded() {
    if (_isAnimating) return;
    setState(() {
      _isAnimating = true;
      _isExpanded = !_isExpanded;
    });
    if (_isExpanded) {
      _animationController.forward().then((_) {
        if (mounted) setState(() => _isAnimating = false);
      });
      if (_autoSpeak) {
        final isTwi = VoiceAssistant.instance.selectedLanguage == 'tw';
        VoiceAssistant.instance.speak(
          isTwi
              ? 'Kofi abue. Mia mfonyin bi anaa kasa kyerɛ me baabi a wopɛ sɛ wokɔ.'
              : 'Kofi navigator opened. Tap an icon or tell me where you want to go.',
        );
      }
    } else {
      _animationController.reverse().then((_) {
        if (mounted) setState(() => _isAnimating = false);
      });
    }
  }

  AppNavigationTarget? _parseNavTarget(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    switch (raw.toLowerCase().trim()) {
      case 'home':
        return AppNavigationTarget.home;
      case 'profile':
        return AppNavigationTarget.profile;
      case 'market':
        return AppNavigationTarget.market;
      case 'sell':
        return AppNavigationTarget.sell;
      case 'map':
        return AppNavigationTarget.map;
      case 'activity':
        return AppNavigationTarget.activity;
      case 'settings':
        return AppNavigationTarget.settings;
      case 'transport':
        return AppNavigationTarget.transport;
      case 'orders':
        return AppNavigationTarget.orders;
      default:
        return null;
    }
  }

  Future<void> _applyBackendSetting(Map<String, dynamic>? action) async {
    if (action == null) return;
    final key = action['setting']?.toString();
    final value = action['value'];
    if (key == 'theme' && value is bool) {
      await widget.onControlSetting(AppSetting.theme, value);
    } else if (key == 'language' && value != null) {
      final lang = value.toString();
      await VoiceAssistant.instance.setLanguage(lang);
      await widget.onControlSetting(AppSetting.language, lang);
    }
  }

  Future<void> _sendMessage(String text, {bool alreadySpoken = false}) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusText = 'Processing…';
      _messages.add(
        AIMessage(
          id: 'user_${DateTime.now().millisecondsSinceEpoch}',
          text: cleaned,
          isUser: true,
          timestamp: DateTime.now(),
        ),
      );
    });
    _scrollToBottom();

    try {
      // 1. Check instant local navigation/setting commands first
      final commandResult = await _tryExecuteCommand(cleaned);
      if (commandResult != null) {
        if (!mounted) return;
        setState(() {
          _messages.add(
            AIMessage(
              id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
              text: commandResult,
              isUser: false,
              timestamp: DateTime.now(),
              type: AIMessageType.success,
            ),
          );
          _isProcessing = false;
          _statusText = 'Ready';
        });
        _scrollToBottom();
        if (_autoSpeak && !alreadySpoken) {
          unawaited(VoiceAssistant.instance.speak(commandResult));
        }
        return;
      }

      // 2. Ask backend AI with full navigation + database lookup support
      setState(() => _statusText = 'Kofi is thinking…');
      final reply = await VoiceAssistant.instance.askTextWithNavigation(
        cleaned,
        shouldSpeak: false,
      );

      await _applyBackendSetting(reply.settingAction);
      final target = _parseNavTarget(reply.navTarget);
      if (target != null) {
        await widget.onNavigate(target);
      }

      final responseText = reply.message.trim().isEmpty
          ? 'I could not process that. Try tapping an icon or speaking again.'
          : reply.message;

      if (!mounted) return;
      setState(() {
        _messages.add(
          AIMessage(
            id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
            text: responseText,
            isUser: false,
            timestamp: DateTime.now(),
            type: target != null ? AIMessageType.success : AIMessageType.ai,
          ),
        );
        _isProcessing = false;
        _statusText = 'Ready';
      });
      _scrollToBottom();

      if (_autoSpeak && !alreadySpoken) {
        unawaited(VoiceAssistant.instance.speak(responseText));
      }
    } catch (e) {
      if (!mounted) return;
      final errMsg = 'Error: ${e.toString()}';
      setState(() {
        _messages.add(
          AIMessage(
            id: 'ai_error_${DateTime.now().millisecondsSinceEpoch}',
            text: errMsg,
            isUser: false,
            timestamp: DateTime.now(),
            type: AIMessageType.error,
          ),
        );
        _isProcessing = false;
        _statusText = 'Error';
      });
      _scrollToBottom();
    }
  }

  Future<String?> _tryExecuteCommand(String input) async {
    final lower = input.toLowerCase().trim();
    final isTwi = VoiceAssistant.instance.selectedLanguage == 'tw';

    // Direct navigation commands (English + Twi)
    for (final action in _quickActions) {
      final keywords = _getNavigationKeywords(action.target);
      if (keywords.any(
        (k) => lower == k || lower == 'go to $k' || lower == 'open $k',
      )) {
        await widget.onNavigate(action.target);
        return isTwi ? 'Merebue ${action.label}.' : 'Opening ${action.label}.';
      }
    }

    // Settings control commands
    if (lower.contains('dark mode') || lower.contains('night mode')) {
      await widget.onControlSetting(AppSetting.theme, true);
      return isTwi ? 'Mayɛ screen no tuntum.' : 'Switched to dark mode.';
    }
    if (lower.contains('light mode') || lower.contains('day mode')) {
      await widget.onControlSetting(AppSetting.theme, false);
      return isTwi ? 'Mayɛ screen no hann.' : 'Switched to light mode.';
    }
    if (lower.contains('speak twi') ||
        lower.contains('switch to twi') ||
        lower.contains('ka twi')) {
      await VoiceAssistant.instance.setLanguage('tw');
      await widget.onControlSetting(AppSetting.language, 'tw');
      return 'Yoo, mɛka Twi ne wo.';
    }
    if (lower.contains('speak english') ||
        lower.contains('switch to english')) {
      await VoiceAssistant.instance.setLanguage('en-GH');
      await widget.onControlSetting(AppSetting.language, 'en-GH');
      return 'Language set to English.';
    }
    if (lower.contains('auto speak') || lower.contains('auto talk')) {
      final enable = !lower.contains('off') && !lower.contains('disable');
      setState(() => _autoSpeak = enable);
      await widget.onControlSetting(AppSetting.autoSpeak, enable);
      return 'Auto-speak ${enable ? 'enabled' : 'disabled'}.';
    }
    return null;
  }

  List _getNavigationKeywords(AppNavigationTarget target) {
    switch (target) {
      case AppNavigationTarget.home:
        return ['home', 'dashboard', 'main', 'fie'];
      case AppNavigationTarget.profile:
        return ['profile', 'account', 'my profile'];
      case AppNavigationTarget.market:
        return ['market', 'marketplace', 'gua'];
      case AppNavigationTarget.sell:
        return ['sell', 'sell produce', 'tɔn nnɔbae'];
      case AppNavigationTarget.map:
        return ['map', 'asase mfonyin'];
      case AppNavigationTarget.activity:
        return ['activity', 'insights'];
      case AppNavigationTarget.settings:
        return ['settings', 'preferences', 'nhyehyɛe'];
      case AppNavigationTarget.transport:
        return ['transport', 'delivery', 'rider', 'lɔre', 'okada'];
      case AppNavigationTarget.orders:
        return ['order', 'orders', 'my orders'];
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 100),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future _handleVoiceInput() async {
    final assistant = VoiceAssistant.instance;
    if (assistant.isRecording) {
      setState(() => _statusText = 'Thinking…');
      final reply = await assistant.stopListening(shouldSpeak: false);
      if (reply != null && reply.transcript.isNotEmpty) {
        setState(() {
          _messages.add(
            AIMessage(
              id: 'user${DateTime.now().millisecondsSinceEpoch}',
              text: reply.transcript,
              isUser: true,
              timestamp: DateTime.now(),
            ),
          );
        });
        _scrollToBottom();
        await _applyBackendSetting(
          reply.settingAction ?? reply.reply.settingAction,
        );
        final target = _parseNavTarget(
          reply.navTarget ?? reply.reply.navTarget,
        );
        if (target != null) {
          await widget.onNavigate(target);
        }
        final responseText = reply.reply.message.trim().isEmpty
            ? 'I heard you.'
            : reply.reply.message;
        if (mounted) {
          setState(() {
            _messages.add(
              AIMessage(
                id: 'ai${DateTime.now().millisecondsSinceEpoch}',
                text: responseText,
                isUser: false,
                timestamp: DateTime.now(),
                type: target != null ? AIMessageType.success : AIMessageType.ai,
              ),
            );
            _statusText = 'Ready';
          });
          _scrollToBottom();
        }
        if (_autoSpeak) {
          await assistant.speak(responseText);
        }
      } else if (mounted) {
        setState(() => _statusText = 'Ready');
      }
    } else {
      await assistant.stopPlayback();
      await assistant.startListening();
      setState(() => _statusText = 'Listening…');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    final panelWidth = _widthAnimation.value;
    return AnimatedBuilder(
      animation: _animationController,
      builder: (context, child) {
        return Positioned(
          right: 0,
          top: 84,
          bottom: 96,
          width: panelWidth,
          child: Material(
            elevation: 12,
            borderRadius: const BorderRadius.horizontal(
              left: Radius.circular(22),
            ),
            clipBehavior: Clip.antiAlias,
            color: isDark ? const Color(0xFF1A1A2E) : Colors.white,
            child: Column(
              children: [
                _buildHeader(isDark),
                Expanded(
                  child: Opacity(
                    opacity: _opacityAnimation.value,
                    child: _isExpanded
                        ? _buildExpandedContent(isDark)
                        : const SizedBox.shrink(),
                  ),
                ),
                if (_isExpanded)
                  FadeTransition(
                    opacity: _opacityAnimation,
                    child: _buildInputArea(isDark),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeader(bool isDark) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : const Color(0xFFF5F5F5),
        border: Border(
          bottom: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 64,
            child: Center(
              child: GestureDetector(
                onTap: _toggleExpanded,
                child: Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.auto_awesome_rounded,
                    color: Colors.white,
                    size: 20,
                  ),
                ),
              ),
            ),
          ),
          if (_isExpanded) ...[
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Kofi AI Navigator',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    _statusText,
                    style: TextStyle(
                      fontSize: 11,
                      color: _isProcessing
                          ? Colors.orangeAccent
                          : (isDark ? Colors.white54 : Colors.black54),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: _toggleExpanded,
              tooltip: 'Collapse panel',
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildExpandedContent(bool isDark) {
    return Column(
      children: [
        Container(
          height: 86,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: isDark ? Colors.white10 : Colors.black12,
              ),
            ),
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 4),
            itemCount: _quickActions.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final action = _quickActions[index];
              return _QuickActionButton(
                action: action,
                onTap: () async {
                  await widget.onNavigate(action.target);
                  final msg = 'Opening ${action.label}.';
                  _addMessage(msg, AIMessageType.success);
                  if (_autoSpeak) {
                    unawaited(VoiceAssistant.instance.speak(msg));
                  }
                },
              );
            },
          ),
        ),
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(12),
            itemCount: _messages.length,
            itemBuilder: (context, index) {
              return _AIMessageBubble(
                message: _messages[index],
                isDark: isDark,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInputArea(bool isDark) {
    final isRecording = VoiceAssistant.instance.isRecording;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : const Color(0xFFF5F5F5),
        border: Border(
          top: BorderSide(color: isDark ? Colors.white10 : Colors.black12),
        ),
      ),
      child: Row(
        children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isRecording
                  ? const LinearGradient(colors: [Colors.red, Colors.redAccent])
                  : const LinearGradient(
                      colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)],
                    ),
            ),
            child: IconButton(
              onPressed: _handleVoiceInput,
              icon: Icon(
                isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                color: Colors.white,
                size: 22,
              ),
              tooltip: isRecording ? 'Stop listening' : 'Speak command',
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _textController,
              enabled: !_isProcessing,
              onSubmitted: (value) {
                _textController.clear();
                _sendMessage(value);
              },
              decoration: InputDecoration(
                hintText: 'Say or type "Market", "Sell"...',
                hintStyle: TextStyle(
                  color: isDark ? Colors.white38 : Colors.black38,
                  fontSize: 12,
                ),
                filled: true,
                fillColor: isDark ? const Color(0xFF0F1A2E) : Colors.white,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
              style: TextStyle(
                color: isDark ? Colors.white : Colors.black,
                fontSize: 13,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)],
              ),
              shape: BoxShape.circle,
            ),
            child: IconButton(
              onPressed: _isProcessing
                  ? null
                  : () {
                      final text = _textController.text;
                      _textController.clear();
                      _sendMessage(text);
                    },
              icon: const Icon(
                Icons.send_rounded,
                color: Colors.white,
                size: 18,
              ),
              tooltip: 'Send',
            ),
          ),
        ],
      ),
    );
  }

  void _addMessage(String text, AIMessageType type) {
    setState(() {
      _messages.add(
        AIMessage(
          id: 'msg${DateTime.now().millisecondsSinceEpoch}',
          text: text,
          isUser: false,
          timestamp: DateTime.now(),
          type: type,
        ),
      );
    });
    _scrollToBottom();
  }
}

class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({required this.action, required this.onTap});
  final QuickAction action;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final isDark = context.watch().isDark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 68,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1F2A44) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: isDark ? Colors.white10 : Colors.black12),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(action.icon, color: const Color(0xFF7655FF), size: 22),
              const SizedBox(height: 4),
              Text(
                action.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : Colors.black87,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AIMessageBubble extends StatelessWidget {
  const _AIMessageBubble({required this.message, required this.isDark});
  final AIMessage message;
  final bool isDark;
  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final isError = message.type == AIMessageType.error;
    final isSuccess = message.type == AIMessageType.success;
    Color bubbleColor;
    Color textColor;
    if (isUser) {
      bubbleColor = const Color(0xFF7655FF);
      textColor = Colors.white;
    } else if (isError) {
      bubbleColor = Colors.red.withValues(alpha: 0.15);
      textColor = Colors.redAccent;
    } else if (isSuccess) {
      bubbleColor = Colors.green.withValues(alpha: 0.15);
      textColor = isDark ? Colors.greenAccent : Colors.green.shade900;
    } else {
      bubbleColor = isDark ? const Color(0xFF1F2A44) : const Color(0xFFF0F0F0);
      textColor = isDark ? Colors.white : Colors.black87;
    }
    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: const BoxConstraints(maxWidth: 250),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Text(
          message.text,
          style: TextStyle(color: textColor, fontSize: 13, height: 1.3),
        ),
      ),
    );
  }
}

class AIMessage {
  const AIMessage({
    required this.id,
    required this.text,
    required this.isUser,
    required this.timestamp,
    this.type = AIMessageType.ai,
  });
  final String id;
  final String text;
  final bool isUser;
  final DateTime timestamp;
  final AIMessageType type;
}

enum AIMessageType { ai, user, system, error, success }

class QuickAction {
  const QuickAction({
    required this.icon,
    required this.label,
    required this.target,
    this.tooltip,
  });
  final IconData icon;
  final String label;
  final AppNavigationTarget target;
  final String? tooltip;
}

enum AppNavigationTarget {
  home,
  profile,
  market,
  sell,
  map,
  activity,
  settings,
  transport,
  orders,
}

enum AppSetting { theme, language, voiceEnabled, notifications, autoSpeak }
