import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';

/// Lets the student pick the categories that drive their recommendations,
/// saved via the shared [ProfileCubit] (`PUT /students/me/preferences`).
class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final initial = context.read<ProfileCubit>().state.preferences;
    return BlocProvider<PreferencesCubit>(
      create: (_) => locator<PreferencesCubit>()..load(initial),
      child: const _PreferencesView(),
    );
  }
}

class _PreferencesView extends StatefulWidget {
  const _PreferencesView();

  @override
  State<_PreferencesView> createState() => _PreferencesViewState();
}

class _PreferencesViewState extends State<_PreferencesView> {
  bool _saving = false;

  Future<void> _save() async {
    final selected = context.read<PreferencesCubit>().state.selected.toList();
    setState(() => _saving = true);
    final failure = await context.read<ProfileCubit>().savePreferences(selected);
    if (!mounted) return;
    setState(() => _saving = false);
    if (failure == null) {
      context.showSnackBar('Preferences saved');
      Navigator.of(context).pop();
    } else {
      context.showFailureSnackBar(failure);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PreferencesCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Learning preferences')),
      isScreenScrollable: true,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'Pick your interests',
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            'We\'ll tailor course recommendations to the topics you choose.',
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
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
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    return SingleChildScrollView(
                      child: Wrap(
                        spacing: AppConstants.spacingSm,
                        runSpacing: AppConstants.spacingSm,
                        children: [
                          for (final category in state.categories)
                            _InterestChip(
                              label: category.title,
                              selected: state.selected.contains(category.id),
                              onTap: () => cubit.toggle(category.id),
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
                    : Text('Save (${state.selected.length} selected)'),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _InterestChip extends StatelessWidget {
  const _InterestChip({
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
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingSm + 2,
        ),
        decoration: BoxDecoration(
          color: selected ? colors.primary : colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: selected ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check_rounded, size: 16, color: Colors.white),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
                color: selected ? colors.onPrimary : colors.onSurface,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
