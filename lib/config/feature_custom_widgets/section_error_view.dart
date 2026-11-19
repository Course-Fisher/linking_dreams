import 'package:flutter/material.dart';

import '../../core/index.dart';

/// Compact inline error state for a single section of a screen (e.g. one
/// rail on a dashboard) — shows the failure message and a retry button
/// without taking over the whole page, so the rest of the screen keeps
/// working when only one request failed.
class SectionErrorView extends StatelessWidget {
  const SectionErrorView({
    super.key,
    required this.failure,
    required this.onRetry,
  });

  final Failure failure;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(failure.icon, size: 28, color: colors.error),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            failure.displayMessage,
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          TextButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}
