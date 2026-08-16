// Regression tests for how fast — and how gracefully — the profile header
// appears.
//
// It used to sit on a 232px shimmer until *both* `GET /students/me` and
// `GET /students/me/preferences` had returned, even though `AuthCubit` already
// holds the name, email, avatar, account type and bio in memory (restored from
// its secure cache at launch, before any request goes out). Two round trips of
// blank space for data the app was already holding.
import 'dart:async';

import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/profile/index.dart';
import 'package:flutter_test/flutter_test.dart';

const _cachedUser = AuthUser(
  id: 'u1',
  email: 'asha@example.com',
  name: 'Asha Sharma',
  image: 'https://example.com/a.png',
  accountType: 'student',
  bio: 'Learning Flutter',
);

class _FakeAuthService implements AuthService {
  @override
  Future<Result<AuthUser>> currentUser() async =>
      const Result.success(_cachedUser);

  @override
  Future<String?> readToken() async => 'test-session-token';

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

/// Both endpoints are held open so the test can observe the state *while* the
/// network is still in flight — which is the whole point.
class _FakeProfileService implements ProfileService {
  final profile = Completer<Result<StudentModel>>();
  final preferences = Completer<Result<List<int>>>();

  @override
  Future<Result<StudentModel>> fetchProfile() => profile.future;

  @override
  Future<Result<List<int>>> fetchPreferences() => preferences.future;

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

Future<AuthCubit> _signedInAuth() async {
  final auth = AuthCubit(_FakeAuthService(), InMemoryAuthUserCache());
  await auth.onAuthenticated(_cachedUser);
  return auth;
}

void main() {
  test(
    'header paints from the cached session user before the network',
    () async {
      final auth = await _signedInAuth();
      final service = _FakeProfileService();
      final cubit = ProfileCubit(service, auth);

      // Don't await: we want the state as it stands with both calls in flight.
      unawaited(cubit.load());
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.status, ProfileStatus.success);
      expect(cubit.state.isSeeded, isTrue);
      expect(cubit.state.isRefreshing, isTrue);
      expect(cubit.state.profile?.name, 'Asha Sharma');
      expect(cubit.state.profile?.email, 'asha@example.com');
      expect(cubit.state.profile?.avatarUrl, 'https://example.com/a.png');
      expect(cubit.state.profile?.bio, 'Learning Flutter');
    },
  );

  test('a slow preferences call no longer holds the header back', () async {
    final auth = await _signedInAuth();
    final service = _FakeProfileService();
    final cubit = ProfileCubit(service, auth);

    unawaited(cubit.load());
    // The profile answers; preferences stay outstanding indefinitely.
    service.profile.complete(
      const Result.success(
        StudentModel(id: 'u1', name: 'Asha Sharma', email: 'asha@example.com'),
      ),
    );
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.status, ProfileStatus.success);
    expect(cubit.state.isSeeded, isFalse, reason: 'real profile has landed');
    expect(cubit.state.isRefreshing, isFalse);
    expect(service.preferences.isCompleted, isFalse);
  });

  test('preferences fold in when they arrive', () async {
    final auth = await _signedInAuth();
    final service = _FakeProfileService();
    final cubit = ProfileCubit(service, auth);

    unawaited(cubit.load());
    service.profile.complete(
      const Result.success(
        StudentModel(id: 'u1', name: 'Asha Sharma', email: 'asha@example.com'),
      ),
    );
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.preferences, isEmpty);

    service.preferences.complete(const Result.success([3, 7]));
    await Future<void>.delayed(Duration.zero);
    expect(cubit.state.preferences, [3, 7]);
  });

  test('a failed refresh keeps the seeded header instead of erroring', () async {
    final auth = await _signedInAuth();
    final service = _FakeProfileService();
    final cubit = ProfileCubit(service, auth);

    unawaited(cubit.load());
    service.profile.complete(const Result.failure(NetworkFailure()));
    service.preferences.complete(const Result.failure(NetworkFailure()));
    await Future<void>.delayed(Duration.zero);

    // Replacing visible content with a full-screen error would be a regression:
    // the seeded profile is still perfectly good.
    expect(cubit.state.status, ProfileStatus.success);
    expect(cubit.state.profile?.name, 'Asha Sharma');
    expect(cubit.state.isRefreshing, isFalse);
  });

  test('with no cached user it still shows the loading state', () async {
    // Fresh install: nothing to seed from, so the skeleton is correct.
    final auth = AuthCubit(_FakeAuthService(), InMemoryAuthUserCache());
    final service = _FakeProfileService();
    final cubit = ProfileCubit(service, auth);

    unawaited(cubit.load());
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state.profile, isNull);
    expect(cubit.state.status, ProfileStatus.loading);
  });
}
