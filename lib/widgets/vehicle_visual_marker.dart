import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

class VehicleVisualMarker extends StatelessWidget {
  const VehicleVisualMarker({
    super.key,
    required this.vehicleType,
    required this.zoom,
    required this.selected,
    required this.onTap,
  });

  final String vehicleType;
  final double zoom;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (zoom < 12) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
      );
    }

    if (zoom < 16 || !selected) {
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 46,
          height: 46,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: theme.colorScheme.primary, width: 2),
            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 7)],
          ),
          child: Icon(
            _iconForVehicle(vehicleType),
            color: theme.colorScheme.primary,
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 96,
        height: 96,
        child: ModelViewer(
          src: _assetForVehicle(vehicleType),
          alt: '${_labelForVehicle(vehicleType)} 3D vehicle',
          ar: false,
          autoRotate: false,
          cameraControls: false,
          disablePan: true,
          disableZoom: true,
          shadowIntensity: 0.5,
          exposure: 1.0,
        ),
      ),
    );
  }

  IconData _iconForVehicle(String type) => switch (type) {
    'okada' => Icons.two_wheeler,
    'aboboya' => Icons.electric_rickshaw,
    'pickup' => Icons.local_shipping_outlined,
    'cargo' || 'truck' => Icons.fire_truck,
    _ => Icons.directions_car,
  };

  String _assetForVehicle(String type) => switch (type) {
    'okada' => 'assets/models/motorcycle.glb',
    'aboboya' => 'assets/models/aboboyaa.glb',
    'pickup' => 'assets/models/pickup.glb',
    'cargo' || 'truck' => 'assets/models/truck.glb',
    _ => 'assets/models/pickup.glb',
  };

  String _labelForVehicle(String type) => switch (type) {
    'okada' => 'Motorcycle',
    'aboboya' => 'Aboboyaa',
    'pickup' => 'Pickup',
    'cargo' || 'truck' => 'Truck',
    _ => 'Vehicle',
  };
}
