import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../auth/cubit/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../notification_deep_link.dart';
import '../widgets/index.dart';

/// The notifications screen: the student's own notifications, newest first,
/// filtered by the chips at the top and paged as the list is scrolled.
///
/// Login-only — guests have no notifications, so they get the sign-in gate
/// rather than a 401.
class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, auth) {
        if (!auth.isAuthenticated) {
          return BaseScaffoldWrapper(
            appBar: AppBar(title: const Text('Notifications')),
            body: const LoginRequiredView(
              icon: Icons.notifications_none_rounded,
              title: 'Stay in the loop',
              message:
                  'Log in to get course announcements, payment updates and Q&A replies.',
            ),
          );
        }
        // The cubit is app-wide (provided above the navigation shell) so the
        // bell badge and this list are always the same numbers.
        return const _NotificationsView();
      },
    );
  }
}

class _NotificationsView extends StatefulWidget {
  const _NotificationsView();

  @override
  State<_NotificationsView> createState() => _NotificationsViewState();
}

class _NotificationsViewState extends State<_NotificationsView> {
  final ScrollController _scroll = ScrollController();

  /// How close to the bottom (in px) the next page starts loading.
  static const double _loadMoreThreshold = 320;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // Opening the screen is the moment the list matters most — reconcile
    // against the server so anything the live channels missed shows up.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<NotificationCubit>().reconcile();
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final remaining =
        _scroll.position.maxScrollExtent - _scroll.position.pixels;
    if (remaining <= _loadMoreThreshold) {
      context.read<NotificationCubit>().loadMore();
    }
  }

  /// Opening a notification marks it read and follows the server's computed
  /// `deepLink`/`target`. One with no destination — an admin broadcast, say —
  /// opens as a popup instead: its image, its full message, and Close.
  void _open(NotificationModel notification) {
    context.read<NotificationCubit>().markAsRead(notification.id);
    if (NotificationDeepLink.open(notification)) return;
    NotificationPopup.show(context, id: notification.id, initial: notification);
  }

  /// A stable key per visual state so the switcher cross-fades skeleton →
  /// empty → list without re-animating on every read/arrival.
  String _bodyKey(NotificationState state) {
    switch (state.status) {
      case NotificationStatus.initial:
      case NotificationStatus.loading:
        return 'loading';
      case NotificationStatus.failure:
        return 'failure';
      case NotificationStatus.success:
        return state.items.isEmpty ? 'empty' : 'content';
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotificationCubit>();
    return BaseScaffoldWrapper(
      onPullToRefresh: cubit.refresh,
      // Rows run edge to edge like a standard inbox, so the screen drops the
      // wrapper's 16px gutter and each section pads itself instead.
      hPadding: 0,
      appBar: AppBar(
        title: const Text('Notifications'),
        actions: [
          BlocBuilder<NotificationCubit, NotificationState>(
            buildWhen: (previous, current) =>
                previous.hasUnread != current.hasUnread ||
                previous.isMarkingAll != current.isMarkingAll,
            builder: (context, state) {
              if (!state.hasUnread) return const SizedBox.shrink();
              return TextButton(
                onPressed: state.isMarkingAll ? null : cubit.markAllAsRead,
                child: Text(
                  'Mark all read',
                  style: context.textTheme.labelLarge?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          ),
          IconButton(
            tooltip: 'Notification settings',
            onPressed: () => context.pushNamed(AppRoutes.notificationSettings),
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: BlocConsumer<NotificationCubit, NotificationState>(
        listenWhen: (previous, current) =>
            previous.feedbackId != current.feedbackId,
        listener: (context, state) {
          final message = state.feedback;
          if (message != null) context.showSnackBar(message, isError: true);
        },
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppConstants.spacingMd,
                  AppConstants.spacingSm,
                  AppConstants.spacingMd,
                  AppConstants.spacingMd,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _UnreadSummary(unreadCount: state.unreadCount),
                    const SizedBox(height: AppConstants.spacingMd),
                    NotificationFilterBar(
                      query: state.query,
                      filters: state.filterOptions,
                      onChanged: cubit.applyQuery,
                    ),
                  ],
                ),
              ),
              Divider(
                height: 1,
                color: context.colors.outlineVariant.withValues(alpha: 0.7),
              ),
              Expanded(
                child: AnimatedContentSwitcher(
                  expand: true,
                  child: KeyedSubtree(
                    key: ValueKey(_bodyKey(state)),
                    child: _NotificationsBody(
                      state: state,
                      cubit: cubit,
                      scrollController: _scroll,
                      onOpen: _open,
                    ),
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

/// The one-line status above the filters: how many are unread right now.
class _UnreadSummary extends StatelessWidget {
  const _UnreadSummary({required this.unreadCount});

  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: unreadCount > 0 ? colors.primary : colors.outlineVariant,
          ),
        ),
        const SizedBox(width: AppConstants.spacingSm),
        Text(
          unreadCount == 0
              ? "You're all caught up"
              : '$unreadCount unread notification${unreadCount == 1 ? '' : 's'}',
          style: context.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _NotificationsBody extends StatelessWidget {
  const _NotificationsBody({
    required this.state,
    required this.cubit,
    required this.scrollController,
    required this.onOpen,
  });

  final NotificationState state;
  final NotificationCubit cubit;
  final ScrollController scrollController;
  final ValueChanged<NotificationModel> onOpen;

  @override
  Widget build(BuildContext context) {
    switch (state.status) {
      case NotificationStatus.initial:
      case NotificationStatus.loading:
        return const NotificationListSkeleton();
      case NotificationStatus.failure:
        return AppErrorView(failure: state.failure!, onRetry: cubit.refresh);
      case NotificationStatus.success:
        if (state.items.isEmpty) return _EmptyState(state: state, cubit: cubit);
        return _NotificationsList(
          state: state,
          cubit: cubit,
          scrollController: scrollController,
          onOpen: onOpen,
        );
    }
  }
}

/// Empty state. A filtered empty list is a different situation from an empty
/// inbox — one has an obvious fix ("clear filters"), the other doesn't.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.state, required this.cubit});

  final NotificationState state;
  final NotificationCubit cubit;

  @override
  Widget build(BuildContext context) {
    if (!state.query.isDefault) {
      return PremiumEmptyView(
        icon: Icons.filter_alt_off_rounded,
        title: 'Nothing matches these filters',
        message:
            'Try a different category, or clear the filters to see '
            'everything.',
        actionLabel: 'Clear filters',
        onAction: cubit.clearFilters,
      );
    }
    return PremiumEmptyView(
      icon: Icons.notifications_none_rounded,
      title: 'No notifications yet',
      message:
          'Course announcements, payment updates and replies to your '
          'questions will land here.',
      actionLabel: 'Browse courses',
      onAction: () => context.goNamed(AppRoutes.home),
    );
  }
}

/// The date-grouped list. Rows are flattened into one [ListView] with sticky-ish
/// section labels rather than nested scrollables, so paging and scroll position
/// stay simple.
class _NotificationsList extends StatelessWidget {
  const _NotificationsList({
    required this.state,
    required this.cubit,
    required this.scrollController,
    required this.onOpen,
  });

  final NotificationState state;
  final NotificationCubit cubit;
  final ScrollController scrollController;
  final ValueChanged<NotificationModel> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    // The list is newest-first, so groups come out in order and each one only
    // needs a header when it differs from the row above it.
    final entries = <Widget>[];
    NotificationDateGroup? currentGroup;

    for (final notification in state.items) {
      final group = NotificationDateGroup.of(notification.createdAt);
      final startsGroup = group != currentGroup;
      if (startsGroup) {
        currentGroup = group;
        entries.add(_GroupHeader(label: group.label));
      } else {
        // Hairline between rows *within* a group, indented past the medallion
        // so it reads as a separator and not as a full-width rule.
        entries.add(
          Divider(
            height: 1,
            indent: AppConstants.spacingMd + 44 + AppConstants.spacingMd - 4,
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
        );
      }
      entries.add(
        NotificationTile(
          notification: notification,
          onTap: () => onOpen(notification),
          onMarkRead: () => cubit.markAsRead(notification.id),
        ),
      );
    }

    if (state.isLoadingMore) {
      entries.add(const _LoadMoreIndicator());
    } else if (!state.hasNextPage && state.items.length > 6) {
      entries.add(const _EndOfList());
    }

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      children: entries,
    );
  }
}

/// "Today" / "Yesterday" / … band between date groups. Given a tinted full-width
/// strip rather than floating text so it separates the runs of edge-to-edge
/// rows on either side of it.
class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingSm - 1,
      ),
      child: Text(
        label.toUpperCase(),
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.onSurfaceVariant,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _LoadMoreIndicator extends StatelessWidget {
  const _LoadMoreIndicator();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
      child: Center(
        child: SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      ),
    );
  }
}

class _EndOfList extends StatelessWidget {
  const _EndOfList();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingLg),
      child: Center(
        child: Text(
          "That's everything",
          style: context.textTheme.labelSmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
