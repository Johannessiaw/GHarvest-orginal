import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/auth_service.dart';
import 'package:gharvest/data_models.dart';
import 'package:gharvest/models/community_models.dart';
import 'package:gharvest/models/marketplace_models.dart';
import 'package:gharvest/services/staff_operations_service.dart';
import 'package:gharvest/staff_account_screen.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/state/theme_controller.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:provider/provider.dart';

class StaffDashboardPage extends StatelessWidget {
  const StaffDashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month);
    final orders = controller.orderHistory;
    final monthlyOrders = orders
        .where((order) => !order.createdAt.isBefore(monthStart))
        .toList();
    final deliveredOrders = monthlyOrders
        .where((order) => order.status == OrderStatus.delivered)
        .toList();
    final cancelledOrders = monthlyOrders
        .where((order) => order.status == OrderStatus.cancelled)
        .toList();
    final listings = controller.allListings
        .where((item) => item.isAvailable)
        .toList();
    final mappedListings = listings
        .map((item) => (item: item, point: _locationFor(item)))
        .where((entry) => entry.point != null)
        .toList();
    final revenueTrend = List<double>.generate(7, (index) {
      final date = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(Duration(days: 6 - index));
      return deliveredOrders
          .where(
            (order) =>
                order.createdAt.year == date.year &&
                order.createdAt.month == date.month &&
                order.createdAt.day == date.day,
          )
          .fold<double>(0, (total, order) => total + order.total);
    });
    final activeSellers = listings
        .map((item) => item.sellerName.trim().toLowerCase())
        .where((name) => name.isNotEmpty)
        .toSet()
        .length;

    final metrics = [
      _StaffHomeMetricData(
        icon: Icons.groups_rounded,
        label: 'Registered users',
        value: '${AuthService.instance.userDirectory.length}',
        note: 'Accounts saved on this device',
        accent: _StaffHomeColors.emerald,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const StaffMetricDetailPage(
              title: 'Registered users',
              detail:
                  'Only user accounts saved on this device are counted. The standalone app has no shared user directory.',
            ),
          ),
        ),
      ),
      _StaffHomeMetricData(
        icon: Icons.account_balance_wallet_rounded,
        label: 'Monthly revenue',
        value: '₵ ${_money(_total(deliveredOrders))}',
        note: 'Delivered orders this month · trend shows 7 days',
        accent: _StaffHomeColors.emerald,
        sparkline: revenueTrend,
        onTap: () => _openOrderDetails(
          context,
          'Delivered orders this month',
          deliveredOrders,
        ),
      ),
      _StaffHomeMetricData(
        icon: Icons.trending_down_rounded,
        label: 'Monthly loss',
        value: 'Not tracked',
        note: 'No refund or loss ledger is connected',
        accent: _StaffHomeColors.coral,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => StaffMetricDetailPage(
              title: 'Monthly loss',
              detail:
                  'The standalone app does not record financial losses or refunds. ${cancelledOrders.length} canceled orders this month are not treated as losses.',
            ),
          ),
        ),
      ),
      _StaffHomeMetricData(
        icon: Icons.agriculture_rounded,
        label: 'Sellers with listings',
        value: '$activeSellers',
        note: 'Unique sellers with available local listings',
        accent: _StaffHomeColors.gold,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => const StaffMetricDetailPage(
              title: 'Sellers with listings',
              detail:
                  'This counts unique seller names on available listings stored on this device. It is not a global count of active farmers.',
            ),
          ),
        ),
      ),
    ];

    return ColoredBox(
      color: _StaffHomeColors.background,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final padding = width < 600 ? 16.0 : 24.0;
          return SingleChildScrollView(
            padding: EdgeInsets.all(padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Home Dashboard - Staff Overview',
                        style: TextStyle(
                          color: _StaffHomeColors.textPrimary,
                          fontSize: 22,
                          fontWeight: FontWeight.w600,
                          letterSpacing: .3,
                        ),
                      ),
                    ),
                    if (width > 650) const _StaffHomeLocalBadge(),
                  ],
                ),
                if (width <= 650) ...[
                  const SizedBox(height: 10),
                  const _StaffHomeLocalBadge(),
                ],
                const SizedBox(height: 20),
                _StaffHomeMetricGrid(metrics: metrics),
                const SizedBox(height: 20),
                if (width >= 1120)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 5,
                        child: _StaffRecentPurchasesCard(
                          orders: orders.take(8).toList(),
                          onViewAll: () => _openOrderDetails(
                            context,
                            'Recent purchases',
                            orders,
                          ),
                        ),
                      ),
                      const SizedBox(width: 20),
                      Expanded(
                        flex: 5,
                        child: Column(
                          children: [
                            _StaffGhanaMapCard(
                              listings: mappedListings,
                              onListingTap: _showListing,
                            ),
                            const SizedBox(height: 20),
                            _StaffTopProduceCard(listings: listings),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  _StaffRecentPurchasesCard(
                    orders: orders.take(8).toList(),
                    onViewAll: () =>
                        _openOrderDetails(context, 'Recent purchases', orders),
                  ),
                  const SizedBox(height: 20),
                  _StaffGhanaMapCard(
                    listings: mappedListings,
                    onListingTap: _showListing,
                  ),
                  const SizedBox(height: 20),
                  _StaffTopProduceCard(listings: listings),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  static LatLng? _locationFor(MarketplaceItem item) {
    if (item.latitude != null && item.longitude != null) {
      return LatLng(item.latitude!, item.longitude!);
    }
    final location = item.location.toLowerCase();
    const towns = <String, LatLng>{
      'accra': LatLng(5.6037, -0.1870),
      'kumasi': LatLng(6.6885, -1.6244),
      'techiman': LatLng(7.5833, -1.9333),
      'tamale': LatLng(9.4034, -0.8424),
      'takoradi': LatLng(4.9016, -1.7831),
      'cape coast': LatLng(5.1053, -1.2466),
      'sunnyani': LatLng(7.3399, -2.3268),
      'koforidua': LatLng(6.0941, -0.2591),
      'ho': LatLng(6.6008, 0.4713),
    };
    for (final town in towns.entries) {
      if (location.contains(town.key)) return town.value;
    }
    return null;
  }

  static double _total(List<Order> orders) =>
      orders.fold<double>(0, (total, order) => total + order.total);

  static String _money(double amount) => amount.toStringAsFixed(2);

  static void _openOrderDetails(
    BuildContext context,
    String title,
    List<Order> orders,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => StaffOrderMetricPage(title: title, orders: orders),
      ),
    );
  }

  static void _showListing(BuildContext context, MarketplaceItem item) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(item.title),
        content: Text(
          '${item.sellerName}\n${item.location}\n${item.stockAvailable} ${item.unit} available',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _StaffHomeColors {
  static const background = Color(0xFF11161D);
  static const card = Color(0xFF1A222D);
  static const border = Color(0xFF2A3544);
  static const textPrimary = Color(0xFFF3F4F6);
  static const textSecondary = Color(0xFF9CA3AF);
  static const emerald = Color(0xFF22C55E);
  static const gold = Color(0xFFEAB308);
  static const coral = Color(0xFFEF4444);
  static const cocoa = Color(0xFF9A4D2E);
  static const olive = Color(0xFF65A30D);
  static const slateBlue = Color(0xFF475569);
}

class _StaffHomeMetricData {
  const _StaffHomeMetricData({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    required this.accent,
    required this.onTap,
    this.sparkline,
  });

  final IconData icon;
  final String label;
  final String value;
  final String note;
  final Color accent;
  final VoidCallback onTap;
  final List<double>? sparkline;
}

class _StaffHomeLocalBadge extends StatelessWidget {
  const _StaffHomeLocalBadge();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: _StaffHomeColors.gold.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: _StaffHomeColors.gold.withValues(alpha: .35)),
    ),
    child: const Text(
      'DEVICE-LOCAL DATA',
      style: TextStyle(
        color: _StaffHomeColors.gold,
        fontSize: 10,
        fontWeight: FontWeight.w700,
        letterSpacing: .5,
      ),
    ),
  );
}

