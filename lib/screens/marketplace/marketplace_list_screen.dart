import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/marketplace_models.dart';
import 'package:gharvest/state/marketplace_controller.dart';
import 'package:gharvest/widgets/marketplace_product_card.dart';
import 'package:gharvest/widgets/marketplace_category_chip.dart';

/// Grid listing of marketplace items filtered by category and search.
/// Includes both the seeded catalogue and user-uploaded listings.
class MarketplaceListScreen extends StatelessWidget {
  const MarketplaceListScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final items = _allFilteredItems(controller);
    final category = marketCategories.firstWhere(
      (c) => c.id == controller.selectedCategory,
      orElse: () => const MarketCategoryInfo(
        id: 'all',
        label: 'All',
        icon: '🌾',
        subtitle: '',
      ),
    );

    return Column(
      children: [
        // ── Header ──
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  category.label == 'All' ? 'All listings' : category.label,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (controller.canGoBack)
                TextButton(
                  onPressed: controller.goHome,
                  child: const Text('Back to home'),
                ),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // ── Search ──
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: TextField(
            onChanged: controller.updateSearchQuery,
            decoration: InputDecoration(
              hintText: 'Search items…',
              filled: true,
              fillColor: Theme.of(context).colorScheme.surface,
              prefixIcon: const Icon(Icons.search),
              suffixIcon: controller.searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => controller.updateSearchQuery(''),
                    )
                  : null,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // ── Category chips ──
        SizedBox(
          height: 38,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            itemCount: marketCategories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final cat = marketCategories[index];
              return MarketplaceCategoryChip(
                label: cat.label,
                icon: cat.icon,
                selected: controller.selectedCategory == cat.id,
                onTap: () => controller.updateCategory(cat.id),
              );
            },
          ),
        ),

        const SizedBox(height: 12),

        // ── Grid ──
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search_off,
                        size: 48,
                        color: AppColors.muted,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'No items found.',
                        style: TextStyle(color: AppColors.muted, fontSize: 16),
                      ),
                    ],
                  ),
                )
              : GridView.builder(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 14,
                    crossAxisSpacing: 14,
                    childAspectRatio: 0.7,
                  ),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final item = items[index];
                    return MarketplaceProductCard(
                      item: item,
                      onTap: () => controller.openProductDetail(item),
                    );
                  },
                ),
        ),
      ],
    );
  }

  /// Filters both user-uploaded listings and the seeded catalogue.
  static List<MarketplaceItem> _allFilteredItems(
    MarketplaceController controller,
  ) {
    final query = controller.searchQuery.trim().toLowerCase();
    final all = controller.allListings;
    return all.where((item) {
      final categoryMatches =
          controller.selectedCategory == 'all' ||
          item.category == controller.selectedCategory;
      final matchesSearch =
          query.isEmpty ||
          item.title.toLowerCase().contains(query) ||
          item.tags.any((tag) => tag.toLowerCase().contains(query)) ||
          item.sellerName.toLowerCase().contains(query) ||
          item.location.toLowerCase().contains(query);
      return categoryMatches && matchesSearch;
    }).toList();
  }
}
