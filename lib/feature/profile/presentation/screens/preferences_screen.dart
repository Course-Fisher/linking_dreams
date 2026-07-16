import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// Lets the student pick the categories that drive their recommendations,
/// saved via the shared [ProfileCubit] (`PUT /students/me/preferences`).
///
/// Two modes:
///  * [onboarding] — the one-time post-sign-up flow (Udemy-style): serif
///    headline, "Save & exit" to skip, "Start learning" to save. Both clear the
///    [PreferencesPromptGate] and land on Home.
///  * edit (default) — reached from Home ("Edit occupation and interests") and
///    Profile → Learning preferences; saving pops back.
class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key, this.onboarding = false});

  final bool onboarding;

  @override
  Widget build(BuildContext context) {
    final initial = context.read<ProfileCubit>().state.preferences;
    return BlocProvider<PreferencesCubit>(
      create: (_) => locator<PreferencesCubit>()..load(initial),
      child: _PreferencesView(onboarding: onboarding),
    );
  }
}

class _PreferencesView extends StatefulWidget {
  const _PreferencesView({required this.onboarding});

  final bool onboarding;

  @override
  State<_PreferencesView> createState() => _PreferencesViewState();
}

class _PreferencesViewState extends State<_PreferencesView> {
  /// How many category rows show before "Show more" expands the list.
  static const int _initiallyShown = 6;

  bool _saving = false;
  bool _showAll = false;

  /// Leave the screen: onboarding clears the router gate (so the redirect
  /// stops forcing this screen) and lands on Home; the edit flow pops back.
  void _finish() {
    if (widget.onboarding) {
      locator<PreferencesPromptGate>().clear();
      context.goNamed(AppRoutes.home);
    } else {
      context.pop();
    }
  }

  Future<void> _save() async {
    final selected = context.read<PreferencesCubit>().state.selected.toList();
    if (selected.isEmpty) {
      // PUT requires a non-empty array — treat an empty save as a skip.
      _finish();
      return;
    }
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().savePreferences(
      selected,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == null) {
      context.showSnackBar('Preferences saved');
      _finish();
    } else {
      context.showFailureSnackBar(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PreferencesCubit>();
    final colors = context.colors;
    return BaseScaffoldWrapper(
      // In onboarding the system back gesture acts like "Save & exit".
      onPopInvokedWithResult: widget.onboarding
          ? (didPop, Object? result) => _finish()
          : null,
      appBar: AppBar(
        title: widget.onboarding ? null : const Text('Learning preferences'),
        leading: widget.onboarding
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: _finish,
              )
            : null,
        actions: [
          if (widget.onboarding)
            TextButton(
              onPressed: _finish,
              child: Text(
                'Save & exit',
                style: context.textTheme.labelLarge?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      isScreenScrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.onboarding) ...[
            // "Answer a few questions…" strip, like Udemy's.
            Container(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(AppConstants.radius),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.person_outline_rounded,
                    color: AppColors.ratingStar,
                  ),
                  const SizedBox(width: AppConstants.spacingSm),
                  Expanded(
                    child: Text(
                      'Answer a few questions to improve your content recommendations',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            // Serif marketing headline, mirroring Udemy's onboarding.
            Text(
              'What are you learning for?',
              style: context.textTheme.displaySmall,
            ),
          ] else ...[
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'Pick your interests',
              style: context.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              "We'll tailor course recommendations to the topics you choose.",
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: AppConstants.spacingLg),
          Expanded(
            child: BlocBuilder<PreferencesCubit, PreferencesState>(
              builder: (context, state) {
                switch (state.status) {
                  case PreferencesStatus.loading:
                    return const Center(child: CircularProgressIndicator());
                  case PreferencesStatus.failure:
                    return AppErrorView(
                      failure: state.failure!,
                      onRetry: () => cubit.load(state.selected.toList()),
                    );
                  case PreferencesStatus.success:
                    if (state.categories.isEmpty) {
                      return Center(
                        child: Text(
                          'No categories available.',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    final visible = _showAll
                        ? state.categories
                        : state.categories.take(_initiallyShown).toList();
                    final hidden = state.categories.length - visible.length;
                    return SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final (i, category) in visible.indexed) ...[
                            if (i > 0)
                              const SizedBox(
                                height: AppConstants.spacingSm + 2,
                              ),
                            _InterestRow(
                              label: category.title,
                              selected: state.selected.contains(category.id),
                              onTap: () => cubit.toggle(category.id),
                            ),
                          ],
                          if (hidden > 0)
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                style: TextButton.styleFrom(
                                  padding: EdgeInsets.zero,
                                  minimumSize: const Size(0, 40),
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                onPressed: () =>
                                    setState(() => _showAll = true),
                                child: const Text('Show more'),
                              ),
                            ),
                        ],
                      ),
                    );
                }
              },
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          BlocBuilder<PreferencesCubit, PreferencesState>(
            builder: (context, state) {
              final enabled =
                  state.status == PreferencesStatus.success && !_saving;
              return FilledButton(
                onPressed: enabled ? _save : null,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    vertical: AppConstants.spacingMd,
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Text(
                        widget.onboarding
                            ? 'Start learning'
                            : 'Save (${state.selected.length} selected)',
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Udemy-style full-width selectable row: bordered box with a leading check
/// circle that fills when selected (multi-select).
class _InterestRow extends StatelessWidget {
  const _InterestRow({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingMd,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(
            color: selected ? colors.onSurface : AppColors.courseBorder,
            width: selected ? 1.8 : 1.4,
          ),
        ),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: selected ? colors.onSurface : Colors.transparent,
                border: Border.all(
                  color: selected ? colors.onSurface : colors.outline,
                  width: 2,
                ),
              ),
              child: selected
                  ? Icon(Icons.check_rounded, size: 14, color: colors.surface)
                  : null,
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Text(
                label,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