class _StaffHomeMetricGrid extends StatelessWidget {
  const _StaffHomeMetricGrid({required this.metrics});

  final List<_StaffHomeMetricData> metrics;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = constraints.maxWidth >= 1200
          ? 4
          : constraints.maxWidth >= 580
          ? 2
          : 1;
      return GridView.builder(
        itemCount: metrics.length,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: columns == 4
              ? 1.5
              : columns == 2
              ? 1.75
              : 2.4,
        ),
        itemBuilder: (context, index) =>
            _StaffHomeMetricCard(metric: metrics[index]),
      );
    },
  );
}

class _StaffHomeMetricCard extends StatelessWidget {
  const _StaffHomeMetricCard({required this.metric});

  final _StaffHomeMetricData metric;

  @override
  Widget build(BuildContext context) => Material(
    color: _StaffHomeColors.card,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: metric.onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _StaffHomeColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: metric.accent.withValues(alpha: .14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(metric.icon, color: metric.accent, size: 21),
                ),
                const Spacer(),
                const Icon(
                  Icons.arrow_outward,
                  color: _StaffHomeColors.textSecondary,
                  size: 16,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              metric.label,
              style: const TextStyle(
                color: _StaffHomeColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              metric.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: _StaffHomeColors.textPrimary,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Expanded(
              child: Align(
                alignment: Alignment.bottomLeft,
                child: metric.sparkline == null
                    ? Text(
                        metric.note,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _StaffHomeColors.textSecondary,
                          fontSize: 10,
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            metric.note,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: _StaffHomeColors.textSecondary,
                              fontSize: 10,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Expanded(
                            child: CustomPaint(
                              size: Size.infinite,
                              painter: _StaffSparklinePainter(
                                values: metric.sparkline!,
                                color: metric.accent,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _StaffSparklinePainter extends CustomPainter {
  const _StaffSparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.length < 2 || size.isEmpty) return;
    final minValue = values.reduce((a, b) => a < b ? a : b);
    final maxValue = values.reduce((a, b) => a > b ? a : b);
    final range = (maxValue - minValue).abs();
    final path = Path();
    for (var index = 0; index < values.length; index++) {
      final x = size.width * index / (values.length - 1);
      final normalized = range == 0 ? .5 : (values[index] - minValue) / range;
      final y = size.height - (normalized * (size.height - 4)) - 2;
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, linePaint);
    final areaPath = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(areaPath, Paint()..color = color.withValues(alpha: .12));
  }

  @override
  bool shouldRepaint(covariant _StaffSparklinePainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.color != color;
}

class _StaffDashboardCard extends StatelessWidget {
  const _StaffDashboardCard({required this.child, this.padding = 16});

  final Widget child;
  final double padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.all(padding),
    decoration: BoxDecoration(
      color: _StaffHomeColors.card,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: _StaffHomeColors.border),
    ),
    child: child,
  );
}

class _StaffRecentPurchasesCard extends StatelessWidget {
  const _StaffRecentPurchasesCard({
    required this.orders,
    required this.onViewAll,
  });

  final List<Order> orders;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) => _StaffDashboardCard(
    padding: 18,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Recent Purchases & Transactions',
                style: TextStyle(
                  color: _StaffHomeColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(onPressed: onViewAll, child: const Text('View all')),
          ],
        ),
        if (orders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Text(
              'No purchases have been recorded on this device yet.',
              style: TextStyle(color: _StaffHomeColors.textSecondary),
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowHeight: 38,
              dataRowMinHeight: 52,
              dataRowMaxHeight: 62,
              columnSpacing: 20,
              horizontalMargin: 8,
              dividerThickness: .6,
              headingTextStyle: const TextStyle(
                color: _StaffHomeColors.textSecondary,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              columns: const [
                DataColumn(label: Text('ORDER')),
                DataColumn(label: Text('SELLER / FARMER')),
                DataColumn(label: Text('PRODUCE')),
                DataColumn(label: Text('QTY')),
                DataColumn(label: Text('VALUE (₵)')),
                DataColumn(label: Text('STATUS')),
              ],
              rows: orders.map((order) {
                final sellers = order.items
                    .map((line) => line.item.sellerName.trim())
                    .where((name) => name.isNotEmpty)
                    .toSet()
                    .join(', ');
                final produce = order.items
                    .map((line) => line.item.title)
                    .toSet()
                    .join(', ');
                final quantity = order.items.fold<int>(
                  0,
                  (total, line) => total + line.quantity,
                );
                final statusColor = order.status == OrderStatus.delivered
                    ? _StaffHomeColors.emerald
                    : order.status == OrderStatus.cancelled
                    ? _StaffHomeColors.coral
                    : _StaffHomeColors.gold;
                return DataRow(
                  cells: [
                    DataCell(
                      Text(
                        order.id,
                        style: const TextStyle(
                          color: _StaffHomeColors.textSecondary,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        sellers.isEmpty ? 'Not recorded' : sellers,
                        style: const TextStyle(
                          color: _StaffHomeColors.textPrimary,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    DataCell(
                      SizedBox(
                        width: 120,
                        child: Text(
                          produce,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: _StaffHomeColors.textSecondary,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        '$quantity',
                        style: const TextStyle(
                          color: _StaffHomeColors.textPrimary,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        order.total.toStringAsFixed(2),
                        style: const TextStyle(
                          color: _StaffHomeColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: statusColor.withValues(alpha: .13),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: statusColor.withValues(alpha: .35),
                          ),
                        ),
                        child: Text(
                          order.status.label,
                          style: TextStyle(
                            color: statusColor,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
      ],
    ),
  );
}

class _StaffGhanaMapCard extends StatefulWidget {
  const _StaffGhanaMapCard({
    required this.listings,
    required this.onListingTap,
  });

  final List<({MarketplaceItem item, LatLng? point})> listings;
  final void Function(BuildContext, MarketplaceItem) onListingTap;

  @override
  State<_StaffGhanaMapCard> createState() => _StaffGhanaMapCardState();
}

class _StaffGhanaMapCardState extends State<_StaffGhanaMapCard> {
  final MapController _mapController = MapController();
  double _zoom = 6.3;

  static const _center = LatLng(7.9465, -1.0232);
  static final _bounds = LatLngBounds(
    const LatLng(4.6, -3.4),
    const LatLng(11.3, 1.3),
  );
  static const _illustrativeHubs = [
    (name: 'Accra', point: LatLng(5.6037, -0.1870)),
    (name: 'Takoradi', point: LatLng(4.9340, -1.7137)),
    (name: 'Techiman', point: LatLng(7.5897, -1.9344)),
    (name: 'Wa', point: LatLng(10.0601, -2.5099)),
  ];

  void _zoomBy(double change) {
    setState(() => _zoom = (_zoom + change).clamp(5.5, 12.0));
    _mapController.move(_mapController.camera.center, _zoom);
  }

  @override
  Widget build(BuildContext context) => _StaffDashboardCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Farmer & Produce Location Map',
          style: TextStyle(
            color: _StaffHomeColors.textPrimary,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 12),
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: SizedBox(
            height: 260,
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: _zoom,
                    cameraConstraint: CameraConstraint.contain(bounds: _bounds),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://{s}.basemaps.cartocdn.com/dark_all/{z}/{x}/{y}{r}.png',
                      subdomains: const ['a', 'b', 'c', 'd'],
                      userAgentPackageName: 'com.gharvest.dashboard',
                    ),
                    MarkerLayer(
                      markers: [
                        ...widget.listings.map((entry) {
                          return Marker(
                            point: entry.point!,
                            width: 20,
                            height: 20,
                            child: GestureDetector(
                              onTap: () =>
                                  widget.onListingTap(context, entry.item),
                              child: Container(
                                decoration: BoxDecoration(
                                  color: _StaffHomeColors.emerald,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: _StaffHomeColors.emerald
                                          .withValues(alpha: .55),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                        ..._illustrativeHubs.map(
                          (hub) => Marker(
                            point: hub.point,
                            width: 24,
                            height: 24,
                            child: Tooltip(
                              message: 'Illustrative hub: ${hub.name}',
                              child: const Icon(
                                Icons.star_rounded,
                                color: _StaffHomeColors.gold,
                                size: 22,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: _StaffHomeColors.background.withValues(alpha: .9),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: _StaffHomeColors.border),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StaffMapLegend(
                          color: _StaffHomeColors.emerald,
                          label: 'Seller listings',
                        ),
                        SizedBox(height: 5),
                        _StaffMapLegend(
                          color: _StaffHomeColors.gold,
                          label: 'Illustrative hubs',
                          isStar: true,
                        ),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    decoration: BoxDecoration(
                      color: _StaffHomeColors.textPrimary,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Column(
                      children: [
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Zoom in',
                          onPressed: () => _zoomBy(.7),
                          icon: const Icon(
                            Icons.add,
                            color: _StaffHomeColors.background,
                            size: 17,
                          ),
                        ),
                        const Divider(height: 1, color: Colors.black26),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Zoom out',
                          onPressed: () => _zoomBy(-.7),
                          icon: const Icon(
                            Icons.remove,
                            color: _StaffHomeColors.background,
                            size: 17,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          '${widget.listings.length} local listings mapped. Town pins are approximate; hub markers are illustrative only.',
          style: const TextStyle(
            color: _StaffHomeColors.textSecondary,
            fontSize: 10,
          ),
        ),
      ],
    ),
  );
}

class _StaffMapLegend extends StatelessWidget {
  const _StaffMapLegend({
    required this.color,
    required this.label,
    this.isStar = false,
  });

  final Color color;
  final String label;
  final bool isStar;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (isStar)
        Icon(Icons.star_rounded, color: color, size: 14)
      else
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      const SizedBox(width: 6),
      Text(
        label,
        style: const TextStyle(
          color: _StaffHomeColors.textPrimary,
          fontSize: 10,
        ),
      ),
    ],
  );
}

class _StaffTopProduceCard extends StatelessWidget {
  const _StaffTopProduceCard({required this.listings});

  final List<MarketplaceItem> listings;

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{};
    for (final listing in listings) {
      counts.update(listing.title, (count) => count + 1, ifAbsent: () => 1);
    }
    final topProduce = counts.entries.toList()
      ..sort((first, second) => second.value.compareTo(first.value));
    final topFive = topProduce.take(5).toList();
    final maxCount = topFive.isEmpty ? 1 : topFive.first.value;
    const colors = [
      _StaffHomeColors.cocoa,
      _StaffHomeColors.gold,
      _StaffHomeColors.slateBlue,
      _StaffHomeColors.olive,
      _StaffHomeColors.emerald,
    ];

    return _StaffDashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Top Produce Distribution',
            style: TextStyle(
              color: _StaffHomeColors.textPrimary,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ranked by available local listings',
            style: TextStyle(
              color: _StaffHomeColors.textSecondary,
              fontSize: 10,
            ),
          ),
          const SizedBox(height: 14),
          if (topFive.isEmpty)
            const Text(
              'No available listings to chart.',
              style: TextStyle(color: _StaffHomeColors.textSecondary),
            )
          else
            ...topFive.indexed.map((entry) {
              final (index, produce) = entry;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    SizedBox(
                      width: 110,
                      child: Text(
                        produce.key,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _StaffHomeColors.textSecondary,
                          fontSize: 11,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: produce.value / maxCount,
                          minHeight: 10,
                          backgroundColor: _StaffHomeColors.border,
                          valueColor: AlwaysStoppedAnimation<Color>(
                            colors[index % colors.length],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 30,
                      child: Text(
                        '${produce.value}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(
                          color: _StaffHomeColors.textPrimary,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class StaffMetricDetailPage extends StatelessWidget {
  const StaffMetricDetailPage({
    super.key,
    required this.title,
    required this.detail,
  });

  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: Padding(
      padding: const EdgeInsets.all(24),
      child: _EmptyCard(
        icon: Icons.analytics_outlined,
        title: title,
        detail: detail,
      ),
    ),
  );
}

class StaffOrderMetricPage extends StatelessWidget {
  const StaffOrderMetricPage({
    super.key,
    required this.title,
    required this.orders,
  });

  final String title;
  final List<Order> orders;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: orders.isEmpty
        ? const _EmptyCard(
            icon: Icons.receipt_long_outlined,
            title: 'No orders recorded for this period',
            detail: 'Orders completed on this device will appear here.',
          )
        : ListView(
            padding: const EdgeInsets.all(16),
            children: orders
                .map(
                  (order) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.receipt_long_outlined),
                      ),
                      title: Text(order.id),
                      subtitle: Text(
                        '${order.createdAt.toLocal()} • ${order.status.label}',
                      ),
                      trailing: Text('GH₵ ${order.total.toStringAsFixed(2)}'),
                    ),
                  ),
                )
                .toList(),
          ),
  );
}

class StaffHomePage extends StatefulWidget {
  const StaffHomePage({super.key});

  @override
  State<StaffHomePage> createState() => _StaffHomePageState();
}

class _StaffHomePageState extends State<StaffHomePage> {
  final _service = StaffOperationsService.instance;
  List<StaffContentEntry> _entries = [];
  List<CommunityPost> _communityPosts = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    try {
      final entries = await _service.loadContent();
      final posts = await _service.loadCommunityPosts();
      if (!mounted) return;
      setState(() {
        _entries = entries;
        _communityPosts = posts;
        _loadError = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = 'Could not load staff data: $error';
        _loading = false;
      });
    }
  }

  Future<void> _compose(String type) async {
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => StaffContentComposer(type: type)),
    );
    if (!mounted) return;
    if (published == true) {
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Published on this device and added to the app feed.'),
        ),
      );
    }
  }

  Future<void> _removePost(CommunityPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this community post?'),
        content: const Text(
          'It will be removed from the community feed saved on this device.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove post'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await _service.removeCommunityPost(post.id);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not remove post: $error')));
    }
  }

  Future<void> _deleteEntry(StaffContentEntry entry) async {
    try {
      await _service.deleteContent(entry.id);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not remove update: $error')),
      );
    }
  }

  Future<void> _removeModeratedPost(String id) async {
    try {
      await _service.removeCommunityPost(id);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not remove post: $error')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingCount = _communityPosts.length;
    return RefreshIndicator(
      onRefresh: _reload,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _StaffWelcomeCard(
            name: AuthService.instance.staffDisplayName,
            subtitle: 'Your operations workspace for the GHarvest community.',
          ),
          const SizedBox(height: 14),
          const _LocalModeNotice(),
          const SizedBox(height: 20),
          Text(
            'Quick actions',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 12),
          _ActionGrid(
            actions: [
              _StaffAction(
                title: 'Trending produce',
                subtitle: 'Publish a market highlight',
                icon: Icons.trending_up,
                onTap: () => _compose('trending'),
              ),
              _StaffAction(
                title: 'Outbreak alert',
                subtitle: 'Post a crop health warning',
                icon: Icons.warning_amber_rounded,
                onTap: () => _compose('outbreak'),
              ),
              _StaffAction(
                title: 'Community lesson',
                subtitle: 'Share trusted farming advice',
                icon: Icons.school_outlined,
                onTap: () => _compose('community'),
              ),
              _StaffAction(
                title: 'Moderate updates',
                subtitle: '$pendingCount saved posts to review',
                icon: Icons.fact_check_outlined,
                onTap: () => _showModeration(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Published by staff',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _reload,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          if (_loading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: CircularProgressIndicator(),
              ),
            )
          else if (_entries.isEmpty)
            const _EmptyCard(
              icon: Icons.campaign_outlined,
              title: 'Nothing published yet',
              detail:
                  'Use a quick action to create the first staff update for this device.',
            )
          else
            ..._entries.map(
              (entry) => _StaffEntryTile(
                entry: entry,
                onDelete: () => _deleteEntry(entry),
              ),
            ),
          if (_loadError != null)
            _EmptyCard(
              icon: Icons.error_outline,
              title: 'Staff data unavailable',
              detail: _loadError!,
            ),
          const SizedBox(height: 24),
          Text(
            'Community moderation',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 10),
          if (_communityPosts.isEmpty)
            const _EmptyCard(
              icon: Icons.forum_outlined,
              title: 'No saved community posts',
              detail:
                  'New user posts and staff lessons on this device will appear here for review.',
            )
          else
            ..._communityPosts
                .take(5)
                .map(
                  (post) => Card(
                    child: ListTile(
                      leading: const CircleAvatar(
                        child: Icon(Icons.article_outlined),
                      ),
                      title: Text(
                        post.author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        post.text,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: IconButton(
                        tooltip: 'Remove post',
                        onPressed: () => _removePost(post),
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.red,
                        ),
                      ),
                    ),
                  ),
                ),
          if (_communityPosts.length > 5)
            TextButton(
              onPressed: () => _showModeration(context),
              child: Text('Review all ${_communityPosts.length} posts'),
            ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  void _showModeration(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * .78,
          child: _ModerationSheet(
            posts: _communityPosts,
            onRemoved: _removeModeratedPost,
          ),
        ),
      ),
    );
  }
}

class _ModerationSheet extends StatelessWidget {
  const _ModerationSheet({required this.posts, required this.onRemoved});

  final List<CommunityPost> posts;
  final Future<void> Function(String) onRemoved;

  @override
  Widget build(BuildContext context) {
    if (posts.isEmpty) {
      return const _EmptyCard(
        icon: Icons.fact_check_outlined,
        title: 'Nothing to review',
        detail: 'Community posts saved on this device will appear here.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Review community posts',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const _LocalModeNotice(),
        const SizedBox(height: 12),
        ...posts.map(
          (post) => Card(
            child: ListTile(
              title: Text(post.author),
              subtitle: Text(post.text),
              trailing: IconButton(
                tooltip: 'Remove post',
                onPressed: () => onRemoved(post.id),
                icon: const Icon(Icons.delete_outline, color: Colors.red),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class StaffModerationPage extends StatefulWidget {
  const StaffModerationPage({super.key});

  @override
  State<StaffModerationPage> createState() => _StaffModerationPageState();
}

class _StaffModerationPageState extends State<StaffModerationPage> {
  List<CommunityPost> _posts = [];
  bool _loading = true;
  String? _error;

  Future<void> _reload() async {
    try {
      final posts = await StaffOperationsService.instance.loadCommunityPosts();
      if (!mounted) return;
      setState(() {
        _posts = posts;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load community posts: $error';
        _loading = false;
      });
    }
  }

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _remove(CommunityPost post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this update?'),
        content: const Text('This removes the post from this device’s feed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    try {
      await StaffOperationsService.instance.removeCommunityPost(post.id);
      await _reload();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not remove post: $error')));
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
    onRefresh: _reload,
    child: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const _LocalModeNotice(),
        const SizedBox(height: 18),
        Text(
          'Review community updates',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (_loading)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: CircularProgressIndicator(),
            ),
          )
        else if (_error != null)
          _EmptyCard(
            icon: Icons.error_outline,
            title: 'Moderation data unavailable',
            detail: _error!,
          )
        else if (_posts.isEmpty)
          const _EmptyCard(
            icon: Icons.forum_outlined,
            title: 'No user updates to review',
            detail:
                'User posts made on this device appear here. Staff lessons are also visible in the community feed.',
          )
        else
          ..._posts.map(
            (post) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: AppColors.primary.withValues(alpha: .12),
                  child: Text(
                    post.author.isEmpty ? '?' : post.author[0].toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                title: Text(post.author),
                subtitle: Text(
                  '${post.text}\n${post.time.toLocal()}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: true,
                trailing: IconButton(
                  tooltip: 'Remove update',
                  onPressed: () => _remove(post),
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class StaffContentComposer extends StatefulWidget {
  const StaffContentComposer({super.key, required this.type, this.onBack});

  final String type;
  final VoidCallback? onBack;

  @override
  State<StaffContentComposer> createState() => _StaffContentComposerState();
}

class _StaffContentComposerState extends State<StaffContentComposer> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _categoryController = TextEditingController();
  Uint8List? _imageBytes;
  bool _saving = false;

  String get _title {
    switch (widget.type) {
      case 'trending':
        return 'Post trending produce';
      case 'outbreak':
        return 'Publish an outbreak alert';
      default:
        return 'Create a community lesson';
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _categoryController.dispose();
    super.dispose();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 720,
        imageQuality: 55,
      );
      if (picked == null) return;
      final bytes = await picked.readAsBytes();
      if (bytes.length > 900000) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Image is too large for local storage. Choose a smaller image.',
            ),
          ),
        );
        return;
      }
      if (mounted) setState(() => _imageBytes = bytes);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not open image source: $error')),
      );
    }
  }

  Future<void> _publish() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      await StaffOperationsService.instance.publishContent(
        StaffContentEntry(
          id: 'staff-${now.microsecondsSinceEpoch}',
          type: widget.type,
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          category: _categoryController.text.trim().isEmpty
              ? null
              : _categoryController.text.trim(),
          imageBytes: _imageBytes,
          author: AuthService.instance.staffDisplayName,
          createdAt: now,
        ),
      );
      if (!mounted) return;
      if (widget.onBack case final onBack?) {
        onBack();
      } else {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not publish update: $error')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _goBack() {
    if (widget.onBack case final onBack?) {
      onBack();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isTrending = widget.type == 'trending';
    final isOutbreak = widget.type == 'outbreak';
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: IconButton(
          tooltip: 'Back',
          onPressed: _goBack,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(_title),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const _LocalModeNotice(),
            const SizedBox(height: 18),
            TextFormField(
              controller: _titleController,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: isTrending
                    ? 'Produce name'
                    : isOutbreak
                    ? 'Crop / outbreak title'
                    : 'Lesson title',
                border: const OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Enter a title.'
                  : null,
            ),
            if (isTrending) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Price and unit (optional)',
                  hintText: 'e.g. GH₵ 45 per crate',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            if (isOutbreak) ...[
              const SizedBox(height: 14),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Region / location (optional)',
                  hintText: 'e.g. Ashanti Region',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 14),
            TextFormField(
              controller: _descriptionController,
              maxLines: 5,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: isOutbreak
                    ? 'Symptoms and advice'
                    : isTrending
                    ? 'Produce details'
                    : 'What should farmers learn?',
                alignLabelWithHint: true,
                border: const OutlineInputBorder(),
              ),
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? 'Add a short description.'
                  : null,
            ),
            const SizedBox(height: 16),
            if (_imageBytes != null)
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Image.memory(
                  _imageBytes!,
                  height: 190,
                  fit: BoxFit.cover,
                ),
              ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt_outlined),
                    label: const Text('Use camera'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library_outlined),
                    label: const Text('Choose photo'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            FilledButton.icon(
              onPressed: _saving ? null : _publish,
              icon: _saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.publish_outlined),
              label: Text(_saving ? 'Publishing…' : 'Publish update'),
            ),
          ],
        ),
      ),
    );
  }
}

class StaffProfilePage extends StatefulWidget {
  const StaffProfilePage({super.key});

  @override
  State<StaffProfilePage> createState() => _StaffProfilePageState();
}

class _StaffProfilePageState extends State<StaffProfilePage> {
  String? _verificationStatus;
  StaffVerificationRequest? _verificationRequest;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  Future<void> _loadStatus() async {
    final service = StaffOperationsService.instance;
    final value = await service.loadVerificationStatus();
    if (!mounted) return;
    setState(() {
      _verificationStatus = value;
      _verificationRequest = service.pendingVerificationRequest;
    });
  }

  Future<void> _reviewVerification(bool approve) async {
    try {
      await StaffOperationsService.instance.reviewVerificationRequest(
        approve: approve,
      );
      if (!mounted) return;
      setState(() {
        _verificationRequest = null;
        _verificationStatus = approve ? 'verified' : 'notSubmitted';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'Profile verified on this device.'
                : 'Verification request rejected on this device.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not review request: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = AuthService.instance;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _StaffWelcomeCard(
          name: auth.staffDisplayName,
          subtitle: 'Your staff profile and account information.',
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.badge_outlined)),
                title: const Text('Staff ID'),
                subtitle: Text(auth.staffId),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.email_outlined)),
                title: const Text('Email'),
                subtitle: Text(
                  auth.staffEmail.isEmpty ? 'Not configured' : auth.staffEmail,
                ),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                title: const Text('Display name'),
                subtitle: Text(auth.staffDisplayName),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: () async {
            await Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StaffAccountScreen()),
            );
            if (mounted) setState(() {});
          },
          icon: const Icon(Icons.edit_outlined),
          label: const Text('Edit staff account'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _StaffAction(
                title: 'Verify users',
                subtitle: 'Open identity review queue',
                icon: Icons.verified_user_outlined,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const StaffVerificationQueuePage(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StaffAction(
                title: 'All users',
                subtitle: 'Search local user profiles',
                icon: Icons.groups_outlined,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const StaffUserDirectoryPage(),
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Text(
          'User identity reviews',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.verified_user_outlined),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _verificationStatus == 'pending' &&
                                _verificationRequest != null
                            ? 'A document submission is ready to review'
                            : _verificationStatus == 'pending'
                            ? 'A pending status has no documents to review'
                            : _verificationStatus == 'verified'
                            ? 'The local profile is marked verified'
                            : 'No reviewable submission on this device',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_verificationRequest == null)
                  const Text(
                    'No identity documents are available for this review. A secure, authenticated staff backend is needed for document review across user accounts.',
                    style: TextStyle(height: 1.4),
                  )
                else ...[
                  _VerificationDetails(request: _verificationRequest!),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _reviewVerification(false),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _reviewVerification(true),
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('Verify user'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Review exists in memory only and is lost if the app closes. Approval changes this device’s profile badge only.',
                    style: TextStyle(height: 1.35, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VerificationDetails extends StatelessWidget {
  const _VerificationDetails({required this.request});

  final StaffVerificationRequest request;

  @override
  Widget build(BuildContext context) {
    final photos = [
      ('Selfie', request.selfieBytes),
      ('ID front', request.idFrontBytes),
      ('ID back', request.idBackBytes),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Divider(height: 24),
        Text(
          request.fullName,
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 5),
        Text(
          '${request.idType} • ${request.idNumber}\nDate of birth: ${request.dateOfBirth}\nAddress: ${request.address}',
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 110,
          child: Row(
            children: photos
                .map(
                  (photo) => Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Column(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.memory(
                                photo.$2,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(photo.$1, style: const TextStyle(fontSize: 11)),
                        ],
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

class StaffVerificationQueuePage extends StatefulWidget {
  const StaffVerificationQueuePage({super.key});

  @override
  State<StaffVerificationQueuePage> createState() =>
      _StaffVerificationQueuePageState();
}

class _StaffVerificationQueuePageState
    extends State<StaffVerificationQueuePage> {
  StaffVerificationRequest? _request;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final request = StaffOperationsService.instance.pendingVerificationRequest;
    await StaffOperationsService.instance.loadVerificationStatus();
    if (mounted) {
      setState(() {
        _request = request;
        _loading = false;
      });
    }
  }

  Future<void> _review(bool approve) async {
    try {
      await StaffOperationsService.instance.reviewVerificationRequest(
        approve: approve,
      );
      if (!mounted) return;
      setState(() => _request = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            approve
                ? 'User verified on this device.'
                : 'Verification request rejected.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not review request: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final request = _request;
    final Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (request == null) {
      body = const Padding(
        padding: EdgeInsets.all(24),
        child: _EmptyCard(
          icon: Icons.verified_user_outlined,
          title: 'No ID submissions waiting for review',
          detail:
              'New submissions are available only in the same running app session in standalone mode.',
        ),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'Identity review',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _VerificationDetails(request: request),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _review(false),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => _review(true),
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('Verify user'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Verify users')),
      body: body,
    );
  }
}

class StaffUserDirectoryPage extends StatefulWidget {
  const StaffUserDirectoryPage({super.key});

  @override
  State<StaffUserDirectoryPage> createState() => _StaffUserDirectoryPageState();
}

class _StaffUserDirectoryPageState extends State<StaffUserDirectoryPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final users = auth.userDirectory.where((user) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          user.name.toLowerCase().contains(query) ||
          user.email.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('All users')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            'User profiles',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          const _LocalModeNotice(),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: InputDecoration(
              hintText: 'Search name or email',
              prefixIcon: const Icon(Icons.search),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('${users.length} accounts on this device'),
          const SizedBox(height: 8),
          if (users.isEmpty)
            const _EmptyCard(
              icon: Icons.people_outline,
              title: 'No matching user profiles',
              detail:
                  'Only accounts used on this installation are available offline.',
            )
          else
            ...users.map(
              (user) => Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                    ),
                  ),
                  title: Text(user.name),
                  subtitle: Text(user.email),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StaffUserDetailPage(user: user),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StaffUserDetailPage extends StatelessWidget {
  const StaffUserDetailPage({super.key, required this.user});

  final UserProfile user;

  @override
  Widget build(BuildContext context) {
    final listings = context
        .watch<MarketplaceController>()
        .allListings
        .where(
          (item) => item.sellerName.toLowerCase() == user.name.toLowerCase(),
        )
        .toList();
    return Scaffold(
      appBar: AppBar(title: Text(user.name)),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            leading: CircleAvatar(
              radius: 28,
              child: Text(user.name.isEmpty ? '?' : user.name[0].toUpperCase()),
            ),
            title: Text(user.name),
            subtitle: Text(user.email),
          ),
          const Divider(),
          Text(
            'Produce listings',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          if (listings.isEmpty)
            const _EmptyCard(
              icon: Icons.inventory_2_outlined,
              title: 'No listings matched this account',
              detail:
                  'The local marketplace does not link listings to all registered accounts.',
            )
          else
            ...listings.map(
              (item) => Card(
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.category} • ${item.location}\n${item.stockAvailable} ${item.unit}',
                  ),
                  isThreeLine: true,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StaffMarketPage extends StatefulWidget {
  const StaffMarketPage({super.key});

  @override
  State<StaffMarketPage> createState() => _StaffMarketPageState();
}

class _StaffMarketPageState extends State<StaffMarketPage> {
  final _searchController = TextEditingController();
  String _query = '';
  List<StaffContentEntry> _sellerDrafts = [];
  String? _draftError;

  @override
  void initState() {
    super.initState();
    _loadSellerDrafts();
  }

  Future<void> _loadSellerDrafts() async {
    try {
      final drafts = await StaffOperationsService.instance.loadSellerDrafts();
      if (mounted) {
        setState(() {
          _sellerDrafts = drafts;
          _draftError = null;
        });
      }
    } catch (error) {
      if (mounted) setState(() => _draftError = '$error');
    }
  }

  Future<void> _openSellerAssist() async {
    await Navigator.of(
      context,
    ).push(MaterialPageRoute(builder: (_) => const StaffSellerAssistPage()));
    if (mounted) await _loadSellerDrafts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final listings = controller.allListings.where((item) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          item.title.toLowerCase().contains(query) ||
          item.sellerName.toLowerCase().contains(query) ||
          item.location.toLowerCase().contains(query);
    }).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _LocalModeNotice(),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: 'Search produce or seller',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                    icon: const Icon(Icons.clear),
                  ),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _StaffAction(
                title: 'Assist buyer',
                subtitle: 'Find suitable produce',
                icon: Icons.shopping_basket_outlined,
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const StaffBuyerAssistPage(),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StaffAction(
                title: 'Assist seller',
                subtitle: 'Find a seller and save a listing draft',
                icon: Icons.support_agent_outlined,
                onTap: _openSellerAssist,
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text(
          '${listings.length} listings',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (listings.isEmpty)
          const _EmptyCard(
            icon: Icons.search_off,
            title: 'No matching listings',
            detail: 'Try searching by crop, seller, or location.',
          )
        else
          ...listings.map(
            (item) => Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primary.withValues(
                          alpha: .12,
                        ),
                        child: const Icon(
                          Icons.agriculture_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      title: Text(
                        item.title,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${item.sellerName} • ${item.location}\n${item.stockAvailable} ${item.unit} available',
                      ),
                      isThreeLine: true,
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue:
                                _categories.any(
                                  (category) => category.id == item.category,
                                )
                                ? item.category
                                : 'staples',
                            decoration: const InputDecoration(
                              labelText: 'Category',
                              isDense: true,
                            ),
                            items: _categories
                                .map(
                                  (category) => DropdownMenuItem<String>(
                                    value: category.id,
                                    child: Text(category.label),
                                  ),
                                )
                                .toList(),
                            onChanged: (category) async {
                              if (category != null) {
                                try {
                                  await controller.reclassifyListing(
                                    item.id,
                                    category,
                                  );
                                } catch (error) {
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Could not save category: $error',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                        IconButton(
                          tooltip: 'Remove listing from this device',
                          onPressed: () => _confirmRemove(context, item.id),
                          icon: const Icon(
                            Icons.visibility_off_outlined,
                            color: Colors.red,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 22),
        Text(
          'Seller assistance drafts',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        if (_draftError != null)
          _EmptyCard(
            icon: Icons.error_outline,
            title: 'Could not load drafts',
            detail: _draftError!,
          )
        else if (_sellerDrafts.isEmpty)
          const _EmptyCard(
            icon: Icons.photo_camera_back_outlined,
            title: 'No seller drafts saved',
            detail:
                'Use Assist seller to capture a product photo and save a draft for the seller.',
          )
        else
          ..._sellerDrafts.map(
            (draft) => Card(
              child: ListTile(
                leading: draft.imageBytes == null
                    ? const CircleAvatar(child: Icon(Icons.image_outlined))
                    : CircleAvatar(
                        backgroundImage: MemoryImage(draft.imageBytes!),
                      ),
                title: Text(draft.title),
                subtitle: Text('${draft.author} • Draft only'),
                trailing: IconButton(
                  tooltip: 'Delete seller draft',
                  onPressed: () async {
                    try {
                      await StaffOperationsService.instance.deleteSellerDraft(
                        draft.id,
                      );
                      await _loadSellerDrafts();
                    } catch (error) {
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Could not delete draft: $error'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.delete_outline),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _confirmRemove(BuildContext context, String listingId) async {
    final controller = context.read<MarketplaceController>();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hide this listing?'),
        content: const Text(
          'This removes it from the marketplace on this device only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Hide listing'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      try {
        await controller.hideListing(listingId);
      } catch (error) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not hide listing: $error')),
        );
      }
    }
  }

  List<MarketCategoryInfo> get _categories => [
    ...marketCategories.where((category) => category.id != 'all'),
    ...marketServices.map(
      (service) => MarketCategoryInfo(
        id: service.id,
        label: service.label,
        icon: service.icon,
        subtitle: service.subtitle,
      ),
    ),
  ];
}

class StaffBuyerAssistPage extends StatefulWidget {
  const StaffBuyerAssistPage({super.key});

  @override
  State<StaffBuyerAssistPage> createState() => _StaffBuyerAssistPageState();
}

class _StaffBuyerAssistPageState extends State<StaffBuyerAssistPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final users = AuthService.instance.userDirectory.where((user) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          user.name.toLowerCase().contains(query) ||
          user.email.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Assist a buyer')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _LocalModeNotice(),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: 'Search for a user',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          if (users.isEmpty)
            const _EmptyCard(
              icon: Icons.person_search_outlined,
              title: 'No matching users',
              detail:
                  'Only profiles registered on this device are available in standalone mode.',
            )
          else
            ...users.map(
              (user) => Card(
                child: ListTile(
                  leading: CircleAvatar(
                    child: Text(
                      user.name.isEmpty ? '?' : user.name[0].toUpperCase(),
                    ),
                  ),
                  title: Text(user.name),
                  subtitle: Text(user.email),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StaffBuyerDetailPage(user: user),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StaffBuyerDetailPage extends StatefulWidget {
  const StaffBuyerDetailPage({super.key, required this.user});

  final UserProfile user;

  @override
  State<StaffBuyerDetailPage> createState() => _StaffBuyerDetailPageState();
}

class _StaffBuyerDetailPageState extends State<StaffBuyerDetailPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final listings = context.watch<MarketplaceController>().allListings.where((
      item,
    ) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          item.title.toLowerCase().contains(query) ||
          item.category.toLowerCase().contains(query) ||
          item.location.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: Text('Help ${widget.user.name}')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            leading: const CircleAvatar(child: Icon(Icons.person_outline)),
            title: Text(widget.user.name),
            subtitle: Text(widget.user.email),
          ),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: 'Find produce, category, or location',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          if (listings.isEmpty)
            const _EmptyCard(
              icon: Icons.search_off,
              title: 'No matching commodities',
              detail: 'Try a different produce name or location.',
            )
          else
            ...listings.map(
              (item) => Card(
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.category} • ${item.location}\n${item.stockAvailable} ${item.unit} • GH₵ ${item.priceGhc.toStringAsFixed(2)}',
                  ),
                  isThreeLine: true,
                  trailing: IconButton(
                    tooltip: 'Select this produce',
                    icon: const Icon(Icons.add_shopping_cart_outlined),
                    onPressed: () => ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          '${item.title} selected to discuss with ${widget.user.name}.',
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StaffSellerAssistPage extends StatefulWidget {
  const StaffSellerAssistPage({super.key});

  @override
  State<StaffSellerAssistPage> createState() => _StaffSellerAssistPageState();
}

class _StaffSellerAssistPageState extends State<StaffSellerAssistPage> {
  final _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final users = AuthService.instance.userDirectory.where((user) {
      final query = _query.toLowerCase();
      return query.isEmpty ||
          user.name.toLowerCase().contains(query) ||
          user.email.toLowerCase().contains(query);
    }).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Assist a seller')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const _LocalModeNotice(),
          const SizedBox(height: 14),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            decoration: const InputDecoration(
              labelText: 'Search seller accounts',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          if (users.isEmpty)
            const _EmptyCard(
              icon: Icons.person_search_outlined,
              title: 'No sellers found',
              detail: 'Search among the user profiles saved on this device.',
            )
          else
            ...users.map(
              (user) => Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.storefront_outlined),
                  ),
                  title: Text(user.name),
                  subtitle: Text(user.email),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => StaffSellerDraftPage(user: user),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class StaffSellerDraftPage extends StatefulWidget {
  const StaffSellerDraftPage({super.key, required this.user});

  final UserProfile user;

  @override
  State<StaffSellerDraftPage> createState() => _StaffSellerDraftPageState();
}

class _StaffSellerDraftPageState extends State<StaffSellerDraftPage> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  Uint8List? _imageBytes;
  bool _saving = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _capture(ImageSource source) async {
    try {
      final image = await ImagePicker().pickImage(
        source: source,
        maxWidth: 720,
        imageQuality: 55,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (bytes.length > 700000) {
        throw StateError('Photo is too large to save on this device.');
      }
      if (mounted) setState(() => _imageBytes = bytes);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not capture photo: $error')),
      );
    }
  }

  Future<void> _saveDraft() async {
    if (_titleController.text.trim().isEmpty || _imageBytes == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add a produce name and photo first.')),
      );
      return;
    }
    setState(() => _saving = true);
    try {
      final now = DateTime.now();
      await StaffOperationsService.instance.saveSellerDraft(
        StaffContentEntry(
          id: 'seller-draft-${now.microsecondsSinceEpoch}',
          type: 'sellerDraft',
          title: _titleController.text.trim(),
          description: _descriptionController.text.trim(),
          author: widget.user.name,
          createdAt: now,
          imageBytes: _imageBytes,
        ),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Draft saved. It has not been published to the market.',
          ),
        ),
      );
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save draft: $error')));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('Seller draft • ${widget.user.name}')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const _LocalModeNotice(),
        const SizedBox(height: 14),
        TextField(
          controller: _titleController,
          decoration: const InputDecoration(labelText: 'Produce name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descriptionController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Seller notes'),
        ),
        const SizedBox(height: 14),
        if (_imageBytes != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.memory(_imageBytes!, height: 210, fit: BoxFit.cover),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _capture(ImageSource.camera),
                icon: const Icon(Icons.camera_alt_outlined),
                label: const Text('Take photo'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _capture(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Choose photo'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _saving ? null : _saveDraft,
          icon: const Icon(Icons.save_outlined),
          label: Text(_saving ? 'Saving…' : 'Save seller draft'),
        ),
      ],
    ),
  );
}

class StaffTransportPage extends StatefulWidget {
  const StaffTransportPage({super.key});

  @override
  State<StaffTransportPage> createState() => _StaffTransportPageState();
}

class _StaffTransportPageState extends State<StaffTransportPage> {
  final _service = StaffOperationsService.instance;

  void _verify(StaffTransportRequest request) {
    try {
      _service.verifyTransportRequest(request.id);
      setState(() {});
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Provider marked verified on this device.'),
        ),
      );
    } catch (error) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not verify provider: $error')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = _service.transportRequests;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _LocalModeNotice(),
        const SizedBox(height: 16),
        Text(
          'Transportation',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        _StaffAction(
          title: 'Assist with transport',
          subtitle: 'View sample nearby options and select one for follow-up',
          icon: Icons.route_outlined,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const StaffTransportAssistPage()),
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Provider verification applications',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        if (requests.isEmpty)
          const _EmptyCard(
            icon: Icons.local_shipping_outlined,
            title: 'No transport applications in this session',
            detail:
                'New provider registrations on this device appear here until the app closes.',
          )
        else
          ...requests.map(
            (request) => Card(
              margin: const EdgeInsets.only(bottom: 12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            request.driverName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(
                            request.verified ? 'Verified here' : 'Review',
                          ),
                          avatar: Icon(
                            request.verified
                                ? Icons.verified
                                : Icons.pending_outlined,
                            size: 17,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${request.vehicleName} • ${request.vehicleType}\n'
                      'Plate: ${request.plateNumber}\nPhone: ${request.phone}',
                    ),
                    if (request.plateImageBytes != null ||
                        request.vehicleImageBytes != null) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 100,
                        child: Row(
                          children: [
                            if (request.plateImageBytes != null)
                              Expanded(
                                child: Image.memory(
                                  request.plateImageBytes!,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            if (request.plateImageBytes != null &&
                                request.vehicleImageBytes != null)
                              const SizedBox(width: 8),
                            if (request.vehicleImageBytes != null)
                              Expanded(
                                child: Image.memory(
                                  request.vehicleImageBytes!,
                                  fit: BoxFit.cover,
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 6),
                      const Text(
                        'Vehicle/plate photos',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                    if (!request.verified) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: () => _verify(request),
                          icon: const Icon(Icons.verified_outlined),
                          label: const Text('Verify provider on this device'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 12),
        const _EmptyCard(
          icon: Icons.map_outlined,
          title: 'Dispatch and live tracking are not connected',
          detail:
              'Verified status here does not publish the provider to the marketplace. Assigning loads and showing real driver locations requires a shared, authenticated transport backend.',
        ),
      ],
    );
  }
}

class StaffTransportAssistPage extends StatefulWidget {
  const StaffTransportAssistPage({super.key});

  @override
  State<StaffTransportAssistPage> createState() =>
      _StaffTransportAssistPageState();
}

class _StaffTransportAssistPageState extends State<StaffTransportAssistPage> {
  static const _sampleLocations = [
    LatLng(5.6037, -0.1870),
    LatLng(6.6885, -1.6244),
    LatLng(7.9465, -1.0232),
    LatLng(9.4034, -0.8424),
  ];

  int? _selectedIndex;

  @override
  Widget build(BuildContext context) {
    final options = sampleTransportOptions;
    final markers = options.indexed.map((entry) {
      final (index, vehicle) = entry;
      final point = _sampleLocations[index % _sampleLocations.length];
      return Marker(
        point: point,
        width: 44,
        height: 44,
        child: IconButton(
          tooltip: '${vehicle.title} (sample)',
          padding: EdgeInsets.zero,
          onPressed: () => setState(() => _selectedIndex = index),
          icon: Icon(
            Icons.local_shipping,
            color: _selectedIndex == index
                ? AppColors.primary
                : Colors.blueGrey,
            size: 34,
          ),
        ),
      );
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _LocalModeNotice(),
        const SizedBox(height: 12),
        Text(
          'Assist with transport',
          style: Theme.of(
            context,
          ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text(
          'Choose a sample transport option to discuss with a farmer. No live driver locations or dispatch assignments are available.',
        ),
        const SizedBox(height: 14),
        ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 300,
            child: FlutterMap(
              options: const MapOptions(
                initialCenter: LatLng(7.9465, -1.0232),
                initialZoom: 6,
                minZoom: 5,
                maxZoom: 13,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.gharvest.app',
                  errorTileCallback: (_, _, _) {},
                ),
                MarkerLayer(markers: markers),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Map pins are illustrative sample points in Ghana, not current vehicle positions.',
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        ...options.indexed.map((entry) {
          final (index, vehicle) = entry;
          final hasLoad = index.isEven;
          return Card(
            child: ListTile(
              selected: _selectedIndex == index,
              leading: const CircleAvatar(
                child: Icon(Icons.local_shipping_outlined),
              ),
              title: Text(vehicle.title),
              subtitle: Text(
                '${vehicle.transportType} • ${vehicle.distance} • ${vehicle.eta}\n'
                '${hasLoad ? 'Sample: carrying a load' : 'Sample: available without load'}',
              ),
              isThreeLine: true,
              trailing: const Chip(label: Text('Sample')),
              onTap: () => setState(() => _selectedIndex = index),
            ),
          );
        }),
        if (_selectedIndex != null)
          Card(
            color: AppColors.primary.withValues(alpha: .08),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Text(
                '${options[_selectedIndex!].title} selected for follow-up. This selection is local only; it does not contact a driver or assign a delivery.',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
          ),
      ],
    );
  }
}

class StaffSettingsPage extends StatelessWidget {
  const StaffSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = context.watch<ThemeController>();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'General settings',
          style: Theme.of(
            context,
          ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        const Text('Configure your staff workspace and support tools.'),
        const SizedBox(height: 16),
        Card(
          child: SwitchListTile(
            secondary: const Icon(Icons.dark_mode_outlined),
            title: const Text('Dark appearance'),
            subtitle: const Text('Apply the saved app theme preference.'),
            value: theme.isDark,
            onChanged: (_) => theme.toggle(),
          ),
        ),
        Card(
          child: ListTile(
            leading: const CircleAvatar(
              child: Icon(Icons.manage_accounts_outlined),
            ),
            title: const Text('Staff account'),
            subtitle: const Text('Update your staff display name.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const StaffAccountScreen()),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const CircleAvatar(child: Icon(Icons.password_outlined)),
            title: const Text('Help a user reset a password'),
            subtitle: const Text(
              'User password management is not connected in standalone mode.',
            ),
            trailing: const Icon(Icons.info_outline),
            onTap: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Password reset unavailable'),
                content: const Text(
                  'This local app has no shared user directory or password-reset service. Connect a trusted identity provider before staff can change another user’s password.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        const _LocalModeNotice(),
      ],
    );
  }
}

class _StaffWelcomeCard extends StatelessWidget {
  const _StaffWelcomeCard({required this.name, required this.subtitle});

  final String name;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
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
          const Icon(Icons.eco_outlined, color: Colors.white, size: 30),
          const SizedBox(height: 14),
          Text(
            'Welcome, $name',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white, height: 1.4),
          ),
        ],
      ),
    );
  }
}

class _StaffAction extends StatelessWidget {
  const _StaffAction({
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
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                backgroundColor: AppColors.primary.withValues(alpha: .12),
                child: Icon(icon, color: AppColors.primary),
              ),
              const SizedBox(height: 12),
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 4),
              const Align(
                alignment: Alignment.centerRight,
                child: Icon(Icons.arrow_forward_rounded, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionGrid extends StatelessWidget {
  const _ActionGrid({required this.actions});
  final List<_StaffAction> actions;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth > 700 ? 4 : 2;
        return GridView.count(
          crossAxisCount: columns,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
          childAspectRatio: constraints.maxWidth > 700 ? 1.1 : 1.05,
          children: actions,
        );
      },
    );
  }
}

class _StaffEntryTile extends StatelessWidget {
  const _StaffEntryTile({required this.entry, required this.onDelete});

  final StaffContentEntry entry;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final icon = switch (entry.type) {
      'trending' => Icons.trending_up,
      'outbreak' => Icons.warning_amber_rounded,
      _ => Icons.school_outlined,
    };
    return Card(
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppColors.primary.withValues(alpha: .12),
          child: Icon(icon, color: AppColors.primary),
        ),
        title: Text(entry.title),
        subtitle: Text(
          '${entry.description}\n${entry.createdAt.toLocal()}',
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
        ),
        isThreeLine: true,
        trailing: IconButton(
          tooltip: 'Remove update',
          onPressed: onDelete,
          icon: const Icon(Icons.delete_outline),
        ),
      ),
    );
  }
}

class _LocalModeNotice extends StatelessWidget {
  const _LocalModeNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, size: 20),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Standalone mode: changes are saved on this device. Cross-user moderation, verification, dispatch, and account support require a secure staff backend.',
              style: TextStyle(height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({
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
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 4),
                  Text(detail, style: const TextStyle(height: 1.4)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
