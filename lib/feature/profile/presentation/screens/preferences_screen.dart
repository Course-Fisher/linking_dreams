import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/index.dart';
import '../../cubit/index.dart';

/// Lets the student pick the categories that drive their recommendations,
/// saved via the shared [ProfileCubit] (`PUT /students/me/preferences`).
///
/// Both modes render the same Udemy onboarding layout (info strip, serif
/// question, selectable rows, "Start learning"); they differ only in how they
/// exit:
///  * [onboarding] — shown before Home while the server says
///    `needsInterests`. "Skip" calls `POST /students/me/preferences/skip`;
///    both paths clear the [PreferencesPromptGate] and land on Home.
///  * edit (default) — reached from Home ("Edit interest") and
///    Profile → Learning preferences; leaving pops back.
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

  /// Onboarding only: tell the server the student skipped, so it stops
  /// asking (`needsInterests` → false), then go Home. A failed skip still
  /// lets them through — they asked to move on — and the server simply asks
  /// again next sign-in.
  Future<void> _skip() async {
    if (_saving) return;
    if (!widget.onboarding) {
      _finish();
      return;
    }
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().skipPreferences();
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure != null) {
      AppLogger.e(
        'Skipping interests failed: ${failure.displayMessage}',
        name: 'PREFS',
      );
    }
    _finish();
  }

  Future<void> _save() async {
    final selected = context.read<PreferencesCubit>().state.selected.toList();
    if (selected.isEmpty) {
      // PUT requires a non-empty array — an empty save is a skip.
      await _skip();
      return;
    }
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().savePreferences(
      selected,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == null) {
      // Rebuild Home's feed against the interests just saved. The showcase is
      // personalised — `recommended` is built from these ids and `interests[]`
      // comes back on the same payload — but [HomeCubit] is a singleton whose
      // `ensureLoaded` is a no-op once filled, and changing preferences doesn't
      // change the account, so nothing else would notice. Without this the
      // student picks "Test Preparation", pops straight back to Home, and reads
      // the *previous* feed with the *previous* chips for the rest of the
      // session unless they happen to pull-to-refresh.
      //
      // `refreshForPreferences` rather than `loadDashboard`: only the showcase
      // depends on the interests, it keeps the category chip the student had
      // picked, and it doesn't throw Home back to a full skeleton.
      //
      // Not awaited: the save already succeeded and this screen is about to
      // leave. A singleton cubit keeps emitting after that, so Home finds the
      // new feed waiting.
      unawaited(locator<HomeCubit>().refreshForPreferences());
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
      // In onboarding the system back gesture acts like "Skip".
      onPopInvokedWithResult: widget.onboarding
          ? (didPop, Object? result) => _skip()
          : null,
      appBar: AppBar(
        automaticallyImplyLeading: !widget.onboarding,
        actions: [
          if (widget.onboarding)
            TextButton(
              onPressed: _saving ? null : _skip,
              child: Text(
                'Skip',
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
          // "Answer a few questions…" strip, like Udemy's — shown in both the
          // onboarding and edit flows so the screen always matches the design.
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
                const SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: Text(
                    'Answer a few questions to improve your content recommendations',
                    style: context.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          // Serif question headline, sized to Udemy's onboarding
          // (headlineLarge metrics + the serif family).
          Text(
            'What field are you learning for?',
            style: context.textTheme.headlineLarge?.copyWith(
              fontFamily: AppNames.serifFontFamily,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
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
                              const SizedBox(height: AppConstants.spacingSm),
                            _InterestRow(
                              label: category.title,
                              selected: state.selected.contains(category.id),
                              onTap: () => cubit.toggle(category.id),
                            ),
                          ],
                          if (hidden > 0) ...[
                            const SizedBox(height: AppConstants.spacingSm),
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
                                child: Text(
                                  'Show more',
                                  style: context.textTheme.titleMedium
                                      ?.copyWith(color: colors.primary),
                                ),
                              ),
                            ),
                          ],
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
              // Udemy's onboarding CTA is near-black (a neutral, not their
              // brand purple), so it maps to onSurface — not our pink.
              return FilledButton(
                onPressed: enabled ? _save : null,
                style: FilledButton.styleFrom(
                  backgroundColor: colors.onSurface,
                  foregroundColor: colors.surface,
                  textStyle: context.textTheme.titleMedium,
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
                    : const Text('Start learning'),
              );
            },
          ),
          const SizedBox(height: AppConstants.spacingMd),
        ],
      ),
    );
  }
}

/// Udemy-style full-width selectable row, matching their onboarding sheet:
/// compact box with a uniform near-black hairline and a leading radio ring
/// that gains an inner dot when selected (still multi-select — the API takes
/// a `categoryIds` array).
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
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingSm + 2,
        ),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(color: colors.onSurface, width: 1.2),
        ),
        child: Row(
          children: [
            // Radio-style indicator: outline ring, inner dot when selected.
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: colors.onSurface, width: 2),
              ),
              child: AnimatedScale(
                scale: selected ? 1 : 0,
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(child: Text(label, style: context.textTheme.titleMedium)),
          ],
        ),
      ),
    );
  }
}
