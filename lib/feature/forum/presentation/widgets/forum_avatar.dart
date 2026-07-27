import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../models/index.dart';

/// A circular author avatar: the profile image when present, otherwise a tinted
/// initials chip. The tint is derived from the name so it's stable per person.
class ForumAvatar extends StatelessWidget {
  const ForumAvatar({super.key, required this.author, this.size = 36});

  final ForumAuthor author;
  final double size;

  @override
  Widget build(BuildContext context) {
    final image = author.image;
    if (image != null && image.isNotEmpty) {
      return AdaptiveImage(
        imageUrl: image,
        width: size,
        height: size,
        shape: BoxShape.circle,
        fit: BoxFit.cover,
      );
    }

    final tint = _tint(context, author.displayName);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tint, shape: BoxShape.circle),
      child: Text(
        author.initials,
        style: context.textTheme.labelMedium?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          fontSize: size * 0.36,
        ),
      ),
    );
  }

  Color _tint(BuildContext context, String name) {
    // A calm palette drawn from the scheme so avatars vary without clashing.
    final colors = context.colors;
    final palette = <Color>[
      colors.primary,
      colors.tertiary,
      colors.secondary,
      AppColors.ratingText,
    ];
    final hash = name.codeUnits.fold<int>(0, (a, b) => a + b);
    return palette[hash % palette.length];
  }
}
