import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../voice_assistant.dart';
import '../state/theme_controller.dart';

/// A persistent, collapsible AI navigation panel that slides in from the right.
/// Like WhatsApp Web's sidebar - always accessible, not fullscreen.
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
  final Future<void> Function(AppSetting setting, dynamic value) onControlSetting;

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
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<AIMessage> _messages = [];
  String _statusText = 'Ready';
  bool _isProcessing = false;

  // Quick action targets for instant navigation
  static const List<QuickAction> _quickActions = [
    QuickAction(
      icon: Icons.dashboard_rounded,
      label: 'Home',
      target: AppNavigationTarget.home,
      tooltip: 'Go to Home dashboard',
    ),
    QuickAction(
      icon: Icons.person_rounded,
      label: 'Profile',
      target: AppNavigationTarget.profile,
      tooltip: 'View your profile',
    ),
    QuickAction(
      icon: Icons.storefront_rounded,
      label: 'Market',
      target: AppNavigationTarget.market,
      tooltip: 'Browse marketplace',
    ),
    QuickAction(
      icon: Icons.map_rounded,
      label: 'Map',
      target: AppNavigationTarget.map,
      tooltip: 'Open map view',
    ),
    QuickAction(
      icon: Icons.insights_rounded,
      label: 'Activity',
      target: AppNavigationTarget.activity,
      tooltip: 'View activity & settings',
    ),
    QuickAction(
      icon: Icons.settings_rounded,
      label: 'Settings',
      target: AppNavigationTarget.settings,
      tooltip: 'Open settings',
    ),
    QuickAction(
      icon: Icons.local_shipping_rounded,
      label: 'Transport',
      target: AppNavigationTarget.transport,
      tooltip: 'Find transport',
    ),
    QuickAction(
      icon: Icons.receipt_long_rounded,
      label: 'Orders',
      target: AppNavigationTarget.orders,
      tooltip: 'View orders',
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

    _widthAnimation = Tween<double>(
      begin: 72.0, // Collapsed width (just icons)
      end: 380.0, // Expanded width
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: Curves.easeOutCubic,
    ));

    _opacityAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(CurvedAnimation(
      parent: _animationController,
      curve: const Interval(0.3, 1.0, curve: Curves.easeOut),
    ));

    if (_isExpanded) {
      _animationController.value = 1.0;
    }

    _addWelcomeMessage();
  }

  void _addWelcomeMessage() {
    _messages.add(AIMessage(
      id: 'welcome',
      text: 'Kofi AI Navigation — Tap a quick action or ask me anything.',
      isUser: false,
      timestamp: DateTime.now(),
      type: AIMessageType.system,
    ));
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
    } else {
      _animationController.reverse().then((_) {
        if (mounted) setState(() => _isAnimating = false);
      });
    }
  }

  Future<void> _sendMessage(String text) async {
    final cleaned = text.trim();
    if (cleaned.isEmpty || _isProcessing) return;

    setState(() {
      _isProcessing = true;
      _statusText = 'Processing…';
      _messages.add(AIMessage(
        id: 'user_${DateTime.now().millisecondsSinceEpoch}',
        text: cleaned,
        isUser: true,
        timestamp: DateTime.now(),
      ));
    });

    _scrollToBottom();

    try {
      // First, try to parse as a navigation/control command for instant execution
      final commandResult = await _tryExecuteCommand(cleaned);

      if (commandResult != null) {
        // Command executed successfully
        setState(() {
          _messages.add(AIMessage(
            id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
            text: commandResult,
            isUser: false,
            timestamp: DateTime.now(),
            type: AIMessageType.success,
          ));
          _isProcessing = false;
          _statusText = 'Ready';
        });
        _scrollToBottom();
        return;
      }

      // Fall back to AI for complex queries
      setState(() => _statusText = 'Kofi is thinking…');
      final assistant = VoiceAssistant.instance;
      final response = await assistant.askText(
        cleaned,
        shouldSpeak: false,
      );

      if (!mounted) return;
      setState(() {
        _messages.add(AIMessage(
          id: 'ai_${DateTime.now().millisecondsSinceEpoch}',
          text: response.isEmpty ? 'I couldn\'t process that. Try a quick action or rephrase.' : response,
          isUser: false,
          timestamp: DateTime.now(),
          type: AIMessageType.ai,
        ));
        _isProcessing = false;
        _statusText = 'Ready';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _messages.add(AIMessage(
          id: 'ai_error_${DateTime.now().millisecondsSinceEpoch}',
          text: 'Error: ${e.toString()}',
          isUser: false,
          timestamp: DateTime.now(),
          type: AIMessageType.error,
        ));
        _isProcessing = false;
        _statusText = 'Error';
      });
    }
    _scrollToBottom();
  }

  /// Try to execute a command instantly for navigation/settings control.
  /// Returns the response message if handled, null if should fall back to AI.
  Future<String?> _tryExecuteCommand(String input) async {
    final lower = input.toLowerCase().trim();

    // Navigation commands - instant execution
    for (final action in _quickActions) {
      final keywords = _getNavigationKeywords(action.target);
      if (keywords.any((k) => lower.contains(k))) {
        await widget.onNavigate(action.target);
        return 'Navigated to ${action.label}.';
      }
    }

    // Settings control commands
    if (lower.contains('theme') || lower.contains('dark mode') || lower.contains('light mode')) {
      final isDark = lower.contains('dark') || lower.contains('night');
      await widget.onControlSetting(AppSetting.theme, isDark);
      return 'Switched to ${isDark ? 'dark' : 'light'} mode.';
    }

    if (lower.contains('language') || lower.contains('twi') || lower.contains('english')) {
      String? lang;
      if (lower.contains('twi')) {
        lang = 'tw';
      } else if (lower.contains('english') || lower.contains('ghana')) {
        lang = 'en-GH';
      }
      if (lang != null) {
        await VoiceAssistant.instance.setLanguage(lang);
        await widget.onControlSetting(AppSetting.language, lang);
        return 'Language set to ${lang == 'tw' ? 'Twi' : 'English (Ghana)'}.';
      }
    }

    if (lower.contains('voice') && (lower.contains('on') || lower.contains('off') || lower.contains('enable') || lower.contains('disable'))) {
      final enable = lower.contains('on') || lower.contains('enable');
      await widget.onControlSetting(AppSetting.voiceEnabled, enable);
      return 'Voice ${enable ? 'enabled' : 'disabled'}.';
    }

    if (lower.contains('notification') && (lower.contains('on') || lower.contains('off') || lower.contains('enable') || lower.contains('disable'))) {
      final enable = lower.contains('on') || lower.contains('enable');
      await widget.onControlSetting(AppSetting.notifications, enable);
      return 'Notifications ${enable ? 'enabled' : 'disabled'}.';
    }

    if (lower.contains('auto speak') || lower.contains('auto talk') || lower.contains('speak replies')) {
      final enable = lower.contains('on') || lower.contains('enable') || lower.contains('yes');
      await widget.onControlSetting(AppSetting.autoSpeak, enable);
      return 'Auto-speak ${enable ? 'enabled' : 'disabled'}.';
    }

    // Quick info queries - instant local responses
    if (lower.contains('what can you do') || lower.contains('help') || lower.contains('commands')) {
      return _getHelpText();
    }

    if (lower.contains('where am i') || lower.contains('current location')) {
      return 'I can\'t access GPS directly, but you can check the Map tab for your location.';
    }

    return null; // Not a recognized command, fall back to AI
  }

  List<String> _getNavigationKeywords(AppNavigationTarget target) {
    switch (target) {
      case AppNavigationTarget.home:
        return ['home', 'dashboard', 'main'];
      case AppNavigationTarget.profile:
        return ['profile', 'account', 'my profile'];
      case AppNavigationTarget.market:
        return ['market', 'marketplace', 'buy', 'sell', 'prices'];
      case AppNavigationTarget.map:
        return ['map', 'location', 'nearby', 'find'];
      case AppNavigationTarget.activity:
        return ['activity', 'settings', 'insights'];
      case AppNavigationTarget.settings:
        return ['settings', 'preferences', 'config'];
      case AppNavigationTarget.transport:
        return ['transport', 'delivery', 'shipping', 'logistics', 'rider'];
      case AppNavigationTarget.orders:
        return ['order', 'orders', 'purchase', 'my orders'];
    }
  }

  String _getHelpText() {
    return '''Quick Commands (instant):
• "Go to Home/Market/Map/Profile/Activity/Transport/Orders/Settings"
• "Switch to dark mode" / "Enable light mode"
• "Set language to Twi" / "Set language to English"
• "Turn voice on/off"
• "Enable/disable notifications"
• "Turn auto-speak on/off"

Ask me anything else for AI-powered help with farming, prices, weather, transport, orders, or plant problems!''';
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

  Future<void> _handleVoiceInput() async {
    final assistant = VoiceAssistant.instance;
    if (assistant.isRecording) {
      final reply = await assistant.stopListening(shouldSpeak: false);
      if (reply != null && reply.transcript.isNotEmpty) {
        _textController.text = reply.transcript;
        await _sendMessage(reply.transcript);
      }
    } else {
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
          top: 0,
          bottom: 0,
          width: panelWidth,
          child: Material(
            elevation: 16,
            color: isDark ? const Color(0xFF1A1A2E) : Colors.white,
            child: Column(
              children: [
                // Header - always visible
                _buildHeader(isDark),

                // Expanded content
                Expanded(
                  child: Opacity(
                    opacity: _opacityAnimation.value,
                    child: _isExpanded ? _buildExpandedContent(isDark) : const SizedBox.shrink(),
                  ),
                ),

                // Input area - only when expanded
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
      height: 72,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : const Color(0xFFF5F5F5),
        border: Border(
          bottom: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 1,
          ),
          left: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
            width: 1,
          ),
        ),
      ),
      child: Row(
        children: [
          // Collapsed: just the avatar + expand button
          SizedBox(
            width: 72,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Kofi Avatar
                GestureDetector(
                  onTap: _toggleExpanded,
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)],
                      ),
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF7655FF).withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.auto_awesome_rounded,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Expanded: title + status + close button
          if (_isExpanded) ...[
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Kofi AI Navigator',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: Colors.white,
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
        // Quick Actions Bar
        Container(
          height: 90,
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
                  _addMessage('Navigated to ${action.label}.', AIMessageType.success);
                },
              );
            },
          ),
        ),

        // Chat Messages
        Expanded(
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.all(12),
            itemCount: _messages.length,
            itemBuilder: (context, index) {
              final msg = _messages[index];
              return _AIMessageBubble(message: msg, isDark: isDark);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildInputArea(bool isDark) {
    final assistant = VoiceAssistant.instance;
    final isRecording = assistant.isRecording;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF16213E) : const Color(0xFFF5F5F5),
        border: Border(
          top: BorderSide(
            color: isDark ? Colors.white10 : Colors.black12,
          ),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            // Voice button
            Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isRecording
                    ? const LinearGradient(colors: [Colors.red, Colors.redAccent])
                    : const LinearGradient(colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)]),
              ),
              child: IconButton(
                onPressed: _handleVoiceInput,
                icon: Icon(
                  isRecording ? Icons.stop_rounded : Icons.mic_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                tooltip: isRecording ? 'Stop listening' : 'Voice input',
              ),
            ),
            const SizedBox(width: 8),

            // Text input
            Expanded(
              child: TextField(
                controller: _textController,
                enabled: !_isProcessing,
                onSubmitted: (value) {
                  _textController.clear();
                  _sendMessage(value);
                },
                decoration: InputDecoration(
                  hintText: 'Type or say "Go to Market", "Dark mode on"...',
                  hintStyle: TextStyle(
                    color: isDark ? Colors.white38 : Colors.black38,
                    fontSize: 13,
                  ),
                  filled: true,
                  fillColor: isDark ? const Color(0xFF0F1A2E) : Colors.white,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide(
                      color: const Color(0xFF7655FF),
                      width: 2,
                    ),
                  ),
                ),
                style: TextStyle(
                  color: isDark ? Colors.white : Colors.black,
                  fontSize: 14,
                ),
              ),
            ),

            const SizedBox(width: 8),

            // Send button
            Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFF7655FF), Color(0xFF4E2BD9)]),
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
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 20),
                tooltip: 'Send',
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addMessage(String text, AIMessageType type) {
    setState(() {
      _messages.add(AIMessage(
        id: 'msg_${DateTime.now().millisecondsSinceEpoch}',
        text: text,
        isUser: false,
        timestamp: DateTime.now(),
        type: type,
      ));
    });
    _scrollToBottom();
  }
}

