import 'package:course_fisher/feature/index.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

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
        // Notes / resources / assignments for whichever day tab is open in the
        // curriculum below. Reloaded by _ContentPreview as the tab changes.
        BlocProvider<ModuleContentCubit>(
          create: (_) => locator<ModuleContentCubit>(),
        ),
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

class _CourseDetailContent extends StatelessWidget {
  const _CourseDetailContent({super.key, required this.state});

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
          if (state.isLoggedIn) ...[
            _GlassButton(
              icon: Icons.receipt_long_outlined,
              onTap: () =>
                  _showBillSheet(context, course.id, state.pendingTransaction),
            ),
            const SizedBox(width: AppConstants.spacingSm),
          ],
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
      // This screen builds its own Scaffold rather than BaseScaffoldWrapper
      // (custom glass app bar + pinned CTA), so the refresh wrapper is wired
      // by hand here. Refresh matters most on this screen: price, enrollment
      // status and reviews all change server-side while it's open.
      body: RefreshIndicator(
        onRefresh: context.read<CourseDetailCubit>().retry,
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverToBoxAdapter(
              child: FadeSlideIn(child: _Hero(course: course)),
            ),
            SliverToBoxAdapter(
              child: FadeSlideIn(
                delay: const Duration(milliseconds: 70),
                child: _Sheet(state: state),
              ),
            ),
          ],
        ),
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
          // Show bill images when the student has a pending / under-review
          // payment — surfaces paymentProofUrl / billImage / invoiceImage
          // without navigating to the transaction screen.
          if (state.pendingTransaction != null)
            _PaymentDetailsCard(
              transaction: state.pendingTransaction!,
              isPendingVerification: state.isPendingVerification,
            ),
          _WhatYouWillLearn(course: course),
          const SizedBox(height: AppConstants.spacingLg),
          _ContentPreview(
            courseId: course.id,
            modules: state.modules,
            isLoggedIn: state.isLoggedIn,
          ),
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

// ─── Payment details & bill bottom sheet ────────────────────────────────────

void _showBillSheet(
  BuildContext context,
  int courseId,
  PaymentTransactionModel? initialTransaction,
) {
  CustomBottomSheet.show<void>(
    context: context,
    title: 'Bills & Payment Proof',
    child: _CourseBillBottomSheet(
      courseId: courseId,
      initialTransaction: initialTransaction,
    ),
  );
}

class _CourseBillBottomSheet extends StatefulWidget {
  const _CourseBillBottomSheet({
    required this.courseId,
    this.initialTransaction,
  });

  final int courseId;
  final PaymentTransactionModel? initialTransaction;

  @override
  State<_CourseBillBottomSheet> createState() => _CourseBillBottomSheetState();
}

