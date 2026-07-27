import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// The course player. `Live Classes` = the rich module player (video + Notes/
/// Resources/Assignments/Announcements + progress); `Course Content` = a
/// section→lesson video browser. Both share the pinned player and the
/// "Course content" picker sheet.
class LearnScreen extends StatelessWidget {
  const LearnScreen({super.key, required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<LearnCubit>(
          create: (_) =>
              locator<LearnCubit>()
                ..load(courseId, courseTitle: courseTitle ?? ''),
        ),
        BlocProvider<ModuleContentCubit>(
          create: (_) => locator<ModuleContentCubit>(),
        ),
      ],
      child: _LearnView(courseId: courseId, courseTitle: courseTitle),
    );
  }
}

class _LearnView extends StatelessWidget {
  const _LearnView({required this.courseId, this.courseTitle});

  final int courseId;
  final String? courseTitle;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<LearnCubit>();
    // Load the selected module's content on first success and whenever the
    // selected module changes.
    return BlocListener<LearnCubit, LearnState>(
      listenWhen: (p, c) =>
          c.status == LearnStatus.success &&
          (p.selectedModuleId != c.selectedModuleId || p.status != c.status),
      listener: (context, state) {
        final id = state.selectedModuleId;
        if (id != null) context.read<ModuleContentCubit>().load(id);
      },
      child: BlocBuilder<LearnCubit, LearnState>(
        builder: (context, state) {
          return Scaffold(
            backgroundColor: context.colors.surface,
            appBar: _buildAppBar(context, state),
            body: switch (state.status) {
              LearnStatus.loading => const Center(
                child: CircularProgressIndicator(),
              ),
              LearnStatus.failure => AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              ),
              LearnStatus.success => _LearnContent(state: state),
            },
          );
        },
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(BuildContext context, LearnState state) {
    final progress = state.progress;
    return AppBar(
      backgroundColor: context.colors.surface,
      elevation: 0,
      scrolledUnderElevation: 0,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () => context.pop(),
      ),
      title: Text(
        state.courseTitle.isNotEmpty ? state.courseTitle : 'Course',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: context.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      actions: [
        if (progress != null && progress.totalModules > 0)
          Center(
            child: Text(
              '${progress.completedModules}/${progress.totalModules}',
              style: context.textTheme.labelLarge?.copyWith(
                color: context.colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        IconButton(
          tooltip: 'Discussions',
          icon: const Icon(Icons.forum_outlined),
          onPressed: () => context.pushNamed(
            AppRoutes.courseForum,
            pathParameters: {'courseId': '$courseId'},
            extra: state.courseTitle.isNotEmpty
                ? state.courseTitle
                : courseTitle,
          ),
        ),
        IconButton(
          tooltip: 'Course chat',
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          onPressed: () => context.pushNamed(
            AppRoutes.courseChat,
            pathParameters: {'courseId': '$courseId'},
            extra: state.courseTitle.isNotEmpty
                ? state.courseTitle
                : courseTitle,
          ),
        ),
        if (state.status == LearnStatus.success)
          IconButton(
            tooltip: 'Course content',
            icon: const Icon(Icons.playlist_play_rounded),
            onPressed: () =>
                ModuleListSheet.show(context, context.read<LearnCubit>()),
          ),
      ],
      bottom: progress != null
          ? PreferredSize(
              preferredSize: const Size.fromHeight(3),
              child: GradientProgressBar(value: progress.fraction, height: 3),
            )
          : null,
    );
  }
}

class _LearnContent extends StatelessWidget {
  const _LearnContent({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.showModeToggle)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppConstants.spacingMd,
              AppConstants.spacingSm,
              AppConstants.spacingMd,
              AppConstants.spacingXs,
            ),
            child: _ModeToggle(mode: state.mode),
          ),
        LearnPlayer(
          videoUrl: state.selectedVideoUrl,
          placeholder: _PlayerPlaceholder(state: state),
        ),
        _ItemHeader(state: state),
        Expanded(
          child: state.mode == LearnMode.liveClasses
              ? _LiveClassTabs(state: state)
              : _CourseContentBody(state: state),
        ),
      ],
    );
  }
}

class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode});

  final LearnMode mode;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<LearnMode>(
      showSelectedIcon: false,
      style: SegmentedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        textStyle: context.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      segments: const [
        ButtonSegment(
          value: LearnMode.liveClasses,
          label: Text('Live Classes'),
        ),
        ButtonSegment(
          value: LearnMode.courseContent,
          label: Text('Course Content'),
        ),
      ],
      selected: {mode},
      onSelectionChanged: (s) => context.read<LearnCubit>().setMode(s.first),
    );
  }
}

