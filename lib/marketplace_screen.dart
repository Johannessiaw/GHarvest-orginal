import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/screens/marketplace/marketplace_landing_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_buy_categories_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_list_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_detail_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_cart_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_checkout_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_orders_screen.dart';
import 'package:gharvest/screens/marketplace/marketplace_sell_screen.dart';
import 'package:gharvest/notification_screen.dart';

/// Marketplace screen — new landing with Sell/Buy buttons, then routes to
/// buy categories, list, detail, cart, checkout, orders, or sell.
class MarketplaceScreen extends StatelessWidget {
  const MarketplaceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();

    final showBack = controller.step != MarketStep.home;

    return Scaffold(
      backgroundColor: Theme.of(context).colorScheme.surface,
      appBar: AppBar(
        leading: showBack
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: controller.goBack,
              )
            : null,
        // Home step shows no title bar (removed dual "GHarvest Market" bar).
        title: controller.step == MarketStep.home
            ? null
            : Text(_titleFor(controller.step)),
        backgroundColor: Theme.of(context).colorScheme.primary,
        elevation: 0,
        actions: [
          // Notifications always visible.
          IconButton(
            icon: const Icon(Icons.notifications_none),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const NotificationScreen()),
              );
            },
            tooltip: 'Notifications',
          ),
          // Show cart and orders only when not on sell or buy categories.
          if (controller.step != MarketStep.sell &&
              controller.step != MarketStep.buyCategories) ...[
            IconButton(
              icon: const Icon(Icons.receipt_long),
              onPressed: controller.openOrders,
              tooltip: 'Order history',
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                IconButton(
                  icon: const Icon(Icons.shopping_cart),
                  onPressed: controller.openCart,
                ),
                if (controller.cartCount > 0)
                  Positioned(
                    right: 11,
                    top: 11,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Colors.red,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${controller.cartCount}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
      body: SafeArea(child: _MarketplaceBody(controller: controller)),
    );
  }

  String _titleFor(MarketStep step) {
    switch (step) {
      case MarketStep.home:
        return 'GHarvest Market';
      case MarketStep.buyCategories:
        return 'What to Buy';
      case MarketStep.list:
        return 'Browse Listings';
      case MarketStep.productDetail:
        return 'Product Details';
      case MarketStep.cart:
        return 'Shopping Cart';
      case MarketStep.checkout:
        return 'Checkout';
      case MarketStep.orders:
        return 'Order History';
      case MarketStep.sell:
        return 'Sell Your Produce';
    }
  }
}

class _MarketplaceBody extends StatelessWidget {
  const _MarketplaceBody({required this.controller});

  final MarketplaceController controller;

  @override
  Widget build(BuildContext context) {
    switch (controller.step) {
      case MarketStep.home:
        return const MarketplaceLandingScreen();
      case MarketStep.buyCategories:
        return const MarketplaceBuyCategoriesScreen();
      case MarketStep.list:
        return const MarketplaceListScreen();
      case MarketStep.productDetail:
        return const MarketplaceDetailScreen();
      case MarketStep.cart:
        return const MarketplaceCartScreen();
      case MarketStep.checkout:
        return const MarketplaceCheckoutScreen();
      case MarketStep.orders:
        return const MarketplaceOrdersScreen();
      case MarketStep.sell:
        return const MarketplaceSellScreen();
    }
  }
}

// ────────────────────────────────────────────────────────────────────
// Section: Home — hero, search, categories, featured, promo banner
// ────────────────────────────────────────────────────────────────────
