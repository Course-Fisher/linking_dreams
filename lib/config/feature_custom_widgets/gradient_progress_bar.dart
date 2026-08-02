import 'package:flutter/material.dart';

import '../../core/extensions/index.dart';

/// A rounded, gradient-filled progress bar (0–1). Used for course completion
/// on My Learning cards.
class GradientProgressBar extends StatelessWidget {
  const GradientProgressBar({super.key, required this.value, this.height = 6});

  /// Completion fraction, clamped to 0–1.
  final double value;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final clamped = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(height),
      child: LayoutBuilder(
        builder: (context, constraints) {
          return Stack(
            children: [
              Container(
                height: height,
                width: constraints.maxWidth,
                color: colors.surfaceContainerHighest,
              ),
              Container(
                height: height,
                width: constraints.maxWidth * clamped,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.primary,
                      colors.primary.withValues(alpha: 0.6),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
