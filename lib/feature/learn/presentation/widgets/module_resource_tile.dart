import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

class ModuleResourceTile extends StatelessWidget {
  const ModuleResourceTile({super.key, required this.resource});

  final ModuleResourceModel resource;

  Future<void> _open(BuildContext context) async {
    final url = resource.primaryUrl;
    if (url == null) {
      context.showSnackBar('This resource is unavailable');
      return;
    }
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this resource", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(AppConstants.radius),
        ),
        child: Icon(resource.icon, size: 20, color: colors.primary),
      ),
      title: Text(
        resource.title,
        style: context.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(resource.type.toUpperCase()),
      trailing: Icon(
        Icons.open_in_new_rounded,
        size: 18,
        color: colors.primary,
      ),
      onTap: () => _open(context),
    );
  }
}
