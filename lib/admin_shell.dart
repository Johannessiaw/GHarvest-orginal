import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/notification_screen.dart';
import 'package:gharvest/signin_screen.dart';
import 'package:gharvest/staff_account_screen.dart';

class AdminShellScreen extends StatefulWidget {
  const AdminShellScreen({super.key});

  @override
  State<AdminShellScreen> createState() => _AdminShellScreenState();
}

class _AdminShellScreenState extends State<AdminShellScreen> {
  int _selectedIndex = 0;

  void _signOut() {
    AuthService.instance.signOut();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const SignInScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      const _StaffOverview(),
      const _StaffManagement(),
      const _StaffSupport(),
      const StaffAccountScreen(),
    ];
    return Scaffold(
      appBar: AppBar(
        title: const Text('GHarvest Staff Control'),
        actions: [
          IconButton(
            tooltip: 'Send announcement',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationScreen()),
            ),
            icon: const Icon(Icons.campaign_outlined),
          ),
          IconButton(
            tooltip: 'Sign out',
            onPressed: _signOut,
            icon: const Icon(Icons.logout),
          ),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'Overview',
          ),
          NavigationDestination(
            icon: Icon(Icons.manage_accounts_outlined),
            selectedIcon: Icon(Icons.manage_accounts),
            label: 'Manage',
          ),
          NavigationDestination(
            icon: Icon(Icons.support_agent_outlined),
            selectedIcon: Icon(Icons.support_agent),
            label: 'Support',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Account',
          ),
        ],
      ),
    );
  }
}

class _StaffOverview extends StatelessWidget {
  const _StaffOverview();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              colors: [Color(0xFF195B40), Color(0xFF2D8060)],
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Welcome back, ${AuthService.instance.staffDisplayName}',
                style: text.headlineSmall?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Everything happening across users, marketplace, transport and support is available here.',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: const [
            _Metric(
              icon: Icons.people_alt_outlined,
              label: 'Active users',
              value: '312',
            ),
            _Metric(
              icon: Icons.storefront_outlined,
              label: 'Listings',
              value: '148',
            ),
            _Metric(
              icon: Icons.local_shipping_outlined,
              label: 'Transport routes',
              value: '126',
            ),
            _Metric(
              icon: Icons.pending_actions_outlined,
              label: 'Open cases',
              value: '18',
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          'Live operations',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        const _OperationTile(
          icon: Icons.verified_user_outlined,
          title: 'Verification queue',
          detail: '7 farmer identities waiting for review',
        ),
        const _OperationTile(
          icon: Icons.report_outlined,
          title: 'Marketplace reports',
          detail: '3 listings need moderation',
        ),
        const _OperationTile(
          icon: Icons.support_agent_outlined,
          title: 'User support',
          detail: '18 conversations need attention',
        ),
        const _OperationTile(
          icon: Icons.notifications_active_outlined,
          title: 'Announcements',
          detail: 'Staff can publish updates to every user',
        ),
      ],
    );
  }
}

class _StaffManagement extends StatelessWidget {
  const _StaffManagement();

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        'User accounts',
        'View users, verify identities and suspend unsafe accounts.',
        Icons.group_outlined,
      ),
      (
        'Marketplace',
        'Approve listings, remove reports and manage categories.',
        Icons.storefront_outlined,
      ),
      (
        'Transport network',
        'Verify providers, routes, vehicles and fares.',
        Icons.route_outlined,
      ),
      (
        'Content & reels',
        'Publish community updates and moderate user posts.',
        Icons.video_library_outlined,
      ),
      (
        'Payments',
        'Review pending settlements and resolve disputes.',
        Icons.payments_outlined,
      ),
      (
        'App settings',
        'Configure announcements and service availability.',
        Icons.tune_outlined,
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Management centre',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Control the active operations of the GHarvest platform.',
          style: TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        ...actions.map(
          (action) => Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              contentPadding: const EdgeInsets.all(14),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.primary.withValues(alpha: 0.14),
                child: Icon(action.$3, color: AppColors.primary),
              ),
              title: Text(
                action.$1,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  action.$2,
                  style: const TextStyle(fontSize: 15, height: 1.35),
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
        ),
      ],
    );
  }
}

class _StaffSupport extends StatelessWidget {
  const _StaffSupport();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'User support',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Help users and keep their account conversations moving.',
          style: TextStyle(fontSize: 16),
        ),
        const SizedBox(height: 16),
        const _OperationTile(
          icon: Icons.chat_bubble_outline,
          title: 'Ama K. - account help',
          detail: 'Needs help updating a phone number',
        ),
        const _OperationTile(
          icon: Icons.chat_bubble_outline,
          title: 'Kojo Farms - order issue',
          detail: 'Payment has not been confirmed',
        ),
        const _OperationTile(
          icon: Icons.chat_bubble_outline,
          title: 'Mensa Transport - verification',
          detail: 'Vehicle documents are ready to review',
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute(builder: (_) => const NotificationScreen())),
          icon: const Icon(Icons.campaign_outlined),
          label: const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Text(
              'Send an app-wide notification',
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      ],
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric({required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.accent),
            const Spacer(),
            Text(
              value,
              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
            ),
            Text(
              label,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OperationTile extends StatelessWidget {
  const _OperationTile({
    required this.icon,
    required this.title,
    required this.detail,
  });
  final IconData icon;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.accent.withValues(alpha: 0.16),
          child: Icon(icon, color: AppColors.accent),
        ),
        title: Text(
          title,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            detail,
            style: const TextStyle(fontSize: 14, height: 1.35),
          ),
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }
}
