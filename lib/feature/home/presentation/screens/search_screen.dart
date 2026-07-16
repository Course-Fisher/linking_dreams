import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:linking_dreams/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SearchCubit>(
      create: (_) => locator<SearchCubit>()..loadInitial(),
      child: const _SearchView(),
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView();

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<SearchCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: cubit.onQueryChanged,
          decoration: const InputDecoration(
            hintText: 'Search courses',
            border: InputBorder.none,
          ),
        ),
      ),
      body: BlocBuilder<SearchCubit, SearchState>(
        builder: (context, state) {
          switch (state.status) {
            case SearchStatus.idle:
              return const _Message('Search for courses by title or topic.');
            case SearchStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case SearchStatus.failure:
              return AppErrorView(failure: state.failure!, onRetry: cubit.retry);
            case SearchStatus.success:
              if (state.results.isEmpty) {
                final query = state.query.trim();
                return _Message(
                  query.isEmpty
                      ? 'No courses available yet.'
                      : 'No courses found for "$query".',
                );
              }
              return ListView.separated(
                itemCount: state.results.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (context, index) {
                  final course = state.results[index];
                  return CourseListTile(
                    course: course,
                    onTap: () => context.pushNamed(
                      AppRoutes.courseDetail,
                      pathParameters: {'id': '${course.id}'},
                    ),
                  );
                },
              );
          }
        },
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppConstants.spacingLg),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
