import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/cubit/index.dart';
import '../../cubit/index.dart';

/// The bell + unread badge, for the Home header.
///
/// Both cubits are read straight off the locator rather than the widget tree,
/// the way [AuthCubit] is read everywhere else in the app. That's deliberate:
/// this widget is meant to be droppable into any header without the host
/// having to provide anything, and both are app-wide singletons anyway.
/// Rebuilds are still narrow — `buildWhen` limits them to an actual change in
/// the count, so an SSE arrival bumps the badge and nothing else.
///
/// Hidden for guests, who have no notifications to count.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      buildWhen: (previous, current) =>
          previous.isAuthenticated != current.isAuthenticated,
      builder: (context, auth) =>
          auth.isAuthenticated ? const _Bell() : const SizedBox.shrink(),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell();

  /// Counts above this render as "99+" so the badge can't outgrow the bell.
  static const int _maxBadgeCount = 99;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<NotificationCubit, NotificationState>(
      bloc: locator<NotificationCubit>(),
      buildWhen: (previous, current) =>
          previous.unreadCount != current.unreadCount,
      builder: (context, state) => _build(context, state.unreadCount),
    );
  }

  Widget _build(BuildContext context, int unread) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: unread == 0 ? 'Notifications' : 'Notifications, $unread unread',
      child: IconButton(
        onPressed: () => context.pushNamed(AppRoutes.notifications),
        style: IconButton.styleFrom(
          backgroundColor: colors.surfaceContainerLow,
          shape: const CircleBorder(),
        ),
        icon: Stack(
          clipBehavior: Clip.none,
          children: [
            Icon(
              unread > 0
                  ? Icons.notifications_rounded
                  : Icons.notifications_none_rounded,
              color: colors.onSurface,
            ),
            if (unread > 0)
              Positioned(
                top: -4,
                right: -6,
                child: _Badge(
                  label: unread > _maxBadgeCount
                      ? '$_maxBadgeCount+'
                      : '$unread',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      constraints: const BoxConstraints(minWidth: 18),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: colors.primary,
        borderRadius: BorderRadius.circular(100),
        // Ring in the surface colour so the badge stays legible against the
        // bell glyph it overlaps.
        border: Border.all(color: colors.surface, width: 1.5),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.onPrimary,
          fontWeight: FontWeight.w800,
          fontSize: 10,
          height: 1.3,
        ),
      ),
    );
  }
}
