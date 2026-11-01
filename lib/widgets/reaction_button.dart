import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/community_models.dart';

/// A Telegram-style reaction bar.
///
/// Shows up to three of the most-reacted emojis with their counts and a
/// "bubble" count of total reactions, plus a comment count. Tapping opens a
/// bottom sheet allowing the user to pick any supported emoji reaction.
class ReactionButton extends StatelessWidget {
  const ReactionButton({
    super.key,
    this.reactions = const {},
    this.commentCount = 0,
    this.onReaction,
    this.compact = false,
  });

  /// The current emoji -> count map (e.g. {'👍': 3, '❤️': 2}).
  final Map<String, int> reactions;

  /// Number of comments to show next to the reaction row.
  final int commentCount;

  /// Called with the reaction key the user tapped (adds/toggles a reaction).
  final ValueChanged<String>? onReaction;

  /// Smaller sizing for embedded use on cards.
  final bool compact;

  /// Total reactions across all emojis.
  int get _totalReactions => reactions.values.fold(0, (sum, v) => sum + v);

  @override
  Widget build(BuildContext context) {
    final active = reactions.entries.where((e) => e.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return GestureDetector(
      onTap: () => _showReactionPicker(context),
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 10 : 12,
          vertical: compact ? 4 : 6,
        ),
        decoration: BoxDecoration(
          color: AppColors.primary.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.primary.withValues(alpha: 0.15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            // Stacked reaction emojis (first 3)
            if (active.isNotEmpty)
              for (var i = 0; i < active.length && i < 3; i++) ...[
                Text(active[i].key, style: fontSizeVal),
              ]
            else
              Icon(
                Icons.add_reaction_outlined,
                size: compact ? 14 : 16,
                color: AppColors.primary,
              ),
            if (active.isNotEmpty) const SizedBox(width: 6),
            Text(
              active.isEmpty ? 'React' : '$_totalReactions',
              style: TextStyle(
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
            if (commentCount > 0) ...[
              Container(
                width: 1,
                height: 12,
                margin: const EdgeInsets.symmetric(horizontal: 8),
                color: AppColors.primary.withValues(alpha: 0.2),
              ),
              Icon(
                Icons.mode_comment_outlined,
                size: compact ? 13 : 15,
                color: AppColors.primary,
              ),
              const SizedBox(width: 4),
              Text(
                '$commentCount',
                style: TextStyle(
                  fontSize: compact ? 11 : 12,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  TextStyle get fontSizeVal => TextStyle(fontSize: compact ? 15 : 17);

  void _showReactionPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(24),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'React to this',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              alignment: WrapAlignment.center,
              children: kReactionEmojis.map((emoji) {
                final count = reactions[emoji] ?? 0;
                return InkWell(
                  onTap: () {
                    Navigator.pop(ctx);
                    onReaction?.call(emoji);
                  },
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: count > 0
                          ? AppColors.primary.withValues(alpha: 0.10)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: count > 0
                            ? AppColors.primary.withValues(alpha: 0.4)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(emoji, style: const TextStyle(fontSize: 30)),
                        if (count > 0) ...[
                          const SizedBox(height: 2),
                          Text(
                            '$count',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
