import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../../home/models/index.dart';
import '../../../home/presentation/widgets/offer_card.dart';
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
            floatingActionButton: state.status == LearnStatus.success
                ? FloatingActionButton.extended(
                    onPressed: () => ModuleListSheet.show(
                      context,
                      context.read<LearnCubit>(),
                    ),
                    backgroundColor: context.colors.primary,
                    foregroundColor: context.colors.onPrimary,
                    icon: const Icon(Icons.playlist_play_rounded),
                    label: const Text('Course content'),
                  )
                : null,
            body: AnimatedContentSwitcher(
              expand: true,
              child: switch (state.status) {
                LearnStatus.loading => const LearnSkeleton(
                  key: ValueKey('loading'),
                ),
                // Refresh is offered on the failure state only. The success
                // state is a video player above a TabBarView, and a
                // screen-wide vertical drag there would compete with both the
                // player and the tabs' own scrollables — the "Course content"
                // sheet is the way back to a fresh module list.
                LearnStatus.failure => RefreshIndicator(
                  key: const ValueKey('failure'),
                  onRefresh: cubit.retry,
                  child: AppErrorView(
                    failure: state.failure!,
                    onRetry: cubit.retry,
                  ),
                ),
                LearnStatus.success => _LearnContent(
                  key: const ValueKey('success'),
                  state: state,
                ),
              },
            ),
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
        IconButton(
          tooltip: 'Discussions',
          visualDensity: VisualDensity.compact,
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
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.chat_bubble_outline_rounded),
          onPressed: () => context.pushNamed(
            AppRoutes.courseChat,
            pathParameters: {'courseId': '$courseId'},
            extra: state.courseTitle.isNotEmpty
                ? state.courseTitle
                : courseTitle,
          ),
        ),
        // Moved to a FloatingActionButton for higher-priority, easier access —
        // see `floatingActionButton` in `_LearnView.build`.
        // if (state.status == LearnStatus.success)
        //   IconButton(
        //     tooltip: 'Course content',
        //     visualDensity: VisualDensity.compact,
        //     icon: const Icon(Icons.playlist_play_rounded),
        //     onPressed: () =>
        //         ModuleListSheet.show(context, context.read<LearnCubit>()),
        //   ),
        const SizedBox(width: AppConstants.spacingXs),
      ],
      bottom: (progress != null && progress.totalModules > 0)
          ? _ProgressStrip(progress: progress)
          : null,
    );
  }
}

/// A premium labelled progress strip under the app bar: a rounded gradient bar
/// with a "completed/total" count, replacing the bare number in the actions.
class _ProgressStrip extends StatelessWidget implements PreferredSizeWidget {
  const _ProgressStrip({required this.progress});

  final CourseProgressModel progress;

  @override
  Size get preferredSize => const Size.fromHeight(30);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingMd,
        0,
        AppConstants.spacingMd,
        AppConstants.spacingSm,
      ),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(AppConstants.radius * 2),
              child: GradientProgressBar(value: progress.fraction, height: 6),
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Text(
            '${progress.completedModules}/${progress.totalModules}',
            style: context.textTheme.labelMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _LearnContent extends StatelessWidget {
  const _LearnContent({super.key, required this.state});

  final LearnState state;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (state.showModeToggle)
          FadeSlideIn(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppConstants.spacingMd,
                AppConstants.spacingSm,
                AppConstants.spacingMd,
                AppConstants.spacingXs,
              ),
              child: _ModeToggle(mode: state.mode),
            ),
          ),
        // Promo offers sit above the player as a compact strip — visible, but
        // never mistaken for a day of content.
        for (final offer in state.offers)
          FadeSlideIn(
            child: OfferCard(
              module: offer,
              compact: true,
              onRespond: () =>
                  context.read<LearnCubit>().respondToOffer(offer.id),
            ),
          ),
        // LearnPlayer(
        //   videoUrl: state.selectedVideoUrl,
        //   placeholder: _PlayerPlaceholder(state: state),
        // ),
        if (state.mode == LearnMode.liveClasses && state.modules.length > 1)
          _DayTabs(
            modules: state.modules,
            selectedModuleId: state.selectedModuleId,
          ),
        FadeSlideIn(
          delay: const Duration(milliseconds: 70),
          child: _ItemHeader(state: state),
        ),
        Expanded(
          child: FadeSlideIn(
            delay: const Duration(milliseconds: 140),
            child: state.mode == LearnMode.liveClasses
                ? _LiveClassTabs(state: state)
                : _CourseContentBody(state: state),
          ),
        ),
      ],
    );
  }
}

/// "Day 1 / Day 2 / …" tabs for the cohort's classes — the same day-per-module
/// model the course-detail curriculum uses, so the two screens read alike.
///
/// Selection lives on [LearnCubit], not the controller: tapping a tab tells the
/// cubit, and the controller follows whatever the state says (which also keeps
/// the tabs in step with the "Course content" sheet).
class _DayTabs extends StatefulWidget {
  const _DayTabs({required this.modules, required this.selectedModuleId});

  final List<CourseModuleModel> modules;
  final int? selectedModuleId;

  @override
  State<_DayTabs> createState() => _DayTabsState();
}

