import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:course_fisher/feature/course/index.dart';

import '../../../../core/index.dart';

class ReviewsScreen extends StatelessWidget {
  const ReviewsScreen({super.key, required this.courseId, this.initialRating});

  final int courseId;

  /// Star filter to open on, from the `?rating=` query parameter. Null shows
  /// every review; the chips above the list can change it either way.
  final int? initialRating;

  @override
  Widget build(BuildContext context) {
    return BlocProvider<ReviewsCubit>(
      create: (_) =>
          locator<ReviewsCubit>()..load(courseId, rating: initialRating),
      child: const _ReviewsView(),
    );
  }
}

class _ReviewsView extends StatelessWidget {
  const _ReviewsView();

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<ReviewsCubit>();
    return BaseScaffoldWrapper(
      appBar: AppBar(title: const Text('Reviews')),
      isScreenScrollable: true,
      // `retry()` re-fetches under the active star filter, so pulling to
      // refresh a "4★ only" view doesn't quietly reset it to All.
      onPullToRefresh: cubit.retry,
      body: BlocBuilder<ReviewsCubit, ReviewsState>(
        builder: (context, state) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _RatingChip(
                      label: 'All',
                      selected: state.selectedRating == null,
                      onSelected: () => cubit.filterByRating(null),
                    ),
                    for (final rating in const [5, 4, 3, 2, 1]) ...[
                      const SizedBox(width: AppConstants.spacingSm),
                      _RatingChip(
                        label: '$rating★',
                        selected: state.selectedRating == rating,
                        onSelected: () => cubit.filterByRating(rating),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppConstants.spacingMd),
              Expanded(
                child: _ReviewsBody(state: state, cubit: cubit),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ReviewsBody extends StatelessWidget {
  const _ReviewsBody({required this.state, required this.cubit});

  final ReviewsState state;
  final ReviewsCubit cubit;

  @override
  Widget build(BuildContext context) {
    switch (state.status) {
      case ReviewsStatus.loading:
        return const Center(child: CircularProgressIndicator());
      case ReviewsStatus.failure:
        return AppErrorView(failure: state.failure!, onRetry: cubit.retry);
      case ReviewsStatus.success:
        if (state.reviews.isEmpty) {
          return ScrollableStateBody(
            child: Text(
              'No reviews yet.',
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          );
        }
        return ListView.separated(
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: state.reviews.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, index) =>
              ReviewTile(review: state.reviews[index]),
        );
    }
  }
}

class _RatingChip extends StatelessWidget {
  const _RatingChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onSelected(),
    );
  }
}
