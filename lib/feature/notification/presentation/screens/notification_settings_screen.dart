import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';

/// Push notification settings — the four switches behind
/// `GET`/`PATCH /notifications/preferences`.
///
/// The copy is deliberate about scope: these switches only silence **push**.
/// Every notification is still stored, still arrives on the live feed and still
/// shows in the list, so a user turning something off doesn't lose it.
class NotificationSettingsScreen extends StatelessWidget {
  const NotificationSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<NotificationPreferencesCubit>(
      create: (_) => locator<NotificationPreferencesCubit>()..load(),
      child: const _NotificationSettingsView(),
    );
  }
}

class _NotificationSettingsView extends StatelessWidget {
  const _NotificationSettingsView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<NotificationPreferencesCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Notifications')),
      body:
          BlocConsumer<
            NotificationPreferencesCubit,
            NotificationPreferencesState
          >(
            listenWhen: (previous, current) =>
                previous.feedbackId != current.feedbackId,
            listener: (context, state) {
              final message = state.feedback;
              if (message != null) context.showSnackBar(message, isError: true);
            },
            builder: (context, state) {
              switch (state.status) {
                case NotificationPreferencesStatus.initial:
                case NotificationPreferencesStatus.loading:
                  return const _SettingsSkeleton();
                case NotificationPreferencesStatus.failure:
                  return AppErrorView(
                    failure: state.failure!,
                    onRetry: cubit.load,
                  );
                case NotificationPreferencesStatus.success:
                  return _SettingsForm(state: state, cubit: cubit);
              }
            },
          ),
    );
  }
}

class _SettingsForm extends StatelessWidget {
  const _SettingsForm({required this.state, required this.cubit});

  final NotificationPreferencesState state;
  final NotificationPreferencesCubit cubit;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final preferences = state.preferences;

    return ListView(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      children: [
        const SizedBox(height: AppConstants.spacingSm),
        _InfoStrip(),
        const SizedBox(height: AppConstants.spacingLg),
        _SettingsCard(
          children: [
            _PreferenceSwitch(
              icon: Icons.notifications_active_rounded,
              title: 'Push notifications',
              subtitle:
                  'The master switch. Turn this off and nothing is pushed to '
                  'this account on any device.',
              value: preferences.pushEnabled,
              onChanged: cubit.setPushEnabled,
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        Padding(
          padding: const EdgeInsets.only(
            left: AppConstants.spacingSm,
            bottom: AppConstants.spacingSm,
          ),
          child: Text(
            'WHAT TO PUSH',
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
        _SettingsCard(
          children: [
            for (final key in NotificationPreferenceKey.values)
              _PreferenceSwitch(
                icon: _iconFor(key),
                title: key.label,
                subtitle: key.description,
                value: preferences.valueOf(key),
                // The category switches are meaningless while the master switch
                // is off, so they grey out — but keep their stored value, so
                // turning push back on restores exactly what was chosen.
                enabled: preferences.pushEnabled,
                onChanged: (value) => cubit.setCategory(key, value),
              ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingSm,
          ),
          child: Text(
            'Sign-in alerts, enrolment confirmations and review activity are '
            'always pushed while push is on — they\'re one-off and '
            'account-critical rather than a recurring stream.',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.4,
            ),
          ),
        ),
      ],
    );
  }

  static IconData _iconFor(NotificationPreferenceKey key) => switch (key) {
    NotificationPreferenceKey.courseUpdates => Icons.campaign_rounded,
    NotificationPreferenceKey.transactionUpdates => Icons.receipt_long_rounded,
    NotificationPreferenceKey.qaUpdates => Icons.forum_rounded,
  };
}

/// The "these only affect push" note, in the same tinted strip the Preferences
/// onboarding uses.
class _InfoStrip extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Row(
        children: [
          Icon(Icons.info_outline_rounded, color: colors.primary, size: 22),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Text(
              'These only control push alerts. Everything still appears in '
              'your notifications list.',
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurface,
                height: 1.4,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bordered card grouping switch rows, matching the Profile menu sections.
class _SettingsCard extends StatelessWidget {
  const _SettingsCard({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 60,
                color: colors.outlineVariant.withValues(alpha: 0.5),
              ),
            children[i],
          ],
        ],
      ),
    );
  }
}

class _PreferenceSwitch extends StatelessWidget {
  const _PreferenceSwitch({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final tint = enabled ? colors.primary : colors.onSurfaceVariant;
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm,
          vertical: AppConstants.spacingSm + 2,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AppConstants.radius - 2),
              ),
              child: Icon(icon, size: 20, color: tint),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: context.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: context.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Switch.adaptive(
              value: value,
              onChanged: enabled ? onChanged : null,
            ),
          ],
        ),
      ),
    );
  }
}

class _SettingsSkeleton extends StatelessWidget {
  const _SettingsSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm),
      physics: const NeverScrollableScrollPhysics(),
      children: const [
        ShimmerBox(height: 68),
        SizedBox(height: AppConstants.spacingLg),
        ShimmerBox(height: 72),
        SizedBox(height: AppConstants.spacingLg),
        ShimmerBox(height: 220),
      ],
    );
  }
}
