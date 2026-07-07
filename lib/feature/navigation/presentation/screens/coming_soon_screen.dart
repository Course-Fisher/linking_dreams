import 'package:flutter/material.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

/// Placeholder body for a bottom-nav tab that hasn't been built out yet.
class ComingSoonScreen extends StatelessWidget {
  const ComingSoonScreen({super.key, required this.title, required this.icon});

  final String title;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return BaseScaffoldWrapper(
      appBar: AppBar(title: Text(title)),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 56, color: colors.onSurfaceVariant),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              '$title is coming soon',
              style: context.textTheme.titleMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
