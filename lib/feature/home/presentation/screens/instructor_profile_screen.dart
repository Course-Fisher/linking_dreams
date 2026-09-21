import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';
import '../../cubit/index.dart';
import '../../models/index.dart';
import '../widgets/index.dart';

/// Udemy-style instructor profile: serif name + headline, a stats row, an
/// "About me" bio and the instructor's own courses. Reached via "View profile"
/// on the course-detail Instructors section.
///
/// Loads `GET /instructors/:id` via [InstructorCubit]. A partial
/// [InstructorModel] may be passed as [seed] — the course page has the photo
/// and name, which that endpoint does not return, so the seed paints the page
/// immediately and the response is merged onto it. Without a seed the screen
/// shows a loader. Every block hides itself when its data is missing, so the
/// screen stays clean no matter how much the API sends.
class InstructorProfileScreen extends StatelessWidget {
  const InstructorProfileScreen({
    super.key,
    required this.instructorId,
    this.seed,
  });

  final String instructorId;
  final InstructorModel? seed;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<InstructorCubit>(
      create: (_) => locator<InstructorCubit>()..load(instructorId, seed: seed),
      child: const _InstructorProfileView(),
    );
  }
}

class _InstructorProfileView extends StatelessWidget {
  const _InstructorProfileView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<InstructorCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(
        title: const Text('Instructor'),
        centerTitle: true,
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            onPressed: () => context.showSnackBar('Sharing coming soon'),
          ),
        ],
      ),
      isScreenScrollable: true,
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<InstructorCubit, InstructorState>(
        builder: (context, state) {
          switch (state.status) {
            case InstructorStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case InstructorStatus.failure:
              return state.failure != null
                  ? AppErrorView(failure: state.failure!, onRetry: cubit.retry)
                  : const _Message('Instructor not found.');
            case InstructorStatus.success:
              return _ProfileContent(instructor: state.instructor!);
          }
        },
      ),
    );
  }
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent({required this.instructor});

  final InstructorModel instructor;

  @override
  Widget build(BuildContext context) {
    final i = instructor;
    final colors = context.colors;
    final courses = i.courses ?? const <CourseModel>[];

    final stats = <({String value, String label})>[
      // "Total students" is commented out, not deleted — it comes back once
      // the numbers are worth showing. Early on the real figure is single
      // digits, and a stat that reads "4" sells the instructor worse than no
      // stat at all. The model still parses `studentsCount`; only this row is
      // withheld.
      // if (i.studentsCount != null)
      //   (value: _compact(i.studentsCount!), label: 'Total students'),
      if (i.reviewsCount != null)
        (value: _compact(i.reviewsCount!), label: 'Reviews'),
      if (i.rating != null)
        (value: i.rating!.toStringAsFixed(1), label: 'Rating'),
      if (i.coursesCount != null)
        (value: '${i.coursesCount}', label: 'Courses'),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingLg),
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            _Avatar(instructor: i),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i.name,
                    style: context.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (i.headline != null && i.headline!.trim().isNotEmpty) ...[
                    const SizedBox(height: AppConstants.spacingXs),
                    Text(
                      i.headline!.trim(),
                      style: context.textTheme.bodyMedium?.copyWith(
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
          const SizedBox(height: AppConstants.spacingLg),
          Wrap(
            spacing: AppConstants.spacingXl,
            runSpacing: AppConstants.spacingMd,
            children: [
              for (final s in stats) _Stat(value: s.value, label: s.label),
            ],
          ),
        ],
        if (i.bio != null && i.bio!.trim().isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('About me'),
          const SizedBox(height: AppConstants.spacingSm),
          _ExpandableBio(text: i.bio!.trim()),
        ],
        if (courses.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('My courses (${i.coursesCount ?? courses.length})'),
          const SizedBox(height: AppConstants.spacingSm),
          for (final c in courses)
            CourseListTile(
              course: c,
              onTap: () => context.pushNamed(
                AppRoutes.courseDetail,
                pathParameters: {'id': '${c.id}'},
              ),
            ),
        ],
        const SizedBox(height: AppConstants.spacingLg),
      ],
    );
  }
}

/// Centred fallback message (e.g. instructor not found).
class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: context.textTheme.bodyMedium?.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.instructor});

  final InstructorModel instructor;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final url = instructor.avatarUrl;
    if (url != null && url.isNotEmpty) {
      return AdaptiveImage(
        imageUrl: url,
        width: 72,
        height: 72,
        shape: BoxShape.circle,
      );
    }
    return Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: colors.onSurface,
      ),
      child: Text(
        instructor.initials,
        style: context.textTheme.titleLarge?.copyWith(
          color: colors.surface,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: context.textTheme.bodySmall?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: context.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: context.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
    );
  }
}

/// Bio text that clamps to a few lines with a "Show more / Show less" toggle.
class _ExpandableBio extends StatefulWidget {
  const _ExpandableBio({required this.text});

  final String text;

  @override
  State<_ExpandableBio> createState() => _ExpandableBioState();
}

class _ExpandableBioState extends State<_ExpandableBio> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final canCollapse = widget.text.length > 220;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: Text(
            widget.text,
            maxLines: _expanded ? null : 5,
            overflow: _expanded ? null : TextOverflow.ellipsis,
            style: context.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: context.colors.onSurface,
            ),
          ),
        ),
        if (canCollapse)
          GestureDetector(
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.only(top: AppConstants.spacingXs),
              child: Text(
                _expanded ? 'Show less' : 'Show more',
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

/// Compacts large counts: 77166 → "77,166"-style short form "77.2k".
String _compact(int n) {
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
