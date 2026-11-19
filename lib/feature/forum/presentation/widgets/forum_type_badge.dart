import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// A small pill labelling a thread's type (Question / Discussion / Announcement)
/// with a type-specific tint and icon.
class ForumTypeBadge extends StatelessWidget {
  const ForumTypeBadge({super.key, required this.type, this.compact = false});

  final ForumThreadType type;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = colorFor(context, type);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : AppConstants.spacingSm,
        vertical: compact ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(type.icon, size: compact ? 12 : 14, color: color),
          SizedBox(width: compact ? 3 : 5),
          Text(
            type.label,
            style:
                (compact
                        ? context.textTheme.labelSmall
                        : context.textTheme.labelMedium)
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }

  static Color colorFor(BuildContext context, ForumThreadType type) {
    final colors = context.colors;
    return switch (type) {
      ForumThreadType.question => colors.primary,
      ForumThreadType.discussion => colors.onSurfaceVariant,
      ForumThreadType.announcement => AppColors.ratingText,
    };
  }
}

/// The green "Answered" chip shown on resolved questions.
class ForumAnsweredBadge extends StatelessWidget {
  const ForumAnsweredBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.successColor(context);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : AppConstants.spacingSm,
        vertical: compact ? 1 : 3,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.check_circle_rounded,
            size: compact ? 12 : 14,
            color: color,
          ),
          SizedBox(width: compact ? 3 : 5),
          Text(
            'Answered',
            style:
                (compact
                        ? context.textTheme.labelSmall
                        : context.textTheme.labelMedium)
                    ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}
