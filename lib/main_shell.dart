import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/marketplace_screen.dart';
import 'package:gharvest/models/community_models.dart';
import 'package:gharvest/models/verification_models.dart';
import 'package:gharvest/notification_screen.dart';
import 'package:gharvest/screens/activity/settings_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_orders_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_sell_screen.dart';
import 'package:gharvest/screens/profile/verification_flow_screen.dart';
import 'package:gharvest/screens/transport/map_explorer_screen.dart';
import 'package:gharvest/screens/transport/seek_transportation_screen.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:gharvest/signin_screen.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/state/theme_controller.dart';
import 'package:gharvest/voice_assistant.dart';
import 'package:gharvest/voice_assistant_screen.dart'
    hide
        VoiceAssistant,
        VoiceAssistantBase,
        VoiceLoopController,
        VoiceLoopState;
import 'package:gharvest/voice_loop_controller.dart';
import 'package:gharvest/widgets/ai_navigation_panel.dart';
import 'package:gharvest/widgets/comment_button.dart';
import 'package:gharvest/widgets/reaction_button.dart';

// ============================================================================
// Main Shell — top-level navigation with 5 tabs + hands-free AI Voice Navigator
// ============================================================================

class MainShellScreen extends StatefulWidget {
  const MainShellScreen({super.key, this.isGuest = false});

  final bool isGuest;

  @override
  State<MainShellScreen> createState() => _MainShellScreenState();
}

class ConversationChatScreen extends StatefulWidget {
  const ConversationChatScreen({
    super.key,
    required this.contactName,
    required this.subtitle,
  });

  final String contactName;
  final String subtitle;

  @override
  State<ConversationChatScreen> createState() => _ConversationChatScreenState();
}

class _ConversationChatScreenState extends State<ConversationChatScreen> {
  final _controller = TextEditingController();
  final _messages = <({String text, bool mine})>[];

