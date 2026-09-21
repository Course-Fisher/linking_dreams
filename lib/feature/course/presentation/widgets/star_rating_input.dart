import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

/// A tappable 1–5 star row for picking a rating.
///
/// Read-only star rows elsewhere (cards, [ReviewTile]) draw their own small
/// icons; this one is sized for touch and is the only star widget that takes
/// input.
class StarRatingInput extends StatelessWidget {
  const StarRatingInput({
    super.key,
    required this.rating,
    required this.onChanged,
    this.size = 40,
    this.enabled = true,
  });

  /// 0–5, where 0 means nothing picked yet.
  final int rating;

  final ValueChanged<int> onChanged;
  final double size;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        for (var star = 1; star <= 5; star++)
          Semantics(
            button: true,
            selected: star <= rating,
            label: '$star star${star == 1 ? '' : 's'}',
            child: InkResponse(
              onTap: enabled ? () => onChanged(star) : null,
              radius: size * 0.6,
              child: Padding(
                padding: const EdgeInsets.all(AppConstants.spacingXs),
                child: Icon(
                  star <= rating
                      ? Icons.star_rounded
                      : Icons.star_border_rounded,
                  size: size,
                  color: star <= rating
                      ? AppColors.ratingStar
                      : colors.onSurfaceVariant.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
