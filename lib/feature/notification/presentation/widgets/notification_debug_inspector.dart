import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import '../notification_deep_link.dart';

/// Debug-only: long-press a notification row to see exactly what the backend
/// sent for it, and what the app will do with it.
///
/// Exists because "the tap did nothing" is otherwise unanswerable without
/// reading logs — and the answer is nearly always one missing field. Showing
/// it on the row itself means whoever hits the bug can read the cause and copy
/// it to the API team without reproducing anything.
///
/// Compiled out of release builds by the [kDebugMode] guard at the call site.
Future<void> showNotificationDebugInspector(
  BuildContext context,
  NotificationModel notification,
) {
  final report = _report(notification);
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Notification payload'),
      content: SingleChildScrollView(
        child: SelectableText(
          report,
          style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: report));
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Copy'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

/// The fields that decide routing, then the verdict.
String _report(NotificationModel n) {
  final target = n.target;
  final buffer = StringBuffer()
    ..writeln('id:         ${n.id}')
    ..writeln('type:       ${n.rawType}')
    ..writeln('relatedId:  ${n.relatedId}')
    ..writeln('deepLink:   ${n.deepLink ?? '— (absent)'}')
    ..writeln();

  if (target == null) {
    buffer.writeln('target:     — (absent)');
  } else {
    buffer
      ..writeln('target.type:     ${target.rawType}')
      ..writeln('target.id:       ${target.id}')
      ..writeln('target.courseId: ${target.courseId ?? '— (absent)'}');
  }

  buffer
    ..writeln()
    ..writeln('Chevron shown: ${NotificationDeepLink.canOpen(target)}')
    ..writeln()
    // Typed, so the verdict matches the tap: `transaction_completed` routes by
    // type + relatedId, not by target alone.
    ..writeln(
      NotificationDeepLink.describe(
        target,
        type: n.type,
        relatedId: n.relatedId,
      ),
    );

  return buffer.toString();
}

/// Wraps [child] so a long-press opens the inspector — in debug builds only.
/// In release it returns [child] untouched, adding no gesture detector at all.
class NotificationDebugInspectable extends StatelessWidget {
  const NotificationDebugInspectable({
    super.key,
    required this.notification,
    required this.child,
  });

  final NotificationModel notification;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) return child;
    return GestureDetector(
      // Opaque would swallow taps meant for the row's own InkWell.
      behavior: HitTestBehavior.translucent,
      onLongPress: () {
        AppLogger.d(
          'Inspecting notification #${notification.id}',
          name: 'NOTIFY-RAW',
        );
        showNotificationDebugInspector(context, notification);
      },
      child: child,
    );
  }
}
