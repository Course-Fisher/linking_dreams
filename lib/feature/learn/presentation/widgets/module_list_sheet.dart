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
                // The framework draws the drag handle (theme sets
                // `showDragHandle: true`); a second one here read as two.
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
      padding: EdgeInsets.fromLTRB(
        0,
        AppConstants.spacingXs,
        0,
        // Plus the gesture bar, so the last class isn't half under it.
        AppConstants.spacingXl + context.sheetBottomInset,
      ),
      itemCount: modules.length,
      itemBuilder: (context, index) {
        final module = modules[index];
        final selected = module.id == selectedId;
        return _ItemRow(
          selected: selected,
          locked: module.isLocked,
          leading: _StatusDot(module: module, selected: selected),
          title: module.title,
          subtitle: _subtitle(module),
          trailing: _statusBadge(context, module),
          onTap: () => onSelect(module.id),
        );
      },
    );
  }

  /// When the class runs. Today's says so in words — a student scanning the
  /// list for "is it today?" shouldn't have to parse a date to answer it.
  String? _subtitle(CourseModuleModel module) {
    // Nepal time, like the course page's hours (see NepalTime).
    final start = module.startsAt?.inNepal;
    if (start == null) return module.isToday ? 'Today' : null;
    final time = DateFormat.jm().format(start);
    return (module.isToday || start.isSameDayAs(NepalTime.now()))
        ? 'Today · $time'
        : DateFormat.yMMMd().add_jm().format(start);
  }

  /// Colored pill mirroring `_ModuleMeta`'s header badge, so the picker and
  /// the player header read as the same status language.
  Widget? _statusBadge(BuildContext context, CourseModuleModel m) {
    final colors = context.colors;
    final today = m.isOpenToday;
    final (String, Color)? status = m.isLocked
        ? ('Locked', colors.onSurfaceVariant)
        : m.isLive
        ? ('Live now', colors.error)
        : m.isCompleted
        ? ('Completed', AppColors.successColor(context))
        : today
        ? ('Today', colors.primary)
        : m.isScheduled
        ? ('Scheduled', colors.onSurfaceVariant)
        : null;
    if (status == null) return null;
    final (label, color) = status;
    final badge = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: today ? color : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: today ? colors.onPrimary : color,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    // Same heartbeat as the hero badge, so today's row is findable while
    // scrolling a long cohort.
    return today ? SoftPulse(child: badge) : badge;
  }
}

/// A small ringed status dot: filled + play glyph when selected, a check when
/// completed, a lock when locked, a live pulse when live, a date glyph when
/// it's today's class, and a plain ring otherwise — the module-list equivalent
/// of a radio indicator.
class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.module, required this.selected});

  final CourseModuleModel module;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (IconData? icon, Color bg, Color border, Color fg) = selected
        ? (
            Icons.play_arrow_rounded,
            colors.primary,
            colors.primary,
            colors.onPrimary,
          )
        : module.isLocked
        ? (
            Icons.lock_outline_rounded,
            Colors.transparent,
            colors.outlineVariant,
            colors.onSurfaceVariant,
          )
        : module.isCompleted
        ? (
            Icons.check_rounded,
            AppColors.successColor(context).withValues(alpha: 0.14),
            AppColors.successColor(context).withValues(alpha: 0.5),
            AppColors.successColor(context),
          )
        : module.isLive
        ? (
            Icons.sensors_rounded,
            colors.error.withValues(alpha: 0.14),
            colors.error.withValues(alpha: 0.5),
            colors.error,
          )
        : module.isOpenToday
        ? (
            Icons.today_rounded,
            colors.primary.withValues(alpha: 0.14),
            colors.primary.withValues(alpha: 0.5),
            colors.primary,
          )
        : (
            null,
            Colors.transparent,
            colors.outlineVariant,
            colors.onSurfaceVariant,
          );
    return Container(
      width: 26,
      height: 26,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: Border.all(color: border, width: 1.5),
      ),
      child: icon != null ? Icon(icon, size: 14, color: fg) : null,
    );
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
      padding: EdgeInsets.only(
        // Plus the gesture bar, so the last lesson isn't half under it.
        bottom: AppConstants.spacingXl + context.sheetBottomInset,
      ),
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
                    : lesson.isPlain
                    ? Icons.article_outlined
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
    this.trailing,
  });

  final bool selected;
  final bool locked;
  final Widget leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AppConstants.radius + 4);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingSm,
        3,
        AppConstants.spacingSm,
        3,
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: selected
                  ? colors.primary.withValues(alpha: 0.08)
                  : Colors.transparent,
              borderRadius: radius,
              border: selected
                  ? Border.all(color: colors.primary, width: 1.5)
                  : null,
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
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
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w600,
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
                if (trailing != null) ...[
                  const SizedBox(width: AppConstants.spacingSm),
                  trailing!,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
