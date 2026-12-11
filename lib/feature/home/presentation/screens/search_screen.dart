import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:course_fisher/feature/index.dart';

import '../../../../config/index.dart';
import '../../../../core/index.dart';

/// Optional route arguments for [SearchScreen], passed via `extra`. Lets Explore
/// deep-link into search pre-seeded with a top-search keyword and/or a browsed
/// category filter.
class SearchArgs {
  const SearchArgs({this.query, this.categoryId});

  final String? query;
  final int? categoryId;
}

class SearchScreen extends StatelessWidget {
  const SearchScreen({super.key, this.args});

  final SearchArgs? args;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<SearchCubit>(
      create: (_) =>
          locator<SearchCubit>()
            ..loadInitial(query: args?.query, categoryId: args?.categoryId),
      child: AdPopupHost(
        screen: AdScreen.search,
        child: _SearchView(initialQuery: args?.query),
      ),
    );
  }
}

class _SearchView extends StatefulWidget {
  const _SearchView({this.initialQuery});

  final String? initialQuery;

  @override
  State<_SearchView> createState() => _SearchViewState();
}

class _SearchViewState extends State<_SearchView> {
  late final _controller = TextEditingController(text: widget.initialQuery);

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
        title: ValueListenableBuilder<TextEditingValue>(
          valueListenable: _controller,
          builder: (context, value, _) => TextField(
            controller: _controller,
            autofocus: true,
            textInputAction: TextInputAction.search,
            onChanged: cubit.onQueryChanged,
            decoration: InputDecoration(
              hintText: 'Search courses',
              border: InputBorder.none,
              // The glass belongs on the field being typed into, not only on
              // the tab that led here.
              prefixIcon: Icon(
                Icons.search_rounded,
                color: context.colors.onSurfaceVariant,
              ),
              // Clearing by holding backspace through a long query was the
              // only way back to the full list.
              suffixIcon: value.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _controller.clear();
                        cubit.onQueryChanged('');
                      },
                    ),
            ),
          ),
        ),
      ),
      // Re-runs the current query rather than clearing it, so results can be
      // refreshed without retyping.
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<SearchCubit, SearchState>(
        builder: (context, state) {
          switch (state.status) {
            case SearchStatus.idle:
              return const _Message('Search for courses by title or topic.');
            case SearchStatus.loading:
              return const Center(child: CircularProgressIndicator());
            case SearchStatus.failure:
              return AppErrorView(
                failure: state.failure!,
                onRetry: cubit.retry,
              );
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
                physics: const AlwaysScrollableScrollPhysics(),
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
    return ScrollableStateBody(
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
