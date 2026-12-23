import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/widgets/marketplace_quantity_stepper.dart';
import 'package:gharvest/widgets/marketplace_farmer_tile.dart';
import 'package:gharvest/widgets/marketplace_image.dart';
import 'package:gharvest/screens/marketplace/farm_trace_map_screen.dart';
import 'package:gharvest/screens/transport/transport_type_screen.dart';
import 'package:latlong2/latlong.dart';

/// Product detail screen with image, description, quantity selector and buy actions.
class MarketplaceDetailScreen extends StatefulWidget {
  const MarketplaceDetailScreen({super.key});

  @override
  State<MarketplaceDetailScreen> createState() =>
      _MarketplaceDetailScreenState();
}

class _MarketplaceDetailScreenState extends State<MarketplaceDetailScreen> {
  int quantity = 1;

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final item = controller.selectedItem;
    final theme = Theme.of(context);

    if (item == null) {
      return Center(
        child: Text(
          'Product not found.',
          style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
        ),
      );
    }

    final total = item.priceGhc * quantity;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Image ──
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: MarketplaceImage(item: item, fit: BoxFit.cover),
            ),
          ),
          const SizedBox(height: 18),

          // ── Title & badges ──
          Text(
            item.title,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              Chip(
                avatar: const Icon(Icons.star, size: 16, color: Colors.amber),
                label: Text('${item.rating}'),
              ),
              if (item.isVerified)
                const Chip(
                  avatar: Icon(
                    Icons.verified,
                    size: 16,
                    color: AppColors.primary,
                  ),
                  label: Text('Verified'),
                ),
              Chip(
                avatar: const Icon(
                  Icons.inventory,
                  size: 16,
                  color: AppColors.primary,
                ),
                label: Text('${item.stockAvailable} in stock'),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // ── Description ──
          Text(
            item.description,
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),

          // ── Price row ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Unit price',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              Text(
                'GH₵${item.priceGhc.toStringAsFixed(2)} / ${item.unit}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Farmer tile ──
          MarketplaceFarmerTile(item: item),
          const SizedBox(height: 18),

          // ── Quantity stepper ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Quantity',
                style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
              ),
              MarketplaceQuantityStepper(
                quantity: quantity,
                onChanged: (v) => setState(() => quantity = v),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // ── Total ──
          Text(
            'Total: GH₵${total.toStringAsFixed(2)}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 18),

          // ── Add to cart ──
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () {
              controller.addToCart(item, quantity);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('Added to cart')));
            },
            child: const Text('Add to cart'),
          ),
          const SizedBox(height: 12),

          // ── Buy now ──
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
              side: const BorderSide(color: AppColors.primary),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: () =>
                _showPaymentSheet(context, controller, item, quantity),
            child: const Text('Buy now'),
          ),
          const SizedBox(height: 12),

          // ── Locate produce ──
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              side: const BorderSide(color: AppColors.highlight),
              foregroundColor: AppColors.highlight,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: item.latitude == null || item.longitude == null
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => FarmTraceMapScreen(item: item),
                      ),
                    );
                  },
            icon: const Icon(Icons.map_outlined),
            label: Text(
              item.latitude == null || item.longitude == null
                  ? 'Seller has not pinned the exact location'
                  : 'View produce location on map',
            ),
          ),
          const SizedBox(height: 10),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(50),
              backgroundColor: AppColors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            onPressed: item.latitude == null || item.longitude == null
                ? null
                : () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => TransportTypeScreen(
                          initialDestination: LatLng(
                            item.latitude!,
                            item.longitude!,
                          ),
                          destinationLabel: item.location.isEmpty
                              ? item.title
                              : '${item.title} · ${item.location}',
                        ),
                      ),
                    );
                  },
            icon: const Icon(Icons.local_shipping_outlined),
            label: Text(
              item.latitude == null || item.longitude == null
                  ? 'Transport unavailable · location not pinned'
                  : 'Find transport to this produce',
            ),
          ),

          // ── Stock info ──
          if (item.stockAvailable > 0)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                '${item.stockAvailable} ${item.unit}(s) available — ${item.deliveryEta} delivery',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontSize: 13,
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showPaymentSheet(
    BuildContext context,
    MarketplaceController controller,
    var item,
    int qty,
  ) {
    final total =
        item.priceGhc * qty * (1 + MarketplaceController.escrowFeeRate);
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => _PaymentSheet(
        totalGhc: total,
        onSelected: (method) async {
          Navigator.pop(sheetContext);
          PurchaseTxn txn;
          try {
            txn = await controller.executePurchase(
              item: item,
              quantity: qty,
              paymentMethod: method,
            );
          } catch (error) {
            if (context.mounted) {
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text(error.toString())));
            }
            return;
          }
          if (context.mounted) {
            controller.navTo(MarketStep.orders);
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Order saved locally — GH₵${txn.amountGhc.toStringAsFixed(2)}. No payment was made; it remains pending.',
                ),
              ),
            );
          }
        },
      ),
    );
  }
}

class _PaymentSheet extends StatelessWidget {
  const _PaymentSheet({required this.totalGhc, required this.onSelected});

  final double totalGhc;
  final ValueChanged<String> onSelected;

  static const _methods = [
    ('MTN_MOMO', 'MTN Mobile Money'),
    ('VODAFONE_CASH', 'Vodafone Cash'),
    ('COOP_ESCROW', 'Cooperative Escrow'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Checkout',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 10),
            Text(
              'Total: GH₵${totalGhc.toStringAsFixed(2)}',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Selecting a method records your choice only. No payment is requested or charged in this standalone flow.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 20),
            for (final method in _methods)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: FilledButton.tonal(
                  onPressed: () => onSelected(method.$1),
                  child: Text(method.$2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
