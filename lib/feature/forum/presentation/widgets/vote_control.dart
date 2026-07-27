import 'package:flutter/material.dart';

import '../../../../core/index.dart';

/// An upvote pill: an arrow + count that fills pink when the caller has voted.
/// Lays out vertically (thread/post rail) or horizontally (compact rows).
class VoteControl extends StatelessWidget {
  const VoteControl({
    super.key,
    required this.count,
    required this.hasVoted,
    required this.onTap,
    this.axis = Axis.vertical,
    this.compact = false,
  });

  final int count;
  final bool hasVoted;
  final VoidCallback onTap;
  final Axis axis;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = hasVoted;
    final fg = active ? colors.primary : colors.onSurfaceVariant;
    final bg = active
        ? colors.primary.withValues(alpha: 0.12)
        : colors.surfaceContainerHighest;
    final double iconSize = compact ? 16 : 18;

    final children = <Widget>[
      Icon(Icons.arrow_upward_rounded, size: iconSize, color: fg),
      SizedBox(width: axis == Axis.horizontal ? 4 : 0, height: 1),
      Text(
        '$count',
        style: context.textTheme.labelMedium?.copyWith(
          color: fg,
          fontWeight: FontWeight.w700,
        ),
      ),
    ];

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppConstants.radius * 3),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppConstants.radius * 3),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppConstants.spacingSm : 10,
            vertical: compact ? 4 : AppConstants.spacingSm,
          ),
          child: axis == Axis.vertical
              ? Column(mainAxisSize: MainAxisSize.min, children: children)
              : Row(mainAxisSize: MainAxisSize.min, children: children),
        ),
      ),
    );
  }
}
