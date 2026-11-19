import 'package:flutter/material.dart';

import '../../../../core/index.dart';
import '../../models/index.dart';
import '../notification_deep_link.dart';
import 'notification_debug_inspector.dart';
import 'notification_visuals.dart';

/// One row in the notifications list.
///
/// Standard inbox row rather than a card: full-bleed, separated by hairline
/// dividers, with a circular icon medallion, the message as the primary line
/// and a quiet meta line under it. Cards-per-row put a box around every entry
/// and made a long list read as twenty competing objects.
///
/// Unread is carried by three quiet signals at once — a faint primary wash, a
/// heavier message weight and a dot beside the timestamp — so a run of unread
/// rows is obvious while scrolling without shouting.
///
/// Swiping right-to-left marks the row read in place. The [Dismissible] never
/// actually dismisses (its `confirmDismiss` always returns false); it's used
/// for the drag affordance, since removing the row would hide a notification
/// the user still wants to see.
class NotificationTile extends StatelessWidget {
  const NotificationTile({
    super.key,
    required this.notification,
    required this.onTap,
    this.onMarkRead,
  });

  final NotificationModel notification;
  final VoidCallback onTap;

  /// Swipe-to-mark-read. Omitted for rows that are already read.
  final VoidCallback? onMarkRead;

  @override
  Widget build(BuildContext context) {
    // Long-press reveals the raw payload + why it does or doesn't route.
    // Debug builds only — a no-op wrapper in release.
    final Widget row = NotificationDebugInspectable(
      notification: notification,
      child: _Row(notification: notification, onTap: onTap),
    );
    if (notification.isRead || onMarkRead == null) return row;

    return Dismissible(
      key: ValueKey('notification-${notification.id}'),
      direction: DismissDirection.endToStart,
      background: const _MarkReadBackground(),
      confirmDismiss: (_) async {
        onMarkRead!();
        // Never remove the row — the swipe marks it read, it stays in the list.
        return false;
      },
      child: row,
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.notification, required this.onTap});

  final NotificationModel notification;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final unread = !notification.isRead;
    final tint = notification.type.tint(context);

    return Material(
      // A 4% wash: enough to group the unread run, not enough to fight the
      // pink accents inside the row.
      color: unread ? colors.primary.withValues(alpha: 0.04) : colors.surface,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingMd,
            vertical: AppConstants.spacingMd - 2,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Leading(
                icon: notification.type.icon,
                tint: tint,
                imageUrl: notification.imageUrl,
              ),
              const SizedBox(width: AppConstants.spacingMd - 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      notification.message,
                      style: context.textTheme.bodyMedium?.copyWith(
                        color: colors.onSurface,
                        fontWeight: unread ? FontWeight.w600 : FontWeight.w400,
                        height: 1.35,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingXs + 1),
                    Row(
                      children: [
                        if (unread) ...[
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: colors.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                        ],
                        Flexible(
                          child: Text(
                            _typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.textTheme.labelSmall?.copyWith(
                              color: tint,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          ' · ${notificationAge(notification.createdAt)}',
                          style: context.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // The chevron promises a destination, so it asks the router the
              // same question the tap will: a target the app can't actually
              // reach (a `lesson` with no `courseId`, say) shows no chevron
              // rather than a tap that appears to do nothing.
              if (NotificationDeepLink.canOpen(notification.target)) ...[
                const SizedBox(width: AppConstants.spacingSm),
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// The type label under the message. Falls back to the raw wire value for a
  /// type this build doesn't know, so it's never blank.
  String get _typeLabel {
    if (notification.type != NotificationType.unknown) {
      return notification.type.label;
    }
    return notification.rawType.isEmpty
        ? 'Notification'
        : notification.rawType.replaceAll('_', ' ');
  }
}

/// What shows behind the row while swiping to mark read.
class _MarkReadBackground extends StatelessWidget {
  const _MarkReadBackground();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      color: colors.primary.withValues(alpha: 0.12),
      alignment: Alignment.centerRight,
      padding: const EdgeInsets.symmetric(horizontal: AppConstants.spacingLg),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.done_all_rounded, size: 19, color: colors.primary),
          const SizedBox(width: AppConstants.spacingSm),
          Text(
            'Mark read',
            style: context.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// The 44×44 leading slot: the notification's own thumbnail when it has one,
/// otherwise a tinted circular medallion carrying the type icon.
class _Leading extends StatelessWidget {
  const _Leading({required this.icon, required this.tint, this.imageUrl});

  final IconData icon;
  final Color tint;
  final String? imageUrl;

  static const double _size = 44;

  @override
  Widget build(BuildContext context) {
    if (imageUrl != null) {
      return ClipOval(
        child: AdaptiveImage(
          imageUrl: imageUrl,
          width: _size,
          height: _size,
          fit: BoxFit.cover,
          borderRadius: BorderRadius.zero,
        ),
      );
    }
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, size: 21, color: tint),
    );
  }
}
