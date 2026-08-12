import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/webview/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/index.dart';
import '../../../notification/index.dart';
import '../../../wishlist/index.dart';
import '../../cubit/index.dart';
import '../widgets/index.dart';

/// The Profile tab — login-only. Guests see a sign-in gate; signed-in users
/// get their account, stats and settings.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, auth) {
        if (!auth.isAuthenticated) {
          return const BaseScaffoldWrapper(
            extendBehindNavBar: true,
            body: LoginRequiredView(
              icon: Icons.person_outline_rounded,
              title: 'Your profile',
              message:
                  'Log in to manage your account, preferences and certificates.',
            ),
          );
        }
        return BlocProvider<ProfileCubit>.value(
          value: locator<ProfileCubit>()..ensureLoaded(),
          child: const _ProfileView(),
        );
      },
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  void _comingSoon(BuildContext context, String label) =>
      context.showSnackBar('$label is coming soon');

  Future<void> _confirmLogout(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Log out?'),
        content: const Text('You can sign back in anytime.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Log out'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    // Unregister this device's FCM token FIRST — that's a session-protected
    // request, so it has to go out while the bearer token is still valid.
    // Otherwise the device keeps receiving the previous account's push.
    await locator<NotificationCubit>().reset();
    // Revoke the session server-side and wipe all local storage (token +
    // anything else persisted). The router's auth guard sees the state flip to
    // signed-out and routes to the login screen automatically.
    await locator<AuthCubit>().signOut();
    // Drop the singleton caches so the next account starts clean — the Home
    // dashboard included, since `recommended` is personalised.
    locator<ProfileCubit>().reset();
    locator<WishlistCubit>().reset();
    locator<HomeCubit>().reset();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ProfileCubit>();
    return BaseScaffoldWrapper(
      isScreenScrollable: true,
      onPullToRefresh: cubit.load,
      extendBehindNavBar: true,
      body: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.only(
          top: AppConstants.spacingMd,
          bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Text(
            'Profile',
            style: context.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          BlocBuilder<ProfileCubit, ProfileState>(
            builder: (context, state) {
              return AnimatedContentSwitcher(
                child: switch (state.status) {
                  ProfileStatus.initial ||
                  ProfileStatus.loading => const ShimmerBox(
                    key: ValueKey('profile-loading'),
                    height: 232,
                  ),
                  ProfileStatus.failure => _HeaderError(
                    key: const ValueKey('profile-failure'),
                    onRetry: cubit.load,
                  ),
                  ProfileStatus.success => ProfileHeader(
                    key: const ValueKey('profile-success'),
                    student: state.profile!,
                    onEdit: () => context.pushNamed(AppRoutes.editProfile),
                  ),
                },
              );
            },
          ),
          const SizedBox(height: AppConstants.spacingLg),
          const _StatsRow(),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Account',
            tiles: [
              ProfileMenuTile(
                icon: Icons.person_outline_rounded,
                title: 'Edit profile',
                subtitle: 'Name, phone and bio',
                onTap: () => context.pushNamed(AppRoutes.editProfile),
              ),
              ProfileMenuTile(
                icon: Icons.tune_rounded,
                title: 'Learning preferences',
                subtitle: 'Personalize your recommendations',
                onTap: () => context.pushNamed(AppRoutes.preferences),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Teaching',
            tiles: [
              ProfileMenuTile(
                icon: Icons.cast_for_education_outlined,
                title: 'Become an instructor',
                subtitle: 'Create courses and start earning',
                onTap: () => context.pushNamed(
                  AppRoutes.webView,
                  extra: const WebViewArgs(
                    url: AppConstants.instructorSignupUrl,
                    title: 'Become an Instructor',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Activity',
            tiles: [
              ProfileMenuTile(
                icon: Icons.school_outlined,
                title: 'My Learning',
                onTap: () => context.goNamed(AppRoutes.myLearning),
              ),
              ProfileMenuTile(
                icon: Icons.favorite_border_rounded,
                title: 'Wishlist',
                onTap: () => context.goNamed(AppRoutes.wishlist),
              ),
              ProfileMenuTile(
                icon: Icons.workspace_premium_outlined,
                title: 'Certificates',
                onTap: () => _comingSoon(context, 'Certificates'),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Settings',
            tiles: [
              ProfileMenuTile(
                icon: Icons.notifications_none_rounded,
                title: 'Notifications',
                subtitle: 'Choose what gets pushed to this device',
                onTap: () => context.pushNamed(AppRoutes.notificationSettings),
              ),
              ProfileMenuTile(
                icon: Icons.help_outline_rounded,
                title: 'Help & support',
                onTap: () => _comingSoon(context, 'Help & support'),
              ),
              ProfileMenuTile(
                icon: Icons.info_outline_rounded,
                title: 'About',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: AppConstants.appName,
                  applicationVersion: AppConstants.appVersion,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Session',
            tiles: [
              ProfileMenuTile(
                icon: Icons.logout_rounded,
                title: 'Log out',
                destructive: true,
                showChevron: false,
                onTap: () => _confirmLogout(context),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          Center(
            child: Text(
              'v${AppConstants.appVersion}',
              style: context.textTheme.labelSmall?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Two quick-glance tiles: wishlist size (shared [WishlistCubit]) and the
/// number of chosen learning interests.
class _StatsRow extends StatelessWidget {
  const _StatsRow();

  @override
  Widget build(BuildContext context) {
    final savedCount = context.select<WishlistCubit, int>(
      (cubit) => cubit.state.items.length,
    );
    final interests = context.select<ProfileCubit, int>(
      (cubit) => cubit.state.preferences.length,
    );
    return Row(
      children: [
        _StatTile(
          value: '$savedCount',
          label: 'Saved',
          icon: Icons.favorite_rounded,
        ),
        const SizedBox(width: AppConstants.spacingMd),
        _StatTile(
          value: '$interests',
          label: 'Interests',
          icon: Icons.interests_rounded,
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.value,
    required this.label,
    required this.icon,
  });

  final String value;
  final String label;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.radius + 2),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppConstants.radius - 2),
              ),
              child: Icon(icon, size: 20, color: colors.primary),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderError extends StatelessWidget {
  const _HeaderError({required this.onRetry, super.key});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 28,
            backgroundColor: colors.surfaceContainerHigh,
            child: Icon(
              Icons.person_off_outlined,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            "Couldn't load your profile",
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Sign in to see your profile details.',
            textAlign: TextAlign.center,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Retry'),
          ),
        ],
      ),
    );
  }
}
