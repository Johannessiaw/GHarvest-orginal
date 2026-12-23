import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/state/marketplace_controller.dart';

/// Checkout screen showing order summary and payment method selection.
class MarketplaceCheckoutScreen extends StatelessWidget {
  const MarketplaceCheckoutScreen({super.key});

  static const _paymentMethods = [
    ('MTN_MOMO', 'MTN Mobile Money', Icons.phone_android),
    ('VODAFONE_CASH', 'Vodafone Cash', Icons.phone_iphone),
    ('COOP_ESCROW', 'Cooperative Escrow', Icons.security),
  ];

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final summary = controller.checkoutSummary;
    final theme = Theme.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Checkout',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            'Choose a payment method to record on your order. In this standalone flow, no payment is requested or charged; the order stays pending.',
            style: TextStyle(
              color: theme.colorScheme.onSurfaceVariant,
              fontSize: 15,
            ),
          ),
          const SizedBox(height: 24),

          // ── Order summary card ──
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: theme.colorScheme.outline),
            ),
            child: Column(
              children: [
                _CheckoutRow(
                  label: 'Items (${controller.cartCount})',
                  value: summary.subtotal,
                ),
                const SizedBox(height: 10),
                _CheckoutRow(
                  label: 'GHarvest fee (4.5%)',
                  value: summary.escrowFee,
                ),
                const Divider(height: 24),
                _CheckoutRow(label: 'Total', value: summary.total, bold: true),
              ],
            ),
          ),
          const SizedBox(height: 24),

          const Text(
            'Payment method',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),

          // ── Payment method tiles ──
          for (final method in _paymentMethods)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton.tonal(
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                onPressed: () => _placeOrder(context, controller, method.$1),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(method.$3, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Text(method.$2),
                  ],
                ),
              ),
            ),

          const SizedBox(height: 12),
          TextButton(
            onPressed: controller.goBack,
            child: const Text('Back to cart'),
          ),
        ],
      ),
    );
  }

  void _placeOrder(
    BuildContext context,
    MarketplaceController controller,
    String method,
  ) async {
    PurchaseTxn txn;
    try {
      txn = await controller.placeOrder(method);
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
            'Order saved locally: ${txn.orderId} — GH₵${txn.amountGhc.toStringAsFixed(2)}. No payment was made; it remains pending.',
          ),
        ),
      );
    }
  }
}

class _CheckoutRow extends StatelessWidget {
  const _CheckoutRow({
    required this.label,
    required this.value,
    this.bold = false,
  });

  final String label;
  final double value;
  final bool bold;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            color: bold ? colors.onSurface : colors.onSurfaceVariant,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          'GH₵${value.toStringAsFixed(2)}',
          style: TextStyle(
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ],
    );
  }
}
