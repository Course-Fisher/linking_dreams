// Which day the course player opens on. Regression for 15 Oct 2026: with D1
// and D2 completed and D3 coming up, the screen opened on D1 — the list
// payload carried no dates, and the date-based guess fell through to "first
// class with a recording".
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/home/models/index.dart';
import 'package:course_fisher/feature/learn/cubit/learn_cubit.dart';
import 'package:course_fisher/feature/learn/models/index.dart';
import 'package:course_fisher/feature/learn/services/learn_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLearnService implements LearnService {
  _FakeLearnService(this.modules);

  final List<Map<String, dynamic>> modules;

  @override
  Future<Result<List<CourseModuleModel>>> fetchModules(int courseId) async =>
      Result.success(modules.map(CourseModuleModel.fromJson).toList());

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) async => const Result.failure(UnknownFailure());

  @override
  Future<Result<List<CourseBundleModel>>> fetchCourseBundles(
    int courseId,
  ) async => const Result.success([]);

  @override
  Future<Result<List<CourseSectionSummary>>> fetchCurriculum(
    int courseId,
  ) async => const Result.success([]);

  @override
  Future<Result<CourseProgressModel>> fetchCourseProgress(int courseId) async =>
      const Result.failure(UnknownFailure());

  @override
  Future<Result<List<AssignmentSubmissionModel>>> fetchMyAssignmentSubmissions(
    int courseId,
  ) async => const Result.success([]);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}

Map<String, dynamic> _class(int id, String status, {String? liveState}) => {
  'id': id,
  'title': 'Class $id',
  'type': 'regular',
  'status': status,
  'liveState': ?liveState,
  'isUnlocked': true,
};

Future<int?> _openedOn(List<Map<String, dynamic>> modules) async {
  final cubit = LearnCubit(_FakeLearnService(modules));
  await cubit.load(1);
  final id = cubit.state.selectedModuleId;
  await cubit.close();
  return id;
}

void main() {
  test(
    'opens on the upcoming class, not a finished one (no dates sent)',
    () async {
      final id = await _openedOn([
        _class(1, 'completed', liveState: 'completed'),
        {
          'id': 90,
          'title': 'Notice',
          'type': 'notification',
          'isUnlocked': true,
        },
        _class(2, 'completed', liveState: 'completed'),
        _class(3, 'scheduled', liveState: 'upcoming'),
        _class(4, 'scheduled', liveState: 'upcoming'),
      ]);
      expect(id, 3);
    },
  );

  test("the server's isCurrent wins", () async {
    final id = await _openedOn([
      _class(1, 'completed'),
      _class(2, 'scheduled'),
      {..._class(3, 'scheduled'), 'isCurrent': true},
    ]);
    expect(id, 3);
  });

  test('a live class wins over the next upcoming one', () async {
    final id = await _openedOn([
      _class(1, 'scheduled', liveState: 'upcoming'),
      _class(2, 'live', liveState: 'live'),
    ]);
    expect(id, 2);
  });

  test('cancelled classes are skipped', () async {
    final id = await _openedOn([
      _class(1, 'completed'),
      _class(2, 'scheduled', liveState: 'cancelled'),
      _class(3, 'scheduled', liveState: 'upcoming'),
    ]);
    expect(id, 3);
  });

  test('every class done: opens on the last one', () async {
    final id = await _openedOn([
      _class(1, 'completed'),
      _class(2, 'completed'),
    ]);
    expect(id, 2);
  });
}
