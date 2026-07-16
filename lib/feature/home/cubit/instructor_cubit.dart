import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'instructor_state.dart';

/// Drives the instructor profile screen: `GET /instructors/:id`.
///
/// Always shows a loader while the authoritative profile loads. When navigated
/// to from a course's Instructors section we may already hold a partial
/// [InstructorModel] — passed as [seed] and used only as a fallback if the
/// fetch fails, so the user still sees the basics instead of an error.
class InstructorCubit extends AppCubit<InstructorState> {
  InstructorCubit(this._service) : super(const InstructorState());

  final HomeService _service;
  String? _id;

  Future<void> load(String id, {InstructorModel? seed}) async {
    _id = id;
    // Always show the loader while the profile loads.
    emit(const InstructorState(status: InstructorStatus.loading));

    if (id.isEmpty) {
      // Nothing to fetch — show the seed if we have one, else fail.
      safeEmit(
        seed != null
            ? InstructorState(
                status: InstructorStatus.success,
                instructor: seed,
              )
            : const InstructorState(status: InstructorStatus.failure),
      );
      return;
    }

    final result = await _service.fetchInstructor(id);
    result.when(
      success: (data) => safeEmit(
        InstructorState(status: InstructorStatus.success, instructor: data),
      ),
      failure: (failure) => safeEmit(
        // Fall back to the partial seed on failure; only surface an error when
        // there's nothing to show.
        seed != null
            ? InstructorState(
                status: InstructorStatus.success,
                instructor: seed,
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
