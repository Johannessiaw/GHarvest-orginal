import 'dart:math';

import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';

/// Static Ghana railway-map background for the transportation landing page.
class MapLandingBackground extends StatelessWidget {
  const MapLandingBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: isDark
                    ? const [Color(0xFF10281E), Color(0xFF1A3328)]
                    : const [Color(0xFFF4F8F1), Color(0xFFE9F0E8)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: CustomPaint(painter: _GhanaRailMapPainter(isDark)),
        ),
        child,
      ],
    );
  }
}

class _GhanaRailMapPainter extends CustomPainter {
  const _GhanaRailMapPainter(this.isDark);

  final bool isDark;

  @override
  void paint(Canvas canvas, Size size) {
    final route = Paint()
      ..color = (isDark ? AppColors.darkAccent : AppColors.primary).withValues(
        alpha: isDark ? 0.52 : 0.28,
      )
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke;
    final secondary = Paint()
      ..color = (isDark ? AppColors.darkMuted : AppColors.muted).withValues(
        alpha: 0.20,
      )
      ..strokeWidth = 1.5;
    final station = Paint()
      ..color = isDark ? AppColors.darkAccent : AppColors.accent
      ..style = PaintingStyle.fill;

    final stations = <Offset>[
      Offset(size.width * 0.14, size.height * 0.76),
      Offset(size.width * 0.28, size.height * 0.69),
      Offset(size.width * 0.41, size.height * 0.58),
      Offset(size.width * 0.54, size.height * 0.48),
      Offset(size.width * 0.68, size.height * 0.36),
      Offset(size.width * 0.82, size.height * 0.25),
    ];
    final path = Path()..moveTo(stations.first.dx, stations.first.dy);
    for (final stationPoint in stations.skip(1)) {
      path.quadraticBezierTo(
        (path.getBounds().right + stationPoint.dx) / 2,
        stationPoint.dy,
        stationPoint.dx,
        stationPoint.dy,
      );
    }
    canvas.drawPath(path, route);

    for (var index = 0; index < stations.length; index++) {
      canvas.drawCircle(stations[index], index == 3 ? 7 : 5, station);
      canvas.drawCircle(stations[index], 11, secondary);
    }

    final eastWest = Path()
      ..moveTo(size.width * 0.12, size.height * 0.38)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.48,
        size.width * 0.88,
        size.height * 0.62,
      );
    canvas.drawPath(eastWest, secondary);

    final border = Paint()
      ..color = (isDark ? Colors.white : AppColors.primary).withValues(
        alpha: 0.09,
      )
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (var index = 0; index < 8; index++) {
      final dx = size.width * (0.08 + index * 0.13);
      canvas.drawArc(
        Rect.fromCenter(
          center: Offset(dx, size.height * 0.52),
          width: 150,
          height: 260,
        ),
        -pi * 0.6,
        pi * 1.2,
        false,
        border,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GhanaRailMapPainter oldDelegate) =>
      oldDelegate.isDark != isDark;
}
