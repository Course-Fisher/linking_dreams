import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class CourseDetailScreen extends StatelessWidget {
  const CourseDetailScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider<CourseDetailCubit>(
          create: (_) => locator<CourseDetailCubit>()..load(courseId),
        ),
        // The shared wishlist singleton, so the heart here stays in sync with
        // Home and the Wishlist tab even though this route sits outside the
        // bottom-nav shell.
        BlocProvider<WishlistCubit>.value(
          value: locator<WishlistCubit>()..ensureLoaded(),
        ),
        // Short-lived checkout flow for this course (intent → gateway →
        // verify), driven from the bottom CTA.
        BlocProvider<CheckoutCubit>(create: (_) => locator<CheckoutCubit>()),
      ],
      child: const _CourseDetailView(),
    );
  }
}

class _CourseDetailView extends StatelessWidget {
  const _CourseDetailView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CourseDetailCubit>();
    return BlocBuilder<CourseDetailCubit, CourseDetailState>(
      builder: (context, state) {
        switch (state.status) {
          case CourseDetailStatus.loading:
            return const _ShellScaffold(child: _DetailSkeleton());
          case CourseDetailStatus.failure:
            return _ShellScaffold(
              child: AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              ),
            );
          case CourseDetailStatus.success:
            return _CourseDetailContent(state: state);
        }
      },
    );
  }
}

// ─── Success layout ─────────────────────────────────────────────────────────

class _CourseDetailContent extends StatelessWidget {
  const _CourseDetailContent({required this.state});

  final CourseDetailState state;

  @override
  Widget build(BuildContext context) {
    final course = state.course!;
    return Scaffold(
      backgroundColor: context.colors.surface,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle.light,
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        leadingWidth: 60,
        leading: Padding(
          padding: const EdgeInsets.only(left: AppConstants.spacingMd),
          child: _GlassButton(
            icon: Icons.arrow_back_rounded,
            onTap: () => context.pop(),
          ),
        ),
        actions: [
          _GlassButton(
            icon: Icons.share_outlined,
            onTap: () => context.showSnackBar('Sharing coming soon'),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Padding(
            padding: const EdgeInsets.only(right: AppConstants.spacingMd),
            child: WishlistHeartButton(course: course),
          ),
        ],
      ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _Hero(course: course)),
          SliverToBoxAdapter(child: _Sheet(state: state)),
        ],
      ),
      bottomNavigationBar: _BottomCta(state: state),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 300,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CourseThumbnail(url: course.thumbnail),
          // Scrims: darken top (for the app-bar buttons) and bottom (for pills).
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent, Colors.black87],
                stops: [0, 0.4, 1],
              ),
            ),
          ),
          if (course.promotionalVideo != null)
            Center(
              child: _PlayButton(
                onTap: () => context.showSnackBar('Preview coming soon'),
              ),
            ),
          Positioned(
            left: AppConstants.spacingLg,
            right: AppConstants.spacingLg,
            bottom: AppConstants.spacingXl + AppConstants.spacingSm,
            child: Wrap(
              spacing: AppConstants.spacingSm,
              runSpacing: AppConstants.spacingSm,
              children: [
                if (course.isFeatured)
                  const _HeroPill(
                    icon: Icons.bolt_rounded,
                    label: 'Bestseller',
                    highlighted: true,
                  ),
                _HeroPill(
                  icon: Icons.signal_cellular_alt_rounded,
                  label: _levelLabel(course.level),
                ),
                _HeroPill(
                  icon: _typeIcon(course.type),
                  label: _typeLabel(course.type),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sheet extends StatelessWidget {
  const _Sheet({required this.state});

  final CourseDetailState state;

  @override
  Widget build(BuildContext context) {
    final course = state.course!;
    final colors = context.colors;
    return Transform.translate(
      offset: const Offset(0, -24),
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingLg,
          AppConstants.spacingLg,
          AppConstants.spacingLg,
          AppConstants.spacingLg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Grabber.
            Center(
              child: Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            if (course.category != null)
              Text(
                course.category!.title.toUpperCase(),
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                ),
              ),
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              course.title,
              style: context.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
                height: 1.2,
              ),
            ),
            const SizedBox(height: AppConstants.spacingMd),
            _MetaStats(course: course),
            if (course.teacher != null) ...[
              const SizedBox(height: AppConstants.spacingLg),
              _TeacherCard(teacher: course.teacher!),
            ],
            const SizedBox(height: AppConstants.spacingLg),
            _SectionLabel('About this course'),
            const SizedBox(height: AppConstants.spacingSm),
            _ExpandableText(text: course.description),
            const SizedBox(height: AppConstants.spacingLg),
            _ContentPreview(course: course, unlocked: state.contentUnlocked),
            const SizedBox(height: AppConstants.spacingLg),
            _SectionLabel('Explore'),
            const SizedBox(height: AppConstants.spacingSm),
            // Reviews / announcements / resources unlock only after purchase.
            if (state.hasPurchased) ...[
              _NavCard(
                icon: Icons.star_rounded,
                color: Colors.amber.shade700,
                label: 'Ratings & reviews',
                subtitle: course.avgRating != null
                    ? '${course.avgRating!.toStringAsFixed(1)} average rating'
                    : 'Read what students say',
                onTap: () => context.pushNamed(
                  AppRoutes.courseReviews,
                  pathParameters: {'courseId': '${course.id}'},
                ),
              ),
              const SizedBox(height: AppConstants.spacingSm),
              _NavCard(
                icon: Icons.campaign_rounded,
                color: colors.primary,
                label: 'Announcements',
                subtitle: 'Updates from the instructor',
                onTap: () => context.pushNamed(
                  AppRoutes.courseAnnouncements,
                  pathParameters: {'courseId': '${course.id}'},
                ),
              ),
              const SizedBox(height: AppConstants.spacingSm),
              _NavCard(
                icon: Icons.folder_rounded,
                color: Colors.blueGrey,
                label: 'Resources',
                subtitle: 'Downloads & materials',
                onTap: () => context.pushNamed(
                  AppRoutes.courseResources,
                  pathParameters: {'courseId': '${course.id}'},
                ),
              ),
            ] else
              const _LockedExplore(),
          ],
        ),
      ),
    );
  }
}

