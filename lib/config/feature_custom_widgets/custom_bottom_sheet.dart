import 'package:flutter/material.dart';
import 'package:linking_dreams/core/constants/app_constants.dart';

class CustomBottomSheet extends StatelessWidget {
  final Widget child;
  final String? title;
  final bool showDragHandle;

  /// Extra bottom padding to clear UI above the sheet (e.g. a nav bar).
  final double bottomNavBarPadding;

  const CustomBottomSheet({
    super.key,
    required this.child,
    this.title,
    this.showDragHandle = true,
    this.bottomNavBarPadding = 0,
  });

  static Future<T?> show<T>({
    required BuildContext context,
    required Widget child,
    String? title,
    bool showDragHandle = true,
    bool isScrollControlled = true,
    bool isDismissible = true,
    double bottomNavBarPadding = 0,
  }) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: isScrollControlled,
      isDismissible: isDismissible,
      // Opaque so the sheet fills the entire area from its top edge down —
      // no see-through gap above the rounded corners.
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => CustomBottomSheet(
        title: title,
        showDragHandle: showDragHandle,
        bottomNavBarPadding: bottomNavBarPadding,
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final navClearance = bottomNavBarPadding > 0
        ? bottomNavBarPadding
        : MediaQuery.of(context).padding.bottom + 10;

    return SafeArea(
      bottom: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showDragHandle)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Container(
                height: 4,
                width: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.onSurfaceVariant.withValues(
                    alpha: 0.65,
                  ),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          if (title != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingLg,
              ),
              child: Text(
                title!,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
          ],
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                AppConstants.spacingLg,
                0,
                AppConstants.spacingLg,
                0, // bottomInset + navClearance - 30,
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}
