import 'package:course_fisher/config/feature_custom_widgets/html_rich_text.dart';
import 'package:course_fisher/core/utils/nepal_time.dart';
import 'package:course_fisher/feature/advertisement/index.dart';
import 'package:course_fisher/feature/home/models/index.dart';
import 'package:course_fisher/feature/learn/cubit/index.dart';
import 'package:course_fisher/feature/profile/presentation/widgets/phone_number_prompt.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

/// Covers the client-review fixes that are pure logic: notice placement in
/// Nepal time, popup frequency, HTML descriptions and phone validation.
void main() {
  group('NepalTime', () {
    test('the date is taken after converting UTC to +05:45', () {
      // 18:30 UTC on the 1st is 00:15 on the 2nd in Kathmandu.
      expect(
        NepalTime.dateOf(DateTime.utc(2026, 6, 1, 18, 30)),
        DateTime.utc(2026, 6, 2),
      );
      // 18:00 UTC is 23:45 — still the 1st.
      expect(
        NepalTime.dateOf(DateTime.utc(2026, 6, 1, 18)),
        DateTime.utc(2026, 6, 1),
      );
    });
  });

  group('LearnCubit.arrangeFeed', () {
    CourseModuleModel module(
      int id, {
      String? type,
      int? order,
      String? startTime,
      String? liveStartedAt,
    }) => CourseModuleModel.fromJson({
      'id': id,
      'title': 'M$id',
      'type': type,
      'order': order,
      'startTime': startTime,
      'liveStartedAt': liveStartedAt,
    });

    test('a dated notice lands on its own day, between the classes', () {
      final feed = [
        module(1, order: 1, startTime: '2026-06-01T13:00:00Z'),
        module(2, order: 2, startTime: '2026-06-02T13:00:00Z'),
        module(3, order: 3, startTime: '2026-06-03T13:00:00Z'),
        // Midnight NPT on the 3rd = 18:15 UTC on the 2nd. Taking the UTC date
        // would wrongly place it on the 2nd.
        module(
          4,
          type: 'notification',
          order: 0,
          liveStartedAt: '2026-06-02T18:15:00Z',
        ),
      ];
      expect(LearnCubit.arrangeFeed(feed).map((m) => m.id), [1, 2, 4, 3]);
    });

    test('an undated notice keeps its order slot', () {
      final feed = [
        module(1, order: 1, startTime: '2026-06-01T13:00:00Z'),
        module(2, type: 'notification', order: 2),
        module(3, order: 3, startTime: '2026-06-03T13:00:00Z'),
      ];
      expect(LearnCubit.arrangeFeed(feed).map((m) => m.id), [1, 2, 3]);
    });

    test('a notice before every class goes first', () {
      final feed = [
        module(1, order: 1, startTime: '2026-06-05T13:00:00Z'),
        module(
          2,
          type: 'notification',
          order: 9,
          liveStartedAt: '2026-06-01T18:15:00Z',
        ),
      ];
      expect(LearnCubit.arrangeFeed(feed).map((m) => m.id), [2, 1]);
    });
  });

  group('popup frequency', () {
    AdvertisementModel popup(int id, String frequency) =>
        AdvertisementModel.fromJson({
          'id': id,
          'title': 'Popup $id',
          'type': 'popup',
          'screen': 'home',
          'frequency': frequency,
          'imageUrl': 'https://cdn.example.com/$id.png',
        });

    test('once is shown once, ever', () async {
      final store = InMemoryPopupFrequencyStore();
      final ad = popup(1, 'once');
      expect(await store.isDue(ad), isTrue);
      await store.markShown(ad, now: DateTime(2026, 6, 1));
      expect(await store.isDue(ad, now: DateTime(2027, 1, 1)), isFalse);
    });

    // A new SecurePopupFrequencyStore over the same storage is a relaunch:
    // the per-ad history survives, the in-session set does not.
    test('once_per_day comes back the next day, not the same day', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final ad = popup(2, 'once_per_day');
      await SecurePopupFrequencyStore().markShown(
        ad,
        now: DateTime(2026, 6, 1, 9),
      );
      final relaunched = SecurePopupFrequencyStore();
      expect(
        await relaunched.isDue(ad, now: DateTime(2026, 6, 1, 22)),
        isFalse,
      );
      expect(await relaunched.isDue(ad, now: DateTime(2026, 6, 2, 8)), isTrue);
    });

    test('every_open shows once per app session', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final ad = popup(3, 'every_open');
      final session = SecurePopupFrequencyStore();
      await session.markShown(ad);
      expect(await session.isDue(ad), isFalse);
      expect(await SecurePopupFrequencyStore().isDue(ad), isTrue);
    });

    test('once survives a relaunch', () async {
      FlutterSecureStorage.setMockInitialValues({});
      final ad = popup(4, 'once');
      await SecurePopupFrequencyStore().markShown(ad);
      expect(await SecurePopupFrequencyStore().isDue(ad), isFalse);
    });

    test('popups are listed for their screen only, never as strip ads', () {
      final state = AdvertisementState(
        status: AdvertisementStatus.success,
        ads: [
          popup(1, 'once'),
          AdvertisementModel.fromJson({
            'id': 2,
            'title': 'Banner',
            'type': 'banner',
            'screen': 'home',
            'placement': 'top',
            'imageUrl': 'https://cdn.example.com/2.png',
          }),
        ],
      );
      expect(state.popupsFor(AdScreen.home).map((a) => a.id), [1]);
      expect(state.popupsFor(AdScreen.courseDetail, courseId: 1), isEmpty);
      expect(state.adsFor(AdScreen.home).map((a) => a.id), [2]);
    });
  });

  group('HtmlRichText', () {
    String rendered(WidgetTester tester) => tester
        .widgetList<RichText>(find.byType(RichText))
        .map((t) => t.text.toPlainText())
        .join('\n');

    testWidgets('renders markup without showing tags', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HtmlRichText(
              '<p>Hello <strong>class</strong> &amp; team</p>'
              '<ul><li>One</li><li>Two</li></ul>',
            ),
          ),
        ),
      );
      final text = rendered(tester);
      expect(text, contains('Hello class & team'));
      expect(text, contains('One'));
      expect(text, contains('Two'));
      expect(text, isNot(contains('<')));
    });

    testWidgets('plain text passes through untouched', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HtmlRichText('Just words, 5 < 6')),
        ),
      );
      expect(rendered(tester), contains('Just words, 5 < 6'));
    });
  });

  group('phone validation', () {
    test('matches the backend pattern once separators are stripped', () {
      expect(validatePhone('+977 980-000-0000', required: true), isNull);
      expect(normalizePhone('+977 (980) 000-0000'), '+9779800000000');
      expect(validatePhone('', required: true), 'Phone number is required');
      expect(validatePhone('', required: false), isNull);
      expect(validatePhone('12345', required: true), isNotNull);
      expect(validatePhone('98abc00000', required: true), isNotNull);
    });
  });
}
