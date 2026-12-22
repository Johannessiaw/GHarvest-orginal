import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/state/marketplace_controller.dart';

/// Landing page: "What can we get for you today?" — two big rectangular
/// buttons: I want to Buy (first) / I want to Sell.
class MarketplaceLandingScreen extends StatelessWidget {
  const MarketplaceLandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<MarketplaceController>();
    final colors = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (controller.listingSyncError != null)
            Card(
              color: Colors.amber.withValues(alpha: 0.12),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shared listings are unavailable: ${controller.listingSyncError}',
                      style: TextStyle(color: colors.onSurface),
                    ),
                    TextButton(
                      onPressed: controller.refreshSharedListings,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),

          // ── Hero greeting ──
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                colors: [
                  AppColors.primary,
                  AppColors.primary.withValues(alpha: 0.85),
                  AppColors.primary,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withValues(alpha: 0.30),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              children: [
                const Text('🌾', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 16),
                const Text(
                  'What can we get for you today?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Buy fresh produce, sell your harvest, or find farm services in Ghana.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 15,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),

          // ── I want to Buy (first) ──
          _ActionCard(
            emoji: '🛍️',
            title: 'I want to Buy',
            subtitle: 'Browse fresh produce from verified sellers',
            backgroundColor: AppColors.primary,
            textColor: Colors.white,
            onTap: controller.openBuyCategories,
          ),

          const SizedBox(height: 16),

          // ── I want to Sell ──
          _ActionCard(
            emoji: '📤',
            title: 'I want to Sell',
            subtitle: 'Upload and sell your harvest',
            backgroundColor: AppColors.primary,
            textColor: Colors.white,
            onTap: controller.openSell,
          ),

          const SizedBox(height: 32),

          // ── Quick stats ──
          Row(
            children: [
              _StatChip(
                icon: '👨‍🌾',
                label: 'Active marketplace',
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              _StatChip(
                icon: '🌾',
                label: '${controller.allListings.length} Listings',
                color: AppColors.primary,
              ),
              const SizedBox(width: 10),
              _StatChip(
                icon: '⭐',
                label: 'Verified listings marked',
                color: AppColors.primary,
              ),
            ],
          ),

          const SizedBox(height: 20),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.backgroundColor,
    required this.textColor,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final Color backgroundColor;
  final Color textColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(20),
      elevation: 4,
      shadowColor: backgroundColor.withValues(alpha: 0.40),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: textColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: Text(emoji, style: const TextStyle(fontSize: 32)),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.80),
                        fontSize: 13,
                        height: 1.4,
                      ),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: textColor, size: 28),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final String icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          children: [
            Text(icon, style: const TextStyle(fontSize: 22)),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