// ─── Meta stats ─────────────────────────────────────────────────────────────

class _MetaStats extends StatelessWidget {
  const _MetaStats({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            _StatCell(
              icon: Icons.star_rounded,
              iconColor: Colors.amber.shade700,
              value: course.avgRating?.toStringAsFixed(1) ?? 'New',
              label: 'Rating',
            ),
            _StatDivider(),
            _StatCell(
              icon: Icons.play_lesson_rounded,
              iconColor: colors.primary,
              value: '${course.sectionsCount ?? course.sections?.length ?? 0}',
              label: 'Sections',
            ),
            _StatDivider(),
            _StatCell(
              icon: _typeIcon(course.type),
              iconColor: colors.onSurfaceVariant,
              value: _levelLabel(course.level),
              label: 'Level',
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCell extends StatelessWidget {
  const _StatCell({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 20, color: iconColor),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: context.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _StatDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return VerticalDivider(
      width: 1,
      indent: AppConstants.spacingSm,
      endIndent: AppConstants.spacingSm,
      color: context.colors.outlineVariant.withValues(alpha: 0.6),
    );
  }
}

// ─── Teacher ────────────────────────────────────────────────────────────────

class _TeacherCard extends StatelessWidget {
  const _TeacherCard({required this.teacher});

  final TeacherModel teacher;

  String get _initials {
    final parts = teacher.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty);
    if (parts.isEmpty) return '?';
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary,
                Color.alphaBlend(
                  Colors.black.withValues(alpha: 0.2),
                  colors.primary,
                ),
              ],
            ),
          ),
          child: Text(
            _initials,
            style: context.textTheme.titleSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(width: AppConstants.spacingMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Instructor',
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Text(
                teacher.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── About (expandable) ─────────────────────────────────────────────────────

class _ExpandableText extends StatefulWidget {
  const _ExpandableText({required this.text});

  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final canCollapse = widget.text.length > 180;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: Text(
            widget.text.isEmpty ? 'No description provided.' : widget.text,
            maxLines: _expanded ? null : 4,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: context.textTheme.bodyMedium?.copyWith(
              height: 1.55,
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        if (canCollapse)
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.only(top: AppConstants.spacingXs),
              child: Text(
                _expanded ? 'Show less' : 'Read more',
                style: context.textTheme.labelLarge?.copyWith(
                  color: context.colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

// ─── Content preview ────────────────────────────────────────────────────────

class _ContentPreview extends StatelessWidget {
  const _ContentPreview({required this.course, required this.unlocked});

  final CourseModel course;

  /// When false (signed-out / guest), taps prompt sign-in instead of opening
  /// the content.
  final bool unlocked;

  void _openSections(BuildContext context) => context.pushNamed(
    AppRoutes.courseSections,
    pathParameters: {'courseId': '${course.id}'},
  );

  @override
  Widget build(BuildContext context) {
    final sections = course.sections ?? const <CourseSectionSummary>[];
    final total = course.sectionsCount ?? sections.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _SectionLabel('Course content')),
            if (!unlocked)
              const _LockPill(label: 'Log in')
            else if (total > 0)
              Text(
                '$total sections',
                style: context.textTheme.labelSmall?.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingSm),
        if (sections.isEmpty)
          _NavCard(
            icon: Icons.menu_book_rounded,
            color: context.colors.primary,
            label: 'View course content',
            subtitle: unlocked ? 'Sections and lessons' : 'Log in to access',
            locked: !unlocked,
            onTap: () =>
                unlocked ? _openSections(context) : _requireLogin(context),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppConstants.radius + 4),
              border: Border.all(
                color: context.colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Column(
              children: [
                for (final (index, section) in sections.take(4).indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      indent: 56,
                      color: context.colors.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  _SectionRow(
                    index: index + 1,
                    title: section.title,
                    locked: !unlocked,
                    onTap: () => unlocked
                        ? context.pushNamed(
                            AppRoutes.sectionDetail,
                            pathParameters: {
                              'courseId': '${course.id}',
                              'sectionId': '${section.id}',
                            },
                          )
                        : _requireLogin(context),
                  ),
                ],
                if (total > sections.take(4).length)
                  Padding(
                    padding: const EdgeInsets.all(AppConstants.spacingSm),
                    child: SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        onPressed: () => unlocked
                            ? _openSections(context)
                            : _requireLogin(context),
                        child: Text('View all $total sections'),
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// Prompts an un-signed-in user to log in before accessing course content.
void _requireLogin(BuildContext context) =>
    promptLogin(context, message: 'Log in to access course content');

/// A small "locked" pill used in section headers.
class _LockPill extends StatelessWidget {
  const _LockPill({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 12,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

/// Shown in place of the Explore links until the student purchases/enrolls.
class _LockedExplore extends StatelessWidget {
  const _LockedExplore();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: colors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(AppConstants.radius),
            ),
            child: Icon(Icons.lock_outline_rounded, color: colors.primary),
          ),
          const SizedBox(width: AppConstants.spacingMd),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unlocks after enrollment',
                  style: context.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Reviews, announcements and resources become available once you enroll.',
                  style: context.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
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

class _SectionRow extends StatelessWidget {
  const _SectionRow({
    required this.index,
    required this.title,
    required this.onTap,
    this.locked = false,
  });

  final int index;
  final String title;
  final VoidCallback onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingSm + 2,
          vertical: AppConstants.spacingSm + 2,
        ),
        child: Row(
          children: [
            Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(AppConstants.radius - 4),
              ),
              child: Text(
                '$index',
                style: context.textTheme.labelMedium?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              locked ? Icons.lock_outline_rounded : Icons.chevron_right_rounded,
              size: locked ? 18 : 24,
              color: colors.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Shared building blocks ─────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: context.textTheme.titleMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.2,
      ),
    );
  }
}

class _NavCard extends StatelessWidget {
  const _NavCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.subtitle,
    required this.onTap,
    this.locked = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final String subtitle;
  final VoidCallback onTap;
  final bool locked;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(AppConstants.radius + 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        child: Container(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius + 4),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.6),
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: Icon(icon, size: 22, color: color),
              ),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                locked
                    ? Icons.lock_outline_rounded
                    : Icons.chevron_right_rounded,
                size: locked ? 18 : 24,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GlassButton extends StatelessWidget {
  const _GlassButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.35),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }
}

class _PlayButton extends StatelessWidget {
  const _PlayButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 64,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.92),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: const Icon(
          Icons.play_arrow_rounded,
          size: 36,
          color: Colors.black,
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({
    required this.icon,
    required this.label,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bg = highlighted
        ? context.colors.primary
        : Colors.white.withValues(alpha: 0.18);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
        border: highlighted
            ? null
            : Border.all(color: Colors.white.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Sticky bottom CTA ──────────────────────────────────────────────────────

class _BottomCta extends StatelessWidget {
  const _BottomCta({required this.state});

  final CourseDetailState state;

  /// Docs step 1: the enrollment lookup decides "Enroll" vs "Go to course";
  /// guests are prompted to log in before checkout can start.
  void _onPressed(BuildContext context) {
    final course = state.course!;
    if (state.hasPurchased) {
      context.pushNamed(
        AppRoutes.courseSections,
        pathParameters: {'courseId': '${course.id}'},
      );
      return;
    }
    if (!state.isLoggedIn) {
      promptLogin(context, message: 'Log in to enroll in this course');
      return;
    }
    context.read<CheckoutCubit>().startCheckout(
      course.id,
      productName: course.title,
    );
  }

  /// Reacts to checkout transitions: free enrollments and verified payments
  /// refresh the course (unlocking content); the cubit opens the native eSewa
  /// sheet itself (`awaitingGateway`); pending/failed offer check-again/retry.
  void _onCheckoutChanged(BuildContext context, CheckoutState checkout) {
    switch (checkout.status) {
      case CheckoutStatus.enrolled:
        context.showSnackBar('Enrolled successfully!');
        context.read<CourseDetailCubit>().retry();
      case CheckoutStatus.unlocked:
        context.showSnackBar('Payment successful — course unlocked!');
        context.read<CourseDetailCubit>().retry();
      case CheckoutStatus.paymentPending:
        showCustomSnackbar(
          context: context,
          messageTitle: checkout.message ?? 'Payment is still processing.',
          trailingLabel: 'Check again',
          onPressedTrailing: () =>
              context.read<CheckoutCubit>().confirmPayment(),
        );
      case CheckoutStatus.paymentFailed:
        showCustomSnackbar(
          context: context,
          messageTitle: checkout.message ?? 'Payment failed.',
          trailingLabel: 'Retry',
          onPressedTrailing: () => context.read<CheckoutCubit>().retryPayment(),
        );
      case CheckoutStatus.failure:
        context.showSnackBar(
          checkout.failure?.displayMessage ?? 'Something went wrong',
          isError: true,
        );
      // The native sheet opens on `awaitingGateway`; these are transient
      // in-flight states — the CTA shows a spinner (see build), nothing to do.
      case CheckoutStatus.awaitingGateway:
      case CheckoutStatus.idle:
      case CheckoutStatus.processing:
      case CheckoutStatus.verifying:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final course = state.course!;
    final display = course.displayPrice;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border(
          top: BorderSide(color: colors.outlineVariant.withValues(alpha: 0.6)),
        ),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.spacingLg,
            AppConstants.spacingMd,
            AppConstants.spacingLg,
            AppConstants.spacingMd,
          ),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    state.hasPurchased
                        ? 'Status'
                        : course.isFree
                        ? 'Price'
                        : 'Total',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (state.hasPurchased)
                    Text(
                      'Enrolled',
                      style: context.textTheme.titleMedium?.copyWith(
                        color: AppColors.successColor(context),
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  else if (course.isFree || display == null)
                    Text(
                      'Free',
                      style: context.textTheme.titleMedium?.copyWith(
                        color: AppColors.successColor(context),
                        fontWeight: FontWeight.w800,
                      ),
                    )
                  else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Rs. ${display.toStringAsFixed(0)}',
                          style: context.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (course.hasDiscount &&
                            course.originalPrice != null) ...[
                          const SizedBox(width: 6),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Text(
                              'Rs. ${course.originalPrice!.toStringAsFixed(0)}',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                ],
              ),
              const SizedBox(width: AppConstants.spacingMd),
              if (kDebugMode)
                IconButton(
                  tooltip: 'Debug: open eSewa sheet directly',
                  icon: const Icon(Icons.bug_report_outlined),
                  onPressed: () => context
                      .read<CheckoutCubit>()
                      .debugOpenEsewaBypassIntent(),
                ),
              Expanded(
                child: BlocConsumer<CheckoutCubit, CheckoutState>(
                  listener: _onCheckoutChanged,
                  builder: (context, checkout) {
                    return FilledButton(
                      onPressed: checkout.isBusy
                          ? null
                          : () => _onPressed(context),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppConstants.spacingMd,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(
                            AppConstants.radius,
                          ),
                        ),
                      ),
                      child: checkout.isBusy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                              ),
                            )
                          : Text(
                              state.hasPurchased
                                  ? 'Go to course'
                                  : course.isFree
                                  ? 'Enroll for free'
                                  : 'Enroll now',
                            ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Loading / error shell ──────────────────────────────────────────────────

class _ShellScaffold extends StatelessWidget {
  const _ShellScaffold({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: child,
    );
  }
}

class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppConstants.spacingLg),
      children: [
        const ShimmerBox(height: 200),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(width: 120, height: 14),
        const SizedBox(height: AppConstants.spacingSm),
        const ShimmerBox(height: 26),
        const SizedBox(height: AppConstants.spacingSm),
        const ShimmerBox(width: 220, height: 26),
        const SizedBox(height: AppConstants.spacingLg),
        const ShimmerBox(height: 80),
        const SizedBox(height: AppConstants.spacingLg),
        for (var i = 0; i < 3; i++) ...[
          const ShimmerBox(height: 64),
          const SizedBox(height: AppConstants.spacingSm),
        ],
      ],
    );
  }
}

// ─── Labels / helpers ───────────────────────────────────────────────────────

String _levelLabel(CourseLevel level) => switch (level) {
  CourseLevel.beginner => 'Beginner',
  CourseLevel.intermediate => 'Intermediate',
  CourseLevel.advanced => 'Advanced',
  CourseLevel.unknown => 'All levels',
};

String _typeLabel(CourseType type) => switch (type) {
  CourseType.online => 'Online',
  CourseType.offline => 'Offline',
  CourseType.private => 'Private',
  CourseType.unknown => 'Course',
};

IconData _typeIcon(CourseType type) => switch (type) {
  CourseType.online => Icons.wifi_rounded,
  CourseType.offline => Icons.location_on_outlined,
  CourseType.private => Icons.lock_outline_rounded,
  CourseType.unknown => Icons.school_outlined,
};
