import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/auth/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/index.dart';
import '../../../notification/index.dart';
import '../../../wishlist/index.dart';
import '../../cubit/index.dart';
import '../widgets/index.dart';
import 'edit_profile_screen.dart';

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

/// Asks the user to confirm signing out, then runs [onConfirm] — the actual
/// teardown — while this dialog is still on screen.
///
/// Keeping the work inside the dialog is the point: signing out makes two
/// network calls, and dismissing first left the user tapping "Log out" and then
/// staring at an unchanged Profile screen until the router finally moved. Here
/// the button becomes a spinner the moment it's tapped and the dialog closes
/// only once the session is really gone, with the router's auth guard taking
/// over from there.
///
/// Top-level (rather than a method on the private view) so it can be pumped in
/// a widget test without the whole Profile screen behind it.
Future<void> showLogoutConfirmation(
  BuildContext context, {
  required Future<void> Function() onConfirm,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _LogoutDialog(onConfirm: onConfirm),
  );
}

class _LogoutDialog extends StatefulWidget {
  const _LogoutDialog({required this.onConfirm});

  final Future<void> Function() onConfirm;

  @override
  State<_LogoutDialog> createState() => _LogoutDialogState();
}

class _LogoutDialogState extends State<_LogoutDialog> {
  bool _signingOut = false;