class _DayTabsState extends State<_DayTabs>
    with SingleTickerProviderStateMixin {
  late TabController _controller = TabController(
    length: widget.modules.length,
    vsync: this,
    initialIndex: _selectedIndex,
  );

  int get _selectedIndex {
    final i = widget.modules.indexWhere((m) => m.id == widget.selectedModuleId);
    return i < 0 ? 0 : i;
  }

  @override
  void didUpdateWidget(covariant _DayTabs oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modules.length != widget.modules.length) {
      _controller.dispose();
      _controller = TabController(
        length: widget.modules.length,
        vsync: this,
        initialIndex: _selectedIndex,
      );
    } else if (_controller.index != _selectedIndex) {
      // Selection changed elsewhere (the sheet, or the initial auto-pick).
      _controller.animateTo(_selectedIndex);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
        ),
      ),
      child: TabBar(
        controller: _controller,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        onTap: (i) =>
            context.read<LearnCubit>().selectModule(widget.modules[i].id),
        tabs: [
          for (final (i, module) in widget.modules.indexed)
            Tab(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Day ${i + 1}'),
                  if (module.isLocked) ...[
                    const SizedBox(width: 4),
                    Icon(
                      Icons.lock_rounded,
                      size: 12,
                      color: colors.onSurfaceVariant,
                    ),
                  ] else if (module.isLive) ...[
                    const SizedBox(width: 4),
                    Icon(Icons.sensors_rounded, size: 12, color: colors.error),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// A premium sliding-pill mode switch (Live Classes ↔ Course Content),
/// replacing the default [SegmentedButton] with brand-pink theming and an
/// animated selection indicator. Text-only labels (no leading icon) so each
/// label sits dead-center in its half — an icon on one side of the text would
/// throw the text itself off-center even though the icon+text group is
/// centered.
class _ModeToggle extends StatelessWidget {
  const _ModeToggle({required this.mode});

  final LearnMode mode;

  static const _pillRadius = AppConstants.radius * 2 + 4;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: 46,
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(_pillRadius),
      ),
      child: Stack(
        children: [
          AnimatedAlign(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOutCubic,
            alignment: mode == LearnMode.liveClasses
                ? Alignment.centerLeft
                : Alignment.centerRight,
            child: FractionallySizedBox(
              widthFactor: 0.5,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(AppConstants.radius * 2),
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(alpha: 0.25),
                      blurRadius: 6,
                      spreadRadius: -2,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Row(
            children: [
              _ModeSegment(
                value: LearnMode.liveClasses,
                current: mode,
                label: 'Live Classes',
              ),
              _ModeSegment(
                value: LearnMode.courseContent,
                current: mode,
                label: 'Course Content',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModeSegment extends StatelessWidget {
  const _ModeSegment({
    required this.value,
    required this.current,
    required this.label,
  });

  final LearnMode value;
  final LearnMode current;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = value == current;
    final fg = selected ? colors.onPrimary : colors.onSurfaceVariant;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppConstants.radius * 2),
            onTap: selected
                ? null
                : () => context.read<LearnCubit>().setMode(value),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingXs,
              ),
              child: Center(
                child: AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 200),
                  style:
                      context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ) ??
                      TextStyle(color: fg),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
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

    return AnimatedContentSwitcher(
      child: Padding(
        key: ValueKey(isLive ? module?.id : lesson?.id),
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
          Container(
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(color: colors.outlineVariant, width: 0.5),
              ),
            ),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              labelColor: colors.primary,
              unselectedLabelColor: colors.onSurfaceVariant,
              labelStyle: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              unselectedLabelStyle: context.textTheme.labelLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              labelPadding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMd,
              ),
              // Clean label-width underline instead of the global full-tab pill,
              // which clips on the last item when the bar scrolls.
              indicatorSize: TabBarIndicatorSize.label,
              indicator: UnderlineTabIndicator(
                borderRadius: BorderRadius.circular(AppConstants.radius),
                borderSide: BorderSide(color: colors.primary, width: 2.5),
                insets: const EdgeInsets.only(bottom: 2),
              ),
              tabs: const [
                Tab(text: 'Notes'),
                Tab(text: 'Resources'),
                Tab(text: 'Assignments'),
                Tab(text: 'Announcements'),
              ],
            ),
          ),
          Expanded(
            child: BlocBuilder<ModuleContentCubit, ModuleContentState>(
              builder: (context, content) {
                return AnimatedContentSwitcher(
                  expand: true,
                  child:
                      content.status == ModuleContentStatus.loading ||
                          content.status == ModuleContentStatus.idle
                      ? const _TabContentSkeleton(key: ValueKey('tab-loading'))
                      : TabBarView(
                          key: const ValueKey('tab-content'),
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
                              builder: (a) =>
                                  ModuleAnnouncementTile(announcement: a),
                            ),
                          ],
                        ),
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

/// Placeholder rows shown while a module's tab content is loading.
class _TabContentSkeleton extends StatelessWidget {
  const _TabContentSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingMd,
        AppConstants.spacingLg,
        AppConstants.spacingXl,
      ),
      children: const [
        ShimmerBox(height: 76),
        SizedBox(height: AppConstants.spacingSm),
        ShimmerBox(height: 76),
        SizedBox(height: AppConstants.spacingSm),
        ShimmerBox(height: 76),
      ],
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
                  : 'Browse the curriculum to pick your next lesson.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (!locked) ...[
              const SizedBox(height: AppConstants.spacingMd),
              CustomButton.outlined(
                text: 'Browse curriculum',
                isFullWidth: false,
                icon: const Icon(Icons.menu_book_rounded, size: 18),
                onPressed: () =>
                    ModuleListSheet.show(context, context.read<LearnCubit>()),
              ),
            ],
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
              CustomButton(
                text: 'Join live class',
                isFullWidth: false,
                icon: const Icon(Icons.videocam_rounded, size: 18),
                onPressed: () => openExternalUrl(module.joinClassUrl),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
