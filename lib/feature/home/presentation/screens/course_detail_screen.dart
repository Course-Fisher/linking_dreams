import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/index.dart';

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
      appBar: AppBar(
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        backgroundColor: context.colors.surface,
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
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CourseThumbnail(url: course.thumbnail),
          // Udemy always surfaces a preview affordance over the thumbnail.
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _PlayButton(
                  onTap: () => context.showSnackBar(
                    course.promotionalVideo != null
                        ? 'Preview coming soon'
                        : 'No preview available',
                  ),
                ),
                const SizedBox(height: AppConstants.spacingSm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(AppConstants.radius),
                  ),
                  child: Text(
                    'Preview this course',
                    style: context.textTheme.labelLarge?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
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

class _Sheet extends StatelessWidget {
  const _Sheet({required this.state});

  final CourseDetailState state;

  @override
  Widget build(BuildContext context) {
    final course = state.course!;
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppConstants.spacingLg,
        AppConstants.spacingLg,
        AppConstants.spacingLg,
        AppConstants.spacingLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (course.category != null) ...[
            Text(
              course.category!.title.toUpperCase(),
              style: context.textTheme.labelSmall?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
          ],
          Text(
            course.title,
            style: context.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
            ),
          ),
          if (course.subtitle != null &&
              course.subtitle!.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              course.subtitle!.trim(),
              style: context.textTheme.bodyLarge?.copyWith(height: 1.4),
            ),
          ],
          if (course.isFeatured) ...[
            const SizedBox(height: AppConstants.spacingMd),
            const CourseBestsellerBadge(),
          ],
          // Each block below hides itself when its data is missing.
          _RatingLine(course: course),
          _CreatedBy(course: course),
          _MetaList(course: course),
          _SaleBanner(course: course),
          _WhatYouWillLearn(course: course),
          const SizedBox(height: AppConstants.spacingLg),
          _ContentPreview(course: course, unlocked: state.contentUnlocked),
          _CourseIncludes(course: course),
          _Requirements(course: course),
          const SizedBox(height: AppConstants.spacingLg),
          _SectionLabel('Description'),
          const SizedBox(height: AppConstants.spacingSm),
          _ExpandableText(text: course.descriptionText),
          _AlsoBought(courses: state.relatedCourses),
          _InstructorsSection(course: course),
          _StudentFeedback(state: state),
          const SizedBox(height: AppConstants.spacingLg),
          _SectionLabel('Explore'),
          const SizedBox(height: AppConstants.spacingSm),
          // Reviews / announcements / resources unlock only after purchase.
          if (state.hasPurchased) ...[
            _NavCard(
              icon: Icons.star_rounded,
              color: AppColors.ratingStar,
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
    );
  }
}

// ─── Udemy info sections (each hides itself when its data is missing) ────────

/// Rating average + stars, ratings count and student count.
class _RatingLine extends StatelessWidget {
  const _RatingLine({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final rating = course.avgRating;
    final ratings = course.ratingsCount;
    final students = course.studentsCount;
    if (rating == null && ratings == null && students == null) {
      return const SizedBox.shrink();
    }
    final colors = context.colors;
    final metaStyle = context.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingMd),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppConstants.spacingSm,
        runSpacing: 4,
        children: [
          if (rating != null) CourseRatingChip(avgRating: rating),
          if (ratings != null)
            Text('(${_compactCount(ratings)} ratings)', style: metaStyle),
          if (students != null)
            Text('${_compactCount(students)} students', style: metaStyle),
        ],
      ),
    );
  }
}

