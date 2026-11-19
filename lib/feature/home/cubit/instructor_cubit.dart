import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'instructor_state.dart';

/// Drives the instructor profile screen: `GET /instructors/:id`.
///
/// When navigated to from a course's Instructors section we already hold a
/// partial [InstructorModel] — the [seed], passed as route `extra`. It is the
/// **base** the response is merged onto, not just a fallback for a failed
/// fetch, because the response is itself partial: it carries headline, bio,
/// stats and courses, and no `id`, `name` or `image` at all. Replacing the
/// model with it blanked the instructor's photo and name the moment the
/// request landed.
///
/// With a seed the page paints immediately and fills in; without one it shows
/// the loader.
class InstructorCubit extends AppCubit<InstructorState> {
  InstructorCubit(this._service) : super(const InstructorState());

  final HomeService _service;
  String? _id;

  /// Kept so [retry] merges onto the same base the first load did.
  InstructorModel? _seed;

  Future<void> load(String id, {InstructorModel? seed}) async {
    _id = id;
    // A later call may arrive without the seed (retry, pull-to-refresh);
    // whatever we were given first still describes this instructor.
    final base = seed ?? _seed ?? state.instructor;
    _seed = base;

    emit(
      base != null
          // Something to draw means this is a refresh, not a cold load.
          ? InstructorState(status: InstructorStatus.success, instructor: base)
          : const InstructorState(status: InstructorStatus.loading),
    );

    if (id.isEmpty) {
      // Nothing to fetch — keep the seed if we have one, else fail.
      if (base == null) {
        safeEmit(const InstructorState(status: InstructorStatus.failure));
      }
      return;
    }

    final result = await _service.fetchInstructor(id);
    result.when(
      success: (data) => safeEmit(
        InstructorState(
          status: InstructorStatus.success,
          // Layered, not swapped: the response fills in what it knows and
          // leaves the photo and name the course page already gave us.
          instructor: base == null ? data : base.mergedWith(data),
        ),
      ),
      failure: (failure) => safeEmit(
        // Fall back to the partial seed on failure; only surface an error when
        // there's nothing to show.
        base != null
            ? InstructorState(
                status: InstructorStatus.success,
                instructor: base,
              )
            : InstructorState(
                status: InstructorStatus.failure,
                failure: failure,
              ),
      ),
    );
  }

  Future<void> retry() async {
    final id = _id;
    if (id != null) await load(id);
  }
}
