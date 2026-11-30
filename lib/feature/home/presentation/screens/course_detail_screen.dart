import 'dart:async';

import 'package:course_fisher/feature/index.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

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
        // Second checkout path: manual/QR (intent → show QR → upload proof).
        // The course's own `myEnrollmentStatus: payment_pending` (same as
        // eSewa) is what surfaces admin approval — this cubit only drives the
        // QR + upload sheet.
        BlocProvider<ManualCheckoutCubit>(
          create: (_) => locator<ManualCheckoutCubit>(),
        ),
      ],
      child: AdPopupHost(
        screen: AdScreen.courseDetail,
        courseId: courseId,
        child: const _CourseDetailView(),
      ),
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
        return AnimatedContentSwitcher(
          expand: true,
          child: switch (state.status) {
            CourseDetailStatus.loading => const _ShellScaffold(
              key: ValueKey('loading'),
              child: _DetailSkeleton(),
            ),
            CourseDetailStatus.failure => _ShellScaffold(
              key: const ValueKey('failure'),
              // AppErrorView scrolls to fill, so the pull works here too —
              // a failed load is retryable by gesture, not just by button.
              onRefresh: cubit.retry,
              child: AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              ),
            ),
            CourseDetailStatus.success => _CourseDetailContent(
              key: const ValueKey('success'),
              state: state,
            ),
          },
        );
      },
    );
  }
}

// ─── Success layout ─────────────────────────────────────────────────────────

class _CourseDetailContent extends StatefulWidget {
  const _CourseDetailContent({super.key, required this.state});

  final CourseDetailState state;

  @override
  State<_CourseDetailContent> createState() => _CourseDetailContentState();
}

class _CourseDetailContentState extends State<_CourseDetailContent> {
  /// The promo video playing inline, or null while the thumbnail hero shows.
  String? _previewUrl;

