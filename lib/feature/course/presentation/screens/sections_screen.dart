import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class SectionsScreen extends StatelessWidget {
  const SectionsScreen({super.key, required this.courseId});

  final int courseId;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SectionsCubit>(
      create: (_) => locator<SectionsCubit>()..load(courseId),
      child: _SectionsView(courseId: courseId),
    );
  }
}

class _SectionsView extends StatefulWidget {
  const _SectionsView({required this.courseId});

  final int courseId;

  @override
  State<_SectionsView> createState() => _SectionsViewState();
}

class _SectionsViewState extends State<_SectionsView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SectionsCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Course content')),
      isScreenScrollable: true,
      // Re-fetches with the active search term (`retry` reuses `state.query`),
      // so a refresh never silently drops the user's filter.
      onPullToRefresh: cubit.retry,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(
              vertical: AppConstants.spacingMd,
            ),
            child: TextField(
              controller: _controller,
              onChanged: cubit.onQueryChanged,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search sections',
              ),
            ),
          ),
          Expanded(
            child: BlocBuilder<SectionsCubit, SectionsState>(
              builder: (context, state) {
                switch (state.status) {
                  case SectionsStatus.loading:
                    return const Center(child: CircularProgressIndicator());
                  case SectionsStatus.failure:
                    return AppErrorView(
                      failure: state.failure!,
                      onRetry: cubit.retry,
                    );
                  case SectionsStatus.success:
                    if (state.sections.isEmpty) {
                      return ScrollableStateBody(
                        child: Text(
                          'No sections found.',
                          style: context.textTheme.bodyMedium?.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      );
                    }
                    return ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      itemCount: state.sections.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final section = state.sections[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 16,
                            backgroundColor:
                                context.colors.surfaceContainerHigh,
                            child: Text('${index + 1}'),
                          ),
                          title: Text(section.title),
                          subtitle: section.lessonsCount != null
                              ? Text('${section.lessonsCount} lessons')
                              : null,
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.pushNamed(
                            AppRoutes.sectionDetail,
                            pathParameters: {
                              'courseId': '${widget.courseId}',
                              'sectionId': '${section.id}',
                            },
                          ),
                        );
                      },
                    );
                }
              },
            ),
          ),
        ],
      ),
    );
  }
}
