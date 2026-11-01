import 'package:flutter/material.dart';
import 'package:gharvest/app_colors.dart';
import 'package:gharvest/models/community_models.dart';
import 'package:gharvest/screens/community/comment_screen.dart';

/// A reusable comment button (Telegram-style). Tapping it opens the comment
/// screen for the given item. Used on weather, posts, market, and outbreak.
class CommentButton extends StatelessWidget {
  CommentButton({
    super.key,
    required this.title,
    required dynamic comments,
    this.onAddComment,
    this.onCommentsChanged,
    this.compact = false,
  }) : comments = toCommentList(comments);

  final String title;
  final List<Comment> comments;
  final ValueChanged<String>? onAddComment;

  /// Fires with the updated comment list so the parent can persist new
  /// comments back on the originating card / post.
  final ValueChanged<List<Comment>>? onCommentsChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => CommentScreen(
              title: title,
              comments: toCommentList(comments),
              onAddComment: onAddComment,
              onCommentsChanged: onCommentsChanged,
            ),
          ),
        );
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.mode_comment_outlined,
              size: compact ? 16 : 18,
              color: AppColors.primary,
            ),
            const SizedBox(width: 4),
            Text(
              '${comments.length}',
              style: TextStyle(
                fontSize: compact ? 12 : 13,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
