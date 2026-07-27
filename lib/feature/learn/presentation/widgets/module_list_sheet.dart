import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../cubit/index.dart';

/// The "Course content" picker: a bottom sheet listing the current mode's items
/// (modules for Live Classes, sections→lessons for Course Content). Selecting an
/// item loads it into the player and closes the sheet.
class ModuleListSheet extends StatelessWidget {
  const ModuleListSheet({super.key});

  static Future<void> show(BuildContext context, LearnCubit cubit) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => BlocProvider<LearnCubit>.value(
        value: cubit,
        child: const ModuleListSheet(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      builder: (context, scrollController) {
        return BlocBuilder<LearnCubit, LearnState>(
          builder: (context, state) {
            final cubit = context.read<LearnCubit>();
            return Column(
              children: [
                const SizedBox(height: AppConstants.spacingSm),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppConstants.spacingLg,
                    AppConstants.spacingMd,
                    AppConstants.spacingLg,
                    AppConstants.spacingSm,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Course content',
                          style: context.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      if (state.mode == LearnMode.liveClasses &&
                          state.progress != null)
                        Text(
                          '${state.progress!.completedModules}/${state.progress!.totalModules} complete',
                          style: context.textTheme.labelMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: state.mode == LearnMode.liveClasses
                      ? _ModuleList(
                          controller: scrollController,
                          modules: state.modules,
                          selectedId: state.selectedModuleId,
                          onSelect: (id) {
                            cubit.selectModule(id);
                            Navigator.of(context).pop();
                          },
                        )
                      : _CurriculumList(
                          controller: scrollController,
                          sections: state.sections,
                          selectedLessonId: state.selectedLessonId,
                          onSelect: (sectionId, lessonId) {
                            cubit.selectLesson(sectionId, lessonId);
                            Navigator.of(context).pop();
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _ModuleList extends StatelessWidget {
  const _ModuleList({
    required this.controller,
    required this.modules,
    required this.selectedId,
    required this.onSelect,
  });

  final ScrollController controller;
  final List<CourseModuleModel> modules;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: controller,
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      itemCount: modules.length,
      itemBuilder: (context, index) {
        final module = modules[index];
        return _ItemRow(
          selected: module.id == selectedId,
          locked: module.isLocked,
          leading: _moduleIcon(context, module),
          title: module.title,
          subtitle: _moduleSubtitle(module),
          onTap: () => onSelect(module.id),
        );
      },
    );
  }

  Widget _moduleIcon(BuildContext context, CourseModuleModel m) {
    final colors = context.colors;
    if (m.isLocked) {
      return Icon(
        Icons.lock_outline_rounded,
        size: 20,
        color: colors.onSurfaceVariant,
      );
    }
    if (m.isCompleted) {
      return Icon(
        Icons.check_circle_rounded,
        size: 20,
        color: AppColors.successColor(context),
      );
    }
    if (m.isLive) {
      return Icon(Icons.sensors_rounded, size: 20, color: colors.error);
    }
    return Icon(
      Icons.play_circle_outline_rounded,
      size: 20,
      color: colors.primary,
    );
  }

  String _moduleSubtitle(CourseModuleModel m) {
    final parts = <String>[
      if (m.startTime != null)
        DateFormat.yMMMd().add_jm().format(m.startTime!.toLocal()),
      if (m.isScheduled) 'Scheduled' else if (m.isLive) 'Live now',
    ];
    return parts.join(' · ');
  }
}

class _CurriculumList extends StatelessWidget {
  const _CurriculumList({
    required this.controller,
    required this.sections,
    required this.selectedLessonId,
    required this.onSelect,
  });

  final ScrollController controller;
  final List<CourseSectionSummary> sections;
  final int? selectedLessonId;
  final void Function(int sectionId, int lessonId) onSelect;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ListView(
      controller: controller,
      padding: const EdgeInsets.only(bottom: AppConstants.spacingXl),
      children: [
        for (final section in sections) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingLg,
              AppConstants.spacingMd,
              AppConstants.spacingLg,
              AppConstants.spacingXs,
            ),
            child: Text(
              section.title,
              style: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w800,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          for (final lesson in section.lessons)
            _ItemRow(
              selected: lesson.id == selectedLessonId,
              locked: lesson.isLocked,
              leading: Icon(
                lesson.isLocked
                    ? Icons.lock_outline_rounded
                    : Icons.play_circle_outline_rounded,
                size: 20,
                color: lesson.isLocked
                    ? colors.onSurfaceVariant
                    : colors.primary,
              ),
              title: lesson.title,
              subtitle: lesson.isPlayablePreview ? 'Free preview' : null,
              onTap: () => onSelect(section.id, lesson.id),
            ),
        ],
      ],
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({
    required this.selected,
    required this.locked,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
  });

  final bool selected;
  final bool locked;
  final Widget leading;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: selected
              ? colors.primary.withValues(alpha: 0.08)
              : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: selected ? colors.primary : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingLg,
          vertical: AppConstants.spacingSm + 2,
        ),
        child: Row(
          children: [
            leading,
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: locked
                          ? colors.onSurfaceVariant
                          : colors.onSurface,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: context.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