/// "Created by A and B" — links (brand-coloured) to the instructor names.
class _CreatedBy extends StatelessWidget {
  const _CreatedBy({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final names = <String>[
      ...?course.instructors?.map((i) => i.name),
      if (course.instructors == null && course.teacher != null)
        course.teacher!.name,
    ].where((n) => n.trim().isNotEmpty).toList();
    if (names.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm),
      child: Text.rich(
        TextSpan(
          style: context.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          children: [
            const TextSpan(text: 'Created by '),
            TextSpan(
              text: _joinNames(names),
              style: TextStyle(
                color: colors.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Last-updated / language / captions rows.
class _MetaList extends StatelessWidget {
  const _MetaList({required this.course});

  final CourseModel course;

  String _captionsLabel(List<String> captions) {
    if (captions.length <= 3) return captions.join(', ');
    return '${captions.take(3).join(', ')}, and ${captions.length - 3} more';
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final updated = course.updatedAt;
    if (updated != null) {
      rows.add(
        _MetaRow(
          icon: Icons.info_outline_rounded,
          text:
              'Last updated ${updated.month.toString().padLeft(2, '0')}/${updated.year}',
        ),
      );
    }
    final language = course.language?.trim();
    if (language != null && language.isNotEmpty) {
      rows.add(_MetaRow(icon: Icons.language_rounded, text: language));
    }
    final captions = course.captions;
    if (captions != null && captions.isNotEmpty) {
      rows.add(
        _MetaRow(
          icon: Icons.closed_caption_off_rounded,
          text: _captionsLabel(captions),
        ),
      );
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, row) in rows.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            row,
          ],
        ],
      ),
    );
  }
}

class _MetaRow extends StatelessWidget {
  const _MetaRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Icon(icon, size: 16, color: colors.onSurfaceVariant),
        const SizedBox(width: AppConstants.spacingSm),
        Expanded(
          child: Text(
            text,
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

/// "34% off · 12 hours left at this price" urgency line.
class _SaleBanner extends StatelessWidget {
  const _SaleBanner({required this.course});

  final CourseModel course;

  String? _timeLeft(DateTime? end) {
    if (end == null) return null;
    final diff = end.difference(DateTime.now());
    if (diff.isNegative) return null;
    if (diff.inHours < 1) return '${diff.inMinutes} minutes';
    if (diff.inHours < 24) return '${diff.inHours} hours';
    return '${diff.inDays} days';
  }

  @override
  Widget build(BuildContext context) {
    final pct = course.discountPercent;
    if (pct == null) return const SizedBox.shrink();
    final colors = context.colors;
    final left = _timeLeft(course.discountEndsAt);
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingMd),
      child: Row(
        children: [
          Icon(Icons.timer_outlined, size: 18, color: colors.error),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: context.textTheme.bodyMedium?.copyWith(
                  color: colors.error,
                  fontWeight: FontWeight.w700,
                ),
                children: [
                  TextSpan(text: '$pct% off'),
                  if (left != null)
                    TextSpan(text: ' · $left left at this price'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "What you'll learn" checklist, in a bordered panel.
class _WhatYouWillLearn extends StatelessWidget {
  const _WhatYouWillLearn({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final items = course.whatYouWillLearn;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel("What you'll learn"),
          const SizedBox(height: AppConstants.spacingSm),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(AppConstants.radius),
              border: Border.all(color: AppColors.courseBorder),
            ),
            child: Column(
              children: [
                for (final (i, item) in items.indexed) ...[
                  if (i > 0) const SizedBox(height: AppConstants.spacingSm),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: colors.onSurface,
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      Expanded(
                        child: Text(
                          item,
                          style: context.textTheme.bodyMedium?.copyWith(
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "This course includes" — video hours, articles, resources, certificate.
class _CourseIncludes extends StatelessWidget {
  const _CourseIncludes({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final rows = <({IconData icon, String label})>[];
    final duration = course.formattedDuration;
    if (duration != null) {
      rows.add((
        icon: Icons.ondemand_video_outlined,
        label: '$duration on-demand video',
      ));
    }
    final articles = course.articlesCount;
    if (articles != null && articles > 0) {
      rows.add((
        icon: Icons.article_outlined,
        label: '$articles article${articles == 1 ? '' : 's'}',
      ));
    }
    final resources = course.resourcesCount;
    if (resources != null && resources > 0) {
      rows.add((
        icon: Icons.inventory_2_outlined,
        label: '$resources downloadable resource${resources == 1 ? '' : 's'}',
      ));
    }
    if (course.hasCertificate == true) {
      rows.add((
        icon: Icons.workspace_premium_outlined,
        label: 'Certificate of completion',
      ));
    }
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('This course includes'),
          const SizedBox(height: AppConstants.spacingSm),
          for (final (i, r) in rows.indexed) ...[
            if (i > 0) const SizedBox(height: AppConstants.spacingSm),
            Row(
              children: [
                Icon(r.icon, size: 18, color: context.colors.onSurfaceVariant),
                const SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: Text(r.label, style: context.textTheme.bodyMedium),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Requirements" bullet list.
class _Requirements extends StatelessWidget {
  const _Requirements({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final items = course.requirements;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Requirements'),
          const SizedBox(height: AppConstants.spacingSm),
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7),
                  child: Container(
                    width: 5,
                    height: 5,
                    decoration: BoxDecoration(
                      color: colors.onSurfaceVariant,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: Text(
                    item,
                    style: context.textTheme.bodyMedium?.copyWith(
                      height: 1.4,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// "Students also bought" related-course list, from `GET /courses/:id/related`.
class _AlsoBought extends StatelessWidget {
  const _AlsoBought({required this.courses});

  final List<CourseModel> courses;

  @override
  Widget build(BuildContext context) {
    if (courses.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Students also bought'),
          const SizedBox(height: AppConstants.spacingSm),
          for (final c in courses.take(4))
            CourseListTile(
              course: c,
              onTap: () => context.pushNamed(
                AppRoutes.courseDetail,
                pathParameters: {'id': '${c.id}'},
              ),
            ),
        ],
      ),
    );
  }
}

/// "Instructor(s)" — profile card(s) with stats and bio.
class _InstructorsSection extends StatelessWidget {
  const _InstructorsSection({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    var instructors = course.instructors ?? const <InstructorModel>[];
    // Fall back to the lightweight single teacher when rich data is absent.
    if (instructors.isEmpty &&
        course.teacher != null &&
        course.teacher!.name.isNotEmpty) {
      instructors = [
        InstructorModel(id: course.teacher!.id, name: course.teacher!.name),
      ];
    }
    if (instructors.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel(instructors.length > 1 ? 'Instructors' : 'Instructor'),
          for (final instructor in instructors) ...[
            const SizedBox(height: AppConstants.spacingMd),
            _InstructorCard(instructor: instructor),
          ],
        ],
      ),
    );
  }
}

class _InstructorCard extends StatelessWidget {
  const _InstructorCard({required this.instructor});

  final InstructorModel instructor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final i = instructor;
    final stats = <({IconData icon, String label})>[
      if (i.rating != null)
        (
          icon: Icons.star_rounded,
          label: '${i.rating!.toStringAsFixed(1)} rating',
        ),
      if (i.reviewsCount != null)
        (
          icon: Icons.reviews_outlined,
          label: '${_compactCount(i.reviewsCount!)} reviews',
        ),
      if (i.studentsCount != null)
        (
          icon: Icons.people_alt_outlined,
          label: '${_compactCount(i.studentsCount!)} students',
        ),
      if (i.coursesCount != null)
        (icon: Icons.play_lesson_outlined, label: '${i.coursesCount} courses'),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _InstructorAvatar(instructor: i),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.name,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (i.headline != null && i.headline!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      i.headline!.trim(),
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (stats.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingSm),
          Wrap(
            spacing: AppConstants.spacingMd,
            runSpacing: 4,
            children: [
              for (final s in stats)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(s.icon, size: 14, color: colors.onSurfaceVariant),
                    const SizedBox(width: 4),
                    Text(
                      s.label,
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
        if (i.bio != null && i.bio!.trim().isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingSm),
          _ExpandableText(text: i.bio!.trim()),
        ],
        if (i.hasProfile) ...[
          const SizedBox(height: AppConstants.spacingMd),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: () => context.pushNamed(
                AppRoutes.instructor,
                pathParameters: {'id': i.id.isEmpty ? '0' : i.id},
                extra: i,
              ),
              child: const Text('View profile'),
            ),
          ),
        ],
      ],
    );
  }
}

class _InstructorAvatar extends StatelessWidget {
  const _InstructorAvatar({required this.instructor});

  final InstructorModel instructor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final url = instructor.avatarUrl;
    if (url != null && url.isNotEmpty) {
      return AdaptiveImage(
        imageUrl: url,
        width: 56,
        height: 56,
        shape: BoxShape.circle,
      );
    }
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.onSurface,
      ),
      child: Text(
        instructor.initials,
        style: context.textTheme.titleSmall?.copyWith(
          color: colors.surface,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// "Student feedback" — big average + a star-distribution histogram.
class _StudentFeedback extends StatelessWidget {
  const _StudentFeedback({required this.state});

  final CourseDetailState state;

  @override
  Widget build(BuildContext context) {
    final course = state.course!;
    final dist = course.ratingDistribution;
    final rating = course.avgRating;
    if ((dist == null || dist.isEmpty) && rating == null) {
      return const SizedBox.shrink();
    }
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Student feedback'),
          const SizedBox(height: AppConstants.spacingSm),
          if (rating != null)
            Row(
              children: [
                Text(
                  rating.toStringAsFixed(1),
                  style: context.textTheme.displaySmall?.copyWith(
                    color: AppColors.ratingText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSm),
                Text(
                  'course rating',
                  style: context.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          if (dist != null && dist.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            for (final star in const [5, 4, 3, 2, 1])
              _RatingBar(star: star, percent: dist[star] ?? 0),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              onPressed: () => context.pushNamed(
                AppRoutes.courseReviews,
                pathParameters: {'courseId': '${course.id}'},
              ),
              child: const Text('See all reviews'),
            ),
          ),
        ],
      ),
    );
  }
}

class _RatingBar extends StatelessWidget {
  const _RatingBar({required this.star, required this.percent});

  final int star;
  final double percent;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: (percent / 100).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: colors.surfaceContainerHigh,
                valueColor: AlwaysStoppedAnimation(colors.onSurfaceVariant),
              ),
            ),
          ),
          const SizedBox(width: AppConstants.spacingMd),
          SizedBox(
            width: 70,
            child: Row(
              children: [
                for (var s = 0; s < 5; s++)
                  Icon(
                    s < star ? Icons.star_rounded : Icons.star_border_rounded,
                    size: 12,
                    color: AppColors.ratingStar,
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          SizedBox(
            width: 34,
            child: Text(
              '${percent.round()}%',
              textAlign: TextAlign.end,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Compacts large counts: 8000 → "8k", 1730000 → "1.7M".
String _compactCount(int n) {
  if (n >= 1000000) {
    final m = n / 1000000;
    return '${m.toStringAsFixed(m % 1 == 0 ? 0 : 1)}M';
  }
  if (n >= 1000) {
    final k = n / 1000;
    return '${k.toStringAsFixed(k % 1 == 0 ? 0 : 1)}k';
  }
  return '$n';
}

/// Joins names as "A", "A and B", or "A, B and C".
String _joinNames(List<String> names) {
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names[0]} and ${names[1]}';
  return '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';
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

/// The curriculum accordion: collapsible sections, each revealing its lectures.
///
/// Sections start expanded for short courses (so the content is visible at a
/// glance) and collapsed for long ones, with an expand/collapse-all toggle.
class _ContentPreview extends StatefulWidget {
  const _ContentPreview({required this.course, required this.unlocked});

  final CourseModel course;

  /// When false (signed-out / guest), locked rows prompt sign-in.
  final bool unlocked;

  @override
  State<_ContentPreview> createState() => _ContentPreviewState();
}

class _ContentPreviewState extends State<_ContentPreview> {
  /// Above this many sections we start collapsed rather than dumping a wall of
  /// lectures on the user.
  static const int _autoExpandLimit = 6;

  /// Ids of the sections currently open.
  late Set<int> _expanded = _initialExpanded();

  List<CourseSectionSummary> get _sections =>
      widget.course.sections ?? const <CourseSectionSummary>[];

  Set<int> _initialExpanded() {
    final sections = widget.course.sections ?? const <CourseSectionSummary>[];
    if (sections.isEmpty) return {};
    if (sections.length <= _autoExpandLimit) {
      return sections.map((s) => s.id).toSet();
    }
    return {sections.first.id};
  }

  bool get _allExpanded =>
      _sections.isNotEmpty && _expanded.length == _sections.length;

  void _toggleAll() => setState(() {
    _expanded = _allExpanded ? <int>{} : _sections.map((s) => s.id).toSet();
  });

  void _toggleSection(int id) => setState(() {
    _expanded.contains(id) ? _expanded.remove(id) : _expanded.add(id);
  });

  void _openSections(BuildContext context) => context.pushNamed(
    AppRoutes.courseSections,
    pathParameters: {'courseId': '${widget.course.id}'},
  );

  @override
  Widget build(BuildContext context) {
    final course = widget.course;
    final unlocked = widget.unlocked;
    final sections = _sections;
    final total = course.sectionsCount ?? sections.length;

    // Udemy curriculum summary line: "33 sections • 256 lectures • 32h 34m".
    final summary = <String>[
      if (total > 0) '$total section${total == 1 ? '' : 's'}',
      if (course.lecturesCount != null && course.lecturesCount! > 0)
        '${course.lecturesCount} lectures',
      if (course.formattedDuration != null)
        '${course.formattedDuration} total length',
    ].join(' • ');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _SectionLabel('Course content')),
            if (!unlocked) const _LockPill(label: 'Log in'),
            if (sections.length > 1)
              TextButton(
                onPressed: _toggleAll,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingSm,
                  ),
                ),
                child: Text(
                  _allExpanded ? 'Collapse all' : 'Expand all',
                  style: context.textTheme.labelMedium?.copyWith(
                    color: context.colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
          ],
        ),
        if (summary.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            summary,
            style: context.textTheme.bodySmall?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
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
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (index, section) in sections.indexed) ...[
                  if (index > 0)
                    Divider(
                      height: 1,
                      color: context.colors.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  _SectionPanel(
                    section: section,
                    expanded: _expanded.contains(section.id),
                    isLoggedIn: unlocked,
                    onToggle: () => _toggleSection(section.id),
                  ),
                ],
                // Sections beyond what the preview payload carried.
                if (total > sections.length)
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

/// One collapsible section: a tappable header plus its lectures, revealed with
/// a smooth height animation.
class _SectionPanel extends StatelessWidget {
  const _SectionPanel({
    required this.section,
    required this.expanded,
    required this.isLoggedIn,
    required this.onToggle,
  });

  final CourseSectionSummary section;
  final bool expanded;
  final bool isLoggedIn;
  final VoidCallback onToggle;

  /// "2 lectures • Free" meta shown on the right of the header.
  String get _meta {
    final count = section.lessons.length;
    return <String>[
      if (count > 0) '$count lecture${count == 1 ? '' : 's'}',
      if (section.isFree) 'Free',
    ].join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: section.lessons.isEmpty ? null : onToggle,
          child: Container(
            color: colors.surfaceContainerLow.withValues(alpha: 0.6),
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
              vertical: AppConstants.spacingMd - 2,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    section.title,
                    style: context.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_meta.isNotEmpty) ...[
                  const SizedBox(width: AppConstants.spacingSm),
                  Text(
                    _meta,
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
                if (section.lessons.isNotEmpty) ...[
                  const SizedBox(width: AppConstants.spacingXs),
                  AnimatedRotation(
                    turns: expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    child: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: expanded
              ? Column(
                  children: [
                    for (final lesson in section.lessons)
                      _LessonRow(lesson: lesson, isLoggedIn: isLoggedIn),
                  ],
                )
              : const SizedBox(width: double.infinity),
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

/// A single lecture nested under its section in the curriculum preview.
///
/// Lock state comes from the lesson itself: the API strips `videoUrl` for
/// lessons the caller can't watch, so [CourseLessonSummary.isPlayable] is the
/// truth — not the sign-in flag. Playable lessons open their video (the
/// backend serves YouTube links) in the external app/browser.
class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson, required this.isLoggedIn});

  final CourseLessonSummary lesson;

  /// Only used to pick the right "why is this locked" message.
  final bool isLoggedIn;

  IconData get _icon {
    if (lesson.isLocked) return Icons.lock_outline_rounded;
    return switch (lesson.type) {
      'article' => Icons.article_outlined,
      _ => Icons.play_circle_outline_rounded,
    };
  }

  Future<void> _onTap(BuildContext context) async {
    if (lesson.isLocked) {
      if (!isLoggedIn) {
        _requireLogin(context);
      } else {
        context.showSnackBar('Enroll in this course to unlock this lecture');
      }
      return;
    }
    // Opens the full-screen player for YouTube links; falls back to the
    // external app for anything else.
    await openVideoPlayer(context, url: lesson.videoUrl, title: lesson.title);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final locked = lesson.isLocked;
    final trailing = lesson.formattedDuration;
    return InkWell(
      onTap: () => _onTap(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppConstants.spacingMd,
          vertical: AppConstants.spacingSm + 2,
        ),
        child: Row(
          children: [
            Icon(
              _icon,
              size: 18,
              color: locked ? colors.onSurfaceVariant : colors.primary,
            ),
            const SizedBox(width: AppConstants.spacingSm + 2),
            Expanded(
              child: Text(
                lesson.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodySmall?.copyWith(
                  // Playable lectures read as links; locked ones stay muted.
                  color: locked ? colors.onSurfaceVariant : colors.primary,
                  fontWeight: locked ? FontWeight.w400 : FontWeight.w600,
                ),
              ),
            ),
            if (trailing != null) ...[
              const SizedBox(width: AppConstants.spacingSm),
              Text(
                trailing,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(width: AppConstants.spacingSm),
            if (lesson.isPlayablePreview)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.play_circle_fill_rounded,
                    size: 14,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Preview',
                    style: context.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              )
            else if (locked)
              Icon(
                Icons.lock_rounded,
                size: 14,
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
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, color: const Color(0xFF1C1D1F), size: 22),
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

// ─── Sticky bottom CTA ──────────────────────────────────────────────────────

class _BottomCta extends StatelessWidget {
  const _BottomCta({required this.state});

  final CourseDetailState state;

  /// `myEnrollmentStatus` decides "Enroll" vs "Go to course" vs "Check payment
  /// status"; guests are prompted to log in before checkout can start.
  void _onPressed(BuildContext context) {
    final course = state.course!;
    if (state.hasPurchased) {
      context.pushNamed(
        AppRoutes.courseSections,
        pathParameters: {'courseId': '${course.id}'},
      );
      return;
    }
    // An order is already in flight — re-fetch rather than opening a second
    // checkout (a fresh intent would 409 on the still-pending order).
    if (state.isPaymentPending) {
      context.read<CourseDetailCubit>().retry();
      context.showSnackBar('Checking your payment status…');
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

  /// Opens the course content — the CTA from the success celebration.
  void _goToCourse(BuildContext context) {
    context.pushNamed(
      AppRoutes.courseSections,
      pathParameters: {'courseId': '${state.course!.id}'},
    );
  }

  /// Reacts to checkout transitions: free enrollments and verified payments
  /// refresh the course (unlocking content); the cubit opens the native eSewa
  /// sheet itself (`awaitingGateway`); pending/failed offer check-again/retry.
  void _onCheckoutChanged(BuildContext context, CheckoutState checkout) {
    switch (checkout.status) {
      case CheckoutStatus.enrolled:
        context.read<CourseDetailCubit>().retry();
        showSuccessCelebration(
          context,
          title: "You're enrolled! 🎉",
          message: 'You now have full access to this course.',
          onCta: () => _goToCourse(context),
        );
      case CheckoutStatus.unlocked:
        context.read<CourseDetailCubit>().retry();
        showSuccessCelebration(
          context,
          title: 'Payment successful 🎉',
          message: 'Your course is unlocked and ready to go.',
          onCta: () => _goToCourse(context),
        );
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
                    state.hasPurchased || state.isPaymentPending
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
                  else if (state.isPaymentPending)
                    Text(
                      'Payment pending',
                      style: context.textTheme.titleMedium?.copyWith(
                        color: AppColors.ratingStar,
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
                                  : state.isPaymentPending
                                  ? 'Check payment status'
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
