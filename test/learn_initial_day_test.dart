// Which day the course player opens on. Regression for 15 Oct 2026: with D1
// and D2 completed and D3 coming up, the screen opened on D1 — the list
// payload carried no dates, and the date-based guess fell through to "first
// class with a recording". Today's class wins whenever anything dates it.
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/home/models/index.dart';
import 'package:course_fisher/feature/learn/cubit/learn_cubit.dart';
import 'package:course_fisher/feature/learn/models/index.dart';
import 'package:course_fisher/feature/learn/services/learn_service.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLearnService implements LearnService {
  _FakeLearnService(this.modules, {this.details = const {}});

  final List<Map<String, dynamic>> modules;

  /// `GET /courses/:id/modules/:moduleId` by module id. Anything missing
  /// fails, like a class the list doesn't date and the detail can't either.
  final Map<int, Map<String, dynamic>> details;

  /// Every detail call, in order.
  final List<int> detailCalls = [];

  @override
  Future<Result<List<CourseModuleModel>>> fetchModules(int courseId) async =>
      Result.success(modules.map(CourseModuleModel.fromJson).toList());

  @override
  Future<Result<CourseModuleModel>> fetchModuleDetail({
    required int courseId,
    required int moduleId,
  }) async {
    detailCalls.add(moduleId);
    final detail = details[moduleId];
    return detail == null
        ? const Result.failure(UnknownFailure())
        : Result.success(CourseModuleModel.fromJson(detail));
  }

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

Future<int?> _openedOn(
  List<Map<String, dynamic>> modules, {
  Map<int, Map<String, dynamic>> details = const {},
  List<int>? detailCalls,
  int? deepLink,
}) async {
  final service = _FakeLearnService(modules, details: details);
  final cubit = LearnCubit(service);
  await cubit.load(1, initialModuleId: deepLink);
  final id = cubit.state.selectedModuleId;
  await cubit.close();
  detailCalls?.addAll(service.detailCalls);
  return id;
}

/// A detail payload dated [dayOffset] days from today, at noon — noon so a
/// suite run just before midnight can't tip "today" into tomorrow.
Map<String, dynamic> _datedDetail(int id, int dayOffset) {
  final now = DateTime.now();
  final start = DateTime(now.year, now.month, now.day + dayOffset, 12);
  return {
    'id': id,
    'title': 'Class $id',
    'startTime': start.toUtc().toIso8601String(),
    'endTime': start.add(const Duration(hours: 1)).toUtc().toIso8601String(),
  };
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

  // The list dates nothing, so on the afternoon of D2 it reads `completed`
  // like D1, and the server's pick has already moved on to D3. Asking the
  // classes around that pick for their dates is what finds today's.
  group("today's class, dated by the detail call", () {
    test('wins over isCurrent once the class has run', () async {
      final calls = <int>[];
      final id = await _openedOn(
        [
          _class(1, 'completed'),
          _class(2, 'completed'),
          {..._class(3, 'scheduled'), 'isCurrent': true},
          _class(4, 'scheduled'),
        ],
        details: {
          2: {..._datedDetail(2, 0), 'status': 'completed'},
          3: _datedDetail(3, 1),
          4: _datedDetail(4, 2),
        },
        detailCalls: calls,
      );
      expect(id, 2);
      // The pick and one neighbour each side — and not D2 again after the
      // screen opens on it.
      expect(calls, [2, 3, 4]);
    });

    test("beats a stale isCurrent left on yesterday's class", () async {
      final id = await _openedOn(
        [
          _class(1, 'completed'),
          {..._class(2, 'scheduled'), 'isCurrent': true},
          _class(3, 'scheduled'),
        ],
        details: {2: _datedDetail(2, -1), 3: _datedDetail(3, 0)},
      );
      expect(id, 3);
    });

    test('with no class today, isCurrent still decides', () async {
      final id = await _openedOn(
        [
          _class(1, 'completed'),
          {..._class(2, 'scheduled'), 'isCurrent': true},
          _class(3, 'scheduled'),
        ],
        details: {
          1: _datedDetail(1, -2),
          2: _datedDetail(2, 1),
          3: _datedDetail(3, 3),
        },
      );
      expect(id, 2);
    });

    test('a class the list already dates today costs no extra call', () async {
      final now = DateTime.now();
      final calls = <int>[];
      final id = await _openedOn([
        _class(1, 'completed'),
        {
          ..._class(2, 'completed'),
          'liveStartedAt': DateTime(
            now.year,
            now.month,
            now.day,
            12,
          ).toUtc().toIso8601String(),
        },
        {..._class(3, 'scheduled'), 'isCurrent': true},
      ], detailCalls: calls);
      expect(id, 2);
      // Only the usual fetch for the class the screen opened on.
      expect(calls, [2]);
    });

    test('never asks for a locked class', () async {
      final calls = <int>[];
      await _openedOn([
        _class(1, 'completed'),
        {..._class(2, 'scheduled'), 'isCurrent': true},
        {..._class(3, 'scheduled'), 'isUnlocked': false},
      ], detailCalls: calls);
      expect(calls, isNot(contains(3)));
    });

    test('a deep link opens without dating anything first', () async {
      final calls = <int>[];
      final id = await _openedOn(
        [
          _class(1, 'completed'),
          {..._class(2, 'scheduled'), 'isCurrent': true},
        ],
        details: {1: _datedDetail(1, 0)},
        detailCalls: calls,
        deepLink: 2,
      );
      expect(id, 2);
      expect(calls, [2]);
    });
  });
}