/// Quick action button for the navigation bar
class _QuickActionButton extends StatelessWidget {
  const _QuickActionButton({
    required this.action,
    required this.onTap,
  });

  final QuickAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 72,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1F2A44) : Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isDark ? Colors.white10 : Colors.black12,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                action.icon,
                color: const Color(0xFF7655FF),
                size: 24,
              ),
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

/// Message bubble in the AI panel
class _AIMessageBubble extends StatelessWidget {
  const _AIMessageBubble({
    required this.message,
    required this.isDark,
  });

  final AIMessage message;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    final isUser = message.isUser;
    final isSystem = message.type == AIMessageType.system;
    final isError = message.type == AIMessageType.error;
    final isSuccess = message.type == AIMessageType.success;

    Color bubbleColor;
    Color textColor;
    Alignment alignment;
    CrossAxisAlignment crossAxisAlignment;

    if (isUser) {
      bubbleColor = const Color(0xFF7655FF);
      textColor = Colors.white;
      alignment = Alignment.centerRight;
      crossAxisAlignment = CrossAxisAlignment.end;
    } else if (isSystem) {
      bubbleColor = isDark ? const Color(0xFF1F2A44) : const Color(0xFFF0F0F0);
      textColor = isDark ? Colors.white70 : Colors.black54;
      alignment = Alignment.centerLeft;
      crossAxisAlignment = CrossAxisAlignment.start;
    } else if (isError) {
      bubbleColor = Colors.red.withValues(alpha: 0.15);
      textColor = Colors.redAccent;
      alignment = Alignment.centerLeft;
      crossAxisAlignment = CrossAxisAlignment.start;
    } else if (isSuccess) {
      bubbleColor = Colors.green.withValues(alpha: 0.15);
      textColor = Colors.greenAccent;
      alignment = Alignment.centerLeft;
      crossAxisAlignment = CrossAxisAlignment.start;
    } else {
      bubbleColor = isDark ? const Color(0xFF1F2A44) : const Color(0xFFF0F0F0);
      textColor = isDark ? Colors.white : Colors.black87;
      alignment = Alignment.centerLeft;
      crossAxisAlignment = CrossAxisAlignment.start;
    }

    return Align(
      alignment: alignment,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        constraints: const BoxConstraints(maxWidth: 280),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.circular(16).copyWith(
            bottomLeft: isUser ? const Radius.circular(16) : const Radius.circular(4),
            bottomRight: isUser ? const Radius.circular(4) : const Radius.circular(16),
          ),
        ),
        child: Column(
          crossAxisAlignment: crossAxisAlignment,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              message.text,
              style: TextStyle(
                color: textColor,
                fontSize: 13,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _formatTime(message.timestamp),
              style: TextStyle(
                color: textColor.withValues(alpha: 0.6),
                fontSize: 9,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatTime(DateTime time) {
    final hour = time.hour.toString().padLeft(2, '0');
    final minute = time.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}

/// AI Message model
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

/// Quick action definition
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

/// Navigation targets for the app
enum AppNavigationTarget {
  home,
  profile,
  market,
  map,
  activity,
  settings,
  transport,
  orders,
}

/// App settings that can be controlled by AI
enum AppSetting {
  theme,
  language,
  voiceEnabled,
  notifications,
  autoSpeak,
}