import '../../../core/index.dart';
import '../models/index.dart';
import '../services/index.dart';

part 'announcements_state.dart';

/// Drives the announcements screen: `GET /courses/:id/announcements`.
class AnnouncementsCubit extends AppCubit<AnnouncementsState> {
  AnnouncementsCubit(this._service) : super(const AnnouncementsState());

  final CourseService _service;
  int? _courseId;

  Future<void> load(int courseId) async {
    _courseId = courseId;
    emit(const AnnouncementsState(status: AnnouncementsStatus.loading));
    final result = await _service.fetchAnnouncements(courseId);
    safeEmit(
      result.when(
        success: (announcements) => AnnouncementsState(
          status: AnnouncementsStatus.success,
          announcements: announcements,
        ),
        failure: (failure) => AnnouncementsState(
          status: AnnouncementsStatus.failure,
          failure: failure,
        ),
      ),
    );
  }

  Future<void> retry() async {
    final courseId = _courseId;
    if (courseId != null) await load(courseId);
  }
}
