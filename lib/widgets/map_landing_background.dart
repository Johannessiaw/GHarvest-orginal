import 'package:flutter/material.dart';

/// Shows the local map image behind the transport choices.
class MapLandingBackground extends StatelessWidget {
  const MapLandingBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/images/map.jpg',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: isDark
                  ? [
                      Colors.black.withValues(alpha: 0.28),
                      Colors.black.withValues(alpha: 0.18),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.66),
                      Colors.white.withValues(alpha: 0.50),
                    ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
        ),
        child,
      ],
    );
  }
}