/// Title + meta + description for the selected item. (The "Course content"
/// picker lives in the app bar.)
class _ItemHeader extends StatelessWidget {
  const _ItemHeader({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final isLive = state.mode == LearnMode.liveClasses;
    final module = state.selectedModule;
    final lesson = state.selectedLesson;

    final title = isLive
        ? (module?.title ?? 'Select a class')
        : (lesson?.title ?? 'Select a lesson');
    final description = isLive ? module?.description : lesson?.description;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingSm,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: AppConstants.spacingXs),
          if (isLive && module != null)
            _ModuleMeta(module: module)
          else if (!isLive && (lesson?.isPlayablePreview ?? false))
            Text(
              'Free preview',
              style: context.textTheme.labelMedium?.copyWith(
                color: context.colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (description != null && description.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              stripHtml(description),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _ModuleMeta extends StatelessWidget {
  const _ModuleMeta({required this.module});

  final CourseModuleModel module;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (String label, Color color) = module.isLive
        ? ('Live now', colors.error)
        : module.isCompleted
        ? ('Completed', AppColors.successColor(context))
        : ('Scheduled', colors.onSurfaceVariant);
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AppConstants.radius),
          ),
          child: Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (module.startTime != null) ...[
          const SizedBox(width: AppConstants.spacingSm),
          Text(
            DateFormat.yMMMd().format(module.startTime!.toLocal()),
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

/// The Notes / Resources / Assignments / Announcements tabs for a module.
class _LiveClassTabs extends StatelessWidget {
  const _LiveClassTabs({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return DefaultTabController(
      length: 4,
      child: Column(
        children: [
          TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: colors.primary,
            unselectedLabelColor: colors.onSurfaceVariant,
            indicatorColor: colors.primary,
            labelStyle: context.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
            tabs: const [
              Tab(text: 'Notes'),
              Tab(text: 'Resources'),
              Tab(text: 'Assignments'),
              Tab(text: 'Announcements'),
            ],
          ),
          Expanded(
            child: BlocBuilder<ModuleContentCubit, ModuleContentState>(
              builder: (context, content) {
                if (content.status == ModuleContentStatus.loading ||
                    content.status == ModuleContentStatus.idle) {
                  return const Center(child: CircularProgressIndicator());
                }
                return TabBarView(
                  children: [
                    _TabList(
                      empty: 'No notes for this class yet.',
                      items: content.notes,
                      builder: (n) => ModuleNoteTile(note: n),
                    ),
                    _TabList(
                      empty: 'No resources for this class yet.',
                      items: content.resources,
                      builder: (r) => ModuleResourceTile(resource: r),
                    ),
                    _TabList(
                      empty: 'No assignments for this class yet.',
                      items: content.assignments,
                      builder: (a) => ModuleAssignmentTile(
                        assignment: a,
                        submission: state.submissionFor(a.id),
                        onSubmit: () => _openSubmit(context, a),
                      ),
                    ),
                    _TabList(
                      empty: 'No announcements for this class yet.',
                      items: content.announcements,
                      builder: (a) => ModuleAnnouncementTile(announcement: a),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _openSubmit(BuildContext context, ModuleAssignmentModel assignment) {
    final learn = context.read<LearnCubit>();
    AssignmentSubmitSheet.show(
      context,
      assignment: assignment,
      initialNotes: learn.state.submissionFor(assignment.id)?.notes ?? '',
      onSubmit: (notes) => learn.submitAssignment(assignment.id, notes),
    );
  }
}

/// Generic tab body: an empty state or a padded list of [items].
class _TabList<T> extends StatelessWidget {
  const _TabList({
    required this.items,
    required this.builder,
    required this.empty,
  });

  final List<T> items;
  final Widget Function(T item) builder;
  final String empty;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingLg),
          child: Text(
            empty,
            textAlign: TextAlign.center,
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingXl,
      ),
      children: [for (final item in items) builder(item)],
    );
  }
}

/// Course Content mode has no per-lesson tabs — just the lesson description and
/// the picker (in the header). This fills the space below.
class _CourseContentBody extends StatelessWidget {
  const _CourseContentBody({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final lesson = state.selectedLesson;
    final locked = lesson?.isLocked ?? true;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock_outline_rounded : Icons.play_circle_outline,
              size: 40,
              color: context.colors.onSurfaceVariant,
            ),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              locked
                  ? 'This lesson unlocks when you enroll.'
                  : 'Tap Contents to browse the curriculum.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Placeholder shown in the player box when there's nothing to play inline.
class _PlayerPlaceholder extends StatelessWidget {
  const _PlayerPlaceholder({required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    final module = state.selectedModule;

    IconData icon = Icons.play_circle_outline_rounded;
    String label = 'Select an item to play';

    if (state.mode == LearnMode.liveClasses && module != null) {
      if (module.isLocked) {
        icon = Icons.lock_outline_rounded;
        label = 'Locked — enroll to watch this class';
      } else if (module.isScheduled) {
        icon = Icons.event_outlined;
        label = module.startTime != null
            ? 'Live on ${DateFormat.yMMMd().add_jm().format(module.startTime!.toLocal())}'
            : 'Live class scheduled';
      } else {
        icon = Icons.videocam_off_outlined;
        label = 'Recording not available yet';
      }
    } else if (state.mode == LearnMode.courseContent) {
      final lesson = state.selectedLesson;
      if (lesson == null || lesson.isLocked) {
        icon = Icons.lock_outline_rounded;
        label = 'Locked — enroll to watch this lesson';
      }
    }

    final canJoin =
        state.mode == LearnMode.liveClasses &&
        module != null &&
        !module.isLocked &&
        module.hasLiveClass;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: Colors.white70),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              label,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: Colors.white,
              ),
            ),
            if (canJoin) ...[
              const SizedBox(height: AppConstants.spacingMd),
              FilledButton.icon(
                onPressed: () => openExternalUrl(module.joinClassUrl),
                icon: const Icon(Icons.videocam_rounded, size: 18),
                label: const Text('Join live class'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
