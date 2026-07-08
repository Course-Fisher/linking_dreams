import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'section_detail_state.dart';

/// Drives the section screen: the section header comes from
/// `GET /courses/:courseId/sections/:id`, the lesson list from
/// `GET /sections/:sectionId/lessons` — fetched together, like [HomeCubit].
class SectionDetailCubit extends AppCubit<SectionDetailState> {
  SectionDetailCubit(this._service) : super(const SectionDetailState());

  final CourseService _service;
  int? _courseId;
  int? _sectionId;

  Future<void> load(int courseId, int sectionId) async {
    _courseId = courseId;
    _sectionId = sectionId;
    emit(const SectionDetailState(status: SectionDetailStatus.loading));

    final sectionFuture = _service.fetchSectionDetail(courseId, sectionId);
    final lessonsFuture = _service.fetchLessons(sectionId);
    final sectionResult = await sectionFuture;
    final lessonsResult = await lessonsFuture;

    safeEmit(
      sectionResult.when(
        success: (section) => lessonsResult.when(
          success: (lessons) => SectionDetailState(
            status: SectionDetailStatus.success,
            section: section,
            lessons: lessons,
          ),
          failure: (failure) => SectionDetailState(
            status: SectionDetailStatus.failure,
            failure: failure,
          ),
        ),
        failure: (failure) => SectionDetailState(
          status: SectionDetailStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> retry() async {
    final courseId = _courseId;
    final sectionId = _sectionId;
    if (courseId != null && sectionId != null) await load(courseId, sectionId);
  }
}
