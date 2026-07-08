import 'package:flutter/material.dart';

import '../../core/constants/index.dart';
import '../../core/error/index.dart';
import '../../core/extensions/index.dart';

/// A reusable full-screen error state driven by a [Failure]. Shows the failure
/// icon, title and message, and a Retry button when the failure is retryable
/// (or whenever [onRetry] is supplied). Use this everywhere instead of building
/// ad-hoc error columns so error states look and behave consistently.
class AppErrorView extends StatelessWidget {
  const AppErrorView({super.key, required this.failure, this.onRetry});

  final Failure failure;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(failure.icon, size: 56, color: context.colors.error),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              failure.title,
              style: context.textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              failure.displayMessage,
              style: context.textTheme.bodyMedium
                  ?.copyWith(color: context.colors.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppConstants.spacingLg),
              FilledButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
