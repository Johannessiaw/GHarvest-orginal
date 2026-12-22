import 'package:flutter/material.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/screens/transport/transport_map_screen.dart';

class MapExplorerScreen extends StatelessWidget {
  const MapExplorerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return TransportMapScreen(
      transportType: ghanaTransportTypes[0],
    );
  }
}