class _CourseBillBottomSheetState extends State<_CourseBillBottomSheet> {
  bool _isLoading = false;
  PaymentTransactionModel? _transaction;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _transaction = widget.initialTransaction;
    _fetchBill();
  }

  Future<void> _fetchBill() async {
    if (_transaction == null) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    final paymentService = locator<PaymentService>();
    final result = await paymentService.fetchTransactionForCourse(
      widget.courseId,
    );
    if (!mounted) return;

    result.when(
      success: (transaction) {
        setState(() {
          _isLoading = false;
          _transaction = transaction;
          _errorMessage = null;
        });
      },
      failure: (failure) {
        setState(() {
          _isLoading = false;
          if (_transaction == null) {
            _errorMessage = failure.displayMessage;
          }
        });
      },
    );
  }

  Future<void> _openTransactionWebUrl(int courseId, int? txId) async {
    final target = txId ?? 'course-$courseId';
    final url =
        'https://linking-dreams-backend.onrender.com/transactions/$target';
    final uri = Uri.parse(url);
    final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!launched && mounted) {
      context.showSnackBar('Could not open transaction URL');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading && _transaction == null) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null && _transaction == null) {
      return Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: Colors.grey,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppConstants.spacingLg),
            FilledButton.icon(
              onPressed: _fetchBill,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final tx = _transaction;
    if (tx == null) {
      return Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: Colors.grey,
            ),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'No payment transaction found for this course.',
              textAlign: TextAlign.center,
              style: context.textTheme.bodyMedium,
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppConstants.spacingMd,
        vertical: AppConstants.spacingSm,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PaymentDetailsCard(
            transaction: tx,
            isPendingVerification: tx.isAwaitingReview,
          ),
          const SizedBox(height: AppConstants.spacingLg),
          Row(
            children: [
              Expanded(
                child: CustomButton(
                  text: 'Download Transaction',
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  onPressed: () =>
                      _openTransactionWebUrl(widget.courseId, tx.id),
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              Expanded(
                child: CustomButton.outlined(
                  text: 'Full Details',
                  icon: const Icon(Icons.receipt_outlined, size: 18),
                  onPressed: () {
                    Navigator.of(context).pop();
                    context.pushNamed(
                      AppRoutes.transactionForCourse,
                      pathParameters: {'courseId': '${widget.courseId}'},
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingLg),
        ],
      ),
    );
  }
}

// ─── Payment details card (bill / proof images for pending payments) ─────────

/// Shown on the course detail screen when the student's `myEnrollmentStatus`
/// is `payment_pending` or `pending_verification`. Displays the payment proof
/// image the student uploaded, the phone number they used, and (once attached
/// by staff) the invoice image — so they can review their submission without
/// navigating to the transaction screen.
///
/// Image URLs are signed and time-limited; the card is rebuilt on every
/// pull-to-refresh (which re-fetches the transaction).
class _PaymentDetailsCard extends StatelessWidget {
  const _PaymentDetailsCard({
    required this.transaction,
    required this.isPendingVerification,
  });

  final PaymentTransactionModel transaction;
  final bool isPendingVerification;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasProof =
        (transaction.paymentProofUrl ?? transaction.billImage) != null;
    final hasInvoice = transaction.invoiceImage != null;
    final hasPhone = transaction.contactPhone != null;

    // Nothing useful to show — skip the card entirely.
    if (!hasProof && !hasInvoice && !hasPhone) return const SizedBox.shrink();

    final (tint, statusLabel, icon) = transaction.isCompleted
        ? (
            AppColors.successColor(context),
            'Paid & Verified',
            Icons.verified_rounded,
          )
        : isPendingVerification
        ? (AppColors.ratingText, 'Under review', Icons.hourglass_top_rounded)
        : (colors.primary, 'Payment pending', Icons.sync_rounded);

    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SectionLabel('Bills & Payment Proof'),
          const SizedBox(height: AppConstants.spacingSm),
          CustomCard(
            child: Padding(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Status pill
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tint.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(100),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icon, size: 14, color: tint),
                            const SizedBox(width: 4),
                            Text(
                              statusLabel,
                              style: context.textTheme.labelSmall?.copyWith(
                                color: tint,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (transaction.amount != null)
                        Text(
                          'Rs. ${transaction.amount}',
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                  if (hasPhone) ...[
                    const SizedBox(height: AppConstants.spacingMd),
                    Row(
                      children: [
                        Icon(
                          Icons.phone_outlined,
                          size: 16,
                          color: colors.onSurfaceVariant,
                        ),
                        const SizedBox(width: AppConstants.spacingSm),
                        Text(
                          'Contact: ${transaction.contactPhone!}',
                          style: context.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (hasProof) ...[
                    const SizedBox(height: AppConstants.spacingMd),
                    Text(
                      'Your Payment Bill / Proof',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    _BillImage(
                      title: 'Payment Proof',
                      url:
                          transaction.paymentProofUrl ?? transaction.billImage!,
                    ),
                  ],
                  if (hasInvoice) ...[
                    const SizedBox(height: AppConstants.spacingMd),
                    Text(
                      'Official Invoice',
                      style: context.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    _BillImage(
                      title: 'Invoice',
                      url: transaction.invoiceImage!,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tappable rounded image that shows a network image at full-width with
/// a shimmer placeholder while loading. Tapping opens the image in a
/// full-screen dialog (InteractiveViewer so the student can zoom in to read
/// the amount / reference number on their proof).
class _BillImage extends StatelessWidget {
  const _BillImage({required this.url, required this.title});

  final String url;
  final String title;

  void _openFullScreen(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => Dialog.fullscreen(
        child: Stack(
          children: [
            InteractiveViewer(
              child: Center(
                child: Image.network(
                  url,
                  fit: BoxFit.contain,
                  loadingBuilder: (_, child, progress) => progress == null
                      ? child
                      : const Center(child: CircularProgressIndicator()),
                  errorBuilder: (_, __, ___) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
            Positioned(
              top: 0,
              right: 0,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _downloadOrOpen(BuildContext context) async {
    final uri = Uri.tryParse(url);
    if (uri != null) {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && context.mounted) {
        context.showSnackBar('Could not launch URL to download bill image');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        GestureDetector(
          onTap: () => _openFullScreen(context),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(AppConstants.radius),
            child: Image.network(
              url,
              width: double.infinity,
              height: 180,
              fit: BoxFit.cover,
              loadingBuilder: (_, child, progress) => progress == null
                  ? child
                  : SizedBox(
                      height: 180,
                      child: ShimmerBox(
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                    ),
              errorBuilder: (_, __, ___) => Container(
                height: 180,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(AppConstants.radius),
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.broken_image_outlined,
                        color: colors.onSurfaceVariant,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Could not load image',
                        style: context.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _openFullScreen(context),
                icon: const Icon(Icons.visibility_outlined, size: 16),
                label: const Text('View'),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(width: AppConstants.spacingSm),
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _downloadOrOpen(context),
                icon: const Icon(Icons.download_rounded, size: 16),
                label: const Text('Download'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
          ],
        ),
      ],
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
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: AppColors.courseBorder),
      ),
      child: Column(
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
            CustomButton.outlined(
              text: 'View profile',
              onPressed: () => context.pushNamed(
                AppRoutes.instructor,
                pathParameters: {'id': i.id.isEmpty ? '0' : i.id},
                extra: i,
              ),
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

/// The curriculum, driven by `GET /courses/:id/modules`: a flat, API-ordered
/// list mixing day content (`type: "regular"`) with the occasional promo card
/// (`type: "offer"`). All modules render vertically in a single list.
class _ContentPreview extends StatefulWidget {
  const _ContentPreview({
    required this.courseId,
    required this.modules,
    required this.isLoggedIn,
  });

  final int courseId;
  final List<CourseModuleModel> modules;

  /// Only used to pick the right "why is this locked" message (log in vs enroll).
  final bool isLoggedIn;

  @override
  State<_ContentPreview> createState() => _ContentPreviewState();
}

class _ContentPreviewState extends State<_ContentPreview> {
  /// Tracks which module indices are expanded to show their content.
  final Set<int> _expandedIndices = {};

  /// Caches loaded module content by moduleId so multiple modules can be
  /// expanded simultaneously without overwriting each other's content.
  final Map<int, ModuleContentState> _moduleContentCache = {};

  /// Caches the detailed module models (containing joinClassUrl and recordedClassUrl).
  final Map<int, CourseModuleModel> _detailedModulesCache = {};

  /// Modules whose content is in flight. Keeps a collapse/expand cycle (or a
  /// rebuild from the parent cubit) from firing a second identical fetch, and
  /// tells the day panel to show its skeleton.
  final Set<int> _loadingModuleIds = {};

  /// Whether to show all modules or just the first 6.
  bool _showAllModules = false;

  static const int _initialModuleCount = 6;

  List<CourseModuleModel> get _displayedModules {
    if (_showAllModules || widget.modules.length <= _initialModuleCount) {
      return widget.modules;
    }
    return widget.modules.take(_initialModuleCount).toList();
  }

  /// Fetches [moduleId]'s content into [_moduleContentCache], unless it is
  /// already there (or already on its way). Pass [force] to retry a module
  /// whose load failed.
  ///
  /// Goes through `fetch` rather than `load` on purpose: several days can be
  /// expanded at once, and the cubit's state only describes one module, so two
  /// overlapping loads would cancel each other out.
  Future<void> _ensureModuleContentLoaded(
    int moduleId, {
    bool force = false,
  }) async {
    if (_loadingModuleIds.contains(moduleId)) return;
    final cached = _moduleContentCache[moduleId];
    if (cached != null &&
        (!force || cached.status == ModuleContentStatus.success)) {
      return;
    }
    final cubit = context.read<ModuleContentCubit>();
    setState(() {
      _loadingModuleIds.add(moduleId);
      _moduleContentCache.remove(moduleId);
    });

    final detailFuture = locator<HomeService>().fetchModuleDetail(
      courseId: widget.courseId,
      moduleId: moduleId,
    );
    final contentFuture = cubit.fetch(moduleId, courseId: widget.courseId);

    final results = await Future.wait([detailFuture, contentFuture]);
    final detailResult = results[0] as Result<CourseModuleModel>;
    final contentResult = results[1] as ModuleContentState;

    if (!mounted) return;
    setState(() {
      _loadingModuleIds.remove(moduleId);
      _moduleContentCache[moduleId] = contentResult;
      if (detailResult.isSuccess) {
        _detailedModulesCache[moduleId] = detailResult.dataOrNull!;
      }
    });
  }

  /// Folds a just-saved submission into the cached content so the assignment
  /// tile flips to "submitted" without a refetch.
  void _cacheSubmission(int moduleId, AssignmentSubmissionModel submission) {
    final cached = _moduleContentCache[moduleId];
    if (cached == null) return;
    setState(() {
      _moduleContentCache[moduleId] = cached.copyWith(
        submissionsByAssignmentId: {
          ...cached.submissionsByAssignmentId,
          submission.assignmentId: submission,
        },
      );
    });
  }

  /// Expands/collapses the module at [index], kicking off its content load the
  /// first time it opens. The fetch runs outside the `setState` so it can drive
  /// its own rebuilds as it starts and finishes.
  void _toggleModule(int index, CourseModuleModel module) {
    final wasExpanded = _expandedIndices.contains(index);
    setState(() {
      if (wasExpanded) {
        _expandedIndices.remove(index);
      } else {
        _expandedIndices.add(index);
      }
    });
    if (!wasExpanded && !module.isOffer && !module.isLocked) {
      _ensureModuleContentLoaded(module.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final displayedModules = _displayedModules;
    final hasMore =
        widget.modules.length > _initialModuleCount && !_showAllModules;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionLabel('Course content'),
        const SizedBox(height: AppConstants.spacingSm),
        if (widget.modules.isEmpty)
          Text(
            'Course content will appear here soon.',
            style: context.textTheme.bodyMedium?.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(AppConstants.radius),
              border: Border.all(
                color: context.colors.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (int i = 0; i < displayedModules.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 1,
                      indent: AppConstants.spacingMd,
                      endIndent: AppConstants.spacingMd,
                      color: context.colors.outlineVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  _ModuleTile(
                    module:
                        _detailedModulesCache[displayedModules[i].id] ??
                        displayedModules[i],
                    courseId: widget.courseId,
                    isLoggedIn: widget.isLoggedIn,
                    isExpanded: _expandedIndices.contains(i),
                    onToggle: () => _toggleModule(
                      i,
                      _detailedModulesCache[displayedModules[i].id] ??
                          displayedModules[i],
                    ),
                    cachedContent: _moduleContentCache[displayedModules[i].id],
                    isLoadingContent: _loadingModuleIds.contains(
                      displayedModules[i].id,
                    ),
                    onRetryContent: () => _ensureModuleContentLoaded(
                      displayedModules[i].id,
                      force: true,
                    ),
                    onSubmissionSaved: (submission) =>
                        _cacheSubmission(displayedModules[i].id, submission),
                  ),
                ],
                if (hasMore)
                  Padding(
                    padding: const EdgeInsets.all(AppConstants.spacingMd),
                    child: CustomButton.outlined(
                      text:
                          'Show more (${widget.modules.length - _initialModuleCount} more)',
                      icon: const Icon(Icons.expand_more_rounded, size: 18),
                      onPressed: () => setState(() => _showAllModules = true),
                      isFullWidth: true,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

/// A single module tile that expands to show its content.
class _ModuleTile extends StatelessWidget {
  const _ModuleTile({
    required this.module,
    required this.courseId,
    required this.isLoggedIn,
    required this.isExpanded,
    required this.onToggle,
    required this.isLoadingContent,
    required this.onRetryContent,
    required this.onSubmissionSaved,
    this.cachedContent,
  });

  final CourseModuleModel module;
  final int courseId;
  final bool isLoggedIn;
  final bool isExpanded;
  final VoidCallback onToggle;
  final ModuleContentState? cachedContent;
  final bool isLoadingContent;
  final VoidCallback onRetryContent;
  final ValueChanged<AssignmentSubmissionModel> onSubmissionSaved;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Module header - always visible
        Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppConstants.spacingMd,
                vertical: AppConstants.spacingSm,
              ),
              child: Row(
                children: [
                  if (module.isOffer) ...[
                    Icon(
                      Icons.local_offer_rounded,
                      size: 16,
                      color: context.colors.primary,
                    ),
                    const SizedBox(width: AppConstants.spacingSm),
                  ] else ...[
                    Icon(
                      module.hasRecording
                          ? Icons.play_circle_outline_rounded
                          : Icons.videocam_rounded,
                      size: 16,
                      color: context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: AppConstants.spacingSm),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          module.title,
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                            fontSize: 14,
                          ),
                        ),
                        if (module.isLocked)
                          Padding(
                            padding: const EdgeInsets.only(top: 1),
                            child: Text(
                              'Locked',
                              style: context.textTheme.labelSmall?.copyWith(
                                color: context.colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (module.isLocked)
                    Icon(
                      Icons.lock_outline_rounded,
                      size: 16,
                      color: context.colors.onSurfaceVariant,
                    )
                  else
                    AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0,
                      duration: const Duration(milliseconds: 200),
                      child: Icon(
                        Icons.expand_more_rounded,
                        size: 20,
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Expandable content
        AnimatedContentSwitcher(
          duration: const Duration(milliseconds: 200),
          child: isExpanded
              ? Padding(
                  key: ValueKey('expanded-${module.id}'),
                  padding: const EdgeInsets.fromLTRB(
                    AppConstants.spacingMd,
                    0,
                    AppConstants.spacingMd,
                    AppConstants.spacingSm,
                  ),
                  child: module.isOffer
                      ? OfferCard(
                          module: module,
                          onRespond: () => context
                              .read<CourseDetailCubit>()
                              .respondToOffer(module.id),
                          compact: true,
                        )
                      : _DayPanel(
                          module: module,
                          courseId: courseId,
                          isLoggedIn: isLoggedIn,
                          cachedContent: cachedContent,
                          isLoadingContent: isLoadingContent,
                          onRetryContent: onRetryContent,
                          onSubmissionSaved: onSubmissionSaved,
                        ),
                )
              : const SizedBox.shrink(key: ValueKey('collapsed')),
        ),
      ],
    );
  }
}

/// One day's content: title + description, then the day's actions — join the
/// live class, resources, the recording, notes, assignments and a way to ask
/// the instructor something.
class _DayPanel extends StatelessWidget {
  const _DayPanel({
    required this.module,
    required this.courseId,
    required this.isLoggedIn,
    required this.isLoadingContent,
    required this.onRetryContent,
    required this.onSubmissionSaved,
    this.cachedContent,
  });

  final CourseModuleModel module;
  final int courseId;
  final bool isLoggedIn;
  final ModuleContentState? cachedContent;
  final bool isLoadingContent;
  final VoidCallback onRetryContent;
  final ValueChanged<AssignmentSubmissionModel> onSubmissionSaved;

  @override
  Widget build(BuildContext context) {
    final description = module.description?.trim();
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            module.title,
            style: context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.25,
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          _DayStatusLine(module: module),
          if (description != null && description.isNotEmpty) ...[
            const SizedBox(height: AppConstants.spacingSm),
            Text(
              stripHtml(description),
              style: context.textTheme.bodySmall?.copyWith(
                color: context.colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ],
          if (module.isLocked)
            _DayLockedNotice(isLoggedIn: isLoggedIn)
          else
            _DayActions(
              module: module,
              courseId: courseId,
              cachedContent: cachedContent,
              isLoadingContent: isLoadingContent,
              onRetryContent: onRetryContent,
              onSubmissionSaved: onSubmissionSaved,
            ),
        ],
      ),
    );
  }
}

/// "Live now" / "Scheduled" / "Completed" pill, plus the class date.
class _DayStatusLine extends StatelessWidget {
  const _DayStatusLine({required this.module});

  final CourseModuleModel module;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (String label, Color color) = module.isLive
        ? ('Live now', colors.error)
        : module.isCompleted
        ? ('Completed', AppColors.successColor(context))
        : ('Scheduled', colors.onSurfaceVariant);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: AppConstants.spacingSm,
      runSpacing: 4,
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
        if (module.startTime != null)
          Text(
            DateFormat.yMMMEd().format(module.startTime!.toLocal()),
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }
}

/// Shown instead of the day's actions until the student can access it.
class _DayLockedNotice extends StatelessWidget {
  const _DayLockedNotice({required this.isLoggedIn});

  final bool isLoggedIn;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingMd),
      child: Row(
        children: [
          Icon(
            Icons.lock_outline_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              isLoggedIn
                  ? 'Enroll in this course to unlock this class.'
                  : 'Log in and enroll to unlock this class.',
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

/// The bulleted action list for an unlocked day. Each block hides itself when
/// the day has nothing of that kind.
class _DayActions extends StatelessWidget {
  const _DayActions({
    required this.module,
    required this.courseId,
    required this.isLoadingContent,
    required this.onRetryContent,
    required this.onSubmissionSaved,
    this.cachedContent,
  });

  final CourseModuleModel module;
  final int courseId;

  /// This day's notes/resources/assignments, once [_ContentPreviewState] has
  /// them. Null while the fetch is still out (or was never made).
  final ModuleContentState? cachedContent;
  final bool isLoadingContent;
  final VoidCallback onRetryContent;
  final ValueChanged<AssignmentSubmissionModel> onSubmissionSaved;

  /// "8:00 – 9:00 PM" from the module's start/end, or just the start.
  String? get _classTime {
    final start = module.startTime?.toLocal();
    if (start == null) return null;
    final end = module.endTime?.toLocal();
    final fmt = DateFormat.jm();
    return end == null
        ? fmt.format(start)
        : '${fmt.format(start)} – ${fmt.format(end)}';
  }

  Future<void> _join(BuildContext context) async {
    final opened = await openExternalUrl(module.liveClassUrl);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open the live class", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final content = cachedContent;
    final loading =
        isLoadingContent || content?.status == ModuleContentStatus.loading;
    // No content and nothing in flight means the fetch failed (or never ran) —
    // offer the retry rather than sitting on a skeleton forever.
    final failed =
        !loading &&
        (content == null || content.status == ModuleContentStatus.failure);
    final notes = content?.notes ?? const <ModuleNoteModel>[];
    final resources = content?.resources ?? const <ModuleResourceModel>[];
    final assignments = content?.assignments ?? const <ModuleAssignmentModel>[];
    final submissions = content?.submissionsByAssignmentId ?? const {};
    final time = _classTime;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // One class, one way in — the live link first, the recording only when
        // there's no link, and an explicit note when neither has been posted.
        // Mirrors `_HeroActions` on the learn screen; the two must not disagree.
        if (module.hasLiveClass)
          _DaySection(
            icon: Icons.videocam_rounded,
            label: time == null ? 'Join class' : 'Join class ($time)',
            child: CustomButton(
              text: module.isLive ? 'Join live class' : 'Join class',
              icon: const Icon(Icons.videocam_rounded, size: 18),
              onPressed: () => _join(context),
            ),
          )
        else if (module.hasRecording)
          _DaySection(
            icon: Icons.play_circle_outline_rounded,
            label: 'Recorded class',
            child: CustomButton(
              text: 'Watch recording',
              icon: const Icon(Icons.play_arrow_rounded, size: 20),
              onPressed: () => openVideoPlayer(
                context,
                url: module.recordedClassUrl,
                title: module.title,
              ),
            ),
          )
        else
          _DaySection(
            icon: Icons.link_off_rounded,
            label: 'Class link',
            child: _DayLinkPending(isCompleted: module.isCompleted),
          ),
        if (loading)
          const _DayContentSkeleton()
        else if (failed)
          _DayContentError(onRetry: onRetryContent)
        else ...[
          if (resources.isNotEmpty)
            _DaySection(
              icon: Icons.folder_open_rounded,
              label: 'Resources',
              child: Wrap(
                spacing: AppConstants.spacingSm,
                runSpacing: AppConstants.spacingSm,
                children: [
                  for (final r in resources) _ResourceChip(resource: r),
                ],
              ),
            ),
          if (notes.isNotEmpty)
            _DaySection(
              icon: Icons.sticky_note_2_outlined,
              label: 'Notes',
              child: Wrap(
                spacing: AppConstants.spacingSm,
                runSpacing: AppConstants.spacingSm,
                children: [for (final n in notes) _NoteChip(note: n)],
              ),
            ),
          if (assignments.isNotEmpty)
            _DaySection(
              icon: Icons.assignment_outlined,
              label: 'Assignments',
              child: Column(
                children: [
                  for (final a in assignments)
                    ModuleAssignmentTile(
                      assignment: a,
                      submission: submissions[a.id],
                      onSubmit: () => _openSubmitSheet(context, a),
                    ),
                ],
              ),
            ),
        ],
        _DaySection(
          icon: Icons.help_outline_rounded,
          label: 'Your notes or query',
          child: CustomButton.outlined(
            text: 'Ask the instructor',
            icon: const Icon(Icons.forum_outlined, size: 18),
            onPressed: () => context.pushNamed(
              AppRoutes.courseForum,
              pathParameters: {'courseId': '$courseId'},
            ),
          ),
        ),
      ],
    );
  }

  void _openSubmitSheet(
    BuildContext context,
    ModuleAssignmentModel assignment,
  ) {
    final cubit = context.read<ModuleContentCubit>();
    final content = cachedContent;
    AssignmentSubmitSheet.show(
      context,
      assignment: assignment,
      initialNotes: content?.submissionFor(assignment.id)?.notes ?? '',
      onSubmit: (notes) async {
        final submission = await cubit.submitAssignment(assignment.id, notes);
        // The cubit's own state isn't what this panel renders — fold the
        // submission into the cached content so the tile flips to "submitted".
        if (submission != null) onSubmissionSaved(submission);
        return submission != null;
      },
    );
  }
}

/// Placeholder where a day's join button would sit — the class carries neither
/// a live link nor a recording yet.
class _DayLinkPending extends StatelessWidget {
  const _DayLinkPending({required this.isCompleted});

  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(AppConstants.radius + 4),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Join class link not available yet',
            style: context.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            isCompleted
                ? 'No link or recording has been posted for this class.'
                : 'It shows up here the moment your instructor publishes it.',
            style: context.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }
}

/// One bulleted block in the day panel: a small icon + label, then its content.
class _DaySection extends StatelessWidget {
  const _DaySection({
    required this.icon,
    required this.label,
    required this.child,
  });

  final IconData icon;
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: colors.primary),
              const SizedBox(width: AppConstants.spacingSm),
              Expanded(
                child: Text(
                  label,
                  style: context.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppConstants.spacingSm),
          child,
        ],
      ),
    );
  }
}

/// A compact resource pill — ".pdf" / ".img" style, opens externally.
class _ResourceChip extends StatelessWidget {
  const _ResourceChip({required this.resource});

  final ModuleResourceModel resource;

  Future<void> _open(BuildContext context) async {
    final url = resource.primaryUrl;
    if (url == null) {
      context.showSnackBar('This resource is unavailable');
      return;
    }
    final opened = await openExternalUrl(url);
    if (!opened && context.mounted) {
      context.showSnackBar("Couldn't open this resource", isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return _Chip(
      icon: resource.icon,
      label: resource.title.trim().isEmpty
          ? resource.type.toUpperCase()
          : resource.title.trim(),
      trailing: Icon(
        Icons.open_in_new_rounded,
        size: 13,
        color: colors.primary,
      ),
      onTap: () => _open(context),
    );
  }
}

/// A note pill; tapping opens the full note (content + attachments).
class _NoteChip extends StatelessWidget {
  const _NoteChip({required this.note});

  final ModuleNoteModel note;

  @override
  Widget build(BuildContext context) {
    return _Chip(
      icon: Icons.sticky_note_2_outlined,
      label: note.title.trim().isEmpty ? 'Note' : note.title.trim(),
      onTap: () => CustomBottomSheet.show<void>(
        context: context,
        title: note.title.trim().isEmpty ? 'Note' : note.title.trim(),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (note.content.trim().isNotEmpty)
                Text(
                  stripHtml(note.content),
                  style: context.textTheme.bodyMedium?.copyWith(height: 1.5),
                ),
              for (final file in note.files) LearnFileRow(file: file),
            ],
          ),
        ),
      ),
    );
  }
}

/// The shared pill shape behind resource/note chips.
class _Chip extends StatelessWidget {
  const _Chip({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(AppConstants.radius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppConstants.radius),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppConstants.spacingSm + 2,
            vertical: AppConstants.spacingSm,
          ),
          constraints: const BoxConstraints(maxWidth: 220),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppConstants.radius),
            border: Border.all(color: AppColors.courseBorder),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: colors.primary),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) ...[const SizedBox(width: 6), trailing!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows while the day's notes/resources/assignments load.
class _DayContentSkeleton extends StatelessWidget {
  const _DayContentSkeleton();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(top: AppConstants.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ShimmerBox(width: 120, height: 14),
          SizedBox(height: AppConstants.spacingSm),
          ShimmerBox(width: double.infinity, height: 38),
          SizedBox(height: AppConstants.spacingMd),
          ShimmerBox(width: 100, height: 14),
          SizedBox(height: AppConstants.spacingSm),
          ShimmerBox(width: double.infinity, height: 38),
        ],
      ),
    );
  }
}

/// Shown in a day panel when its notes/resources/assignments couldn't be
/// fetched. Deliberately quiet — the class link above it still works.
class _DayContentError extends StatelessWidget {
  const _DayContentError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Row(
        children: [
          Icon(
            Icons.cloud_off_rounded,
            size: 18,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Expanded(
            child: Text(
              "Couldn't load this class's materials.",
              style: context.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}

// ─── Shared building blocks ─────────────────────────────────────────────────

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
    if (!state.isLoggedIn) {
      promptLogin(context, message: 'Log in to enroll in this course');
      return;
    }
    // Free courses have nothing to pick a payment method for — go straight
    // through eSewa's (payment-free) intent call, same as before.
    if (course.isFree) {
      context.read<CheckoutCubit>().startCheckout(
        course.id,
        productName: course.title,
      );
      return;
    }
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      state.hasPurchased ||
                              state.isPaymentPending ||
                              state.isPendingVerification
                          ? 'Status'
                          : hasFreeOption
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
                    else if (state.isPendingVerification)
                      Text(
                        'Under review',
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
                    else if (hasFreeOption || display == null)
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
                                state.hasPurchased
                                    ? 'Go to course'
                                    : state.isPendingVerification
                                    ? 'Payment under review'
                                    : state.isPaymentPending
                                    ? 'Check payment status'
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
