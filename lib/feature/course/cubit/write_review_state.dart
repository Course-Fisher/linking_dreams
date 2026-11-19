part of 'write_review_cubit.dart';

enum WriteReviewStatus {
  /// Looking up whether the student already reviewed this course.
  loading,

  /// The form is editable.
  ready,

  /// A create/edit/delete request is in flight.
  submitting,

  /// The review was created or edited — the sheet closes on this.
  saved,

  /// The review was deleted — the sheet closes on this.
  deleted,
}

class WriteReviewState {
  const WriteReviewState({
    this.status = WriteReviewStatus.loading,
    this.rating = 0,
    this.comment = '',
    this.existing,
    this.failure,
  });

  final WriteReviewStatus status;

  /// 1–5, or 0 when the student hasn't picked a star yet.
  final int rating;

  final String comment;

  /// The student's current review, or null when they're writing their first.
  final ReviewModel? existing;

  /// The last create/edit/delete error. Shown inline; the form stays editable.
  final Failure? failure;

  bool get isEditing => existing != null;

  bool get isBusy => status == WriteReviewStatus.submitting;

  bool get isFinished =>
      status == WriteReviewStatus.saved || status == WriteReviewStatus.deleted;

  /// A star is required; the comment isn't.
  bool get canSubmit => rating > 0 && status == WriteReviewStatus.ready;

  WriteReviewState copyWith({
    WriteReviewStatus? status,
    int? rating,
    String? comment,
    ReviewModel? existing,
    Failure? failure,
    bool clearExisting = false,
    bool clearFailure = false,
  }) {
    return WriteReviewState(
      status: status ?? this.status,
      rating: rating ?? this.rating,
      comment: comment ?? this.comment,
      existing: clearExisting ? null : (existing ?? this.existing),
      failure: clearFailure ? null : (failure ?? this.failure),
    );
  }
}
