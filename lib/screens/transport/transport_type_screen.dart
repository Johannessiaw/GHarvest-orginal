import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/screens/transport/driver_tracking_screen.dart';
import 'package:gharvest/screens/transport/transport_map_screen.dart';
import 'package:latlong2/latlong.dart';

/// Screen showing all transport types available in Ghana.
class TransportTypeScreen extends StatelessWidget {
  const TransportTypeScreen({
    super.key,
    this.initialOrigin,
    this.initialDestination,
    this.originLabel,
    this.destinationLabel,
  });

  final LatLng? initialOrigin;
  final LatLng? initialDestination;
  final String? originLabel;
  final String? destinationLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Transport in Ghana'),
        backgroundColor: theme.colorScheme.primary,
        foregroundColor: theme.colorScheme.onPrimary,
        actions: [
          IconButton(
            tooltip: 'Driver location sharing',
            icon: const Icon(Icons.my_location),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const DriverTrackingScreen()),
              );
            },
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.all(20),
        itemCount: ghanaTransportTypes.length,
        separatorBuilder: (_, _) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final type = ghanaTransportTypes[index];
          return _TransportTypeCard(
            type: type,
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => TransportMapScreen(
                    transportType: type,
                    initialOrigin: initialOrigin,
                    initialDestination: initialDestination,
                    originLabel: originLabel,
                    destinationLabel: destinationLabel,
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _TransportTypeCard extends StatelessWidget {
  const _TransportTypeCard({required this.type, required this.onTap});

  final GhanaTransportType type;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(18),
      elevation: 1,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(type.icon, color: AppColors.primary, size: 30),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      type.name,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      type.description,
                      style: TextStyle(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontSize: 13,
                        height: 1.4,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _MiniTag(
                          icon: Icons.speed,
                          label: '${type.avgSpeedKmh.round()} km/h',
                        ),
                        const SizedBox(width: 10),
                        _MiniTag(
                          icon: Icons.inventory_2_outlined,
                          label: type.capacity,
                        ),
                        const SizedBox(width: 10),
                        _MiniTag(
                          icon: Icons.payments_outlined,
                          label:
                              'GH₵${type.farePerKmGhc.toStringAsFixed(1)}/km',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: AppColors.accent, size: 13),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: AppColors.secondary,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
