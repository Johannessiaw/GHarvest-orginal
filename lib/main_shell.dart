import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/signin_screen.dart';
import 'package:gharvest/notification_screen.dart';
import 'package:gharvest/marketplace_screen.dart';
import 'package:gharvest/screens/transport/transport_type_screen.dart';
import 'package:gharvest/screens/transport/register_transport_screen.dart';
import 'package:gharvest/widgets/map_landing_background.dart';
import 'package:gharvest/widgets/comment_button.dart';
import 'package:gharvest/widgets/reaction_button.dart';
import 'package:gharvest/screens/activity/settings_screen.dart';
import 'package:gharvest/screens/profile/verification_flow_screen.dart';
import 'package:gharvest/models/community_models.dart';
import 'package:gharvest/models/verification_models.dart';
import 'package:gharvest/services/weather_service.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/state/theme_controller.dart';
import 'package:gharvest/voice_assistant_screen.dart';
import 'package:image_picker/image_picker.dart';

// ═══════════════════════════════════════════════════════════════════
//  Main Shell — top-level navigation with 5 tabs
// ═══════════════════════════════════════════════════════════════════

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
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Messages are saved on this device only and are not delivered to this contact.',
              style: TextStyle(fontSize: 12, color: AppColors.muted),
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

  static const List<String> _titles = [
    'Home',
    'Profile',
    'Market',
    'Map',
    'Activity',
  ];

  late final List<Widget> _pages;

  @override
  void initState() {
    super.initState();
    _pages = [
      HomeDashboardScreen(
        onNavigate: _onTabSelected,
        onShowNotifications: _openNotifications,
      ),
      const ProfileScreen(),
      const MarketplaceScreen(),
      const MapExplorerScreen(),
      const SettingsHubScreen(),
    ];
  }

  void _onTabSelected(int index) {
    setState(() => _selectedIndex = index);
  }

  void _openNotifications() {
    Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const NotificationScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Scaffold(
      appBar: _selectedIndex == 0 || _selectedIndex == 2
          ? null // Market tab has its own appbar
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
                  onPressed: _openNotifications,
                  tooltip: 'Show notifications',
                ),
              ],
            ),
      body: IndexedStack(index: _selectedIndex, children: _pages),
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

