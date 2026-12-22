import 'package:flutter/material.dart';

/// A compact quantity selector for adding items to the cart.
class MarketplaceQuantityStepper extends StatelessWidget {
  const MarketplaceQuantityStepper({
    super.key,
    required this.quantity,
    required this.onChanged,
    this.minimum = 1,
  });

  final int quantity;
  final ValueChanged<int> onChanged;
  final int minimum;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: theme.colorScheme.outline),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: const Icon(Icons.remove),
            onPressed: quantity > minimum
                ? () => onChanged(quantity - 1)
                : null,
          ),
          Text(
            '$quantity',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => onChanged(quantity + 1),
          ),
        ],
      ),
    );
  }
}
