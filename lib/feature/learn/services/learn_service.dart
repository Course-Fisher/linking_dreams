import 'dart:io';

import '../../../core/index.dart';
import '../../home/models/index.dart';
import '../models/index.dart';

/// The course-player ("learn") API: the curriculum, the cohort modules and
/// their per-module content (notes / resources / assignments / announcements /
/// progress), plus assignment submissions.
abstract interface class LearnService {
  /// `GET /courses/:id/modules` — cohort modules (Live Classes), plus any
  /// promo `offer` cards mixed into the same feed.
  Future<Result<List<CourseModuleModel>>> fetchModules(int courseId);

  /// `GET /courses/:courseId/modules/:moduleId` — get detailed info for a single
  /// module, containing fields like `joinClassUrl` and `recordedClassUrl`.
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  });

  /// `POST /courses/:courseId/modules/:moduleId/respond` — records that the
  /// student acted on a promo `offer` module.
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  });

  /// `GET /courses/:id/modules/bundles` — the course's installment bundles,
  /// each stating what this student already owns. The player needs them to
  /// price the way out of a locked class.
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(int courseId);

  /// `GET /courses/:id/curriculum` — sections → lessons (Course Content).
  Future<Result<List<CourseSectionSummary>>> fetchCurriculum(int courseId);

  /// `GET /courses/:id/progress` — course completion summary.
  Future<Result<CourseProgressModel>> fetchCourseProgress(int courseId);

  /// `GET /modules/:id/notes`.
  Future<Result<List<ModuleNoteModel>>> fetchModuleNotes(int moduleId);

  /// `GET /modules/:id/resources`.
  Future<Result<List<ModuleResourceModel>>> fetchModuleResources(int moduleId);

  /// `GET /modules/:id/assignments`.
  Future<Result<List<ModuleAssignmentModel>>> fetchModuleAssignments(
    int moduleId,
  );

  /// `GET /modules/:id/announcements`.
  Future<Result<List<ModuleAnnouncementModel>>> fetchModuleAnnouncements(
    int moduleId,
  );

  /// `GET /modules/:id/progress/me`.
  Future<Result<ModuleProgressModel>> fetchModuleProgress(int moduleId);

  /// `GET /courses/:id/module-assignments/submissions/mine` — the student's own
  /// submissions across the course (each embeds its `assignment`).
  Future<Result<List<AssignmentSubmissionModel>>> fetchMyAssignmentSubmissions(
    int courseId,
  );

  /// `POST /module-assignments/:assignmentId/submissions` — create or overwrite
  /// the student's submission. Multipart: `text` (the notes), `links[]` and
  /// `files[]` (PDF, Word, images — 10 MB each). Any of the three may be
  /// empty, but the sheet refuses a submission with nothing in it.
  Future<Result<AssignmentSubmissionModel>> submitAssignment(
    int assignmentId, {
    String notes = '',
    List<String> links = const [],
    List<File> files = const [],
  });
}
