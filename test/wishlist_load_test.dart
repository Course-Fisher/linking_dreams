// The wishlist has to be on screen without anyone asking for it: the hearts on
// every course card read from this one cubit, so if it never fetches, the whole
// app quietly reports "nothing saved".
//
// These cover the two halves of that — when the fetch fires, and how the rows
// map — without a widget tree, so the ordering is explicit rather than a
// side effect of whether some shell happened to rebuild.
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/auth/index.dart';
import 'package:course_fisher/feature/wishlist/index.dart';

const _me = AuthUser(id: 'u1', email: 'asha@example.com', name: 'Asha Sharma');

Map<String, dynamic> _courseJson(int id, String title) => {
  'id': id,
  'slug': 'course-$id',
  'title': title,
  'isFree': false,
  'price': '1500.00',
};

class _FakeWishlistService implements WishlistService {
  int fetchCount = 0;
  Result<List<WishlistItemModel>> next = const Result.success([]);

  @override
  Future<Result<List<WishlistItemModel>>> fetchWishlist({
    int page = 1,
    int limit = 20,
  }) async {
    fetchCount++;
    return next;
  }

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

class _FakeAuthService implements AuthService {
  @override
  Future<Result<AuthUser>> currentUser() async => const Result.success(_me);

  @override
  Future<String?> readToken() async => 'test-session-token';

  @override
  Future<Result<void>> signOut() async => const Result.success(null);

  @override
  Future<void> clearSession() async {}

  @override
  noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not faked');
}

AuthCubit _authCubit() =>
    AuthCubit(_FakeAuthService(), InMemoryAuthUserCache());

void main() {
  group('WishlistCubit fetches off the auth session', () {
    test('a cubit resolved into a live session loads itself', () async {
      final auth = _authCubit();
      await auth.onAuthenticated(_me);
      final service = _FakeWishlistService()
        ..next = Result.success([
          WishlistItemModel.fromJson({
            'id': 10,
            'course': _courseJson(3, 'UI/UX'),
          }),
        ]);

      // Nobody calls ensureLoaded: this is the lazy singleton being resolved
      // after sign-in, which is the usual case and the one that used to depend
      // on the navigation shell rebuilding.
      final cubit = WishlistCubit(service, auth);
      await Future<void>.delayed(Duration.zero);

      expect(service.fetchCount, 1);
      expect(cubit.state.status, WishlistStatus.success);
      expect(cubit.isWishlisted(3), isTrue);
      await cubit.close();
    });

    test('a guest fetches nothing, then loads on sign-in', () async {
      final auth = _authCubit();
      final service = _FakeWishlistService()
        ..next = Result.success([
          WishlistItemModel.fromJson({
            'id': 10,
            'course': _courseJson(3, 'UI/UX'),
          }),
        ]);

      final cubit = WishlistCubit(service, auth);
      await Future<void>.delayed(Duration.zero);
      expect(service.fetchCount, 0, reason: '/wishlists would just 401');
      expect(cubit.isWishlisted(3), isFalse);

      await auth.onAuthenticated(_me);
      await Future<void>.delayed(Duration.zero);

      expect(service.fetchCount, 1);
      expect(cubit.isWishlisted(3), isTrue);
      await cubit.close();
    });

    test(
      'signing out clears the previous account and rearms the load',
      () async {
        final auth = _authCubit();
        await auth.onAuthenticated(_me);
        final service = _FakeWishlistService()
          ..next = Result.success([
            WishlistItemModel.fromJson({
              'id': 10,
              'course': _courseJson(3, 'UI/UX'),
            }),
          ]);
        final cubit = WishlistCubit(service, auth);
        await Future<void>.delayed(Duration.zero);
        expect(cubit.isWishlisted(3), isTrue);

        await auth.onSessionExpired();
        await Future<void>.delayed(Duration.zero);
        expect(cubit.state.items, isEmpty);
        expect(cubit.state.status, WishlistStatus.initial);

        // The next account gets its own fetch rather than inheriting a
        // non-initial status that `ensureLoaded` would skip.
        await auth.onAuthenticated(_me);
        await Future<void>.delayed(Duration.zero);
        expect(service.fetchCount, 2);
        await cubit.close();
      },
    );

    test('a failed load is retried rather than left wrong forever', () async {
      final auth = _authCubit();
      await auth.onAuthenticated(_me);
      final service = _FakeWishlistService()
        ..next = const Result.failure(Failure.network());
      final cubit = WishlistCubit(service, auth);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.status, WishlistStatus.failure);

      service.next = Result.success([
        WishlistItemModel.fromJson({
          'id': 10,
          'course': _courseJson(3, 'UI/UX'),
        }),
      ]);
      await cubit.ensureLoaded();

      expect(service.fetchCount, 2);
      expect(cubit.isWishlisted(3), isTrue);
      await cubit.close();
    });

    test('a finished load is not refetched on every build', () async {
      final auth = _authCubit();
      await auth.onAuthenticated(_me);
      final service = _FakeWishlistService();
      final cubit = WishlistCubit(service, auth);
      await Future<void>.delayed(Duration.zero);

      await cubit.ensureLoaded();
      await cubit.ensureLoaded();

      expect(service.fetchCount, 1);
      await cubit.close();
    });
  });

  group('WishlistItemModel.fromJson', () {
    test('reads a row wrapping an embedded course', () {
      final item = WishlistItemModel.fromJson({
        'id': 7,
        'courseId': 42,
        'course': _courseJson(42, 'Flutter'),
      });
      expect(item.id, 7);
      expect(item.course.id, 42);
      expect(item.course.title, 'Flutter');
    });

    test('reads a re-spread map, where the course is not typed', () {
      // What a cached or copied body looks like: nested maps come back as
      // `Map<dynamic, dynamic>`. The old `is Map<String, dynamic>` check
      // missed it and fell through to treating the row as the course.
      final Map<String, dynamic> row = {
        'id': 7,
        'courseId': 42,
        'course': <dynamic, dynamic>{..._courseJson(42, 'Flutter')},
      };
      final item = WishlistItemModel.fromJson(row);
      expect(item.id, 7);
      expect(item.course.id, 42);
      expect(item.course.title, 'Flutter');
    });

    test('a course-less row still resolves the course id, not the entry id', () {
      // `id` here is the wishlist entry. Taking it as the course id made every
      // heart compare against the wrong number.
      final item = WishlistItemModel.fromJson({
        'id': 7,
        'courseId': 42,
        'title': 'Flutter',
        'slug': 'flutter',
      });
      expect(item.id, 7);
      expect(item.course.id, 42);
      expect(item.course.title, 'Flutter');
    });

    test('a course payload carrying wishlistId keeps its own id', () {
      final item = WishlistItemModel.fromJson({
        ..._courseJson(42, 'Flutter'),
        'wishlistId': 7,
      });
      expect(item.id, 7);
      expect(item.course.id, 42);
    });
  });
}