// ═══════════════════════════════════════════════════════════════════
//  HOME DASHBOARD
// ═══════════════════════════════════════════════════════════════════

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

  final List<CommunityPost> _posts = [
    CommunityPost(
      id: 'sample-pepper',
      author: 'Ama K.',
      text: 'My pepper harvest is almost ready!',
      imageUrl:
          'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=500',
      time: DateTime(2026, 9, 17, 9),
      reactions: {'👍': 20},
      views: 128,
    ),
    CommunityPost(
      id: 'sample-tomato',
      author: "Kwesi's Farm",
      text: "Check out Kwesi's tomato farm update!",
      imageUrl:
          'https://images.unsplash.com/photo-1551754655-cd27e38d2076?w=500',
      time: DateTime(2026, 9, 15),
      reactions: {'❤️': 18},
      views: 96,
    ),
  ];
  List<StaffContentEntry> _staffTrending = const [];
  List<StaffContentEntry> _staffOutbreaks = const [];

  ValueChanged<int>? get onNavigate => widget.onNavigate;
  VoidCallback? get onShowNotifications => widget.onShowNotifications;

  @override
  void initState() {
    super.initState();
    _sortPosts();
    _loadStaffContent();
  }

  Future<void> _loadStaffContent() async {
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
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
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
              bottom: 20,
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
            backgroundImage: NetworkImage(
              'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=150',
            ),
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

  Future<void> _handleQuickAction(String label, int index) async {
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
      (
        'Tomato',
        'GH₵ 45.00',
        'crate',
        'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=200',
      ),
      (
        'Maize',
        'GH₵ 220.00',
        'bag',
        'https://images.unsplash.com/photo-1551754655-cd27e38d2076?w=200',
      ),
      (
        'Pepper',
        'GH₵ 60.00',
        'crate',
        'https://images.unsplash.com/photo-1563565375-f3fdfdbefa83?w=200',
      ),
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
                  'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=200',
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
        'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=300',
      ),
      (
        'Okra leaf curl',
        'Farmers in Ashanti are reporting symptoms.',
        '2 days ago',
        'https://images.unsplash.com/photo-1570272817931-4cf8e9480969?w=300',
      ),
      (
        'Plantain sigatoka',
        'Inspect young leaves and improve drainage.',
        '5 days ago',
        'https://images.unsplash.com/photo-1518976024611-4882fca5d246?w=300',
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
                        'https://images.unsplash.com/photo-1592924357228-91a4daadcfea?w=300',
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
                    Icon(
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
              final uri = Uri.parse(
                'https://www.youtube.com/results?search_query=GHarvest+tomato+farming',
              );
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

    showModalBottomSheet<void>(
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

// ── Weather card with live data + rain chance + comments ──

// ignore: unused_element
class _WeatherCard extends StatelessWidget {
  const _WeatherCard({
    required this.weather,
    required this.loading,
    required this.comments,
    required this.onRefresh,
  });

  final WeatherSummary? weather;
  final bool loading;
  final List<Comment> comments;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: [
              isDark
                  ? AppColors.darkPrimary.withValues(alpha: 0.5)
                  : AppColors.primary.withValues(alpha: 0.12),
              isDark
                  ? AppColors.darkAccent.withValues(alpha: 0.3)
                  : AppColors.accent.withValues(alpha: 0.15),
            ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud, color: AppColors.accent, size: 24),
                const SizedBox(width: 8),
                const Text(
                  'Weather forecast',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.refresh, size: 20),
                  onPressed: onRefresh,
                  tooltip: 'Refresh weather',
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (weather == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text(
                    'Could not load weather. Tap refresh to try again.',
                    style: TextStyle(color: AppColors.muted),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              _buildWeatherContent(context, weather!),
          ],
        ),
      ),
    );
  }

  Widget _buildWeatherContent(BuildContext context, WeatherSummary w) {
    final chance = (w.rainChanceToday * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Current weather summary
        Row(
          children: [
            Text(w.weatherCode, style: const TextStyle(fontSize: 40)),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${w.temperatureC.toStringAsFixed(1)}°C',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  '${w.locationName} · ${w.description}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Rain chance banner
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: chance >= 40
                ? Colors.blue.withValues(alpha: 0.15)
                : Colors.green.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                chance >= 40 ? Icons.umbrella : Icons.wb_sunny,
                color: chance >= 40 ? Colors.blue : Colors.green,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  chance >= 40
                      ? 'There is a $chance% chance of rain today at your current location. Carry an umbrella!'
                      : 'Low chance of rain ($chance%) today at your current location.',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        // Hourly forecast
        SizedBox(
          height: 90,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: w.hourly.take(6).map((h) {
              final rainLevel = h.precipitationProbability;
              return Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Icon(
                      Icons.water_drop,
                      size: 12 + rainLevel * 10,
                      color: Colors.blue.withValues(
                        alpha: 0.3 + rainLevel * 0.7,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${h.temperatureC.round()}°',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _shortTime(h.time),
                      style: const TextStyle(
                        color: AppColors.muted,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'Humidity ${w.humidity}% · Wind ${w.windSpeedKmh.round()} km/h',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
            const Spacer(),
            CommentButton(title: 'Weather comments', comments: comments),
          ],
        ),
      ],
    );
  }

  String _shortTime(String iso) {
    // ISO e.g. "2026-08-03T09:00" → "09:00"
    try {
      final t = iso.split('T').last;
      return t.substring(0, 5);
    } catch (_) {
      return iso;
    }
  }
}

// ── Crops bar chart card — gradient sliders ──

// ignore: unused_element
class _CropsBarChartCard extends StatelessWidget {
  const _CropsBarChartCard();

  static const List<Map<String, dynamic>> _crops = [
    {'name': 'Plantain', 'value': 85},
    {'name': 'Cassava', 'value': 72},
    {'name': 'Tomatoes', 'value': 64},
    {'name': 'Maize', 'value': 58},
    {'name': 'Yam', 'value': 41},
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: isDark
                ? [
                    AppColors.darkSurface,
                    AppColors.darkPrimary.withValues(alpha: 0.25),
                  ]
                : [
                    AppColors.surface,
                    AppColors.primary.withValues(alpha: 0.06),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.trending_up, color: AppColors.primary, size: 24),
                SizedBox(width: 8),
                Text(
                  'Latest trading crops',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ...List.generate(_crops.length, (index) {
              final crop = _crops[index];
              final value = crop['value'] as int;
              final maxVal = 100;
              final colors = [
                [AppColors.primary, AppColors.highlight],
                [AppColors.highlight, AppColors.accent],
                [AppColors.accent, AppColors.primary],
                [AppColors.primary, AppColors.accent],
                [AppColors.highlight, AppColors.primary],
              ][index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          crop['name'] as String,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '$value%',
                          style: const TextStyle(
                            color: AppColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        height: 14,
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        alignment: Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: value / maxVal,
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              gradient: LinearGradient(
                                colors: colors,
                                begin: Alignment.centerLeft,
                                end: Alignment.centerRight,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
            const Text(
              'Trending in Accra and Kumasi markets',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Riders card (real transport photos correlated with Map tab) ──

// ignore: unused_element
class _RidersCard extends StatelessWidget {
  const _RidersCard();

  static const List<Map<String, dynamic>> _vehicles = [
    {
      'label': 'Aboboya',
      'count': 2,
      'image':
          'https://images.unsplash.com/photo-1579154204601-01588f351e67?auto=format&fit=crop&w=400&q=80',
    },
    {
      'label': 'Okada',
      'count': 3,
      'image':
          'https://images.unsplash.com/photo-1558981403-c5f9899a28bc?auto=format&fit=crop&w=400&q=80',
    },
    {
      'label': 'Pickup',
      'count': 1,
      'image':
          'https://images.unsplash.com/photo-1583267746897-2cf415887172?auto=format&fit=crop&w=400&q=80',
    },
    {
      'label': 'Tro-tro',
      'count': 4,
      'image':
          'https://images.unsplash.com/photo-1544620347-c4fd4a3d5957?auto=format&fit=crop&w=400&q=80',
    },
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            colors: isDark
                ? [
                    AppColors.darkSurface,
                    AppColors.darkHighlight.withValues(alpha: 0.2),
                  ]
                : [
                    AppColors.surface,
                    AppColors.highlight.withValues(alpha: 0.06),
                  ],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.delivery_dining, color: Colors.green, size: 24),
                SizedBox(width: 8),
                Text(
                  'Available riders',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _VehiclePhoto(
                  label: _vehicles[0]['label'] as String,
                  count: _vehicles[0]['count'] as int,
                  image: _vehicles[0]['image'] as String,
                ),
                _VehiclePhoto(
                  label: _vehicles[1]['label'] as String,
                  count: _vehicles[1]['count'] as int,
                  image: _vehicles[1]['image'] as String,
                ),
                _VehiclePhoto(
                  label: _vehicles[2]['label'] as String,
                  count: _vehicles[2]['count'] as int,
                  image: _vehicles[2]['image'] as String,
                ),
                _VehiclePhoto(
                  label: _vehicles[3]['label'] as String,
                  count: _vehicles[3]['count'] as int,
                  image: _vehicles[3]['image'] as String,
                ),
              ],
            ),
            const SizedBox(height: 8),
            const Text(
              'Tap a vehicle to find nearby riders on the map',
              style: TextStyle(color: AppColors.muted, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}

class _VehiclePhoto extends StatelessWidget {
  const _VehiclePhoto({
    required this.label,
    required this.count,
    required this.image,
  });

  final String label;
  final int count;
  final String image;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const TransportTypeScreen()));
      },
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              image,
              width: 52,
              height: 52,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Container(
                width: 52,
                height: 52,
                color: AppColors.primary.withValues(alpha: 0.10),
                child: const Icon(
                  Icons.local_shipping,
                  color: AppColors.primary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
          ),
          Text(
            '$count near',
            style: const TextStyle(color: AppColors.muted, fontSize: 10),
          ),
        ],
      ),
    );
  }
}

// ── Post card with comments ──

// ignore: unused_element
class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    // ignore: unused_element_parameter
    this.onCommentsChanged,
    // ignore: unused_element_parameter
    this.onReaction,
  });

  final CommunityPost post;
  final ValueChanged<List<Comment>>? onCommentsChanged;
  final ValueChanged<String>? onReaction;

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
                  title: '${post.author}\'s post',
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

// ═══════════════════════════════════════════════════════════════════
//  PROFILE SCREEN — with verified red tick
// ═══════════════════════════════════════════════════════════════════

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

  // Verification state — controls the red verified tick on the profile.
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
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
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
    final shouldSignOut = await showDialog<bool>(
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
        MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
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
      MaterialPageRoute<void>(builder: (_) => const SignInScreen()),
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
    ValueChanged<String> onChanged, {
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
      (
        'D',
        'Demo buyer',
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

  /*
                        AppColors.highlight,
                        AppColors.secondary,
                      ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Column(
              children: [
                // Avatar with verified red tick badge
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    CircleAvatar(
                      radius: 48,
                      backgroundImage: _profileImageFile != null
                          ? FileImage(_profileImageFile!) as ImageProvider
                          : const NetworkImage(
                              'https://images.unsplash.com/photo-1544005313-94ddf0286df2?auto=format&fit=crop&w=500&q=60',
                            ),
                    ),
                    if (_isVerified)
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: Container(
                          width: 26,
                          height: 26,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Colors.red,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.check,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      _name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (_isVerified)
                      const Icon(Icons.verified, color: Colors.red, size: 20),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  _isVerified ? 'Verified profile' : 'Profile pending',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  _residence,
                  style: const TextStyle(color: Colors.white70, fontSize: 14),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(5, (index) {
                    final filled = index < _rating.round();
                    return Icon(
                      filled ? Icons.star : Icons.star_border,
                      color: Colors.amber,
                      size: 20,
                    );
                  }),
                ),
                const SizedBox(height: 6),
                Text(
                  '${_rating.toStringAsFixed(1)} rating — Trusted producer',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // ── Animated stat tiles ──
          Row(
            children: [
              _StatTile(
                label: 'Orders',
                value: '$_totalOrders',
                icon: Icons.receipt_long,
              ),
              const SizedBox(width: 12),
              _StatTile(
                label: 'Listings',
                value: '$_verifiedListings',
                icon: Icons.storefront,
              ),
              const SizedBox(width: 12),
              _StatTile(label: 'Rating', value: '$_rating', icon: Icons.star),
            ],
          ),
          const SizedBox(height: 20),

          // ── Photo buttons ──
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.camera),
                  icon: const Icon(Icons.camera_alt),
                  label: const Text('Take live photo'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _pickImage(ImageSource.gallery),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Upload photo'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isDark
                        ? AppColors.darkSurface
                        : Colors.white,
                    foregroundColor: AppColors.secondary,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 16),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // ── Verification status ──
          _buildVerificationCard(),
          const SizedBox(height: 24),

          // ── Account details ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Account details',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
              ),
              TextButton(
                onPressed: () => setState(() => _isEditMode = !_isEditMode),
                child: Text(_isEditMode ? 'Save' : 'Edit'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Card(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18.0),
              child: Column(
                children: [
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Full name',
                      value: _name,
                      controllerKey: 'name',
                      onChanged: (v) => _name = v,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.person_outline,
                      title: 'Full name',
                      subtitle: _name,
                    ),
                  const Divider(),
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Phone',
                      value: _phone,
                      controllerKey: 'phone',
                      onChanged: (v) => _phone = v,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.phone_android,
                      title: 'Phone',
                      subtitle: _phone,
                    ),
                  const Divider(),
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Email',
                      value: _email,
                      controllerKey: 'email',
                      onChanged: (v) => _email = v,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.email_outlined,
                      title: 'Email',
                      subtitle: _email,
                    ),
                  const Divider(),
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Location',
                      value: _location,
                      controllerKey: 'location',
                      onChanged: (v) => _location = v,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.place_outlined,
                      title: 'Location',
                      subtitle: _location,
                    ),
                  const Divider(),
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Residence',
                      value: _residence,
                      controllerKey: 'residence',
                      onChanged: (v) => _residence = v,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.location_on_outlined,
                      title: 'Residence',
                      subtitle: _residence,
                    ),
                  const Divider(),
                  if (_isEditMode)
                    _buildEditableField(
                      label: 'Bio',
                      value: _bio,
                      controllerKey: 'bio',
                      onChanged: (v) => _bio = v,
                      maxLines: 3,
                    )
                  else
                    _buildInfoTile(
                      icon: Icons.info_outline,
                      title: 'About',
                      subtitle: _bio,
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
  */

  Widget _buildEditableField({
    required String label,
    required String value,
    required ValueChanged<String> onChanged,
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

// ═══════════════════════════════════════════════════════════════════
//  MAP EXPLORER — with real imagery, animated transport, mute & direct
// ═══════════════════════════════════════════════════════════════════

class MapExplorerScreen extends StatelessWidget {
  const MapExplorerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MapLandingBackground(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const SizedBox(height: 20),
            Text(
              'Transportation mode',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.bold,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Choose a transport type for live routing across Ghana.',
              style: TextStyle(color: colors.onSurfaceVariant, fontSize: 16),
            ),
            const SizedBox(height: 32),
            _OptionCard(
              title: 'Seek transportation',
              subtitle:
                  'Browse all Ghana transport types — Aboboya, Okada, Tro-tro, Taxi, Pickup, Cargo & more.',
              icon: Icons.directions_bus,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const TransportTypeScreen(),
                  ),
                );
              },
            ),
            const SizedBox(height: 16),
            _OptionCard(
              title: 'Register transport',
              subtitle:
                  'Add your vehicle or transport service with live plate & photo capture.',
              icon: Icons.local_shipping,
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RegisterTransportScreen(),
                  ),
                );
              },
            ),
            const Spacer(),
            Center(
              child: Text(
                'Live location tracking · Road-based routing · Twi voice navigation',
                textAlign: TextAlign.center,
                style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = context.watch<ThemeController>().isDark;
    return Material(
      color: isDark
          ? AppColors.darkSurface.withValues(alpha: 0.9)
          : Colors.white.withValues(alpha: 0.92),
      borderRadius: BorderRadius.circular(18),
      elevation: 2,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18.0),
          child: Row(
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: isDark ? AppColors.darkMuted : Colors.black54,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black26),
            ],
          ),
        ),
      ),
    );
  }
}