  void _playPreview(CourseModel course) {
    final url = course.promotionalVideo?.trim();
    if (url == null || url.isEmpty) {
      context.showSnackBar('No preview available');
      return;
    }
    if (!CoursePreviewPlayer.canPlayInline(url)) {
      openVideoPlayer(context, url: url, title: course.title);
      return;
    }
    setState(() => _previewUrl = url);
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final course = state.course!;
    return Scaffold(
      backgroundColor: context.colors.surface,
      appBar: AppBar(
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
          if (state.isLoggedIn) ...[
            _GlassButton(
              icon: Icons.receipt_long_outlined,
              // Straight to the payment screen, addressed by course — it loads
              // the order from `GET /transactions?courseId=`, the one call this
              // screen already uses.
              onTap: () => context.pushNamed(
                AppRoutes.transactionForCourse,
                pathParameters: {'courseId': '${course.id}'},
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
          ],
          // Builder so the share sheet anchors to this button on iPad.
          Builder(
            builder: (buttonContext) => _GlassButton(
              icon: Icons.share_outlined,
              onTap: () => shareCourse(buttonContext, course),
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Padding(
            padding: const EdgeInsets.only(right: AppConstants.spacingMd),
            child: WishlistHeartButton(course: course),
          ),
        ],
      ),
      // This screen builds its own Scaffold rather than BaseScaffoldWrapper
      // (custom glass app bar + pinned CTA), so the refresh wrapper is wired
      // by hand here. Refresh matters most on this screen: price, enrollment
      // status and reviews all change server-side while it's open.
      body: Column(
        children: [
          if (_previewUrl != null)
            CoursePreviewPlayer(
              key: ValueKey(_previewUrl),
              url: _previewUrl!,
              title: course.title,
              onClose: () => setState(() => _previewUrl = null),
            ),
          Expanded(child: _buildScrollBody(context, state, course)),
        ],
      ),
      // `bottomNavigationBar` is pinned to the scaffold's physical bottom, so
      // anything placed there hides under an open keyboard. `_BottomCta` brings
      // its own chrome and safe area; this only lifts it clear. (Same reason as
      // [KeyboardAwareFooter], which the plainer footers use.)
      bottomNavigationBar: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: _BottomCta(state: state),
      ),
    );
  }

  Widget _buildScrollBody(
    BuildContext context,
    CourseDetailState state,
    CourseModel course,
  ) {
    return RefreshIndicator(
      // Ads refresh alongside the course: they are throttled on their own
      // schedule, so a pull is the only way to force a re-check inside the
      // window.
      onRefresh: () => Future.wait([
        context.read<CourseDetailCubit>().retry(),
        locator<AdvertisementCubit>().loadForScreen(AdScreen.courseDetail),
      ]),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // While a preview plays, the player is pinned above the scroll
          // view instead, so only the sheet scrolls under it.
          if (_previewUrl == null)
            SliverToBoxAdapter(
              child: FadeSlideIn(
                child: _Hero(
                  course: course,
                  onPlay: () => _playPreview(course),
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: FadeSlideIn(
              delay: const Duration(milliseconds: 70),
              child: _Sheet(state: state),
            ),
          ),
        ],
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({required this.course, required this.onPlay});

  final CourseModel course;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CourseThumbnail(url: course.thumbnail),
          // Anchors the hero into the sheet below regardless of how bright
          // the thumbnail is, without relying on the theme's surface colour
          // (this sits on an arbitrary photo, not a themed surface).
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.transparent, Color(0x66000000)],
                stops: [0.6, 1.0],
              ),
            ),
          ),
          // Only offer a preview when there's a promo video to play.
          if (course.promotionalVideo?.trim().isNotEmpty ?? false)
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _PlayButton(onTap: onPlay),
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

  /// How many ads one slot on this page may show.
  ///
  /// The page already renders the course's own promo slot cards, and there
  /// are three ad slots on it. Letting each show a carousel on top of those
  /// turns a product page into a billboard, so the allowance halves as soon
  /// as the course is promoting something itself.
  static int _adSlotSize(CourseDetailState state) =>
      state.promoModules.isEmpty ? 2 : 1;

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
          // The full set here: this is the one surface with room for it, and
          // a course can legitimately be all three at once.
          if (course.displayLabels.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            CourseLabelBadges(course: course),
          ],
          // Each block below hides itself when its data is missing.
          _RatingLine(course: course),
          _CreatedBy(course: course),
          _MetaList(course: course),
          _SaleBanner(course: course),
          // Paid placement, first slot. Deliberately *below* the title, price,
          // rating and meta rows: those are what a buyer came for, and an ad
          // above them would sit between the student and the decision.
          AdvertisementStrip(
            screen: AdScreen.courseDetail,
            courseId: course.id,
            placement: AdPlacement.top,
            maxAds: _adSlotSize(state),
          ),
          // Bills and payment proof live on the payment screen (the receipt
          // action in the app bar), not inline here.
          _WhatYouWillLearn(course: course),
          // Slot cards (offer / payment / notification / ad) ride in the same
          // `/modules` feed as the live classes. The classes belong to the
          // learn screen; the cards are still worth showing here, so they keep
          // a block of their own. No `onPay` — buying happens at the CTA bar
          // pinned to the bottom of this very screen, and a second way in
          // would just be two buttons for one purchase.
          for (final slot in state.promoModules) ...[
            const SizedBox(height: AppConstants.spacingLg),
            ModuleSlotCard(
              module: slot,
              onRespond: (choiceId) => context
                  .read<CourseDetailCubit>()
                  .respondToOffer(slot.id, choiceId: choiceId),
            ),
          ],
          // Mid-page slot, sitting with the course's own promo cards and above
          // the curriculum. Unplaced ads land here too — `AdPlacement.unknown`
          // ranks with `inline`, so a token nobody anticipated still draws
          // somewhere sensible instead of vanishing.
          AdvertisementStrip(
            screen: AdScreen.courseDetail,
            courseId: course.id,
            placement: AdPlacement.inline,
            maxAds: _adSlotSize(state),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          _CurriculumPreview(sections: course.sections ?? const []),
          _CourseIncludes(course: course),
          _Requirements(course: course),
          // Guarded like every other block here: an empty description used to
          // leave a bare "Description" heading with nothing under it.
          if (course.descriptionText.trim().isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingLg),
            _SectionLabel('Description'),
            const SizedBox(height: AppConstants.spacingSm),
            _ExpandableText(text: course.descriptionText),
          ],
          _AlsoBought(courses: state.relatedCourses),
          _InstructorsSection(course: course),
          _StudentFeedback(state: state),
          // Closing slot. Every documented placement needs somewhere to land:
          // `adsFor` matches placement exactly, so a `bottom` ad with no slot
          // is fetched, kept, and then drawn nowhere.
          AdvertisementStrip(
            screen: AdScreen.courseDetail,
            courseId: course.id,
            placement: AdPlacement.bottom,
            maxAds: _adSlotSize(state),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          // _SectionLabel('Explore'),
          // const SizedBox(height: AppConstants.spacingSm),
          // // Reviews / announcements / resources unlock only after purchase.
          // if (state.hasPurchased) ...[
          //   _NavCard(
          //     icon: Icons.star_rounded,
          //     color: AppColors.ratingStar,
          //     label: 'Ratings & reviews',
          //     subtitle: course.avgRating != null
          //         ? '${course.avgRating!.toStringAsFixed(1)} average rating'
          //         : 'Read what students say',
          //     onTap: () => context.pushNamed(
          //       AppRoutes.courseReviews,
          //       pathParameters: {'courseId': '${course.id}'},
          //     ),
          //   ),
          //   const SizedBox(height: AppConstants.spacingSm),
          //   _NavCard(
          //     icon: Icons.campaign_rounded,
          //     color: colors.primary,
          //     label: 'Announcements',
          //     subtitle: 'Updates from the instructor',
          //     onTap: () => context.pushNamed(
          //       AppRoutes.courseAnnouncements,
          //       pathParameters: {'courseId': '${course.id}'},
          //     ),
          //   ),
          //   const SizedBox(height: AppConstants.spacingSm),
          //   _NavCard(
          //     icon: Icons.folder_rounded,
          //     color: colors.onSurfaceVariant,
          //     label: 'Resources',
          //     subtitle: 'Downloads & materials',
          //     onTap: () => context.pushNamed(
          //       AppRoutes.courseResources,
          //       pathParameters: {'courseId': '${course.id}'},
          //     ),
          //   ),
          // ] else
          //   const _LockedExplore(),
        ],
      ),
    );
  }
}

// ─── Payment details card (bill / proof images for pending payments) ─────────

/// Rating average + stars, ratings count and student count.
class _RatingLine extends StatelessWidget {
  const _RatingLine({required this.course});

  final CourseModel course;

