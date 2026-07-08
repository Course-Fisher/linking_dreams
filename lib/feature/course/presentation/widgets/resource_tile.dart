import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';

class ResourceTile extends StatelessWidget {
  const ResourceTile({super.key, required this.resource});

  final ResourceModel resource;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final locked = !resource.isFree && resource.fileUrl == null;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        locked ? Icons.lock_outline : Icons.file_download_outlined,
        color: locked ? colors.onSurfaceVariant : colors.primary,
      ),
      title: Text(resource.title),
      subtitle: locked ? const Text('Purchase the course to unlock') : null,
      onTap: locked
          ? null
          : () => context.showSnackBar('Download coming soon'),
    );
  }
}
