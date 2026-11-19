import '../../../core/index.dart';
import '../../auth/cubit/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'write_review_state.dart';

/// Drives the "rate this course" sheet: finds the signed-in student's existing
/// review (if any), then creates, edits or deletes it.
///
/// There is no `GET /courses/:id/reviews/mine` and the course preview carries
/// no `myReview` field, so [load] scans the published review list for one
/// written by the signed-in student. That's a stopgap with a known hole: a
/// review the admin hasn't published is invisible here, so the student is
/// offered a blank form and the `POST` comes back as a duplicate. When the
/// backend adds `myReview` to the preview response, [load] should read it
/// instead and the scan can go.
class WriteReviewCubit extends AppCubit<WriteReviewState> {
  WriteReviewCubit(this._service, this._authCubit)
    : super(const WriteReviewState());

  final CourseService _service;
  final AuthCubit _authCubit;

  int? _courseId;

  /// Pages the review list far enough to cover a realistically sized course —
  /// the student's own review is somewhere in it or nowhere at all.
  static const int _lookupLimit = 100;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const WriteReviewState());

    final result = await _service.fetchReviews(courseId, limit: _lookupLimit);
    safeEmit(
      result.when(
        success: (reviews) {
          final mine = _findMine(reviews);
          return WriteReviewState(
            status: WriteReviewStatus.ready,
            existing: mine,
            rating: mine?.rating ?? 0,
            comment: mine?.comment ?? '',
          );
        },
        // A failed lookup isn't fatal — the student can still write a fresh
        // review, and a duplicate `POST` surfaces as a server error they can
        // read. Blocking the whole sheet on it would be worse.
        failure: (_) => const WriteReviewState(status: WriteReviewStatus.ready),
      ),
    );
  }

  ReviewModel? _findMine(List<ReviewModel> reviews) {
    final myId = _authCubit.state.user?.id;
    if (myId == null) return null;
    for (final review in reviews) {
      if (review.studentId == myId) return review;
    }
    return null;
  }

  void setRating(int rating) =>
      emit(state.copyWith(rating: rating, clearFailure: true));

  void setComment(String comment) => emit(state.copyWith(comment: comment));

  Future<void> submit() async {
    final courseId = _courseId;
    final existing = state.existing;
    if (courseId == null || !state.canSubmit) return;

    emit(
      state.copyWith(status: WriteReviewStatus.submitting, clearFailure: true),
    );
    final result = existing == null
        ? await _service.submitReview(
            courseId,
            rating: state.rating,
            comment: state.comment,
          )
        : await _service.updateReview(
            courseId,
            existing.id,
            rating: state.rating,
            comment: state.comment,
          );

    safeEmit(
      result.when(
        success: (review) => state.copyWith(
          status: WriteReviewStatus.saved,
          existing: review,
          rating: review.rating,
        ),
        // Back to `ready`, not `failure` — the form keeps what was typed so a
        // retry doesn't cost the student their comment.
        failure: (failure) =>
            state.copyWith(status: WriteReviewStatus.ready, failure: failure),
      ),
    );
  }

  Future<void> deleteReview() async {
    final courseId = _courseId;
    final existing = state.existing;
    if (courseId == null || existing == null || state.isBusy) return;

    emit(
      state.copyWith(status: WriteReviewStatus.submitting, clearFailure: true),
    );
    final result = await _service.deleteReview(courseId, existing.id);

    safeEmit(
      result.when(
        success: (_) => state.copyWith(
          status: WriteReviewStatus.deleted,
          clearExisting: true,
        ),
        failure: (failure) =>
            state.copyWith(status: WriteReviewStatus.ready, failure: failure),
      ),
    );
  }
}
