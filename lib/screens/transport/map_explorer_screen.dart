import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/screens/transport/driver_tracking_screen.dart';
import 'package:gharvest/screens/transport/register_transport_screen.dart';
import 'package:gharvest/screens/transport/transport_type_screen.dart';
import 'package:gharvest/widgets/map_landing_background.dart';

class MapExplorerScreen extends StatelessWidget {
  const MapExplorerScreen({super.key});

  void _openPage(BuildContext context, Widget page) {
    Navigator.of(
      context,
    ).push(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: MapLandingBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                Text(
                  'Move with GHarvest',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: AppColors.primary,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Find transport, drive with GHarvest, or register your vehicle.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: AppColors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 32),
                _MapActionButton(
                  icon: Icons.search,
                  label: 'Seek means of transport',
                  onPressed: () =>
                      _openPage(context, const TransportTypeScreen()),
                ),
                const SizedBox(height: 14),
                _MapActionButton(
                  icon: Icons.drive_eta_outlined,
                  label: 'Let’s Drive',
                  onPressed: () =>
                      _openPage(context, const DriverTrackingScreen()),
                ),
                const SizedBox(height: 14),
                _MapActionButton(
                  icon: Icons.app_registration,
                  label: 'Register means of transport',
                  onPressed: () =>
                      _openPage(context, const RegisterTransportScreen()),
                ),
                const Spacer(),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapActionButton extends StatelessWidget {
  const _MapActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    onPressed: onPressed,
    icon: Icon(icon),
    label: Text(label, textAlign: TextAlign.center),
    style: FilledButton.styleFrom(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.primary,
      minimumSize: const Size.fromHeight(62),
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      elevation: 3,
    ),
  );
}
