import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/notification_screen.dart';
import 'package:gharvest/signin_screen.dart';
import 'package:gharvest/staff_pages.dart';
import 'package:url_launcher/url_launcher.dart';

enum _StaffDestination {
  notifications,
  dashboard,
  trending,
  outbreak,
  lessons,
  moderation,
  profile,
  market,
  transport,
  settings,
}

class AdminShellScreen extends StatefulWidget {
  const AdminShellScreen({super.key});

  @override
  State<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends State<AdminShellScreen> {
  _StaffDestination _destination = _StaffDestination.dashboard;

  String get _title => switch (_destination) {
    _StaffDestination.notifications => 'Notifications',
    _StaffDestination.dashboard => 'Home',
    _StaffDestination.trending => 'Post trending produce',
    _StaffDestination.outbreak => 'Post outbreak alert',
    _StaffDestination.lessons => 'Community lessons',
    _StaffDestination.moderation => 'Moderate updates',
    _StaffDestination.profile => 'Staff profile',
    _StaffDestination.market => 'Market operations',
    _StaffDestination.transport => 'Transportation',
    _StaffDestination.settings => 'General settings',
  };

  Future<void> _signOut() async {
    await AuthService.instance.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInScreen()),
      (_) => false,
    );
  }

  Future<void> _openUserApp() async {
    final uri = Uri.base;
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the GHarvest user app.')),
      );
    }
  }

  void _select(_StaffDestination destination, {bool closeDrawer = false}) {
    setState(() => _destination = destination);
    if (closeDrawer) Navigator.of(context).pop();
  }

  Widget _page() => switch (_destination) {
    _StaffDestination.notifications => const NotificationScreen(
      showAppBar: false,
    ),
    _StaffDestination.dashboard => const StaffDashboardPage(),
    _StaffDestination.trending => StaffContentComposer(
      type: 'trending',
      onBack: () => _select(_StaffDestination.dashboard),
    ),
    _StaffDestination.outbreak => StaffContentComposer(
      type: 'outbreak',
      onBack: () => _select(_StaffDestination.dashboard),
    ),
    _StaffDestination.lessons => StaffContentComposer(
      type: 'community',
      onBack: () => _select(_StaffDestination.dashboard),
    ),
    _StaffDestination.moderation => const StaffModerationPage(),
    _StaffDestination.profile => const StaffProfilePage(),
    _StaffDestination.market => const StaffMarketPage(),
    _StaffDestination.transport => const StaffTransportPage(),
    _StaffDestination.settings => const StaffSettingsPage(),
  };

  Widget _sidebar({bool drawer = false}) {
    void choose(_StaffDestination value) => _select(value, closeDrawer: drawer);

    return Container(
      color: Theme.of(context).colorScheme.surface,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/gharvestLogo.jpg',
                    height: 38,
                    width: 38,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'GHarvest Staff',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                _SidebarItem(
                  label: 'Notifications',
                  icon: Icons.notifications_outlined,
                  selected: _destination == _StaffDestination.notifications,
                  onTap: () => choose(_StaffDestination.notifications),
                ),
                _SidebarItem(
                  label: 'Home',
                  icon: Icons.home_outlined,
                  selected: _destination == _StaffDestination.dashboard,
                  onTap: () => choose(_StaffDestination.dashboard),
                ),
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 14, 8, 6),
                  child: Text(
                    'HOME TOOLS',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.1,
                      color: AppColors.muted,
                    ),
                  ),
                ),
                _SidebarItem(
                  label: 'Trending produce',
                  icon: Icons.trending_up,
                  selected: _destination == _StaffDestination.trending,
                  onTap: () => choose(_StaffDestination.trending),
                  compact: true,
                ),
                _SidebarItem(
                  label: 'Outbreak alerts',
                  icon: Icons.warning_amber_outlined,
                  selected: _destination == _StaffDestination.outbreak,
                  onTap: () => choose(_StaffDestination.outbreak),
                  compact: true,
                ),
                _SidebarItem(
                  label: 'Community lessons',
                  icon: Icons.school_outlined,
                  selected: _destination == _StaffDestination.lessons,
                  onTap: () => choose(_StaffDestination.lessons),
                  compact: true,
                ),
                _SidebarItem(
                  label: 'Moderate updates',
                  icon: Icons.fact_check_outlined,
                  selected: _destination == _StaffDestination.moderation,
                  onTap: () => choose(_StaffDestination.moderation),
                  compact: true,
                ),
                const Divider(height: 24),
                _SidebarItem(
                  label: 'Profile',
                  icon: Icons.person_outline,
                  selected: _destination == _StaffDestination.profile,
                  onTap: () => choose(_StaffDestination.profile),
                ),
                _SidebarItem(
                  label: 'Market',
                  icon: Icons.storefront_outlined,
                  selected: _destination == _StaffDestination.market,
                  onTap: () => choose(_StaffDestination.market),
                ),
                _SidebarItem(
                  label: 'Transportation',
                  icon: Icons.local_shipping_outlined,
                  selected: _destination == _StaffDestination.transport,
                  onTap: () => choose(_StaffDestination.transport),
                ),
                _SidebarItem(
                  label: 'General settings',
                  icon: Icons.settings_outlined,
                  selected: _destination == _StaffDestination.settings,
                  onTap: () => choose(_StaffDestination.settings),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(10),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: .12),
                child: const Icon(Icons.person, color: AppColors.primary),
              ),
              title: Text(
                AuthService.instance.staffDisplayName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: const Text('Staff account'),
              onTap: () => choose(_StaffDestination.profile),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 820;
      return Scaffold(
        appBar: AppBar(
          leading: desktop
              ? null
              : Builder(
                  builder: (context) => IconButton(
                    tooltip: 'Open staff menu',
                    onPressed: () => Scaffold.of(context).openDrawer(),
                    icon: const Icon(Icons.menu),
                  ),
                ),
          title: Text(_title),
          actions: [
            TextButton.icon(
              onPressed: _openUserApp,
              icon: const Icon(Icons.open_in_new),
              label: const Text('User app'),
            ),
            IconButton(
              tooltip: 'Sign out',
              onPressed: _signOut,
              icon: const Icon(Icons.logout),
            ),
            const SizedBox(width: 8),
          ],
        ),
        drawer: desktop
            ? null
            : Drawer(
                width: 270,
                child: SafeArea(child: _sidebar(drawer: true)),
              ),
        body: desktop
            ? Row(
                children: [
                  SizedBox(width: 248, child: _sidebar()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _page()),
                ],
              )
            : _page(),
      );
    },
  );
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: compact ? 2 : 4),
    child: ListTile(
      dense: compact,
      minLeadingWidth: 22,
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      selected: selected,
      selectedTileColor: AppColors.primary.withValues(alpha: .12),
      selectedColor: AppColors.primary,
      leading: Icon(icon, size: compact ? 19 : 21),
      title: Text(
        label,
        style: TextStyle(
          fontSize: compact ? 13 : 14,
          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
      onTap: onTap,
    ),
  );
}
