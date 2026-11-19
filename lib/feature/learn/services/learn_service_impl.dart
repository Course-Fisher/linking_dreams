import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/index.dart';
import '../../home/models/index.dart';
import '../models/index.dart';
import 'learn_service.dart';

class LearnServiceImpl implements LearnService {
  const LearnServiceImpl(this._apiClient);

  final ApiClient _apiClient;

  @override
  Future<Result<List<CourseModuleModel>>> fetchModules(int courseId) {
    return _apiClient.get<List<CourseModuleModel>>(
      ApiEndpoints.courseModules(courseId),
      parser: (json) => parseJsonList(json, CourseModuleModel.fromJson),
    );
  }

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) {
    return _apiClient.get<CourseModuleModel>(
      ApiEndpoints.courseModuleDetail(courseId, moduleId),
      parser: (json) =>
          CourseModuleModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<ModuleOfferResponse>> respondToOffer({
    required int courseId,
    required int moduleId,
    String? choiceId,
  }) {
    return _apiClient.post<ModuleOfferResponse>(
      ApiEndpoints.moduleRespond(courseId, moduleId),
      // A plain acknowledgement posts nothing; a `choices` card names the
      // option the student picked by its own id.
      data: choiceId == null ? null : {'choiceId': choiceId},
      parser: (json) => ModuleOfferResponse.fromJson(
        // The row is returned bare, but tolerate a {data: …} envelope.
        (json is Map<String, dynamic> && json['data'] is Map<String, dynamic>
                ? json['data']
                : json)
            as Map<String, dynamic>,
      ),
    );
  }

  @override
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(int courseId) {
    return _apiClient.get<List<CourseBundleModel>>(
      ApiEndpoints.courseBundles(courseId),
      parser: (json) => parseJsonList(json, CourseBundleModel.fromJson),
    );
  }

  @override
  Future<Result<List<CourseSectionSummary>>> fetchCurriculum(int courseId) {
    return _apiClient.get<List<CourseSectionSummary>>(
      ApiEndpoints.courseCurriculum(courseId),
      parser: (json) => parseJsonList(json, CourseSectionSummary.fromJson),
    );
  }

  @override
  Future<Result<CourseProgressModel>> fetchCourseProgress(int courseId) {
    return _apiClient.get<CourseProgressModel>(
      ApiEndpoints.courseProgress(courseId),
      parser: (json) =>
          CourseProgressModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<ModuleNoteModel>>> fetchModuleNotes(int moduleId) {
    return _apiClient.get<List<ModuleNoteModel>>(
      ApiEndpoints.moduleNotes(moduleId),
      parser: (json) => parseJsonList(json, ModuleNoteModel.fromJson),
    );
  }

  @override
  Future<Result<List<ModuleResourceModel>>> fetchModuleResources(int moduleId) {
    return _apiClient.get<List<ModuleResourceModel>>(
      ApiEndpoints.moduleResources(moduleId),
      parser: (json) => parseJsonList(json, ModuleResourceModel.fromJson),
    );
  }

  @override
  Future<Result<List<ModuleAssignmentModel>>> fetchModuleAssignments(
    int moduleId,
  ) {
    return _apiClient.get<List<ModuleAssignmentModel>>(
      ApiEndpoints.moduleAssignments(moduleId),
      parser: (json) => parseJsonList(json, ModuleAssignmentModel.fromJson),
    );
  }

  @override
  Future<Result<List<ModuleAnnouncementModel>>> fetchModuleAnnouncements(
    int moduleId,
  ) {
    return _apiClient.get<List<ModuleAnnouncementModel>>(
      ApiEndpoints.moduleAnnouncements(moduleId),
      parser: (json) => parseJsonList(json, ModuleAnnouncementModel.fromJson),
    );
  }

  @override
  Future<Result<ModuleProgressModel>> fetchModuleProgress(int moduleId) {
    return _apiClient.get<ModuleProgressModel>(
      ApiEndpoints.moduleProgressMe(moduleId),
      parser: (json) =>
          ModuleProgressModel.fromJson(json as Map<String, dynamic>),
    );
  }

  @override
  Future<Result<List<AssignmentSubmissionModel>>> fetchMyAssignmentSubmissions(
    int courseId,
  ) {
    return _apiClient.get<List<AssignmentSubmissionModel>>(
      ApiEndpoints.courseModuleAssignmentSubmissionsMine(courseId),
      parser: (json) => parseJsonList(json, AssignmentSubmissionModel.fromJson),
    );
  }

  @override
  Future<Result<AssignmentSubmissionModel>> submitAssignment(
    int assignmentId, {
    String notes = '',
    List<String> links = const [],
    List<File> files = const [],
  }) async {
    final form = FormData();
    if (notes.isNotEmpty) form.fields.add(MapEntry('text', notes));
    for (final link in links) {
      form.fields.add(MapEntry('links[]', link));
    }
    for (final file in files) {
      form.files.add(
        MapEntry(
          'files[]',
          await MultipartFile.fromFile(
            file.path,
            filename: file.uri.pathSegments.last,
            contentType: MultipartFile.lookupMediaType(file.path),
          ),
        ),
      );
    }
    return _apiClient.post<AssignmentSubmissionModel>(
      ApiEndpoints.moduleAssignmentSubmissions(assignmentId),
      data: form,
      parser: (json) {
        // Tolerate a `{ submission: {...} }` / `{ data: {...} }` envelope.
        final map = json as Map<String, dynamic>;
        final row = map['submission'] is Map<String, dynamic>
            ? map['submission'] as Map<String, dynamic>
            : map['data'] is Map<String, dynamic>
            ? map['data'] as Map<String, dynamic>
            : map;
        return AssignmentSubmissionModel.fromJson(row);
      },
    );
  }
}