  String get _storageKey =>
      'gharvest_chat_${widget.contactName.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_')}';

  @override
  void initState() {
    super.initState();
    _loadMessages();
  }

  Future<void> _loadMessages() async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getStringList(_storageKey);
    if (!mounted) return;
    setState(() {
      _messages
        ..clear()
        ..addAll(
          (stored ?? const <String>[]).map((entry) {
            final mine = entry.startsWith('mine:');
            return (text: entry.substring(entry.indexOf(':') + 1), mine: mine);
          }),
        );
    });
  }

  Future<void> _saveMessages() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _storageKey,
      _messages
          .map(
            (message) => '${message.mine ? 'mine' : 'theirs'}:${message.text}',
          )
          .toList(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _send() {
    final text = _controller.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add((text: text, mine: true));
      _controller.clear();
    });
    _saveMessages();
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            CircleAvatar(
              backgroundColor: colors.primaryContainer,
              child: Text(widget.contactName.substring(0, 1)),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.contactName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  widget.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: Colors.white70),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Voice call',
            icon: const Icon(Icons.call),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Calling is unavailable until a verified contact number is connected.',
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Video call',
            icon: const Icon(Icons.videocam_outlined),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Video calling is not configured in this app yet.',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Messages are saved on this device only and are not delivered to this contact.',
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, index) {
                final message = _messages[index];
                return Align(
                  alignment: message.mine
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    constraints: const BoxConstraints(maxWidth: 300),
                    decoration: BoxDecoration(
                      color: message.mine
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
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _controller,
                      textInputAction: TextInputAction.send,
                      onSubmitted: (_) => _send(),
                      decoration: const InputDecoration(
                        hintText: 'Write a message',
                        prefixIcon: Icon(Icons.attach_file),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(24)),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _send,
                    icon: const Icon(Icons.send),
                    tooltip: 'Send message',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MainShellScreenState extends State<MainShellScreen> {
  int _selectedIndex = 0;
  bool _announceScreenChanges = true;
  late final VoiceLoopController _voiceLoop;
  late final List<Widget> _pages;

  static const List<String> _titles = [
    'Home',
    'Profile',
    'Market',
    'Map',
    'Activity',
  ];

  static const List<String> _screenVoiceGuidesEn = [
    'Home screen. Say market to check prices, sell to post crops, or transport to find a rider.',
    'Profile screen. View your account and verification status.',
    'Market screen. Say a crop name to hear prices or say sell to list your produce.',
    'Map screen. See nearby riders and trucks.',
    'Activity and settings screen.',
  ];

  static const List<String> _screenVoiceGuidesTw = [
    'Fie ha. Ka sɛ gua na hwɛ boɔ, anaa ka sɛ lɔre na nya akwantuo.',
    'Wo profile ne wo din ho nsɛm.',
    'Gua no so. Ka nnɔbae bi din na te boɔ no.',
    'Asase mfonyin no so. Hwɛ lɔre ne okada a ɛbɛn wo.',
    'Nhyehyɛe ne settings.',
  ];

  @override
  void initState() {
    super.initState();
    _voiceLoop = VoiceLoopController()
      ..onNavigationCommand = _handleAiNavTarget
      ..onSettingCommand = _handleAiSettingCommand;

    _pages = [
      HomeDashboardScreen(
        onNavigate: _onTabSelected,
        onShowNotifications: openNotifications,
      ),
      const ProfileScreen(),
      const MarketplaceScreen(),
      const MapExplorerScreen(),
      const SettingsHubScreen(),
    ];
  }

  @override
  void dispose() {
    _voiceLoop.dispose();
    super.dispose();
  }

  Future<void> _handleAiSettingCommand(String setting, dynamic value) async {
    if (!mounted) return;
    if (setting == 'theme' && value is bool) {
      context.read().setDark(value);
    } else if (setting == 'language' && value != null) {
      await VoiceAssistant.instance.setLanguage(value.toString());
    } else if (setting == 'autoSpeak' && value is bool) {
      setState(() => _announceScreenChanges = value);
    }
  }

  Future<void> _handleAiNavTarget(String target) async {
    if (!mounted) return;
    switch (target.toLowerCase().trim()) {
      case 'home':
        _onTabSelected(0, speakGuide: false);
        break;
      case 'profile':
        _onTabSelected(1, speakGuide: false);
        break;
      case 'market':
        _onTabSelected(2, speakGuide: false);
        break;
      case 'sell':
        _onTabSelected(2, speakGuide: false);
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const MarketplaceSellScreen()),
        );
        break;
      case 'map':
        _onTabSelected(3, speakGuide: false);
        break;
      case 'transport':
        _onTabSelected(3, speakGuide: false);
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const SeekTransportationScreen()),
        );
        break;
      case 'orders':
        _onTabSelected(2, speakGuide: false);
        await Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const MarketplaceOrdersScreen()),
        );
        break;
      case 'activity':
      case 'settings':
        _onTabSelected(4, speakGuide: false);
        break;
    }
  }

  void _onTabSelected(int index, {bool speakGuide = true}) {
    if (index == _selectedIndex) return;
    setState(() => _selectedIndex = index);
    // Automatically speak a clear audio guide when navigating tabs
    // (skipped when triggered by an AI voice command that already speaks its own reply)
    if (speakGuide &&
        _announceScreenChanges &&
        !_voiceLoop.isContinuousModeActive) {
      final isTwi = VoiceAssistant.instance.selectedLanguage == 'tw';
      final guides = isTwi ? _screenVoiceGuidesTw : _screenVoiceGuidesEn;
      if (index >= 0 && index < guides.length) {
        unawaited(VoiceAssistant.instance.speak(guides[index]));
      }
    }
  }

  void openNotifications() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
  }

  String _voiceStatusLabel(VoiceLoopState state, bool isTwi) {
    switch (state) {
      case VoiceLoopState.calibrating:
        return isTwi ? 'Retie…' : 'Starting mic…';
      case VoiceLoopState.listening:
        return isTwi ? 'Kasa…' : 'Listening…';
      case VoiceLoopState.userSpeaking:
        return isTwi ? 'Merete wo…' : 'Hearing you…';
      case VoiceLoopState.processingSTT:
      case VoiceLoopState.thinking:
        return isTwi ? 'Redwene…' : 'Thinking…';
      case VoiceLoopState.speaking:
        return isTwi ? 'Kofi rekasa…' : 'Kofi speaking…';
      case VoiceLoopState.interrupted:
        return isTwi ? 'Retie bio…' : 'Listening…';
      case VoiceLoopState.error:
        return isTwi ? 'San ka bio' : 'Try again';
      case VoiceLoopState.idle:
        return isTwi ? 'Kasa kyerɛ Kofi' : 'Talk to Kofi';
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Scaffold(
      appBar: _selectedIndex == 0 || _selectedIndex == 2
          ? null
          : AppBar(
              leading: _selectedIndex == 3
                  ? IconButton(
                      icon: const Icon(Icons.arrow_back),
                      tooltip: 'Back to Home',
                      onPressed: () => _onTabSelected(0),
                    )
                  : null,
              title: Text(_titles[_selectedIndex]),
              backgroundColor: AppColors.primary,
              actions: [
                IconButton(
                  icon: const Icon(Icons.notifications_none),
                  onPressed: openNotifications,
                  tooltip: 'Show notifications',
                ),
              ],
            ),
      body: Stack(
        children: [
          IndexedStack(index: _selectedIndex, children: _pages),
          AINavigationPanel(
            onNavigate: (target) => _handleAiNavTarget(target.name),
            onControlSetting: (setting, value) =>
                _handleAiSettingCommand(setting.name, value),
          ),
          // Persistent, large hands-free voice button for non-literate navigation
          Positioned(
            left: 16,
            bottom: 16,
            child: ListenableBuilder(
              listenable: _voiceLoop,
              builder: (context, _) {
                final active = _voiceLoop.isContinuousModeActive;
                final state = _voiceLoop.state;
                final isTwi = VoiceAssistant.instance.selectedLanguage == 'tw';
                final label = _voiceStatusLabel(state, isTwi);
                return FloatingActionButton.extended(
                  heroTag: 'kofi_handsfree_navigator_fab',
                  backgroundColor: active
                      ? Colors.red.shade600
                      : AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 6,
                  onPressed: () async {
                    if (active) {
                      await _voiceLoop.stopContinuousMode();
                    } else {
                      await _voiceLoop.startContinuousMode();
                    }
                  },
                  icon: Icon(
                    active
                        ? (state == VoiceLoopState.speaking
                              ? Icons.volume_up_rounded
                              : Icons.graphic_eq_rounded)
                        : Icons.mic_rounded,
                    size: 26,
                  ),
                  label: Text(
                    label,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
      bottomNavigationBar: Padding(
        padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _onTabSelected,
            backgroundColor: isDark
                ? AppColors.darkSurface.withValues(alpha: 0.9)
                : Colors.white.withValues(alpha: 0.9),
            surfaceTintColor: Colors.transparent,
            shadowColor: Colors.black.withValues(alpha: 0.08),
            elevation: 1,
            indicatorColor: AppColors.primary.withValues(alpha: 0.14),
            height: 72,
            labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'Home',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
              NavigationDestination(
                icon: Icon(Icons.storefront_outlined),
                selectedIcon: Icon(Icons.storefront),
                label: 'Market',
              ),
              NavigationDestination(
                icon: Icon(Icons.map_outlined),
                selectedIcon: Icon(Icons.map),
                label: 'Map',
              ),
              NavigationDestination(
                icon: Icon(Icons.insights_outlined),
                selectedIcon: Icon(Icons.insights),
                label: 'Activity',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ============================================================================
// HOME DASHBOARD
// ============================================================================
class HomeDashboardScreen extends StatefulWidget {
  const HomeDashboardScreen({
    super.key,
    this.onNavigate,
    this.onShowNotifications,
  });
  final ValueChanged<int>? onNavigate;
  final VoidCallback? onShowNotifications;
  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  @override
  Widget build(BuildContext context) {
    return _GeoHarvestHomeDesign(
      onNavigate: widget.onNavigate,
      onShowNotifications: widget.onShowNotifications,
    );
  }
}

class _GeoHarvestHomeDesign extends StatefulWidget {
  const _GeoHarvestHomeDesign({this.onNavigate, this.onShowNotifications});
  final ValueChanged<int>? onNavigate;
  final VoidCallback? onShowNotifications;
  @override
  State<_GeoHarvestHomeDesign> createState() => _GeoHarvestHomeDesignState();
}

class _GeoHarvestHomeDesignState extends State<_GeoHarvestHomeDesign> {
  bool _isDark = false;
  Color get _background =>
      _isDark ? AppColors.darkBackground : AppColors.background;
  Color get _card => _isDark ? AppColors.darkSurface : Colors.white;
  Color get _cardSecondary =>
      _isDark ? const Color(0xFF213429) : AppColors.background;
  Color get _text => _isDark ? AppColors.darkText : AppColors.text;
  Color get _muted => _isDark ? AppColors.darkMuted : AppColors.muted;
  Color get _primary => _isDark ? AppColors.darkPrimary : AppColors.primary;
  Color get _accent => _isDark ? AppColors.darkAccent : AppColors.accent;
  final List _posts = [
    CommunityPost(
      id: 'sample-pepper',
      author: 'Ama K.',
      text: 'My pepper harvest is almost ready!',
      imageUrl: 'unsplash.com',
      time: DateTime(2026, 9, 17, 9),
      reactions: {'👍': 20},
      views: 128,
    ),
    CommunityPost(
      id: 'sample-tomato',
      author: "Kwesi's Farm",
      text: "Check out Kwesi's tomato farm update!",
      imageUrl: 'unsplash.com',
      time: DateTime(2026, 9, 15),
      reactions: {'❤️': 18},
      views: 96,
    ),
  ];
  List _staffTrending = const [];
  List _staffOutbreaks = const [];
  ValueChanged<int>? get onNavigate => widget.onNavigate;
  VoidCallback? get onShowNotifications => widget.onShowNotifications;
  @override
  void initState() {
    super.initState();
    _sortPosts();
    _loadStaffContent();
  }

  Future _loadStaffContent() async {
    final service = StaffOperationsService.instance;
    final trending = await service.loadContent(type: 'trending');
    final outbreaks = await service.loadContent(type: 'outbreak');
    final storedPosts = await service.loadCommunityPosts();
    if (!mounted) return;
    setState(() {
      _staffTrending = trending;
      _staffOutbreaks = outbreaks;
      for (final post in storedPosts.reversed) {
        _posts.removeWhere((existing) => existing.id == post.id);
        _posts.insert(0, post);
      }
      _sortPosts();
    });
  }

  void _sortPosts() {
    _posts.sort((a, b) {
      final reactionComparison = _reactionTotal(b).compareTo(_reactionTotal(a));
      return reactionComparison != 0
          ? reactionComparison
          : b.time.compareTo(a.time);
    });
  }

  int _reactionTotal(CommunityPost post) =>
      post.reactions.values.fold(0, (sum, value) => sum + value);
  @override
  Widget build(BuildContext context) {
    _isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      color: _background,
      child: SafeArea(
        child: Stack(
          children: [
            SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildHeader(context),
                  const SizedBox(height: 16),
                  Text(
                    'Welcome, Johannes',
                    style: TextStyle(
                      color: _text,
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Your farm, markets, and logistics - all in one place.',
                    style: TextStyle(color: _muted, fontSize: 12),
                  ),
                  const SizedBox(height: 16),
                  _buildKofiCard(context),
                  const SizedBox(height: 20),
                  _buildQuickActions(),
                  const SizedBox(height: 22),
                  _buildTrendingProduce(),
                  const SizedBox(height: 22),
                  _buildDiseaseOutbreaks(),
                  const SizedBox(height: 22),
                  _buildReels(),
                  const SizedBox(height: 22),
                  _buildCommunityFeed(),
                ],
              ),
            ),
            Positioned(
              bottom: 84,
              right: 16,
              child: FloatingActionButton(
                heroTag: 'home_post',
                backgroundColor: _primary,
                foregroundColor: _background,
                onPressed: () => _openPostStatusModal(context),
                child: const Icon(Icons.camera_alt),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 42,
          height: 42,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              'assets/images/gharvestLogo.jpg',
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'GHarvest',
            style: TextStyle(
              color: _text,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: _card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Row(
            children: [
              Icon(Icons.location_on, color: _accent, size: 13),
              const SizedBox(width: 4),
              Text(
                'Techiman, BE',
                style: TextStyle(color: _text, fontSize: 11),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onShowNotifications,
          icon: Icon(Icons.notifications_none, color: _text),
          tooltip: 'Notifications',
        ),
        GestureDetector(
          onTap: () => onNavigate?.call(1),
          child: const CircleAvatar(
            radius: 18,
            backgroundImage: NetworkImage('unsplash.com'),
          ),
        ),
      ],
    );
  }

  Widget _buildKofiCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _primary.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Container(
            height: 46,
            width: 46,
            decoration: BoxDecoration(color: _primary, shape: BoxShape.circle),
            child: Icon(Icons.mic, color: _background, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Talk to Kofi',
                  style: TextStyle(
                    color: _text,
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Ask about crops, prices, buyers, or transport.',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const VoiceAssistantScreen()),
            ),
            icon: Icon(Icons.arrow_forward_ios, color: _primary, size: 18),
            tooltip: 'Open Kofi',
          ),
        ],
      ),
    );
  }

  Future _handleQuickAction(String label, int index) async {
    if (label == 'Weather') {
      final uri = Uri.parse(
        'https://www.google.com/search?q=${Uri.encodeComponent('weather Techiman Ghana')}',
      );
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Unable to open weather search.')),
        );
      }
      return;
    }
    onNavigate?.call(index);
  }

  Widget _buildQuickActions() {
    const actions = [
      (Icons.sell_outlined, 'Sell', 2),
      (Icons.storefront_outlined, 'Market', 2),
      (Icons.local_shipping_outlined, 'Transport', 3),
      (Icons.wb_sunny_outlined, 'Weather', 0),
    ];
    return Row(
      children: actions.map((action) {
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: GestureDetector(
              onTap: () => _handleQuickAction(action.$2, action.$3),
              child: Container(
                height: 82,
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  color: _cardSecondary,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: _primary.withValues(alpha: 0.12)),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(action.$1, color: _primary, size: 24),
                    const SizedBox(height: 8),
                    Text(
                      action.$2,
                      style: TextStyle(
                        color: _text,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTrendingProduce() {
    const crops = [
      ('Tomato', 'GH₵ 45.00', 'crate', 'unsplash.com'),
      ('Maize', 'GH₵ 220.00', 'bag', 'unsplash.com'),
      ('Pepper', 'GH₵ 60.00', 'crate', 'unsplash.com'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Trending produce',
          style: TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              ...crops.map(
                (crop) => _cropCard(crop.$1, crop.$2, crop.$3, crop.$4),
              ),
              ..._staffTrending.map(
                (entry) => _cropCard(
                  entry.title,
                  entry.category ?? 'Trending',
                  'update',
                  'unsplash.com',
                  imageBytes: entry.imageBytes,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDiseaseOutbreaks() {
    const alerts = [
      (
        'Tomato blight',
        'Late blight reported near Techiman.',
        '1 hour ago',
        'unsplash.com',
      ),
      (
        'Okra leaf curl',
        'Farmers in Ashanti are reporting symptoms.',
        '2 days ago',
        'unsplash.com',
      ),
      (
        'Plantain sigatoka',
        'Inspect young leaves and improve drainage.',
        '5 days ago',
        'unsplash.com',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Disease outbreaks',
          style: TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 156,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children:
                alerts
                    .map(
                      (alert) =>
                          _outbreakCard(alert.$1, alert.$2, alert.$3, alert.$4),
                    )
                    .toList()
                  ..addAll(
                    _staffOutbreaks.map(
                      (entry) => _outbreakCard(
                        entry.title,
                        entry.description,
                        'Staff update',
                        'unsplash.com',
                        imageBytes: entry.imageBytes,
                      ),
                    ),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _outbreakCard(
    String title,
    String description,
    String time,
    String imageUrl, {
    Uint8List? imageBytes,
  }) {
    return Container(
      width: 220,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: imageBytes != null
                ? Image.memory(
                    imageBytes,
                    height: 62,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  )
                : imageUrl.isEmpty
                ? Container(
                    height: 62,
                    width: double.infinity,
                    color: Colors.red.withValues(alpha: .1),
                    child: const Icon(Icons.warning_amber_rounded),
                  )
                : Image.network(
                    imageUrl,
                    height: 62,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 7, 10, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          color: _text,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: Colors.red,
                      size: 16,
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  description,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
                const SizedBox(height: 4),
                Text(
                  time,
                  style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _cropCard(
    String crop,
    String price,
    String unit,
    String imageUrl, {
    Uint8List? imageBytes,
  }) {
    return Container(
      width: 135,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            child: imageBytes != null
                ? Image.memory(
                    imageBytes,
                    height: 45,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  )
                : imageUrl.isEmpty
                ? Container(
                    height: 45,
                    width: double.infinity,
                    color: AppColors.primary.withValues(alpha: .12),
                    child: const Icon(Icons.agriculture_outlined),
                  )
                : Image.network(
                    imageUrl,
                    height: 45,
                    width: double.infinity,
                    fit: BoxFit.cover,
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  crop,
                  style: TextStyle(
                    color: _text,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$price / $unit',
                  style: TextStyle(color: _muted, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReels() {
    final reels = [
      (
        'Ama K.',
        'Fresh pepper harvest ready for market',
        Icons.agriculture,
        '1.8k',
      ),
      ('Kojo Farms', 'How I protect tomatoes from pests', Icons.eco, '964'),
      (
        'GHarvest Staff',
        'New transport route now available',
        Icons.local_shipping,
        '642',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Updates',
              style: TextStyle(
                color: _text,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              'Reels',
              style: TextStyle(color: _accent, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 210,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: reels.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final reel = reels[index];
              return Container(
                width: 160,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  gradient: LinearGradient(
                    colors: [
                      _primary.withValues(alpha: 0.92),
                      _accent.withValues(alpha: 0.78),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Align(
                      alignment: Alignment.topRight,
                      child: CircleAvatar(
                        radius: 17,
                        backgroundColor: Colors.white24,
                        child: Icon(reel.$3, color: Colors.white),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      reel.$1,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      reel.$2,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(
                          Icons.visibility,
                          color: Colors.white70,
                          size: 16,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          reel.$4,
                          style: const TextStyle(color: Colors.white70),
                        ),
                        const Spacer(),
                        const Icon(Icons.play_circle_fill, color: Colors.white),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildCommunityFeed() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Community',
          style: TextStyle(
            color: _text,
            fontSize: 16,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        _buildStaffSpotlight(),
        const SizedBox(height: 14),
        _buildPostComposer(),
        const SizedBox(height: 14),
        ..._posts.map(
          (post) => _PostCard(
            post: post,
            onCommentsChanged: (comments) =>
                _updatePost(post, post.copyWith(comments: comments)),
            onReaction: (reaction) => _updatePost(
              post,
              post.copyWith(
                reactions: {
                  ...post.reactions,
                  reaction: (post.reactions[reaction] ?? 0) + 1,
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStaffSpotlight() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accent.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.play_circle_fill,
              color: Colors.red,
              size: 30,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Staff spotlight',
                  style: TextStyle(
                    color: _text,
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Tomato farming update from GHarvest staff',
                  style: TextStyle(color: _muted, fontSize: 11),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Watch on YouTube',
            icon: const Icon(Icons.open_in_new),
            color: Colors.red,
            onPressed: () async {
              final uri = Uri.parse('youtube.com');
              await launchUrl(uri, mode: LaunchMode.externalApplication);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPostComposer() {
    return InkWell(
      onTap: () => _openPostStatusModal(context),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 22,
              backgroundColor: _primary,
              child: Icon(Icons.person, color: _background),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                "What's on your farm today?",
                style: TextStyle(color: _muted, fontSize: 13),
              ),
            ),
            IconButton(
              onPressed: () => _openPostStatusModal(context),
              icon: Icon(Icons.photo_library_outlined, color: _primary),
              tooltip: 'Add a photo or video',
            ),
          ],
        ),
      ),
    );
  }

  void _updatePost(CommunityPost oldPost, CommunityPost updatedPost) {
    final index = _posts.indexOf(oldPost);
    if (index == -1) return;
    setState(() {
      _posts[index] = updatedPost;
      _sortPosts();
    });
  }

  void _openPostStatusModal(BuildContext context) {
    final textController = TextEditingController();
    Uint8List? imageBytes;
    String? attachmentName;
    bool isVideo = false;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: _card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            20 + MediaQuery.of(context).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Create post',
                      style: TextStyle(
                        color: _text,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    icon: Icon(Icons.close, color: _muted),
                  ),
                ],
              ),
              Text(
                'Share a farm update with your GHarvest community.',
                style: TextStyle(color: _muted, fontSize: 12),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: textController,
                maxLines: 4,
                autofocus: true,
                style: TextStyle(color: _text),
                decoration: InputDecoration(
                  hintText: "What's happening on your farm?",
                  hintStyle: TextStyle(color: _muted),
                  filled: true,
                  fillColor: _background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (attachmentName != null) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    Icon(Icons.attach_file, color: _primary, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        attachmentName!,
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                    IconButton(
                      onPressed: () => setSheetState(() {
                        imageBytes = null;
                        attachmentName = null;
                      }),
                      icon: Icon(Icons.close, color: _muted, size: 18),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await ImagePicker().pickImage(
                          source: ImageSource.gallery,
                        );
                        if (picked == null) return;
                        final bytes = await picked.readAsBytes();
                        setSheetState(() {
                          imageBytes = bytes;
                          attachmentName = picked.name;
                          isVideo = false;
                        });
                      },
                      icon: const Icon(Icons.photo_library_outlined),
                      label: const Text('Gallery'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await ImagePicker().pickImage(
                          source: ImageSource.camera,
                        );
                        if (picked == null) return;
                        final bytes = await picked.readAsBytes();
                        setSheetState(() {
                          imageBytes = bytes;
                          attachmentName = picked.name;
                        });
                      },
                      icon: const Icon(Icons.camera_alt_outlined),
                      label: const Text('Camera'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final picked = await ImagePicker().pickVideo(
                          source: ImageSource.gallery,
                        );
                        if (picked == null) return;
                        final bytes = await picked.readAsBytes();
                        setSheetState(() {
                          imageBytes = bytes;
                          attachmentName = picked.name;
                          isVideo = true;
                        });
                      },
                      icon: const Icon(Icons.videocam_outlined),
                      label: const Text('Video'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    final text = textController.text.trim();
                    if (text.isEmpty && imageBytes == null) return;
                    final post = CommunityPost(
                      id: DateTime.now().microsecondsSinceEpoch.toString(),
                      author:
                          AuthService.instance.currentUser?.name ??
                          'GHarvest Farmer',
                      text: text.isEmpty ? 'Shared a farm photo.' : text,
                      imageBytes: imageBytes,
                      isVideo: isVideo,
                      time: DateTime.now(),
                      views: 0,
                    );
                    setState(() {
                      _posts.insert(0, post);
                    });
                    try {
                      await StaffOperationsService.instance.saveCommunityPost(
                        post,
                      );
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Post is visible in this session but could not be saved for staff review: $error',
                            ),
                          ),
                        );
                      }
                    }
                    if (sheetContext.mounted) Navigator.pop(sheetContext);
                  },
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Post to community'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    this.onCommentsChanged,
    this.onReaction,
  });
  final CommunityPost post;
  final ValueChanged<List>? onCommentsChanged;
  final ValueChanged? onReaction;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: Theme.of(context).cardColor,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const CircleAvatar(
                  radius: 18,
                  child: Icon(Icons.person, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.author,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                        ),
                      ),
                      Text(
                        _timeAgo(post.time),
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              post.text,
              style: TextStyle(color: colors.onSurface, fontSize: 14),
            ),
            if (post.imageBytes != null || post.imageUrl != null) ...[
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    post.isVideo
                        ? Container(
                            height: 160,
                            width: double.infinity,
                            color: colors.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: const Icon(
                              Icons.videocam,
                              color: Colors.white70,
                              size: 42,
                            ),
                          )
                        : post.imageBytes != null
                        ? Image.memory(
                            post.imageBytes!,
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                        : Image.network(
                            post.imageUrl!,
                            height: 160,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                    if (post.isVideo)
                      const Icon(
                        Icons.play_circle_fill,
                        color: Colors.white,
                        size: 48,
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: ReactionButton(
                    reactions: post.reactions,
                    commentCount: post.comments.length,
                    onReaction: onReaction,
                    compact: true,
                  ),
                ),
                CommentButton(
                  title: "${post.author}'s post",
                  comments: post.comments,
                  onCommentsChanged: onCommentsChanged,
                  compact: true,
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.visibility_outlined,
                  color: colors.onSurfaceVariant,
                  size: 16,
                ),
                const SizedBox(width: 4),
                Text(
                  '${post.views}',
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  String _timeAgo(DateTime t) {
    final diff = DateTime.now().difference(t);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }
}
// ============================================================================
// PROFILE SCREEN — with verified red tick
// ============================================================================

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _verificationStatusKey = 'gharvest_verification_status';

  File? _profileImageFile;
  Uint8List? _profileImageBytes;
  bool _isEditMode = false;
  bool _showAccountDetails = false;
  final double _rating = 0;
  final int _totalOrders = 0;

  VerificationStatus _verificationStatus = VerificationStatus.notSubmitted;

  bool get _isVerified => _verificationStatus == VerificationStatus.verified;

  String _name = 'Your profile';
  String _location = 'Not provided';
  String _email = '';
  String _phone = '';
  String _residence = 'Not provided';
  String _bio = '';
  String _conversationQuery = '';

  final Map<String, TextEditingController> _fieldControllers = {};

  @override
  void initState() {
    super.initState();
    _loadVerificationStatus();
    _loadProfileData();
  }

  Future<void> _loadProfileData() async {
    await AuthService.instance.restoreSession();
    if (!mounted) return;
    final user = AuthService.instance.currentUser;
    setState(() {
      if (user != null) {
        _name = user.name;
        _email = user.email;
      }
      _profileImageBytes = AuthService.instance.profileImageBytes;
    });
  }

  Future<void> _loadVerificationStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(_verificationStatusKey);
    if (!mounted || value == null) return;
    final status = VerificationStatus.values.where(
      (candidate) => candidate.name == value,
    );
    if (status.isEmpty) return;
    setState(() => _verificationStatus = status.first);
  }

  Future<void> _saveVerificationStatus(VerificationStatus status) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_verificationStatusKey, status.name);
  }

  @override
  void dispose() {
    for (final controller in _fieldControllers.values) {
      controller.dispose();
    }
    _fieldControllers.clear();
    super.dispose();
  }

  TextEditingController _getFieldController(String key, String value) {
    if (!_fieldControllers.containsKey(key)) {
      _fieldControllers[key] = TextEditingController(text: value);
    }
    final controller = _fieldControllers[key]!;
    if (controller.text != value) {
      controller.text = value;
    }
    return controller;
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(
        source: source,
        maxWidth: 800,
        imageQuality: 80,
      );
      if (picked == null) return;
      if (!mounted) return;
      final imageBytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() {
        if (kIsWeb) {
          _profileImageBytes = imageBytes;
        } else {
          _profileImageFile = File(picked.path);
          _profileImageBytes = imageBytes;
        }
      });
      await AuthService.instance.setProfileImage(imageBytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile photo updated successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not update photo. Please try again.'),
        ),
      );
    }
  }

  Future<void> _startVerification() async {
    final navigator = Navigator.of(context);
    final submitted = await navigator.push<bool>(
      MaterialPageRoute(builder: (_) => const VerificationFlowScreen()),
    );
    if (!mounted || submitted != true) return;
    if (_verificationStatus == VerificationStatus.notSubmitted) {
      setState(() => _verificationStatus = VerificationStatus.pending);
      await _saveVerificationStatus(VerificationStatus.pending);
    }
  }

  Widget _buildVerificationCard() {
    final colors = Theme.of(context).colorScheme;
    final isVerified = _isVerified;
    final isPending = _verificationStatus == VerificationStatus.pending;

    IconData statusIcon;
    Color statusColor;
    String statusText;
    String statusDesc;

    if (isVerified) {
      statusIcon = Icons.verified;
      statusColor = Colors.red;
      statusText = 'Verified';
      statusDesc =
          'Your account is fully verified. Your red verified tick is shown on your profile.';
    } else if (isPending) {
      statusIcon = Icons.hourglass_top;
      statusColor = Colors.orange;
      statusText = 'Application under review';
      statusDesc =
          'We are reviewing your verification documents. You will get a red tick once approved.';
    } else {
      statusIcon = Icons.verified_outlined;
      statusColor = colors.primary;
      statusText = 'Not verified yet';
      statusDesc =
          'Get the red verified tick by submitting a live selfie and a valid Ghanaian ID.';
    }

    return Card(
      color: Theme.of(context).cardColor,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, color: statusColor, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              statusDesc,
              style: TextStyle(
                color: colors.onSurfaceVariant,
                fontSize: 11,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: EdgeInsets.zero,
              title: Text(
                'Verification progress',
                style: TextStyle(
                  color: colors.onSurface,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              children: [
                _buildVerificationStep(
                  label: 'Identity details',
                  complete: isPending || isVerified,
                ),
                _buildVerificationStep(
                  label: 'Documents submitted',
                  complete: isPending || isVerified,
                ),
                _buildVerificationStep(
                  label: 'GHarvest review approved',
                  complete: isVerified,
                  last: true,
                ),
              ],
            ),
            if (!isVerified) ...[
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: _startVerification,
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  minimumSize: const Size.fromHeight(42),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                icon: const Icon(Icons.verified_user_outlined),
                label: Text(
                  isPending
                      ? 'View verification status'
                      : 'Submit verification',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildVerificationStep({
    required String label,
    required bool complete,
    bool last = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    final color = complete ? const Color(0xFF22C55E) : Colors.white38;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Icon(
              complete ? Icons.check_circle : Icons.radio_button_unchecked,
              color: color,
              size: 18,
            ),
            if (!last) Container(width: 2, height: 18, color: Colors.white12),
          ],
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Text(
            label,
            style: TextStyle(
              color: complete ? colors.onSurface : colors.onSurfaceVariant,
              fontSize: 12,
              fontWeight: complete ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return _buildReferenceProfile(context);
  }

  Widget _buildReferenceProfile(BuildContext context) {
    final ImageProvider? imageProvider = _profileImageBytes != null
        ? MemoryImage(_profileImageBytes!) as ImageProvider
        : _profileImageFile != null
        ? FileImage(_profileImageFile!) as ImageProvider
        : null;
    final currentName = AuthService.instance.currentUser?.name;
    final listingCount = context
        .watch<MarketplaceController>()
        .allListings
        .where(
          (item) =>
              item.sellerName == currentName ||
              item.sellerName == 'You (your listing)',
        )
        .length;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark ? AppColors.darkBackground : Colors.white;
    final card = isDark ? AppColors.darkSurface : const Color(0xFFF7F9F8);
    final cardLight = isDark
        ? const Color(0xFF213429)
        : const Color(0xFFEAF2EE);
    final white = Theme.of(context).colorScheme.onSurface;
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    const green = Color(0xFF22C55E);
    const blue = Color(0xFF3B82F6);
    return Container(
      color: background,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 96),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: card,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white10),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 18,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      CircleAvatar(
                        radius: 38,
                        backgroundColor: cardLight,
                        backgroundImage: imageProvider,
                        child: imageProvider == null
                            ? Icon(Icons.person, color: white, size: 36)
                            : null,
                      ),
                      if (_isVerified)
                        Positioned(
                          right: -3,
                          bottom: -3,
                          child: Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: Colors.red,
                              shape: BoxShape.circle,
                              border: Border.all(color: card, width: 3),
                            ),
                            child: const Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 17,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: white,
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _isVerified
                        ? 'Verified profile'
                        : _verificationStatus == VerificationStatus.pending
                        ? 'Verification under review'
                        : 'Not verified yet',
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  Text(
                    _residence,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: muted, fontSize: 12),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _rating > 0
                        ? '${_rating.toStringAsFixed(1)} rating'
                        : 'Ratings appear after completed sales.',
                    style: TextStyle(color: muted, fontSize: 11),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      _referenceStat(
                        Icons.assignment,
                        '$_totalOrders',
                        'Orders',
                        green,
                      ),
                      _referenceStat(
                        Icons.storefront,
                        '$listingCount',
                        'Listings',
                        green,
                      ),
                      _referenceStat(
                        Icons.star_border,
                        _rating.toStringAsFixed(1),
                        'Rating',
                        green,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _pickImage(ImageSource.camera),
                          style: FilledButton.styleFrom(
                            backgroundColor: blue,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          icon: const Icon(Icons.camera_alt, size: 16),
                          label: const Text(
                            'Take live photo',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => _pickImage(ImageSource.gallery),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: white,
                            side: const BorderSide(color: Colors.white24),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          icon: const Icon(Icons.upload_file, size: 16),
                          label: const Text(
                            'Upload photo',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _buildVerificationCard(),
            const SizedBox(height: 20),
            _referenceSectionHeader(
              'Account details',
              _showAccountDetails ? (_isEditMode ? 'Save' : 'Hide') : 'Show',
              () => setState(() {
                if (!_showAccountDetails) {
                  _showAccountDetails = true;
                } else if (_isEditMode) {
                  _isEditMode = false;
                } else {
                  _showAccountDetails = false;
                }
              }),
              blue,
            ),
            const SizedBox(height: 8),
            if (_showAccountDetails)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: card,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white10),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    _referenceDetail(
                      Icons.person_outline,
                      'Full name',
                      _name,
                      'name',
                      (value) => _name = value,
                    ),
                    _referenceDetail(
                      Icons.phone,
                      'Phone',
                      _phone,
                      'phone',
                      (value) => _phone = value,
                    ),
                    _referenceDetail(
                      Icons.email,
                      'Email',
                      _email,
                      'email',
                      (value) => _email = value,
                    ),
                    _referenceDetail(
                      Icons.location_on,
                      'Location',
                      _location,
                      'location',
                      (value) => _location = value,
                    ),
                    _referenceDetail(
                      Icons.home,
                      'Residence',
                      _residence,
                      'residence',
                      (value) => _residence = value,
                    ),
                    _referenceDetail(
                      Icons.info_outline,
                      'About',
                      _bio,
                      'bio',
                      (value) => _bio = value,
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            _referenceSectionHeader(
              'Recent conversations',
              'Chats',
              () => setState(() => _conversationQuery = ''),
              green,
            ),
            const SizedBox(height: 8),
            TextField(
              onChanged: (value) => setState(() => _conversationQuery = value),
              decoration: const InputDecoration(
                hintText: 'Search conversations',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(14)),
                ),
              ),
            ),
            const SizedBox(height: 8),
            _buildConversationList(card, cardLight, white, muted, green),
            const SizedBox(height: 24),
            _buildSessionActions(card),
          ],
        ),
      ),
    );
  }

  Widget _referenceStat(
    IconData icon,
    String value,
    String label,
    Color color,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
            color: colors.onSurface,
            fontSize: 14,
            fontWeight: FontWeight.bold,
          ),
        ),
        Text(
          label,
          style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
        ),
      ],
    );
  }

  Widget _buildSessionActions(Color cardColor) {
    return Consumer<AuthService>(
      builder: (context, auth, _) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: Theme.of(context).colorScheme.outlineVariant,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.14),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              auth.isSignedIn
                  ? 'Signed in as ${auth.currentUser?.name ?? 'GHarvest user'}'
                  : 'You are using GHarvest as a guest.',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _signOutFromProfile,
                    icon: const Icon(Icons.logout),
                    label: const Text('Sign out'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _openSignIn(auth),
                    icon: const Icon(Icons.login),
                    label: Text(auth.isSignedIn ? 'Switch account' : 'Sign in'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _signOutFromProfile() async {
    final shouldSignOut = await showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('You can sign in again at any time.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (shouldSignOut != true || !mounted) return;
    try {
      await AuthService.instance.signOut();
      if (!mounted) return;
      Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const SignInScreen()),
        (_) => false,
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not sign out: $error')));
    }
  }

  Future<void> _openSignIn(AuthService auth) async {
    if (auth.isSignedIn) {
      try {
        await auth.signOut();
      } catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not switch accounts: $error')),
        );
        return;
      }
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInScreen()),
      (_) => false,
    );
  }

  Widget _referenceSectionHeader(
    String title,
    String action,
    VoidCallback onTap,
    Color color,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        TextButton(
          onPressed: onTap,
          child: Text(action, style: TextStyle(color: color, fontSize: 13)),
        ),
      ],
    );
  }

  Widget _referenceDetail(
    IconData icon,
    String label,
    String value,
    String key,
    ValueChanged onChanged, {
    int maxLines = 1,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      children: [
        if (_isEditMode)
          _buildEditableField(
            label: label,
            value: value,
            controllerKey: key,
            onChanged: onChanged,
            maxLines: maxLines,
          )
        else
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Icon(icon, color: colors.onSurfaceVariant, size: 18),
            title: Text(
              label,
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 11),
            ),
            subtitle: Text(
              value,
              maxLines: maxLines > 1 ? maxLines : 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: colors.onSurface,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        if (label != 'About') Divider(color: colors.outlineVariant, height: 8),
      ],
    );
  }

  Widget _buildConversationList(
    Color card,
    Color cardLight,
    Color white,
    Color muted,
    Color green,
  ) {
    final conversations = [
      (
        'D',
        'Demo buyer',
        'Example contact',
        'Demo chat - messages stay on this device',
        '',
        '',
        false,
      ),
      (
        'D',
        'Demo driver',
        'Example contact',
        'Demo chat - messages stay on this device',
        '',
        '',
        false,
      ),
    ];
    final visibleConversations = conversations.where((conversation) {
      final query = _conversationQuery.trim().toLowerCase();
      if (query.isEmpty) return true;
      return conversation.$2.toLowerCase().contains(query) ||
          conversation.$3.toLowerCase().contains(query) ||
          conversation.$4.toLowerCase().contains(query);
    }).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Example contacts only. Messages are not delivered to other users.',
            style: TextStyle(color: muted, fontSize: 12),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: card,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            children: visibleConversations.map((conversation) {
              return ListTile(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ConversationChatScreen(
                      contactName: conversation.$2,
                      subtitle: conversation.$3,
                    ),
                  ),
                ),
                leading: Stack(
                  children: [
                    CircleAvatar(
                      backgroundColor: cardLight,
                      child: Text(
                        conversation.$1,
                        style: TextStyle(
                          color: green,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (conversation.$7)
                      const Positioned(
                        right: 0,
                        bottom: 0,
                        child: CircleAvatar(
                          radius: 5,
                          backgroundColor: Color(0xFF22C55E),
                        ),
                      ),
                  ],
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        conversation.$2,
                        style: TextStyle(
                          color: white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    Text(
                      conversation.$5,
                      style: TextStyle(color: muted, fontSize: 10),
                    ),
                  ],
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      conversation.$3,
                      style: TextStyle(color: green, fontSize: 10),
                    ),
                    Text(
                      conversation.$4,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: muted, fontSize: 11),
                    ),
                  ],
                ),
                trailing: conversation.$6.isEmpty
                    ? Icon(Icons.chevron_right, color: muted)
                    : CircleAvatar(
                        radius: 10,
                        backgroundColor: green,
                        child: Text(
                          conversation.$6,
                          style: const TextStyle(
                            color: Color(0xFF0D1410),
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildEditableField({
    required String label,
    required String value,
    required ValueChanged onChanged,
    required String controllerKey,
    int maxLines = 1,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: TextField(
        controller: _getFieldController(controllerKey, value),
        onChanged: onChanged,
        maxLines: maxLines,
        decoration: InputDecoration(
          labelText: label,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}
