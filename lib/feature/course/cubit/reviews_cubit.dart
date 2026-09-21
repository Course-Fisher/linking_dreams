import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'reviews_state.dart';

/// Drives the reviews screen: `GET /courses/:id/reviews`, refetched whenever
/// the rating filter changes.
class ReviewsCubit extends AppCubit<ReviewsState> {
  ReviewsCubit(this._service) : super(const ReviewsState());

  final CourseService _service;
  int? _courseId;

  /// [rating] opens the screen already filtered — the course-detail histogram
  /// deep-links "show me the 3-star reviews" straight into this screen.
  Future<void> load(int courseId, {int? rating}) async {
    _courseId = courseId;
    await _fetch(rating: rating);
  }

  Future<void> filterByRating(int? rating) => _fetch(rating: rating);

  Future<void> retry() => _fetch(rating: state.selectedRating);

  Future<void> _fetch({required int? rating}) async {
    final courseId = _courseId;
    if (courseId == null) return;

    emit(
      ReviewsState(
        status: ReviewsStatus.loading,
        selectedRating: rating,
        reviews: state.reviews,
      ),
    );
    final result = await _service.fetchReviews(courseId, rating: rating);
    safeEmit(
      result.when(
        success: (reviews) => ReviewsState(
          status: ReviewsStatus.success,
          selectedRating: rating,
          reviews: reviews,
        ),
        failure: (failure) => ReviewsState(
          status: ReviewsStatus.failure,
          selectedRating: rating,
          reviews: state.reviews,
          failure: failure,
        ),
      ),
    );
  }
}
