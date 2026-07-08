import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'lesson_detail_state.dart';

/// Drives the lesson detail screen: `GET /sections/:sectionId/lessons/:id`.
class LessonDetailCubit extends AppCubit<LessonDetailState> {
  LessonDetailCubit(this._service) : super(const LessonDetailState());

  final CourseService _service;
  int? _sectionId;
  int? _lessonId;

  Future<void> load(int sectionId, int lessonId) async {
    _sectionId = sectionId;
    _lessonId = lessonId;
    emit(const LessonDetailState(status: LessonDetailStatus.loading));
    final result = await _service.fetchLessonDetail(sectionId, lessonId);
    safeEmit(
      result.when(
        success: (lesson) => LessonDetailState(
          status: LessonDetailStatus.success,
          lesson: lesson,
        ),
        failure: (failure) => LessonDetailState(
          status: LessonDetailStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> retry() async {
    final sectionId = _sectionId;
    final lessonId = _lessonId;
    if (sectionId != null && lessonId != null) await load(sectionId, lessonId);
  }
}