  @override
  Widget build(BuildContext context) {
    final rating = course.avgRating;
    final ratings = course.ratingsCount;
    if (rating == null && ratings == null) {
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
            Text(
              '(${_compactCount(ratings)} '
              '${ratings == 1 ? 'rating' : 'ratings'})',
              style: metaStyle,
            ),
          // The enrolled count is withheld, the same way the instructor
          // profile withholds "Total students" (see `instructor_profile_
          // screen.dart`): early on the real figure is single digits, and
          // "6 students" beside the price sells the course worse than saying
          // nothing — it reads as an empty classroom, not a cohort. The model
          // still parses `studentsCount`; only this chip is withheld, so it
          // comes back by uncommenting once the numbers are worth showing.
          // if (course.studentsCount != null)
          //   Text(
          //     '${_compactCount(course.studentsCount!)} students',
          //     style: metaStyle,
          //   ),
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
    final people = _instructorsOf(course);
    if (people.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final base = context.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final link = base?.copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w700,
    );
    final separators = _nameSeparators(people.length);
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm),
      child: Text.rich(
        TextSpan(
          style: base,
          children: [
            const TextSpan(text: 'Created by '),
            for (final (index, person) in people.indexed) ...[
              WidgetSpan(
                alignment: PlaceholderAlignment.baseline,
                baseline: TextBaseline.alphabetic,
                child: Semantics(
                  link: person.id.isNotEmpty,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: person.id.isEmpty
                        ? null
                        : () => _openInstructor(context, person),
                    child: Text(person.name, style: link),
                  ),
                ),
              ),
              if (separators[index].isNotEmpty)
                TextSpan(text: separators[index]),
            ],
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

  /// Matches the delivery mode rather than decorating it — a student scanning
  /// this list should be able to tell "online" from "in person" by the icon.
  IconData _typeIcon(CourseType type) => switch (type) {
    CourseType.online => Icons.videocam_outlined,
    CourseType.offline => Icons.location_on_outlined,
    CourseType.private => Icons.lock_outline_rounded,
    CourseType.unknown => Icons.school_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    // Delivery mode, timetable and dates come first: they're what decides
    // whether a student *can* take the course, ahead of language or captions.
    final typeLabel = course.typeLabel;
    if (typeLabel != null) {
      rows.add(_MetaRow(icon: _typeIcon(course.type), text: typeLabel));
    }
    final classTime = course.classTimeLabel;
    if (classTime != null) {
      rows.add(
        _MetaRow(icon: Icons.schedule_rounded, text: 'Classes $classTime'),
      );
    }
    // One row, because "when it runs" and "how long it runs" are one thought —
    // and either half can be missing.
    final when = [?course.dateRangeLabel, ?course.durationLabel];
    if (when.isNotEmpty) {
      rows.add(_MetaRow(icon: Icons.event_rounded, text: when.join(' · ')));
    }
    // Capacity, right after "when it runs": it is the other thing that decides
    // whether a student can take the course, and the reason the CTA may be
    // inert. Hidden entirely for an uncapped cohort, which is most of them.
    final seats = course.seatsLabel;
    if (seats != null) {
      rows.add(
        _MetaRow(
          icon: course.isSoldOut
              ? Icons.event_busy_rounded
              : Icons.people_outline_rounded,
          text: seats,
        ),
      );
    }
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
class _WhatYouWillLearn extends StatefulWidget {
  const _WhatYouWillLearn({required this.course});

  final CourseModel course;

  @override
  State<_WhatYouWillLearn> createState() => _WhatYouWillLearnState();
}

class _WhatYouWillLearnState extends State<_WhatYouWillLearn> {
  /// Points shown while collapsed.
  static const _collapsedCount = 4;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.course.whatYouWillLearn;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final collapsible = items.length > _collapsedCount + 1;
    final visible = collapsible && !_expanded
        ? items.take(_collapsedCount).toList()
        : items;
    final hidden = items.length - _collapsedCount;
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
              border: Border.all(color: context.colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: Column(
                    children: [
                      for (final (i, item) in visible.indexed) ...[
                        if (i > 0)
                          const SizedBox(height: AppConstants.spacingSm),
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
                if (collapsible) ...[
                  const SizedBox(height: AppConstants.spacingSm),
                  TextButton.icon(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      foregroundColor: colors.primary,
                    ),
                    iconAlignment: IconAlignment.end,
                    icon: AnimatedRotation(
                      turns: _expanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 220),
                      child: const Icon(Icons.keyboard_arrow_down_rounded),
                    ),
                    label: Text(
                      _expanded ? 'Show less' : 'Show $hidden more',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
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
    // The admin's own list (`courseIncludes`) leads; the derived counts below
    // only fill in for a course that doesn't carry one.
    for (final line in course.courseIncludes ?? const <String>[]) {
      rows.add((icon: Icons.check_circle_outline_rounded, label: line));
    }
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

/// "Requirements" bullet list — collapsed to the first few, like "What
/// you'll learn", so a long prerequisites list doesn't push the curriculum
/// off the page.
class _Requirements extends StatefulWidget {
  const _Requirements({required this.course});

  final CourseModel course;

  @override
  State<_Requirements> createState() => _RequirementsState();
}

class _RequirementsState extends State<_Requirements> {
  static const _collapsedCount = 3;

  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final all = widget.course.requirements;
    if (all == null || all.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    final collapsible = all.length > _collapsedCount + 1;
    final items = collapsible && !_expanded
        ? all.take(_collapsedCount).toList()
        : all;
    final hidden = all.length - _collapsedCount;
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
          if (collapsible) ...[
            const SizedBox(height: AppConstants.spacingXs),
            TextButton.icon(
              onPressed: () => setState(() => _expanded = !_expanded),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 36),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                foregroundColor: colors.primary,
              ),
              iconAlignment: IconAlignment.end,
              icon: AnimatedRotation(
                turns: _expanded ? 0.5 : 0,
                duration: const Duration(milliseconds: 220),
                child: const Icon(Icons.keyboard_arrow_down_rounded),
              ),
              label: Text(
                _expanded ? 'Show less' : 'Show $hidden more',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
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
    final instructors = _instructorsOf(course);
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
      // Withheld for the same reason as the course's own count above and the
      // "Total students" stat on the instructor profile — all three are the
      // same single-digit figure today.
      // if (i.studentsCount != null)
      //   (
      //     icon: Icons.people_alt_outlined,
      //     label: '${_compactCount(i.studentsCount!)} students',
      //   ),
      if (i.coursesCount != null)
        (icon: Icons.play_lesson_outlined, label: '${i.coursesCount} courses'),
    ];
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: context.colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: i.id.isEmpty ? null : () => _openInstructor(context, i),
            borderRadius: BorderRadius.circular(AppConstants.radius),
            child: Row(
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
                      if (i.headline != null &&
                          i.headline!.trim().isNotEmpty) ...[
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
          if (i.id.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            CustomButton.outlined(
              text: 'View profile',
              onPressed: () => _openInstructor(context, i),
            ),
          ],
        ],
      ),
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
    final ratingsCount = course.ratingsCount ?? course.reviewsCount;
    final hasFeedback = rating != null || (dist != null && dist.isNotEmpty);
    if (!hasFeedback && !state.hasPurchased) {
      return const SizedBox.shrink();
    }
    final colors = context.colors;
    final detailCubit = context.read<CourseDetailCubit>();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Student feedback'),
          const SizedBox(height: AppConstants.spacingSm),
          if (rating != null)
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Text(
                  rating.toStringAsFixed(1),
                  style: context.textTheme.displaySmall?.copyWith(
                    color: AppColors.ratingText,
                    fontWeight: FontWeight.w700,
                    height: 1,
                  ),
                ),
                const SizedBox(width: AppConstants.spacingMd),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _Stars(filled: rating, size: 18),
                    const SizedBox(height: 2),
                    Text(
                      ratingsCount != null
                          ? '${_compactCount(ratingsCount)} '
                                '${ratingsCount == 1 ? 'rating' : 'ratings'}'
                          : 'course rating',
                      style: context.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          if (dist != null && dist.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingMd),
            for (final star in const [5, 4, 3, 2, 1])
              _RatingBar(
                star: star,
                percent: dist[star] ?? 0,
                courseId: course.id,
              ),
          ],
          if (!hasFeedback)
            Text(
              'No ratings yet — be the first to rate this course.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          if (hasFeedback)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: colors.onSurface,
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppConstants.spacingSm,
                  ),
                  minimumSize: const Size(0, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => context.pushNamed(
                  AppRoutes.courseReviews,
                  pathParameters: {'courseId': '${course.id}'},
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'See all reviews',
                      style: context.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          if (state.hasPurchased) ...[
            const SizedBox(height: AppConstants.spacingSm),
            RateCourseButton(
              courseId: course.id,
              courseTitle: course.title,
              fullWidth: true,
              onChanged: detailCubit.retry,
            ),
          ],
        ],
      ),
    );
  }
}

/// A five-star row. [filled] may be fractional (3.4 → three solid, one half)
/// so the same widget draws an average and a whole-star histogram label.
class _Stars extends StatelessWidget {
  const _Stars({required this.filled, this.size = 12});

  final double filled;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          Icon(
            filled >= i + 1
                ? Icons.star_rounded
                : (filled >= i + 0.5
                      ? Icons.star_half_rounded
                      : Icons.star_border_rounded),
            size: size,
            color: AppColors.ratingStar,
          ),
      ],
    );
  }
}

/// One row of the star histogram: proportion bar, the star count it belongs
/// to, and the percentage.
///
/// A row with reviews behind it is tappable and opens the reviews list already
/// filtered to that star. A 0% row is inert — there'd be nothing on the other
/// side of the tap, and the missing ink says so.
class _RatingBar extends StatelessWidget {
  const _RatingBar({
    required this.star,
    required this.percent,
    required this.courseId,
  });

  final int star;
  final double percent;
  final int courseId;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasReviews = percent > 0;
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: (percent / 100).clamp(0.0, 1.0),
                minHeight: 8,
                backgroundColor: colors.surfaceContainerHigh,
                // Orange, not grey: the bar and the stars beside it are one
                // fact, and a lone dark slab among empty tracks reads as an
                // error state rather than a result.
                valueColor: const AlwaysStoppedAnimation(AppColors.ratingStar),
              ),
            ),
          ),
          const SizedBox(width: AppConstants.spacingMd),
          _Stars(filled: star.toDouble()),
          const SizedBox(width: AppConstants.spacingSm),
          // Wide enough for "100%" on one line at any text scale — at 34 it
          // wrapped the percent sign onto a second line and pushed the row
          // out of its slot.
          SizedBox(
            width: 46,
            child: Text(
              '${percent.round()}%',
              textAlign: TextAlign.end,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: hasReviews ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );

    if (!hasReviews) return row;
    return Semantics(
      container: true,
      excludeSemantics: true,
      button: true,
      label: '$star star reviews, ${percent.round()} percent',
      child: InkWell(
        onTap: () => context.pushNamed(
          AppRoutes.courseReviews,
          pathParameters: {'courseId': '$courseId'},
          queryParameters: {'rating': '$star'},
        ),
        borderRadius: BorderRadius.circular(AppConstants.radius),
        child: row,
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
/// The course's instructors, falling back to the lightweight `teacher` when
/// the rich list is absent. Blank names are dropped.
List<InstructorModel> _instructorsOf(CourseModel course) {
  final rich = (course.instructors ?? const <InstructorModel>[])
      .where((i) => i.name.trim().isNotEmpty)
      .toList();
  if (rich.isNotEmpty) return rich;
  final teacher = course.teacher;
  if (teacher == null || teacher.name.trim().isEmpty) return const [];
  return [
    InstructorModel(
      id: teacher.id,
      name: teacher.name,
      avatarUrl: teacher.image,
      bio: teacher.bio,
      rating: teacher.avgRating,
      studentsCount: teacher.studentsCount,
      coursesCount: teacher.coursesCount,
    ),
  ];
}

/// `GET /instructors/{id}` behind the instructor profile route; [seed] paints
/// the photo and name before it answers.
void _openInstructor(BuildContext context, InstructorModel seed) =>
    context.pushNamed(
      AppRoutes.instructor,
      pathParameters: {'id': seed.id},
      extra: seed,
    );

/// What follows each of [count] names: ", " … " and " … "".
List<String> _nameSeparators(int count) => [
  for (var i = 0; i < count; i++)
    i == count - 1
        ? ''
        : i == count - 2
        ? ' and '
        : ', ',
];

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

/// The curriculum from `GET /courses/:id` — the course's sections, each
/// expanding to its own lessons.
///
/// Access is the server's call, not ours: it strips `videoUrl` from any lesson
/// the caller may not watch, so a lesson with a URL is playable and one without
/// is locked (see [CourseLessonSummary.isPlayable]). The first section opens on
/// arrival, so the block reads as content rather than a wall of closed rows.
class _CurriculumPreview extends StatefulWidget {
  const _CurriculumPreview({required this.sections});

  final List<CourseSectionSummary> sections;

  @override
  State<_CurriculumPreview> createState() => _CurriculumPreviewState();
}

class _CurriculumPreviewState extends State<_CurriculumPreview> {
  late final Set<int> _expanded = {
    if (widget.sections.isNotEmpty) widget.sections.first.id,
  };

  void _toggle(int sectionId) => setState(() {
    if (!_expanded.remove(sectionId)) _expanded.add(sectionId);
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sections = widget.sections;
    final lessonCount = sections.fold<int>(0, (n, s) => n + s.lessons.length);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel('Course curriculum'),
        if (sections.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingXs),
          Text(
            '${_plural(sections.length, 'section')} · '
            '${_plural(lessonCount, 'lesson')}',
            style: context.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: AppConstants.spacingSm),
        if (sections.isEmpty)
          Text(
            'The curriculum will appear here soon.',
            style: context.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppConstants.radius),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, section) in sections.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      color: colors.outlineVariant.withValues(alpha: 0.6),
                    ),
                  _SectionTile(
                    section: section,
                    isExpanded: _expanded.contains(section.id),
                    onToggle: () => _toggle(section.id),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  static String _plural(int count, String noun) =>
      '$count $noun${count == 1 ? '' : 's'}';
}

/// One section: a tappable header, and its lessons once open.
class _SectionTile extends StatelessWidget {
  const _SectionTile({
    required this.section,
    required this.isExpanded,
    required this.onToggle,
  });

  final CourseSectionSummary section;
  final bool isExpanded;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lessons = section.lessons;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: onToggle,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppConstants.spacingMd,
              vertical: AppConstants.spacingMd - 2,
            ),
            child: Row(
              children: [
                AnimatedRotation(
                  turns: isExpanded ? 0.5 : 0,
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: AppConstants.spacingSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        section.title,
                        style: context.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          height: 1.25,
                        ),
                      ),
                      if (lessons.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          '${lessons.length} '
                          'lesson${lessons.length == 1 ? '' : 's'}',
                          style: context.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (section.isFree) ...[
                  const SizedBox(width: AppConstants.spacingSm),
                  // "Free preview", not "Free" — the course's own price says
                  // "Free" too, and one word shouldn't mean both things on the
                  // same screen.
                  const _CurriculumTag(label: 'Free preview'),
                ],
              ],
            ),
          ),
        ),
        AnimatedContentSwitcher(
          duration: const Duration(milliseconds: 200),
          child: isExpanded
              ? Padding(
                  key: ValueKey('section-${section.id}'),
                  padding: const EdgeInsets.only(
                    bottom: AppConstants.spacingSm,
                  ),
                  child: Column(
                    children: [
                      for (final lesson in lessons) _LessonRow(lesson: lesson),
                    ],
                  ),
                )
              : const SizedBox.shrink(key: ValueKey('collapsed')),
        ),
      ],
    );
  }
}

/// One lesson. Playable ones open the video; locked ones say so and stay put —
/// there is nothing behind them to show until the course is bought. A lesson
/// with no video is neither: a plain row, no lock and no play button.
class _LessonRow extends StatelessWidget {
  const _LessonRow({required this.lesson});

  final CourseLessonSummary lesson;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final playable = lesson.isPlayable;
    final icon = lesson.type == 'article'
        ? Icons.article_outlined
        : Icons.play_circle_outline_rounded;
    final duration = lesson.formattedDuration;

    return InkWell(
      onTap: playable
          ? () => openVideoPlayer(
              context,
              url: lesson.videoUrl,
              title: lesson.title,
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppConstants.spacingMd + AppConstants.spacingLg,
          AppConstants.spacingSm,
          AppConstants.spacingMd,
          AppConstants.spacingSm,
        ),
        child: Row(
          children: [
            Icon(
              playable
                  ? icon
                  : lesson.isLocked
                  ? Icons.lock_outline_rounded
                  : Icons.article_outlined,
              size: 16,
              color: playable ? colors.primary : colors.onSurfaceVariant,
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: Text(
                lesson.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: context.textTheme.bodyMedium?.copyWith(
                  color: lesson.isLocked ? colors.onSurfaceVariant : null,
                  height: 1.3,
                ),
              ),
            ),
            if (lesson.isPlayablePreview) ...[
              const SizedBox(width: AppConstants.spacingSm),
              const _CurriculumTag(label: 'Preview'),
            ],
            if (duration != null) ...[
              const SizedBox(width: AppConstants.spacingSm),
              Text(
                duration,
                style: context.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// The small brand-tinted tag used for "Free" and "Preview".
class _CurriculumTag extends StatelessWidget {
  const _CurriculumTag({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingSm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: colors.primary.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(AppConstants.radius),
      ),
      child: Text(
        label,
        style: context.textTheme.labelSmall?.copyWith(
          color: colors.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Thin wrapper over the shared [SectionHeader] so every in-page subsection
/// ("Description", "Requirements", "Instructor", …) reads with the same bold
/// title style as Home's rail headers, instead of a one-off local style.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionHeader(title: text);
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
  /// status" vs "Payment under review"; guests are prompted to log in before
  /// checkout can start.
  void _onPressed(BuildContext context) {
    final course = state.course!;
    if (state.hasPurchased) {
      _goToCourse(context);
      return;
    }
    // `pendingPayment` is the backend's own word on an open manual order:
    // proof still owed → straight back to the upload for that order; proof in
    // → nothing to do but wait.
    final pending = course.pendingPayment;
    if (pending != null && pending.isInReview) {
      context.showSnackBar(
        'Your payment is in review. '
        "We'll notify you once it's verified.",
      );
      return;
    }
    if (pending != null && pending.isAwaitingProof) {
      context.read<ManualCheckoutCubit>().resumeProof(pending.transactionId);
      return;
    }
    // A manual/QR payment proof is with an admin — there's no gateway to poll,
    // so re-fetching wouldn't tell us anything new; just remind the student.
    if (state.isPendingVerification) {
      context.showSnackBar(
        'Your payment is still under review. '
        "We'll notify you once it's verified.",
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
    // Withdrawn by the admin, full, or already started — whichever it is,
    // there's no checkout to open. Say why, ahead of the login prompt, so a
    // guest isn't pushed to sign in for a course they can't buy either way.
    if (state.unavailableReason case final reason?) {
      context.showSnackBar(reason.explanation);
      return;
    }
    if (!state.isLoggedIn) {
      promptLogin(context, message: 'Log in to enroll in this course');
      return;
    }
    // Free courses have nothing to pick a payment method for — go straight
    // through eSewa's (payment-free) intent call, same as before.
    if (course.isFree) {
      unawaited(_enrollFree(context, course));
      return;
    }
    _openCheckoutSheet(context);
  }

  /// A free course still needs a phone number on file before enrolling.
  Future<void> _enrollFree(BuildContext context, CourseModel course) async {
    final checkout = context.read<CheckoutCubit>();
    if (!await ensurePhoneNumber(context)) return;
    checkout.startCheckout(course.id, productName: course.title);
  }

  /// `400 PROFILE_INCOMPLETE`: ask for the phone number, then pick up where
  /// the student left off.
  Future<void> _onProfileIncomplete(BuildContext context) async {
    if (!await ensurePhoneNumber(context, force: true)) return;
    if (!context.mounted) return;
    context.showSnackBar('Phone number saved.');
    _onPressed(context);
  }

  /// The plan picker: full course, free trial and installments. Also how a
  /// student on the free trial buys their first installment.
  void _openCheckoutSheet(BuildContext context) {
    final course = state.course!;
    PaymentMethodSheet.show(
      context,
      courseId: course.id,
      courseTitle: course.title,
      displayPrice: course.displayPrice ?? 0,
      originalPrice: course.originalPrice,
      hasDiscount: course.hasDiscount,
      discountPercent: course.discountPercent,
      bundles: state.bundles,
    );
  }

  /// Opens the course player — used by "Go to course" and the post-checkout
  /// success celebration.
  void _goToCourse(BuildContext context) {
    context.pushNamed(
      AppRoutes.learn,
      pathParameters: {'courseId': '${state.course!.id}'},
      extra: state.course!.title,
    );
  }

  /// Both checkout paths' "you already own this" outcome (see
  /// [EnrollmentConflict]). Nothing failed, so nothing is shown in red: the
  /// screen simply held a stale answer about this student's enrollment.
  /// Reloading re-runs `GET /enrollments/course/:id`, which settles the CTA
  /// into "Go to course"; the snackbar offers that door immediately rather
  /// than making them find it.
  ///
  /// The words are the server's (the 409's `message`), never the app's own
  /// "You're already enrolled": a 409 also comes back for a student this page
  /// rightly shows as not enrolled — a refunded one, or an installment out of
  /// order — and telling them they're in sent them to a course that was still
  /// locked. "Go to course" is only offered when this page already agrees
  /// they're enrolled; otherwise the reload settles the CTA.
  void _onAlreadyEnrolled(BuildContext context, Failure? failure) {
    context.read<CourseDetailCubit>().retry();
    final message = failure?.displayMessage ?? 'Could not start enrollment.';
    if (!state.hasPurchased) {
      context.showSnackBar(message, isError: true);
      return;
    }
    showCustomSnackbar(
      context: context,
      messageTitle: message,
      trailingLabel: 'Go to course',
      onPressedTrailing: () => _goToCourse(context),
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
      // The server says this course is already ours and the screen didn't
      // know. Re-load (that re-checks `/enrollments/course/:id`, which is the
      // source that disagreed) and point the student at the course instead of
      // leaving them under a red error below an "Enroll" button.
      case CheckoutStatus.alreadyEnrolled:
        _onAlreadyEnrolled(context, checkout.failure);
      case CheckoutStatus.failure when isProfileIncomplete(checkout.failure):
        unawaited(_onProfileIncomplete(context));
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

  /// Reacts to manual/QR checkout transitions: `awaitingProof` opens the
  /// QR/upload sheet (it also covers resuming an order whose proof was
  /// already submitted — the sheet itself picks the right view); `submitted`
  /// refreshes the course so the CTA picks up `payment_pending`, exactly like
  /// eSewa's pending path — no separate poll needed here. The sheet stays
  /// open across `awaitingProof` → `submitted` (same route), so this must NOT
  /// also open it for `submitted` or a second sheet would stack on top.
  void _onManualCheckoutChanged(
    BuildContext context,
    ManualCheckoutState checkout,
  ) {
    switch (checkout.status) {
      case ManualCheckoutStatus.awaitingProof:
        ManualPaymentSheet.show(context, context.read<ManualCheckoutCubit>());
      case ManualCheckoutStatus.submitted:
        context.read<CourseDetailCubit>().retry();
        context.showSnackBar(
          'Payment proof submitted! An admin will review it shortly.',
        );
      case ManualCheckoutStatus.enrolled:
        context.read<CourseDetailCubit>().retry();
        showSuccessCelebration(
          context,
          title: "You're enrolled! 🎉",
          message: 'You now have full access to this course.',
          onCta: () => _goToCourse(context),
        );
      case ManualCheckoutStatus.alreadyEnrolled:
        _onAlreadyEnrolled(context, checkout.failure);
      case ManualCheckoutStatus.failure
          when isProfileIncomplete(checkout.failure):
        unawaited(_onProfileIncomplete(context));
      case ManualCheckoutStatus.failure:
        context.showSnackBar(
          checkout.failure?.displayMessage ?? 'Something went wrong',
          isError: true,
        );
      case ManualCheckoutStatus.idle:
      case ManualCheckoutStatus.processing:
      case ManualCheckoutStatus.submittingProof:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final course = state.course!;
    final display = course.displayPrice;
    // A course can be free outright, or priced but with a free bundle among its
    // purchase options (e.g. a Rs. 250 course whose first installment is Rs. 0).
    // Either way there's a way in at no cost, so the bar advertises "Free"
    // rather than the full price — the paid options are still one tap away in
    // the checkout sheet.
    final hasFreeOption =
        course.isFree || state.bundles.any((bundle) => bundle.priceValue == 0);
    // A free trial is advertised as such, with the real price beside it so
    // "free" never reads as the whole course being free.
    // A trial the student already holds (`freeTrial.used`) isn't offered
    // again; after a refund `used` is back to false and it is.
    final freeTrial =
        !course.isFree &&
        course.hasFreeTrial &&
        !(course.freeTrial?.used ?? false);
    // On the trial with installments left: "Go to course" stays the main
    // action, and the installments sit beside it.
    final onTrial = state.isOnFreeTrial && state.unavailableReason == null;
    // Whether this bar may print "Free" where the price goes.
    //
    // Only ever about the *course's* price. A free trial is a sample of a paid
    // course — three of the seven live courses are priced Rs. 5,000–6,000 with
    // a one-or-two-class trial, and the trial ships as a Rs. 0 bundle, so
    // `hasFreeOption` is true for all of them. Printing "Free" there told the
    // buyer the course costs nothing.
    final showsFree = hasFreeOption && !freeTrial;
    final pending = course.pendingPayment;
    final inReview =
        !state.hasPurchased &&
        (pending?.isInReview ?? state.isPendingVerification);
    final awaitingProof =
        !state.hasPurchased && (pending?.isAwaitingProof ?? false);
    // Excludes owners and payments in flight (see the getter), so this branch
    // can be read first without stealing their CTA.
    final unavailable = state.unavailableReason;
    final closed = unavailable != null;
    return MultiBlocListener(
      listeners: [
        BlocListener<CheckoutCubit, CheckoutState>(
          listener: _onCheckoutChanged,
        ),
        BlocListener<ManualCheckoutCubit, ManualCheckoutState>(
          listener: _onManualCheckoutChanged,
        ),
      ],
      child: Container(
        decoration: BoxDecoration(
          color: colors.surface,
          border: Border(
            top: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.6),
            ),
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
                if (onTrial)
                  OutlinedButton(
                    onPressed: () => _openCheckoutSheet(context),
                    style: OutlinedButton.styleFrom(
                      // The theme's minimum is `Size.fromHeight` — an infinite
                      // width — which a Row can't lay out: the whole bar,
                      // "Go to course" included, failed to draw once a trial
                      // started. Keep the height, size the width to content.
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(
                        vertical: AppConstants.spacingMd,
                        horizontal: AppConstants.spacingMd,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                    ),
                    child: const Text('Pay installment'),
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        unavailable == CourseUnavailableReason.soldOut
                            ? 'Seats'
                            : closed
                            ? 'Enrollment'
                            : state.hasPurchased ||
                                  state.isPaymentPending ||
                                  inReview ||
                                  awaitingProof
                            ? 'Status'
                            : showsFree
                            ? 'Price'
                            : 'Total',
                        style: context.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      if (unavailable != null)
                        // The price is no longer the point once nobody can pay
                        // it — what the student needs from this bar is the
                        // reason the button is inert.
                        Text(
                          unavailable.barValue,
                          style: context.textTheme.titleMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else if (state.hasPurchased)
                        Text(
                          'Enrolled',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: AppColors.successColor(context),
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else if (inReview)
                        Text(
                          'In review',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: AppColors.ratingStar,
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else if (awaitingProof)
                        Text(
                          'Proof needed',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: AppColors.ratingStar,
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
                      else if (showsFree)
                        Text(
                          'Free',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: AppColors.successColor(context),
                            fontWeight: FontWeight.w800,
                          ),
                        )
                      else if (display == null)
                        // A priced course whose payload carried no readable
                        // price. "Free" used to stand in here, which is the one
                        // substitution that can't be allowed to happen on a
                        // paid course — a dash says "we don't know" instead of
                        // naming a price that would be wrong.
                        Text(
                          '—',
                          style: context.textTheme.titleMedium?.copyWith(
                            color: colors.onSurfaceVariant,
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
                // if (kDebugMode)  // needs: import 'package:flutter/foundation.dart';
                //   IconButton(
                //     tooltip: 'Debug: open eSewa sheet directly',
                //     icon: const Icon(Icons.bug_report_outlined),
                //     onPressed: () => context
                //         .read<CheckoutCubit>()
                //         .debugOpenEsewaBypassIntent(),
                //   ),
                Expanded(
                  child: Builder(
                    builder: (context) {
                      // Two independent short-lived cubits can each be "busy"
                      // (creating the order, opening a sheet) before the user
                      // even picks a method — the CTA spinner covers both.
                      final esewaBusy = context
                          .watch<CheckoutCubit>()
                          .state
                          .isBusy;
                      final manualBusy =
                          context.watch<ManualCheckoutCubit>().state.status ==
                          ManualCheckoutStatus.processing;
                      final busy = esewaBusy || manualBusy;
                      return FilledButton(
                        onPressed: busy ? null : () => _onPressed(context),
                        style: FilledButton.styleFrom(
                          // A closed cohort is muted rather than disabled: a
                          // truly disabled button swallows the tap, and the
                          // snackbar is the only thing that explains itself.
                          backgroundColor: closed
                              ? colors.surfaceContainerHighest
                              : null,
                          foregroundColor: closed
                              ? colors.onSurfaceVariant
                              : null,
                          padding: const EdgeInsets.symmetric(
                            vertical: AppConstants.spacingMd,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(
                              AppConstants.radius,
                            ),
                          ),
                        ),
                        child: busy
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : Text(
                                unavailable != null
                                    ? unavailable.ctaLabel
                                    : state.hasPurchased
                                    ? 'Go to course'
                                    : inReview
                                    ? 'Your payment is in review'
                                    : awaitingProof
                                    ? 'Upload payment proof'
                                    : state.isPaymentPending
                                    ? 'Check payment status'
                                    : freeTrial
                                    ? 'Start free trial'
                                    : hasFreeOption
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
      ),
    );
  }
}

// ─── Loading / error shell ──────────────────────────────────────────────────

class _ShellScaffold extends StatelessWidget {
  const _ShellScaffold({super.key, required this.child, this.onRefresh});

  final Widget child;

  /// Optional pull-to-refresh. Supplied for the failure state (where retrying
  /// is the whole point) and omitted for the skeleton, which has nothing to
  /// refresh and is about to be replaced by real content anyway.
  final Future<void> Function()? onRefresh;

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
      body: onRefresh == null
          ? child
          : RefreshIndicator(onRefresh: onRefresh!, child: child),
    );
  }
}

/// Mirrors the real layout — 16:9 hero, title block, rating row, "What
/// you'll learn" panel, curriculum rows — so the swap to real content doesn't
/// jump.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        const AspectRatio(
          aspectRatio: 16 / 9,
          child: ShimmerBox(borderRadius: BorderRadius.zero),
        ),
        Padding(
          padding: const EdgeInsets.all(AppConstants.spacingLg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ShimmerBox(width: 100, height: 12),
              const SizedBox(height: AppConstants.spacingSm),
              const ShimmerBox(height: 24),
              const SizedBox(height: AppConstants.spacingXs),
              const ShimmerBox(width: 220, height: 24),
              const SizedBox(height: AppConstants.spacingMd),
              const ShimmerBox(width: 180, height: 16),
              const SizedBox(height: AppConstants.spacingLg),
              const ShimmerBox(width: 160, height: 20),
              const SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(
                height: 130,
                borderRadius: BorderRadius.circular(AppConstants.radius),
              ),
              const SizedBox(height: AppConstants.spacingLg),
              const ShimmerBox(width: 180, height: 20),
              const SizedBox(height: AppConstants.spacingSm),
              ShimmerBox(
                height: 220,
                borderRadius: BorderRadius.circular(AppConstants.radius + 4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
