// Parsing tests for the Advertisements feature.
//
// The fixture in `realListResponse` is the **verbatim** body of
// `GET https://api.coursefisher.com/advertisements?limit=3`, captured
// 2026-09-21. The OpenAPI spec declares this response as a bare `object` with
// no schema, so a recorded real body is the only contract there is — if the
// backend changes shape, this is the test that should notice.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/feature/advertisement/index.dart';

const realListResponse = '''
{"data":[{"id":1,"title":"Graphic Design with ai","type":"banner","placement":"top","screen":"home","courseId":null,"imageUrl":"https://cdn.coursefisher.com/coursefisher/public/advertisements/246658fd-e41c-4d86-b8bc-b711583c3174-graphics-design-with-ai-1.png","linkUrl":"https://www.knowlary.com/","metadata":null}],"page":1,"limit":3,"hasMore":false}
''';

AdvertisementModel _ad(Map<String, dynamic> overrides) =>
    AdvertisementModel.fromJson({
      'id': 1,
      'title': 'Ad',
      'type': 'banner',
      'placement': 'top',
      'screen': 'home',
      'courseId': null,
      'imageUrl': 'https://cdn.example.com/a.png',
      'linkUrl': 'https://example.com',
      'metadata': null,
      ...overrides,
    });

void main() {
  group('AdvertisementPage.fromJson', () {
    test('reads the real recorded response', () {
      final page = AdvertisementPage.fromJson(
        jsonDecode(realListResponse) as Object,
      );

      expect(page.items, hasLength(1));
      expect(page.page, 1);
      expect(page.limit, 3);
      expect(page.hasMore, isFalse);

      final ad = page.items.single;
      expect(ad.id, 1);
      expect(ad.title, 'Graphic Design with ai');
      expect(ad.type, AdType.banner);
      expect(ad.placement, AdPlacement.top);
      expect(ad.screen, AdScreen.home);
      expect(ad.courseId, isNull);
      expect(ad.hasImage, isTrue);
      expect(ad.linkUrl, 'https://www.knowlary.com/');
      expect(ad.metadata, isNull);
      expect(ad.isRenderable, isTrue);
      expect(ad.hasDestination, isTrue);
    });

    test('tolerates a bare array as well as the envelope', () {
      final page = AdvertisementPage.fromJson([
        {'id': 3, 'title': 'Bare', 'screen': 'home'},
      ]);
      expect(page.items.single.id, 3);
      expect(page.hasMore, isFalse);
    });

    test('drops a malformed row instead of losing the whole page', () {
      final page = AdvertisementPage.fromJson({
        'data': [
          'not an object',
          {'id': 4, 'title': 'Good', 'screen': 'home'},
          42,
        ],
      });
      expect(page.items.map((a) => a.id), [4]);
    });

    test('one wrong-typed field costs that row, not the whole inventory', () {
      // The bug this pins down: `json['screen'] as String?` threw on an int,
      // and because the parser runs inside ApiClient's try/catch the entire
      // ad inventory came back as a ResultFailure. One bad row published by
      // the admin took every ad in the app off the screen.
      final page = AdvertisementPage.fromJson({
        'data': [
          {
            'id': 1,
            'title': 'Good',
            'screen': 'home',
            'imageUrl': 'https://a/b.png',
          },
          {'id': 2, 'title': 'Bad', 'screen': 1},
          {'id': 3, 'title': 'Also good', 'screen': 'home'},
        ],
      });
      // Row 2 still parses — `screen: 1` simply reads as unknown — but the
      // point is the page survives regardless of what that row contains.
      expect(page.items.map((a) => a.id), containsAll([1, 3]));
      expect(page.items, isNotEmpty);
    });

    test('a non-String key does not take the page down', () {
      // `Map<String, dynamic>.from` throws on one of these.
      final page = AdvertisementPage.fromJson({
        'data': [
          <dynamic, dynamic>{
            'id': 1,
            'title': 'Odd keys',
            'screen': 'home',
            7: 'ignored',
          },
        ],
      });
      expect(page.items.single.id, 1);
      expect(page.items.single.title, 'Odd keys');
    });

    test('an unusable body is an empty page, not a crash', () {
      expect(AdvertisementPage.fromJson(null).items, isEmpty);
      expect(AdvertisementPage.fromJson('nope').items, isEmpty);
      expect(AdvertisementPage.fromJson({'data': null}).items, isEmpty);
    });
  });

  group('AdvertisementModel tolerant parsing', () {
    test('normalises screen across every spelling an admin might type', () {
      for (final raw in const [
        'course_detail',
        'courseDetail',
        'course-detail',
        'COURSE DETAIL',
        'coursedetails',
        'coursePage',
      ]) {
        expect(
          _ad({'screen': raw}).screen,
          AdScreen.courseDetail,
          reason: 'screen "$raw"',
        );
      }
      expect(_ad({'screen': 'HOME'}).screen, AdScreen.home);
      expect(_ad({'screen': 'dashboard'}).screen, AdScreen.home);
    });

    test(
      'an unrecognised screen is unknown, not a crash or a wrong bucket',
      () {
        final ad = _ad({'screen': 'leaderboard'});
        expect(ad.screen, AdScreen.unknown);
        expect(ad.rawScreen, 'leaderboard', reason: 'the original is kept');
        expect(ad.targets(AdScreen.home), isFalse);
        expect(ad.targets(AdScreen.courseDetail), isFalse);
      },
    );

    test('normalises placement and type, with unknown fallbacks', () {
      expect(_ad({'placement': 'TOP'}).placement, AdPlacement.top);
      expect(_ad({'placement': 'footer'}).placement, AdPlacement.bottom);
      expect(_ad({'placement': 'mid'}).placement, AdPlacement.inline);
      expect(_ad({'placement': 'sidebar'}).placement, AdPlacement.unknown);

      expect(_ad({'type': 'banner'}).type, AdType.banner);
      expect(_ad({'type': 'interstitial'}).type, AdType.popup);
      expect(_ad({'type': 'carousel'}).type, AdType.unknown);
    });

    test('ids survive arriving as numeric strings', () {
      final ad = _ad({'id': '7', 'courseId': '42'});
      expect(ad.id, 7);
      expect(ad.courseId, 42);
    });

    test('blank urls become null so the render guards are honest', () {
      final ad = _ad({'imageUrl': '   ', 'linkUrl': ''});
      expect(ad.imageUrl, isNull);
      expect(ad.linkUrl, isNull);
      expect(ad.hasImage, isFalse);
      expect(ad.hasDestination, isFalse);
    });

    test('repairs the scheme-less host an admin actually types', () {
      // A live ad is published with exactly this. It used to be rejected, so
      // the ad page told the user "This promotion has no link."
      expect(_ad({'linkUrl': 'google.com'}).linkUrl, 'https://google.com');
      expect(
        _ad({'linkUrl': 'a.example/promo?x=1'}).linkUrl,
        'https://a.example/promo?x=1',
      );
      expect(_ad({'linkUrl': 'google.com'}).hasDestination, isTrue);
      // Not everything without a scheme is a host.
      expect(_ad({'linkUrl': 'nonsense'}).linkUrl, isNull);
      expect(_ad({'linkUrl': '1.5'}).linkUrl, isNull);
      // A creative is repaired the same way.
      expect(
        _ad({'imageUrl': 'cdn.example.com/a.png'}).imageUrl,
        'https://cdn.example.com/a.png',
      );
    });

    test('rejects a URL this app should not act on', () {
      // Ads are third-party content. A relative path would become the
      // nonsense `https:///uploads/x` once openExternalUrl prepends a scheme.
      // Still rejected: no host at all, so repairing it is guesswork.
      expect(_ad({'linkUrl': '/uploads/x'}).linkUrl, isNull);
      expect(_ad({'linkUrl': 'javascript:alert(1)'}).linkUrl, isNull);
      expect(_ad({'linkUrl': 'intent://evil'}).linkUrl, isNull);
      expect(_ad({'linkUrl': 'https://'}).linkUrl, isNull);
      expect(_ad({'linkUrl': 'file:///etc/passwd'}).linkUrl, isNull);
      // ...and keeps the ones it should.
      expect(
        _ad({'linkUrl': 'https://a.example'}).linkUrl,
        'https://a.example',
      );
      expect(_ad({'linkUrl': 'http://a.example'}).linkUrl, 'http://a.example');
    });

    test('a creative may be a data URI, a link may not', () {
      const dataUri = 'data:image/png;base64,iVBORw0KGgo=';
      expect(_ad({'imageUrl': dataUri}).imageUrl, dataUri);
      expect(_ad({'linkUrl': dataUri}).linkUrl, isNull);
    });

    test('metadata with non-String keys parses instead of throwing', () {
      final ad = _ad({
        'metadata': <dynamic, dynamic>{1: 'dropped', 'cta': 'Kept'},
      });
      expect(ad.ctaLabel, 'Kept');
    });

    test('an ad with no usable id cannot be rendered or routed to', () {
      // It would link to /advertisements/0 — a guaranteed 404 — and every
      // such ad would collide on the same route.
      expect(_ad({'id': null}).isRenderable, isFalse);
      expect(_ad({'id': 'not-a-number'}).isRenderable, isFalse);
      expect(_ad({'id': 0}).isRenderable, isFalse);
    });

    test('an ad with neither image nor title is not renderable', () {
      expect(_ad({'imageUrl': null, 'title': '  '}).isRenderable, isFalse);
      // Title alone is enough — it can render as a text promo.
      expect(_ad({'imageUrl': null, 'title': 'Sale'}).isRenderable, isTrue);
    });

    test('metadata is read defensively and never required', () {
      expect(_ad({}).description, isNull);
      expect(_ad({'metadata': 'not a map'}).metadata, isNull);
      expect(
        _ad({
          'metadata': {'description': ' Learn design ', 'cta': 'Enrol now'},
        }).description,
        'Learn design',
      );
      expect(
        _ad({
          'metadata': {'cta': 'Enrol now'},
        }).ctaLabel,
        'Enrol now',
      );
      // A re-spread body gives Map<dynamic, dynamic>; it must still parse.
      expect(
        _ad({
          'metadata': <dynamic, dynamic>{'subtitle': 'Hello'},
        }).description,
        'Hello',
      );
    });
  });

  group('AdvertisementModel.targets', () {
    test('a global ad shows on every course', () {
      final global = _ad({'screen': 'course_detail', 'courseId': null});
      expect(global.targets(AdScreen.courseDetail, courseId: 1), isTrue);
      expect(global.targets(AdScreen.courseDetail, courseId: 999), isTrue);
    });

    test('a pinned ad shows only on its own course', () {
      final pinned = _ad({'screen': 'course_detail', 'courseId': 42});
      expect(pinned.targets(AdScreen.courseDetail, courseId: 42), isTrue);
      expect(pinned.targets(AdScreen.courseDetail, courseId: 7), isFalse);
      // This is the case the server's exact-match `?courseId=` filter gets
      // wrong, which is why matching happens here.
      expect(pinned.targets(AdScreen.courseDetail), isFalse);
    });

    test('on Home a courseId is a destination, not a filter', () {
      // The bug: an admin sets courseId to say which course the promo sells —
      // exactly what the ad page's "View course" CTA reads — and the ad then
      // matched nothing anywhere. `12 == null` on Home, and the wrong screen
      // on course 12's own page. Published, paid, invisible, silent.
      final homeAd = _ad({'screen': 'home', 'courseId': 12});
      expect(homeAd.targets(AdScreen.home), isTrue);
      expect(homeAd.targets(AdScreen.home, courseId: 99), isTrue);
      // It is still a home ad, so it does not appear on course pages.
      expect(homeAd.targets(AdScreen.courseDetail, courseId: 12), isFalse);
    });

    test('screen always has to match', () {
      final homeAd = _ad({'screen': 'home', 'courseId': null});
      expect(homeAd.targets(AdScreen.home), isTrue);
      expect(homeAd.targets(AdScreen.courseDetail, courseId: 1), isFalse);
    });
  });
}
