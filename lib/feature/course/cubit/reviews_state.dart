part of 'reviews_cubit.dart';

enum ReviewsStatus { loading, success, failure }

class ReviewsState {
  const ReviewsState({
    this.status = ReviewsStatus.loading,
    this.selectedRating,
    this.reviews = const [],
    this.failure,
  });

  final ReviewsStatus status;
  final int? selectedRating;
  final List<ReviewModel> reviews;
  final Failure? failure;
}
