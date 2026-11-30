// The inventory cubit: paging, partial failure, and the client-side bucketing
// that exists because the server's own filters can't answer our question.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/index.dart';
import 'package:course_fisher/feature/advertisement/index.dart';

AdvertisementModel _ad(
  int id, {
  String screen = 'home',
  String placement = 'top',
  int? courseId,
  String? title,
  String? imageUrl = 'https://cdn.example.com/a.png',
}) => AdvertisementModel.fromJson({
  'id': id,
  'title': title ?? 'Ad $id',
  'type': 'banner',
  'placement': placement,
  'screen': screen,
  'courseId': courseId,
  'imageUrl': imageUrl,
  'linkUrl': 'https://example.com',
});

class _FakeService implements AdvertisementService {
  _FakeService(
    this.pages, {
    this.detail,
    this.holdDetail = false,
    this.screenPages = const {},
  });

  /// What `?screen=<key>` resolves to, page by page. Absent means the
  /// server's literal match found nothing under that token.
  final Map<String, List<Result<AdvertisementPage>>> screenPages;

  /// Every `screen` token the cubit actually put on the wire, in order.
  final List<String> screenRequests = [];

  /// What `fetchAdvertisement` resolves to, and whether it resolves at all —
  /// [holdDetail] leaves the request in flight so the seed's behaviour before
  /// it lands can be observed.
  final Result<AdvertisementModel>? detail;
  final bool holdDetail;
  final _detailGate = Completer<void>();

  /// One entry per page number requested, in order. A [Result] so a page can
  /// be made to fail.
  final List<Result<AdvertisementPage>> pages;
  final List<int> requested = [];

  @override
  Future<Result<AdvertisementPage>> fetchAdvertisements({
    int page = 1,
    int limit = 100,
    String? screen,
  }) async {
    if (screen != null) {
      screenRequests.add(screen);
      final forScreen = screenPages[screen] ?? const [];
      if (page - 1 >= forScreen.length) {
        return const Result.success(AdvertisementPage.empty);
      }
      return forScreen[page - 1];
    }
    requested.add(page);
    if (page - 1 >= pages.length) {
      return const Result.success(AdvertisementPage.empty);
    }
    return pages[page - 1];
  }

  @override
  Future<Result<AdvertisementModel>> fetchAdvertisement(int id) async {
    if (holdDetail) await _detailGate.future;
    return detail ?? Result.success(_ad(id));
  }

  void releaseDetail() => _detailGate.complete();
}

Result<AdvertisementPage> _page(
  List<AdvertisementModel> items, {
  bool hasMore = false,
}) => Result.success(AdvertisementPage(items: items, hasMore: hasMore));

