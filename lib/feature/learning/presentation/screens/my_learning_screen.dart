import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/auth/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// The My Learning tab — login-only. Guests see a sign-in gate; signed-in
/// users get their enrollments and progress.
class MyLearningScreen extends StatelessWidget {
  const MyLearningScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: locator<AuthCubit>(),
      builder: (context, auth) {
        if (!auth.isAuthenticated) {
          return const BaseScaffoldWrapper(
            extendBehindNavBar: true,
            body: LoginRequiredView(
              icon: Icons.school_outlined,
              title: 'Start learning',
              message:
                  'Log in to enroll in courses and track your progress here.',
            ),
          );
        }
        return BlocProvider<MyLearningCubit>(
          create: (_) => locator<MyLearningCubit>()..load(),
          child: const _MyLearningView(),
        );
      },
    );
  }
}

class _MyLearningView extends StatelessWidget {
  const _MyLearningView();

  void _openCourse(BuildContext context, int? courseId) {
    if (courseId == null) return;
    context.pushNamed(
      AppRoutes.courseDetail,
      pathParameters: {'id': '$courseId'},
    );
  }

  /// The "Continue learning" resume card drops straight into the course player.
  void _continueLearning(BuildContext context, EnrollmentModel enrollment) {
    final courseId = enrollment.course?.id;
    if (courseId == null) return;
    context.pushNamed(
      AppRoutes.learn,
      pathParameters: {'courseId': '$courseId'},
      extra: enrollment.course?.title,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MyLearningCubit>();
    return BaseScaffoldWrapper(
      onPullToRefresh: cubit.load,
      extendBehindNavBar: true,
      body: BlocBuilder<MyLearningCubit, MyLearningState>(
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppConstants.spacingMd),
              Text(
                'My Learning',
                style: context.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: AppConstants.spacingXs),
              Text(
                'Track your progress and keep the streak alive',
                style: context.textTheme.bodyMedium?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppConstants.spacingLg),
              Expanded(
                child: AnimatedContentSwitcher(
                  expand: true,
                  child: KeyedSubtree(
                    key: ValueKey(_bodyKey(state)),
                    child: _buildBody(context, state, cubit),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// A stable key per visual state so the switcher animates skeleton → empty →
  /// content, but stays put while the user flips filters within loaded content.
  String _bodyKey(MyLearningState state) {
    switch (state.status) {
      case MyLearningStatus.initial:
      case MyLearningStatus.loading:
        return 'loading';
      case MyLearningStatus.failure:
        return 'failure';
      case MyLearningStatus.success:
        return state.enrollments.isEmpty ? 'empty' : 'content';
    }
  }

  Widget _buildBody(
    BuildContext context,
    MyLearningState state,
    MyLearningCubit cubit,
  ) {
    switch (state.status) {
      case MyLearningStatus.initial:
      case MyLearningStatus.loading:
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.only(
            bottom:
                AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
          ),
          child: const _LearningSkeleton(),
        );
      case MyLearningStatus.failure:
        return AppErrorView(failure: state.failure!, onRetry: cubit.load);
      case MyLearningStatus.success:
        if (state.enrollments.isEmpty) {
          return PremiumEmptyView(
            icon: Icons.school_rounded,
            title: 'No courses yet',
            message:
                'Browse the catalog and enroll to start building your skills.',
            actionLabel: 'Explore courses',
            onAction: () => context.goNamed(AppRoutes.home),
          );
        }
        return _buildContent(context, state, cubit);
    }
  }

  Widget _buildContent(
    BuildContext context,
    MyLearningState state,
    MyLearningCubit cubit,
  ) {
    final resume = state.continueLearning;
    final visible = state.visible;
    return ListView(
      padding: EdgeInsets.only(
        bottom: AppConstants.spacingMd + MediaQuery.paddingOf(context).bottom,
      ),
      physics: const AlwaysScrollableScrollPhysics(),
      children: [
        _StatsRow(
          inProgress: state.inProgressCount,
          completed: state.completedCount,
          total: state.enrollments.length,
        ),
        if (resume != null) ...[
          const SizedBox(height: AppConstants.spacingLg),
          ContinueLearningCard(
            enrollment: resume,
            onTap: () => _continueLearning(context, resume),
          ),
        ],
        const SizedBox(height: AppConstants.spacingLg),
        _FilterTabs(selected: state.filter, onSelected: cubit.setFilter),
        const SizedBox(height: AppConstants.spacingMd),
        if (visible.isEmpty)
          const SizedBox(
            height: 360,
            child: PremiumEmptyView(
              icon: Icons.filter_list_off_rounded,
              title: 'Nothing in this tab yet',
              message: 'Switch filters or enroll in a course to see it here.',
            ),
          )
        else
          for (final enrollment in visible)
            Padding(
              padding: const EdgeInsets.only(bottom: AppConstants.spacingMd),
              child: EnrollmentCard(
                enrollment: enrollment,
                onTap: () => _openCourse(context, enrollment.course?.id),
                onReviewChanged: cubit.load,
              ),
            ),
      ],
    );
  }
}

class _StatsRow extends StatelessWidget {
  const _StatsRow({
    required this.inProgress,
    required this.completed,
    required this.total,
  });

  final int inProgress;
  final int completed;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatTile(
          value: '$inProgress',
          label: 'In progress',
          icon: Icons.play_circle_outline_rounded,
        ),
        const SizedBox(width: AppConstants.spacingSm),
        _StatTile(
          value: '$completed',
          label: 'Completed',
          icon: Icons.verified_outlined,
        ),
        const SizedBox(width: AppConstants.spacingSm),
        _StatTile(
          value: '$total',
          label: 'Enrolled',
          icon: Icons.menu_book_rounded,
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
        padding: const EdgeInsets.symmetric(
          vertical: AppConstants.spacingMd,
          horizontal: AppConstants.spacingSm,
        ),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.radius + 2),
          border: Border.all(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        child: Column(
          children: [
            Icon(icon, size: 20, color: colors.primary),
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              value,
              style: context.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterTabs extends StatelessWidget {
  const _FilterTabs({required this.selected, required this.onSelected});

  final LearningFilter selected;
  final ValueChanged<LearningFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
      ),
      child: Row(
        children: [
          for (final filter in LearningFilter.values)
            Expanded(
              child: _FilterTab(
                label: switch (filter) {
                  LearningFilter.all => 'All',
                  LearningFilter.inProgress => 'In progress',
                  LearningFilter.completed => 'Completed',
                },
                selected: filter == selected,
                onTap: () => onSelected(filter),
              ),
            ),
        ],
      ),
    );
  }
}

class _FilterTab extends StatelessWidget {
  const _FilterTab({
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
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? colors.surfaceContainerLowest : Colors.transparent,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: 0.08),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: context.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: selected ? colors.primary : colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _LearningSkeleton extends StatelessWidget {
  const _LearningSkeleton();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (var i = 0; i < 3; i++) ...[
              if (i > 0) const SizedBox(width: AppConstants.spacingSm),
              const Expanded(child: ShimmerBox(height: 88)),
            ],
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(height: 168),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(height: 44),
        const SizedBox(height: AppConstants.spacingMd),
        for (var i = 0; i < 3; i++) ...[
          const ShimmerBox(height: 112),
          const SizedBox(height: AppConstants.spacingMd),
        ],
      ],
    );
  }
}