  Future<void> _confirm() async {
    setState(() => _signingOut = true);
    try {
      await widget.onConfirm();
    } catch (e, stackTrace) {
      // Logged, not rethrown: this runs from a tap handler, so letting it fly
      // would surface as an unhandled async error with no one to catch it. The
      // sign-out path wipes local state regardless of what failed, so the user
      // is signed out either way — the log is for us, not them.
      AppLogger.e('Sign-out failed: $e', name: 'AUTH', stackTrace: stackTrace);
    } finally {
      // Always close, even if the teardown threw: a dialog stranded over the
      // login screen would be the worse failure. `mounted` covers the case
      // where the router already tore this route down.
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return PopScope(
      // Mid-sign-out there is nothing to go back to — the session is already
      // being dismantled. This also blocks the barrier tap and the system back
      // gesture, not just the Cancel button.
      canPop: !_signingOut,
      child: AlertDialog(
        title: const Text('Log out?'),
        content: Text(
          _signingOut
              ? 'Signing you out of this device…'
              : 'You can sign back in anytime.',
        ),
        actions: [
          // IntrinsicHeight + stretch, because the text and filled button themes
          // carry different padding: left to centre themselves the two would sit
          // on the same line at visibly different heights, and Cancel's tap
          // target would be shorter than the button beside it. This sizes the
          // row to the taller one and fills both to it, with no hardcoded height
          // to drift from the theme.
          //
          // The Row itself is what keeps them on one line at all: the theme
          // gives the filled button an infinite *minimum width*
          // (`Size.fromHeight`), which an AlertDialog's OverflowBar — measuring
          // against loose constraints — can never fit alongside anything, so it
          // stacks them. Expanded hands each a tight width, clamping that
          // minimum.
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: TextButton(
                    onPressed: _signingOut
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: FilledButton(
                    onPressed: _signingOut ? null : _confirm,
                    // Disabled-while-busy would otherwise grey the button out
                    // (M3's default disabled fill), which reads as "broken"
                    // rather than "working". Keep the brand fill, dimmed.
                    style: FilledButton.styleFrom(
                      disabledBackgroundColor: colors.primary.withValues(
                        alpha: 0.7,
                      ),
                      disabledForegroundColor: colors.onPrimary,
                    ),
                    child: _signingOut
                        ? SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: colors.onPrimary,
                            ),
                          )
                        : const Text('Log out'),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileView extends StatelessWidget {
  const _ProfileView();

  Future<void> _changePhoto(BuildContext context) async {
    final cubit = context.read<ProfileCubit>();
    final file = await pickProfilePhoto(context);
    if (file == null || !context.mounted) return;
    context.showSnackBar('Uploading photo…');
    final failure = await cubit.uploadAvatar(file);
    if (!context.mounted) return;
    if (failure == null) {
      context.showSnackBar('Photo updated');
    } else {
      context.showFailureSnackBar(failure);
    }
  }

  Future<void> _confirmLogout(BuildContext context) =>
      showLogoutConfirmation(context, onConfirm: _signOut);

  /// How long the push-unregister leg gets before the sign-out moves on without
  /// it. It is a courtesy to the *server* (stop pushing to this device), not
  /// something the user should wait on — and it must never be the reason a
  /// sign-out stalls.
  static const Duration _pushUnregisterBudget = Duration(seconds: 5);

  Future<void> _signOut() async {
    // Unregister this device's FCM token FIRST — that's a session-protected
    // request, so it has to go out while the bearer token is still valid.
    // Otherwise the device keeps receiving the previous account's push.
    //
    // Bounded *and* guarded: this used to be an unprotected await, so a throw
    // here (or a request inheriting Dio's 3-minute timeout) abandoned the rest
    // of the sign-out entirely — leaving the user signed in with push already
    // torn down.
    try {
      await locator<NotificationCubit>().reset().timeout(
        _pushUnregisterBudget,
        onTimeout: () => AppLogger.i(
          'Push unregister timed out — continuing the sign-out',
          name: 'AUTH',
        ),
      );
    } catch (e) {
      AppLogger.e('Push unregister failed during sign-out: $e', name: 'AUTH');
    }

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
                  // Only reached on a fresh install — normally the cubit seeds
                  // the header from the cached session user and goes straight
                  // to `success`, so there's nothing to wait behind.
                  ProfileStatus.initial ||
                  ProfileStatus.loading => const ProfileHeaderSkeleton(
                    key: ValueKey('profile-loading'),
                  ),
                  ProfileStatus.failure => _HeaderError(
                    key: const ValueKey('profile-failure'),
                    onRetry: cubit.load,
                  ),
                  ProfileStatus.success => ProfileHeader(
                    key: const ValueKey('profile-success'),
                    student: state.profile!,
                    onEdit: () => context.pushNamed(AppRoutes.editProfile),
                    onChangePhoto: () => _changePhoto(context),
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
              ProfileMenuTile(
                icon: Icons.lock_outline_rounded,
                title: 'Change password',
                subtitle: 'Signs you out on other devices',
                onTap: () => context.pushNamed(AppRoutes.changePassword),
              ),
              // Required by both stores, and required to sit somewhere a
              // reviewer will find it — Apple names "the app's account
              // settings" as the expected home, which is this section. It is
              // deliberately NOT in "Session" next to Log out: the two read as
              // neighbours there, and the whole point is that they are not.
              ProfileMenuTile(
                icon: Icons.delete_forever_outlined,
                title: 'Delete account',
                subtitle: 'Permanently remove your account and data',
                destructive: true,
                onTap: () => openDeleteAccount(context),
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
                onTap: () => openInstructorSignup(context),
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
                icon: Icons.receipt_long_outlined,
                title: 'My Transactions',
                subtitle: 'Orders and payment status',
                onTap: () => context.pushNamed(AppRoutes.transactionsList),
              ),
              ProfileMenuTile(
                icon: Icons.workspace_premium_outlined,
                title: 'Certificates',
                subtitle: 'Courses you have completed',
                onTap: () => context.pushNamed(AppRoutes.certificates),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
          ProfileMenuSection(
            title: 'Settings',
            tiles: [
              ValueListenableBuilder<ThemeMode>(
                valueListenable: locator<ThemeModeController>(),
                builder: (context, mode, _) => ProfileMenuTile(
                  icon: mode.icon,
                  title: 'Appearance',
                  subtitle: mode.label,
                  onTap: () => _pickThemeMode(context, mode),
                ),
              ),
              ProfileMenuTile(
                icon: Icons.notifications_none_rounded,
                title: 'Notifications',
                subtitle: 'Choose what gets pushed to this device',
                onTap: () => context.pushNamed(AppRoutes.notificationSettings),
              ),
              ProfileMenuTile(
                icon: Icons.help_outline_rounded,
                title: 'Help & support',
                subtitle: 'FAQs and how to reach us',
                onTap: () => context.pushNamed(AppRoutes.helpSupport),
              ),
              ProfileMenuTile(
                icon: Icons.info_outline_rounded,
                title: 'About',
                subtitle: 'Version ${locator<AppInfo>().versionWithBuild}',
                onTap: () => showAboutDialog(
                  context: context,
                  applicationName: AppConstants.appName,
                  applicationVersion:
                      'Version ${locator<AppInfo>().versionWithBuild}',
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
          const SizedBox(height: AppConstants.spacingMd),
          const AppVersionFooter(),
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

/// System default / Light / Dark. Applies immediately and is remembered on
/// this phone.
Future<void> _pickThemeMode(BuildContext context, ThemeMode current) async {
  final picked = await showModalBottomSheet<ThemeMode>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: RadioGroup<ThemeMode>(
        groupValue: current,
        onChanged: (mode) => Navigator.of(sheetContext).pop(mode),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spacingLg,
                0,
                AppConstants.spacingLg,
                AppConstants.spacingSm,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Appearance',
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
              ),
            ),
            for (final mode in ThemeMode.values)
              RadioListTile<ThemeMode>(
                value: mode,
                title: Text(mode.label),
                secondary: Icon(mode.icon),
              ),
            const SizedBox(height: AppConstants.spacingSm),
          ],
        ),
      ),
    ),
  );
  if (picked != null) await locator<ThemeModeController>().set(picked);
}
