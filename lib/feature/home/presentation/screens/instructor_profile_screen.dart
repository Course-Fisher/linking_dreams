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
        _Highlights(instructor: i),
        if (i.bio != null && i.bio!.trim().isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('About me'),
          const SizedBox(height: AppConstants.spacingSm),
          _ExpandableBio(text: i.bio!.trim()),
        ],
        if (i.teachingLevels.isNotEmpty || i.teachingLanguages.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('Teaches'),
          const SizedBox(height: AppConstants.spacingSm),
          _ChipGroup(label: 'Levels', items: i.teachingLevels),
          _ChipGroup(label: 'Languages', items: i.teachingLanguages),
        ],
        if (i.academics.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('Education'),
          const SizedBox(height: AppConstants.spacingSm),
          _Timeline(
            icon: Icons.school_outlined,
            entries: [
              for (final a in i.academics)
                (
                  title: a.title,
                  subtitle: a.subtitle,
                  trailing: a.graduationYear,
                  description: null,
                ),
            ],
          ),
        ],
        if (i.experience.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('Work experience'),
          const SizedBox(height: AppConstants.spacingSm),
          _Timeline(
            icon: Icons.work_outline_rounded,
            entries: [
              for (final e in i.experience)
                (
                  title: e.title ?? e.organization!,
                  subtitle: e.title == null ? null : e.organization,
                  trailing: e.period,
                  description: e.description,
                ),
            ],
          ),
        ],
        if (i.previousCompanies.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          _SectionTitle('Previously worked at'),
          const SizedBox(height: AppConstants.spacingSm),
          _ChipGroup(items: i.previousCompanies, icon: Icons.apartment_rounded),
        ],
        if (courses.isNotEmpty) ...[
          const SizedBox(height: AppConstants.spacingLg),
          // The *listed* count, not `coursesCount`: a sold-out or withdrawn
          // course is filtered out of `courses`, and a heading promising five
          // above a list of three reads as a bug. `coursesCount` still backs
          // the stat tile above, where it means "how many this instructor
          // teaches".
          _SectionTitle('My courses (${courses.length})'),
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

/// Quick facts under the stats: current role, experience, highest degree and
/// location. Each line hides itself when the profile doesn't say.
class _Highlights extends StatelessWidget {
  const _Highlights({required this.instructor});

  final InstructorModel instructor;

  @override
  Widget build(BuildContext context) {
    final i = instructor;
    final years = i.yearsOfExperience;
    final rows = <({IconData icon, String text})>[
      if (i.currentRole != null)
        (icon: Icons.badge_outlined, text: i.currentRole!),
      if (years != null && years > 0)
        (
          icon: Icons.workspace_premium_outlined,
          text: '$years+ year${years == 1 ? '' : 's'} of experience',
        ),
      if (qualificationLabel(i.highestQualification) case final degree?)
        (icon: Icons.school_outlined, text: degree),
      if (i.location != null)
        (icon: Icons.location_on_outlined, text: i.location!),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(top: AppConstants.spacingLg),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        decoration: BoxDecoration(
          color: colors.surfaceContainerLow,
          borderRadius: BorderRadius.circular(AppConstants.radius),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (n, r) in rows.indexed) ...[
              if (n > 0) const SizedBox(height: AppConstants.spacingSm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(r.icon, size: 18, color: colors.primary),
                  const SizedBox(width: AppConstants.spacingSm),
                  Expanded(
                    child: Text(
                      r.text,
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
    );
  }
}

/// A wrap of pills, optionally under a small caption ("Levels").
class _ChipGroup extends StatelessWidget {
  const _ChipGroup({required this.items, this.label, this.icon});

  final List<String> items;
  final String? label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (label != null) ...[
            Text(
              label!,
              style: context.textTheme.labelMedium?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppConstants.spacingXs),
          ],
          Wrap(
            spacing: AppConstants.spacingSm,
            runSpacing: AppConstants.spacingSm,
            children: [
              for (final item in items)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (icon != null) ...[
                        Icon(icon, size: 14, color: colors.primary),
                        const SizedBox(width: 6),
                      ],
                      Flexible(
                        child: Text(
                          item,
                          style: context.textTheme.labelLarge?.copyWith(
                            color: colors.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

typedef _TimelineEntry = ({
  String title,
  String? subtitle,
  String? trailing,
  String? description,
});

/// Education / experience entries joined by a thin rail, newest first.
class _Timeline extends StatelessWidget {
  const _Timeline({required this.icon, required this.entries});

  final IconData icon;
  final List<_TimelineEntry> entries;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      children: [
        for (final (n, e) in entries.indexed)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Column(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: colors.primary.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(
                          AppConstants.radius,
                        ),
                      ),
                      child: Icon(icon, size: 20, color: colors.primary),
                    ),
                    if (n < entries.length - 1)
                      Expanded(
                        child: Container(
                          width: 2,
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          color: colors.outlineVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(width: AppConstants.spacingMd),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      bottom: n < entries.length - 1
                          ? AppConstants.spacingMd
                          : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.title,
                          style: context.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (e.subtitle != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            e.subtitle!,
                            style: context.textTheme.bodyMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (e.trailing != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            e.trailing!,
                            style: context.textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                        if (e.description != null) ...[
                          const SizedBox(height: AppConstants.spacingXs),
                          Text(
                            e.description!,
                            style: context.textTheme.bodySmall?.copyWith(
                              height: 1.4,
                            ),
                          ),
                        ],
                      ],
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