void main() {
  group('AdvertisementCubit loading', () {
    test('loads a single page and stops', () async {
      final service = _FakeService([
        _page([_ad(1)]),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(service.requested, [1]);
      expect(cubit.state.status, AdvertisementStatus.success);
      expect(cubit.state.ads.map((a) => a.id), [1]);
      await cubit.close();
    });

    test('follows hasMore across pages', () async {
      final service = _FakeService([
        _page([_ad(1)], hasMore: true),
        _page([_ad(2)], hasMore: true),
        _page([_ad(3)]),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(service.requested, [1, 2, 3]);
      expect(cubit.state.ads.map((a) => a.id), [1, 2, 3]);
      await cubit.close();
    });

    test('a backend stuck on hasMore:true cannot loop forever', () async {
      final service = _FakeService([
        for (var i = 0; i < 50; i++) _page([_ad(i + 1)], hasMore: true),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(service.requested.length, lessThanOrEqualTo(3));
      expect(cubit.state.status, AdvertisementStatus.success);
      await cubit.close();
    });

    test('keeps the pages it did get when a later one fails', () async {
      final service = _FakeService([
        _page([_ad(1)], hasMore: true),
        const Result.failure(Failure.network()),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      // Half an inventory beats none, and the section still renders.
      expect(cubit.state.status, AdvertisementStatus.success);
      expect(cubit.state.ads.map((a) => a.id), [1]);
      await cubit.close();
    });

    test('a first-page failure is a real failure', () async {
      final service = _FakeService([const Result.failure(Failure.network())]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(cubit.state.status, AdvertisementStatus.failure);
      expect(cubit.state.failure, isNotNull);
      expect(cubit.state.ads, isEmpty);
      await cubit.close();
    });

    test('drops entries with nothing to draw', () async {
      final service = _FakeService([
        _page([_ad(1), _ad(2, title: '  ', imageUrl: null), _ad(3)]),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(cubit.state.ads.map((a) => a.id), [1, 3]);
      await cubit.close();
    });

    test('ensureLoaded fetches once, but retries a failure', () async {
      final service = _FakeService([const Result.failure(Failure.network())]);
      final cubit = AdvertisementCubit(service);

      await cubit.ensureLoaded();
      expect(cubit.state.status, AdvertisementStatus.failure);

      // A launch-time blip must not disable ads for the whole session.
      service.pages[0] = _page([_ad(1)]);
      await cubit.ensureLoaded();
      expect(cubit.state.ads.map((a) => a.id), [1]);

      // Now that it has succeeded, further build-time calls are free.
      await cubit.ensureLoaded();
      await cubit.ensureLoaded();
      expect(service.requested.length, 2);
      await cubit.close();
    });
  });

  // Course detail asks the server for its own screen. The token is a guess —
  // the server matches it literally while the admin panel writes it free-form
  // — so these pin down that the guess is additive: it can find rows the
  // inventory hasn't got, and it can never cost one.
  group('AdvertisementCubit per-screen fetch', () {
    test('a course page sends screen=course-detail', () async {
      final service = _FakeService(
        [
          _page([_ad(1, screen: 'course_detail')]),
        ],
        screenPages: {
          'course-detail': [
            _page([_ad(70, screen: 'course-detail')]),
          ],
        },
      );
      final cubit = AdvertisementCubit(service);

      await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

      expect(service.screenRequests, ['course-detail']);
      expect(cubit.state.screenAds[AdScreen.courseDetail]?.map((a) => a.id), [
        70,
      ]);
      await cubit.close();
    });

    test('the targeted slice is merged with the inventory, not swapped in', () {
      // The server's literal match answered with ad 70 only; ad 1 is spelled
      // `course_detail` and comes from the unfiltered inventory through the
      // tolerant normaliser. A client that rendered the filtered response
      // alone would silently drop every row an admin spelled differently.
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [
          _ad(1, screen: 'course_detail'),
          _ad(9, screen: 'course_detail', courseId: 9),
        ],
        screenAds: {
          AdScreen.courseDetail: [_ad(70, screen: 'course-detail')],
        },
      );

      final shown = state.adsFor(AdScreen.courseDetail, courseId: 7);

      // Course 9's pinned ad is still nowhere near course 7 — that match is
      // client-side and unaffected by which query fetched the rows.
      expect(shown.map((a) => a.id), [70, 1]);
    });

    test('an ad in both responses is drawn once', () async {
      // Every targeted row is in the unfiltered inventory too, so the two
      // sources overlap by design.
      final both = _ad(70, screen: 'course-detail');
      final service = _FakeService(
        [
          _page([_ad(1, screen: 'course_detail'), both]),
        ],
        screenPages: {
          'course-detail': [
            _page([both]),
          ],
        },
      );
      final cubit = AdvertisementCubit(service);

      await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

      expect(
        cubit.state.adsFor(AdScreen.courseDetail, courseId: 7).map((a) => a.id),
        [70, 1],
      );
      await cubit.close();
    });

    test('three slots on one page make one request each', () async {
      final service = _FakeService(
        [
          _page([_ad(1)]),
        ],
        screenPages: {
          'course-detail': [
            _page([_ad(70, screen: 'course-detail')]),
          ],
        },
      );
      final cubit = AdvertisementCubit(service);

      // `top`, `inline` and `bottom` all call this in the same frame.
      await Future.wait([
        cubit.ensureLoadedForScreen(AdScreen.courseDetail),
        cubit.ensureLoadedForScreen(AdScreen.courseDetail),
        cubit.ensureLoadedForScreen(AdScreen.courseDetail),
      ]);

      expect(service.screenRequests, ['course-detail'], reason: 'one targeted');
      expect(service.requested, [1], reason: 'one inventory request');
      await cubit.close();
    });

    test(
      'more course pages inside the window cost nothing, after it re-asks',
      () async {
        var now = DateTime(2026, 9, 21, 12);
        final service = _FakeService(
          [
            _page([_ad(1)]),
          ],
          screenPages: {
            'course-detail': [
              _page([_ad(70, screen: 'course-detail')]),
            ],
          },
        );
        final cubit = AdvertisementCubit(service, clock: () => now);

        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);
        now = now.add(const Duration(minutes: 9));
        // Every course page asks the same question and gets the same answer.
        for (var i = 0; i < 5; i++) {
          await cubit.ensureLoadedForScreen(AdScreen.courseDetail);
        }
        expect(service.screenRequests, ['course-detail']);

        now = now.add(AdvertisementCubit.freshFor);
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);
        expect(service.screenRequests, ['course-detail', 'course-detail']);
        await cubit.close();
      },
    );

    test('a screen with no token is never queried', () async {
      final service = _FakeService([
        _page([_ad(1)]),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.ensureLoadedForScreen(AdScreen.unknown);

      expect(service.screenRequests, isEmpty);
      // The inventory still loads — the screen just has no server-side name.
      expect(cubit.state.ads.map((a) => a.id), [1]);
      await cubit.close();
    });

    test(
      'a token the server knows nothing about is remembered, not retried',
      () async {
        final service = _FakeService([
          _page([_ad(1, screen: 'course_detail')]),
        ]);
        final cubit = AdvertisementCubit(service);

        // No `screenPages` entry: the admin spelled it some other way, so the
        // literal match finds nothing. The page is not left blank — it still has
        // the inventory — and it does not ask again on the next rebuild.
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

        expect(service.screenRequests, ['course-detail']);
        expect(cubit.state.screenAds[AdScreen.courseDetail], isEmpty);
        expect(
          cubit.state
              .adsFor(AdScreen.courseDetail, courseId: 7)
              .map((a) => a.id),
          [1],
          reason: 'the inventory carries the page on its own',
        );
        await cubit.close();
      },
    );

    test(
      'a failed targeted fetch keeps the inventory and the last slice',
      () async {
        var now = DateTime(2026, 9, 21, 12);
        final service = _FakeService(
          [
            _page([_ad(1, screen: 'course_detail')]),
          ],
          screenPages: {
            'course-detail': [
              _page([_ad(70, screen: 'course-detail')]),
            ],
          },
        );
        final cubit = AdvertisementCubit(service, clock: () => now);
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

        service.screenPages['course-detail']![0] = const Result.failure(
          Failure.network(),
        );
        now = now.add(AdvertisementCubit.freshFor);
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

        // Neither half is thrown away over a dropped request.
        expect(cubit.state.screenAds[AdScreen.courseDetail]?.map((a) => a.id), [
          70,
        ]);
        expect(
          cubit.state
              .adsFor(AdScreen.courseDetail, courseId: 7)
              .map((a) => a.id),
          [70, 1],
        );
        expect(cubit.state.status, AdvertisementStatus.success);
        await cubit.close();
      },
    );

    test(
      'an inventory refresh does not discard the per-screen slices',
      () async {
        var now = DateTime(2026, 9, 21, 12);
        final service = _FakeService(
          [
            _page([_ad(1)]),
          ],
          screenPages: {
            'course-detail': [
              _page([_ad(70, screen: 'course-detail')]),
            ],
          },
        );
        final cubit = AdvertisementCubit(service, clock: () => now);
        await cubit.ensureLoadedForScreen(AdScreen.courseDetail);

        now = now.add(AdvertisementCubit.freshFor);
        await cubit.load();

        expect(cubit.state.screenAds[AdScreen.courseDetail]?.map((a) => a.id), [
          70,
        ]);
        await cubit.close();
      },
    );
  });

  group('AdvertisementCubit hardening', () {
    test('the same ad on two pages is shown once', () async {
      // Paging is not transactional: an ad inserted while the client is
      // between pages can land on both.
      final service = _FakeService([
        _page([_ad(1), _ad(2)], hasMore: true),
        _page([_ad(2), _ad(3)]),
      ]);
      final cubit = AdvertisementCubit(service);

      await cubit.load();

      expect(cubit.state.ads.map((a) => a.id), [1, 2, 3]);
      await cubit.close();
    });

    test('a persistent failure stops refetching on every build', () async {
      // ensureLoaded is called from build, and every course page the user
      // opens is another build. A backend that is down must not mean one
      // failed request per screen for the rest of the session.
      final service = _FakeService([const Result.failure(Failure.network())]);
      final cubit = AdvertisementCubit(service);

      for (var build = 0; build < 10; build++) {
        await cubit.ensureLoaded();
      }
      expect(service.requested.length, lessThanOrEqualTo(2));

      // Pull-to-refresh is still an escape hatch.
      service.pages[0] = _page([_ad(1)]);
      await cubit.load();
      expect(cubit.state.ads.map((a) => a.id), [1]);
      await cubit.close();
    });

    test('a success re-arms the automatic retries', () async {
      final service = _FakeService([const Result.failure(Failure.network())]);
      final cubit = AdvertisementCubit(service);

      await cubit.ensureLoaded();
      await cubit.ensureLoaded();
      service.pages[0] = _page([_ad(1)]);
      await cubit.load();

      // After a good load the budget resets, so a later outage gets its own
      // couple of attempts rather than inheriting an exhausted counter.
      service.pages[0] = const Result.failure(Failure.network());
      cubit.emit(const AdvertisementState());
      await cubit.ensureLoaded();
      expect(service.requested.length, greaterThan(3));
      await cubit.close();
    });
  });

  group('AdvertisementCubit staleness', () {
    test('a screen opened inside the window reuses the cache', () async {
      var now = DateTime(2026, 9, 21, 12);
      final service = _FakeService([
        _page([_ad(1)]),
      ]);
      final cubit = AdvertisementCubit(service, clock: () => now);

      await cubit.ensureLoaded();
      now = now.add(const Duration(minutes: 9));
      // Three strips per course page, several pages opened.
      for (var i = 0; i < 9; i++) {
        await cubit.ensureLoaded();
      }

      expect(service.requested.length, 1);
      await cubit.close();
    });

    test('a screen opened after the window re-checks the server', () async {
      var now = DateTime(2026, 9, 21, 12);
      final service = _FakeService([
        _page([_ad(1)]),
      ]);
      final cubit = AdvertisementCubit(service, clock: () => now);

      await cubit.ensureLoaded();
      expect(service.requested.length, 1);

      // A campaign could have ended while the app sat open.
      now = now.add(AdvertisementCubit.freshFor);
      await cubit.ensureLoaded();

      expect(service.requested.length, 2);
      expect(cubit.state.ads.map((a) => a.id), [1]);
      await cubit.close();
    });

    test('a refresh that fails leaves the ads on screen', () async {
      var now = DateTime(2026, 9, 21, 12);
      final service = _FakeService([
        _page([_ad(1)]),
      ]);
      final cubit = AdvertisementCubit(service, clock: () => now);
      await cubit.ensureLoaded();

      service.pages[0] = const Result.failure(Failure.network());
      now = now.add(AdvertisementCubit.freshFor);
      await cubit.ensureLoaded();

      // Pulling a promo off a screen mid-session over one dropped request
      // would be a worse outcome than showing it a few minutes longer.
      expect(cubit.state.ads.map((a) => a.id), [1]);
      expect(cubit.state.status, AdvertisementStatus.success);

      // ...and it does not hammer: the failed attempt reset the window too.
      for (var i = 0; i < 5; i++) {
        await cubit.ensureLoaded();
      }
      expect(service.requested.length, 2);
      await cubit.close();
    });
  });

  group('AdvertisementState.adsFor', () {
    test('splits Home from course detail', () async {
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [
          _ad(1, screen: 'home'),
          _ad(2, screen: 'course_detail'),
          _ad(3, screen: 'leaderboard'),
        ],
      );

      expect(state.adsFor(AdScreen.home).map((a) => a.id), [1]);
      expect(
        state.adsFor(AdScreen.courseDetail, courseId: 9).map((a) => a.id),
        [2],
      );
      // An unrecognised screen is placed nowhere rather than guessed.
      expect(
        state.ads.where((a) => a.screen == AdScreen.unknown).map((a) => a.id),
        [3],
      );
    });

    test('a course page gets its global and its own pinned ads only', () {
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [
          _ad(1, screen: 'course_detail', courseId: null),
          _ad(2, screen: 'course_detail', courseId: 42),
          _ad(3, screen: 'course_detail', courseId: 7),
        ],
      );

      // Pinned first: ad 2 belongs to course 42 alone, ad 1 runs everywhere.
      // Callers cap the slot, so the more relevant one has to be at the front
      // or it is the one that gets cut.
      expect(
        state.adsFor(AdScreen.courseDetail, courseId: 42).map((a) => a.id),
        [2, 1],
      );
      expect(
        state.adsFor(AdScreen.courseDetail, courseId: 7).map((a) => a.id),
        [3, 1],
      );
    });

    test('orders top before inline before bottom', () {
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [
          _ad(1, placement: 'bottom'),
          _ad(2, placement: 'top'),
          _ad(3, placement: 'sidebar'), // unknown → treated as inline
          _ad(4, placement: 'inline'),
          _ad(5, placement: 'top'),
        ],
      );

      expect(state.adsFor(AdScreen.home).map((a) => a.id), [2, 5, 3, 4, 1]);
    });

    test('equal placements keep the order the server sent them in', () {
      // Bucketed, not sorted — Dart's sort is not stable, and a promo strip
      // that reshuffles between rebuilds is a bug users notice.
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [for (var i = 1; i <= 8; i++) _ad(i, placement: 'top')],
      );

      expect(state.adsFor(AdScreen.home).map((a) => a.id), [
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
      ]);
    });

    test('isFirstLoad only covers the empty opening load', () {
      const initial = AdvertisementState();
      expect(initial.isFirstLoad, isTrue);

      const refreshing = AdvertisementState(
        status: AdvertisementStatus.loading,
      );
      expect(refreshing.isFirstLoad, isTrue);

      final reloadingWithContent = AdvertisementState(
        status: AdvertisementStatus.loading,
        ads: [_ad(1)],
      );
      expect(
        reloadingWithContent.isFirstLoad,
        isFalse,
        reason: 'a refresh must not flash the skeleton back',
      );
    });
  });

  group('AdvertisementDetailCubit', () {
    test('a seed paints immediately, before the fetch lands', () async {
      final service = _FakeService(const [], holdDetail: true);
      final cubit = AdvertisementDetailCubit(service);
      final seed = _ad(5, title: 'Seeded promo');

      // Not awaited: the request is still in flight behind the gate.
      final pending = cubit.load(5, seed: seed);
      await Future<void>.delayed(Duration.zero);

      expect(cubit.state.status, AdvertisementDetailStatus.success);
      expect(cubit.state.ad?.title, 'Seeded promo');

      service.releaseDetail();
      await pending;
      // The server's copy wins once it arrives.
      expect(cubit.state.ad?.title, 'Ad 5');
      await cubit.close();
    });

    test('with no seed it starts on the skeleton', () async {
      final service = _FakeService(const [], holdDetail: true);
      final cubit = AdvertisementDetailCubit(service);

      final pending = cubit.load(5);
      await Future<void>.delayed(Duration.zero);
      expect(cubit.state.status, AdvertisementDetailStatus.loading);
      expect(cubit.state.ad, isNull);

      service.releaseDetail();
      await pending;
      expect(cubit.state.status, AdvertisementDetailStatus.success);
      await cubit.close();
    });

    test('a refresh keeps the ad on screen instead of blanking it', () async {
      // The screen's pull-to-refresh and retry both call `load(id)` with no
      // seed. Without the fallback, that wiped `ad` to null and the page
      // flashed out to a skeleton on every pull.
      final service = _FakeService(const []);
      final cubit = AdvertisementDetailCubit(service);
      await cubit.load(5, seed: _ad(5, title: 'Seeded'));
      expect(cubit.state.ad, isNotNull);

      // `load` emits synchronously before its first await, so this observes
      // exactly the frame the user would have seen mid-refresh.
      final pending = cubit.load(5);
      expect(cubit.state.status, AdvertisementDetailStatus.success);
      expect(cubit.state.ad, isNotNull, reason: 'no skeleton flash');

      await pending;
      await cubit.close();
    });

    test('a refresh that fails does not error over working content', () async {
      final service = _FakeService(
        const [],
        detail: const Result.failure(Failure.network()),
      );
      final cubit = AdvertisementDetailCubit(service);
      await cubit.load(5, seed: _ad(5, title: 'On screen'));
      expect(cubit.state.ad?.title, 'On screen');

      // A seedless refresh that also fails — the real pull-to-refresh path.
      await cubit.load(5);

      expect(cubit.state.status, AdvertisementDetailStatus.success);
      expect(cubit.state.ad?.title, 'On screen');
      await cubit.close();
    });

    test(
      'a failed refresh keeps the seed rather than erroring over it',
      () async {
        final service = _FakeService(
          const [],
          detail: const Result.failure(Failure.network()),
        );
        final cubit = AdvertisementDetailCubit(service);

        await cubit.load(5, seed: _ad(5, title: 'Seeded promo'));

        // The user tapped a card we already had; showing an error instead would
        // be a regression on nothing.
        expect(cubit.state.status, AdvertisementDetailStatus.success);
        expect(cubit.state.ad?.title, 'Seeded promo');
        await cubit.close();
      },
    );

    test('a failure with no seed is a real failure', () async {
      final service = _FakeService(
        const [],
        detail: const Result.failure(Failure.notFound()),
      );
      final cubit = AdvertisementDetailCubit(service);

      await cubit.load(999);

      expect(cubit.state.status, AdvertisementDetailStatus.failure);
      expect(cubit.state.failure, isNotNull);
      expect(cubit.state.ad, isNull);
      await cubit.close();
    });
  });
}
