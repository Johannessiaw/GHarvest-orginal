import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/state/theme_controller.dart';
import 'package:gharvest/services/location_service.dart';

/// Activity tab — hosts recent activity plus a single "Settings" button that
/// pops up all app settings (appearance, location, notifications) in a
/// professional, interactive settings panel.
class SettingsHubScreen extends StatefulWidget {
  const SettingsHubScreen({super.key});

  @override
  State<SettingsHubScreen> createState() => _SettingsHubScreenState();
}

class _SettingsHubScreenState extends State<SettingsHubScreen> {
  bool _notificationsEnabled = true;
  String _locationStatus = 'Not requested yet';

  Future<void> _requestLocation() async {
    final loc = await LocationService.instance.getCurrentLocation();
    if (!mounted) return;
    final latitude = loc?.latitude;
    final longitude = loc?.longitude;
    setState(() {
      _locationStatus =
          LocationService.instance.permissionGranted &&
              latitude != null &&
              longitude != null
          ? 'Location granted (${latitude.toStringAsFixed(3)}, '
                '${longitude.toStringAsFixed(3)})'
          : 'Location unavailable. Enable GPS or check app permissions.';
    });
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(_locationStatus)));
  }

  /// Opens the interactive settings panel (bottom sheet) with every app
  /// setting in one professional, scrollable list.
  Future<void> _openSettings() async {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => DraggableScrollableSheet(
        initialChildSize: 0.74,
        minChildSize: 0.5,
        maxChildSize: 0.96,
        expand: false,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              // ── Drag handle + title ──
              Center(
                child: Container(
                  width: 44,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
              const Row(
                children: [
                  Icon(Icons.settings, color: AppColors.primary, size: 24),
                  SizedBox(width: 10),
                  Text(
                    'Settings',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Everything you need to control the app in one place.',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 22),

              // ── Appearance ──
              const _SettingsSectionHeader(
                icon: Icons.palette_outlined,
                title: 'Appearance',
              ),
              const SizedBox(height: 10),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Consumer<ThemeController>(
                  builder: (context, tc, _) {
                    final dark = tc.isDark;
                    return SwitchListTile(
                      secondary: Icon(
                        dark ? Icons.dark_mode : Icons.light_mode,
                        color: AppColors.primary,
                      ),
                      title: const Text('Dark mode'),
                      subtitle: Text(
                        dark
                            ? 'Dark theme is active across the app'
                            : 'Light theme is active across the app',
                      ),
                      value: dark,
                      activeThumbColor: AppColors.primary,
                      onChanged: (_) => tc.toggle(),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),

              // ── Location ──
              const _SettingsSectionHeader(
                icon: Icons.location_on_outlined,
                title: 'Location',
              ),
              const SizedBox(height: 10),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: ListTile(
                  leading: const Icon(
                    Icons.my_location,
                    color: AppColors.primary,
                  ),
                  title: const Text('Current location'),
                  subtitle: Text(_locationStatus),
                  trailing: TextButton(
                    onPressed: _requestLocation,
                    child: const Text('Request'),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // ── Notifications ──
              const _SettingsSectionHeader(
                icon: Icons.notifications_outlined,
                title: 'Notifications',
              ),
              const SizedBox(height: 10),
              Card(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(18),
                ),
                child: SwitchListTile(
                  secondary: const Icon(
                    Icons.notifications_active_outlined,
                    color: AppColors.primary,
                  ),
                  title: const Text('Push notifications'),
                  subtitle: const Text('Weather, market and rider alerts'),
                  value: _notificationsEnabled,
                  activeThumbColor: AppColors.primary,
                  onChanged: (v) => setState(() => _notificationsEnabled = v),
                ),
              ),
              const SizedBox(height: 20),

              // ── Done button ──
              FilledButton.icon(
                onPressed: () => Navigator.pop(context),
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.check),
                label: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text(
          'Activity',
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 6),
        Text(
          'Track your farm updates and manage the app from one place.',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 24),

        // ── Single "Settings" button — pops up all settings ──
        Material(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(20),
          elevation: 4,
          shadowColor: AppColors.primary.withValues(alpha: 0.4),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: _openSettings,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: const Icon(
                      Icons.settings,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                  const SizedBox(width: 18),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Settings',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Appearance · Location · Notifications',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // ── Recent activity ──
        const _SectionHeader(icon: Icons.timeline, title: 'Recent activity'),
        const SizedBox(height: 10),
        ...sampleActivities.map(
          (activity) => Card(
            margin: const EdgeInsets.only(bottom: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            child: ListTile(
              leading: const Icon(Icons.check_circle, color: AppColors.primary),
              title: Text(
                activity.title,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(activity.subtitle),
              trailing: Text(
                activity.timestamp,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _SettingsSectionHeader extends StatelessWidget {
  const _SettingsSectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: AppColors.primary, size: 20),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
