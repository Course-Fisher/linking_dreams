// Unit tests for notification deep linking — the parsing half of "always use
// the `target`/`deepLink` the API returns, never re-derive it from
// `type` + `relatedId`".
//
// The cases below are the ones the API guide calls out as *not guessable*
// client-side (`quiz_passed` → a course, `transaction_completed` → a course
// while `transaction_initiated` → a transaction), plus the shapes each of the
// three transports uses: REST/SSE JSON (real numbers), the FCM `data` block
// (every value a string), and the raw `linkingdreams://` URL.
//
// Navigation itself isn't exercised here — that needs a router — but every
// decision it makes comes from the `NotificationTarget` these tests pin down.
import 'dart:io';

import 'package:course_fisher/feature/notification/index.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _row({
  required int id,
  required String type,
  int? relatedId,
  Map<String, dynamic>? target,
  String? deepLink,
}) => {
  'id': id,
  'type': type,
  'relatedId': relatedId,
  'message': 'hello',
  'imageUrl': null,
  'isRead': false,
  'targetType': null,
  'targetCourseId': null,
  'createdAt': '2026-08-16T09:00:00.000Z',
  'target': ?target,
  'deepLink': ?deepLink,
};

void main() {
  group('NotificationTarget.tryParseDeepLink', () {
    // The scheme's underscore makes these strings invalid URIs, so the parser
    // strips the prefix by hand — `Uri.tryParse` on the whole URL returns null.
    test('reads the target type and id out of an unparseable scheme', () {
      final target = NotificationTarget.tryParseDeepLink(
        'linking_dreams://module/88?courseId=12',
      );

      expect(target, isNotNull);
      expect(target!.type, NotificationTargetType.module);
      expect(target.id, 88);
      expect(target.courseId, 12);
      expect(target.isResolvable, isTrue);
    });

    test('a course link carries no courseId of its own', () {
      final target = NotificationTarget.tryParseDeepLink(
        'linking_dreams://course/12',
      );

      expect(target!.type, NotificationTargetType.course);
      expect(target.id, 12);
      expect(target.courseId, isNull);
    });

    test('accepts both scheme spellings the docs have used', () {
      // `linking_dreams://` (payment-return flow) and `linkingdreams://`
      // (screen-mapping doc's FCM note) must both parse — betting on one
      // spelling would silently kill push fallback routing if the backend
      // mints the other.
      for (final url in [
        'linking_dreams://module/88?courseId=12',
        'linkingdreams://module/88?courseId=12',
      ]) {
        final target = NotificationTarget.tryParseDeepLink(url);
        expect(target?.type, NotificationTargetType.module, reason: url);
        expect(target?.id, 88, reason: url);
        expect(target?.courseId, 12, reason: url);
      }
    });

    test('underscored target types round-trip', () {
      expect(
        NotificationTarget.tryParseDeepLink(
          'linking_dreams://qa_question/201?courseId=12',
        )!.type,
        NotificationTargetType.qaQuestion,
      );
      expect(
        NotificationTarget.tryParseDeepLink(
          'linking_dreams://forum_thread/77?courseId=12',
        )!.type,
        NotificationTargetType.forumThread,
      );
    });

    test('profile resolves without an id', () {
      final target = NotificationTarget.tryParseDeepLink(
        'linking_dreams://profile',
      );

      expect(target!.type, NotificationTargetType.profile);
      expect(target.id, isNull);
      // The only target kind that needs no id to be openable.
      expect(target.isResolvable, isTrue);
    });

    test('a target type this build has no screen for stays unresolvable', () {
      final target = NotificationTarget.tryParseDeepLink(
        'linking_dreams://podcast/5',
      );

      expect(target!.type, NotificationTargetType.unknown);
      expect(target.rawType, 'podcast');
      expect(target.isResolvable, isFalse);
    });

    // The 5 Oct 2026 contract: `chat_message` arrives on the `coursefisher`
    // scheme, pointing at a course's chat room by course id.
    test('reads a coursefisher:// chat link, and can open it', () {
      final target = NotificationTarget.tryParseDeepLink(
        'coursefisher://chat/12?courseId=12',
      );

      expect(target!.type, NotificationTargetType.chat);
      expect(target.id, 12);
      expect(target.courseId, 12);
      expect(NotificationDeepLink.canOpen(target), isTrue);

      final row = NotificationModel.fromJson(
        _row(
          id: 7,
          type: 'chat_message',
          target: {'type': 'chat', 'id': 12, 'courseId': 12},
        ),
      );
      expect(row.type, NotificationType.chatMessage);
      expect(NotificationDeepLink.canOpen(row.target), isTrue);
    });

    test('rejects another app\'s scheme, and junk', () {
      expect(
        NotificationTarget.tryParseDeepLink('https://example.com/course/12'),
        isNull,
      );
      expect(NotificationTarget.tryParseDeepLink(''), isNull);
      expect(NotificationTarget.tryParseDeepLink(null), isNull);
    });
  });

  group('NotificationTarget.fromPushData', () {
    test('parses the all-strings FCM data block', () {
      final target = NotificationTarget.fromPushData({
        'notificationId': '1042',
        'type': 'class_reminder',
        'targetType': 'module',
        'targetId': '88',
        'courseId': '12',
        'deepLink': 'linking_dreams://module/88?courseId=12',
      });

      expect(target!.type, NotificationTargetType.module);
      expect(target.id, 88);
      expect(target.courseId, 12);
    });

    test('falls back to deepLink when the explicit fields are absent', () {
      final target = NotificationTarget.fromPushData({
        'notificationId': '9',
        'deepLink': 'linking_dreams://certificate/9',
      });

      expect(target!.type, NotificationTargetType.certificate);
      expect(target.id, 9);
    });

    test('a push with no destination yields no target', () {
      expect(
        NotificationTarget.fromPushData({
          'notificationId': '3',
          'type': 'welcome',
        }),
        isNull,
      );
    });
  });

  group('NotificationModel target resolution', () {
    test('takes the server target even when it contradicts the type', () {
      // `quiz_passed`'s relatedId is a *quiz* id and there is no quiz screen,
      // so the server resolves it to the course. Deriving from type+relatedId
      // would have opened course 555 — a quiz id — instead.
      final model = NotificationModel.fromJson(
        _row(
          id: 1,
          type: 'quiz_passed',
          relatedId: 555,
          target: {'type': 'course', 'id': 12, 'courseId': 12},
          deepLink: 'linking_dreams://course/12',
        ),
      );

      expect(model.type, NotificationType.quizPassed);
      expect(model.relatedId, 555);
      expect(model.target!.type, NotificationTargetType.course);
      expect(model.target!.id, 12);
    });

    test(
      'transaction_completed targets the course, initiated the transaction',
      () {
        final completed = NotificationModel.fromJson(
          _row(
            id: 1,
            type: 'transaction_completed',
            relatedId: 55,
            target: {'type': 'course', 'id': 12, 'courseId': 12},
          ),
        );
        final initiated = NotificationModel.fromJson(
          _row(
            id: 2,
            type: 'transaction_initiated',
            relatedId: 55,
            target: {'type': 'transaction', 'id': 55},
          ),
        );

        expect(completed.target!.type, NotificationTargetType.course);
        expect(initiated.target!.type, NotificationTargetType.transaction);
      },
    );

    test('a row with only a deepLink routes on it (v2 contract)', () {
      final model = NotificationModel.fromJson(
        _row(
          id: 3,
          type: 'class_reminder',
          relatedId: 88,
          deepLink: 'linking_dreams://module/88?courseId=12',
        ),
      );

      expect(model.target?.type, NotificationTargetType.module);
      expect(model.target?.id, 88);
      expect(model.target?.courseId, 12);
      expect(model.hasTarget, isTrue);
      expect(model.deepLink, 'linking_dreams://module/88?courseId=12');
    });

    test('tab and itemId reach the class route', () {
      final model = NotificationModel.fromJson(
        _row(
          id: 9,
          type: 'module_assignment',
          target: {'type': 'module', 'id': 12, 'courseId': 3},
          deepLink:
              'coursefisher://module/12?courseId=3&tab=assignments&itemId=40',
        ),
      );

      expect(model.target?.tab, 'assignments');
      expect(model.target?.itemId, 40);
      final description = NotificationDeepLink.describe(model.target);
      expect(description, contains('learn'));
      expect(description, contains('tab: assignments'));
      expect(description, contains('itemId: 40'));
      expect(description, contains('moduleId: 12'));
    });

    test('push data carries tab and itemId', () {
      final target = NotificationTarget.fromPushData({
        'targetType': 'module',
        'targetId': '12',
        'courseId': '3',
        'tab': 'notes',
        'itemId': '7',
      });
      expect(target?.tab, 'notes');
      expect(target?.itemId, 7);
    });

    test('no target and no deepLink means "open the list"', () {
      final model = NotificationModel.fromJson(
        _row(id: 4, type: 'welcome', relatedId: null),
      );

      expect(model.target, isNull);
      expect(model.deepLink, isNull);
      expect(model.hasTarget, isFalse);
    });

    test('an unknown type still parses and keeps its target', () {
      // New server-side types must not break an older build.
      final model = NotificationModel.fromJson(
        _row(
          id: 5,
          type: 'some_future_type',
          target: {'type': 'course', 'id': 12},
        ),
      );

      expect(model.type, NotificationType.unknown);
      expect(model.rawType, 'some_future_type');
      expect(model.hasTarget, isTrue);
    });

    test('marking read carries the target through copyWith', () {
      // Per the new mapping, `announcement` resolves to its course.
      final model = NotificationModel.fromJson(
        _row(
          id: 6,
          type: 'announcement',
          target: {'type': 'course', 'id': 12, 'courseId': 12},
        ),
      ).copyWith(isRead: true);

      expect(model.isRead, isTrue);
      expect(model.target!.type, NotificationTargetType.course);
      expect(model.target!.id, 12);
    });
  });

  group('canOpen agrees with what the router can actually reach', () {
    // The chevron on a list row is drawn from `canOpen`, and the tap routes
    // through the same `_resolve`. If these ever disagree the user gets a
    // chevron that promises a screen and a tap that does nothing — which is
    // exactly how announcements broke.
    NotificationTarget target(String type, {int? id, int? courseId}) =>
        NotificationTarget(
          type: NotificationTargetType.fromWire(type),
          rawType: type,
          id: id,
          courseId: courseId,
        );

    test('an announcement resolves to its lesson, inside the course', () {
      // `announcement` → `target.type: "lesson"`. With course context it opens
      // the course player.
      expect(
        NotificationDeepLink.canOpen(target('lesson', id: 301, courseId: 12)),
        isTrue,
      );
    });

    test('a course-nested target with no courseId is not openable', () {
      // Well-formed but unreachable: the lesson/assignment screens only exist
      // inside a course shell, and the deep link carries no section id.
      expect(NotificationDeepLink.canOpen(target('lesson', id: 301)), isFalse);
      expect(
        NotificationDeepLink.canOpen(target('assignment', id: 14)),
        isFalse,
      );
    });

    test('a target with course context always falls back to the course', () {
      // Rather than dead-ending, anything that names a course opens it.
      for (final type in ['qa_question', 'transaction', 'module', 'podcast']) {
        expect(
          NotificationDeepLink.canOpen(target(type, id: 5, courseId: 12)),
          isTrue,
          reason: '$type with a courseId should reach at least the course',
        );
      }
    });

    test('profile needs no id; certificate falls back to My Learning', () {
      expect(NotificationDeepLink.canOpen(target('profile')), isTrue);
      expect(
        NotificationDeepLink.canOpen(target('certificate', id: 9)),
        isTrue,
      );
    });

    test('a transaction opens the transaction detail screen', () {
      // `transaction_initiated` / `refund_approved` / `refund_rejected` — the
      // order id is target.id, and per the doc courseId is always null here.
      expect(
        NotificationDeepLink.canOpen(target('transaction', id: 55)),
        isTrue,
      );
      expect(
        NotificationDeepLink.describe(target('transaction', id: 55)),
        contains('transaction-detail'),
      );
      // Without an id there is genuinely nothing to open.
      expect(NotificationDeepLink.canOpen(target('transaction')), isFalse);
      expect(NotificationDeepLink.canOpen(null), isFalse);
    });

    test('transaction_completed opens the payment, not the course', () {
      // The one type-driven override. Its server target is the course by
      // contract, but the notification is a receipt — so it resolves to the
      // transaction screen, addressed by whichever id can be trusted.

      // The shape actually observed: relatedId repeats the course id, so it
      // cannot be an order id — route by course and let the screen find it.
      final ambiguous = NotificationModel.fromJson(
        _row(
          id: 9,
          type: 'transaction_completed',
          relatedId: 72,
          target: {'type': 'course', 'id': 72, 'courseId': 72},
        ),
      );
      final byCourse = NotificationDeepLink.describe(
        ambiguous.target,
        type: ambiguous.type,
        relatedId: ambiguous.relatedId,
      );
      expect(byCourse, contains('transaction-for-course'));
      expect(byCourse, contains('72'));

      // A relatedId that differs from the course can only be the order id. It
      // still travels with the course, which the screen uses to verify it.
      final withOrderId = NotificationModel.fromJson(
        _row(
          id: 10,
          type: 'transaction_completed',
          relatedId: 55,
          target: {'type': 'course', 'id': 12, 'courseId': 12},
        ),
      );
      final byId = NotificationDeepLink.describe(
        withOrderId.target,
        type: withOrderId.type,
        relatedId: withOrderId.relatedId,
      );
      expect(byId, contains('transaction-detail'));
      expect(byId, contains('55'));
      expect(byId, contains('12'));

      // Asked about the target alone (a raw `linking_dreams://course/12` tap,
      // or the chevron), a course target is still just a course.
      expect(
        NotificationDeepLink.describe(withOrderId.target),
        contains('course-detail'),
      );
      expect(NotificationDeepLink.canOpen(withOrderId.target), isTrue);
    });

    test('the override touches no other type', () {
      // `transaction_initiated` already arrives as a transaction target and is
      // routed by the switch; `enrollment` on the same course shape stays on
      // the course.
      final initiated = NotificationModel.fromJson(
        _row(
          id: 11,
          type: 'transaction_initiated',
          relatedId: 55,
          target: {'type': 'transaction', 'id': 55},
        ),
      );
      expect(
        NotificationDeepLink.describe(
          initiated.target,
          type: initiated.type,
          relatedId: initiated.relatedId,
        ),
        contains('transaction-detail'),
      );

      final enrollment = NotificationModel.fromJson(
        _row(
          id: 12,
          type: 'enrollment',
          relatedId: 12,
          target: {'type': 'course', 'id': 12, 'courseId': 12},
        ),
      );
      expect(
        NotificationDeepLink.describe(
          enrollment.target,
          type: enrollment.type,
          relatedId: enrollment.relatedId,
        ),
        contains('course-detail'),
      );
    });

    test('a promotion routes by its target, not its type', () {
      // Course-scoped broadcast → the course; unscoped broadcast → no target →
      // the notification list. Both shapes are legitimate for `promotion`.
      final scoped = NotificationModel.fromJson(
        _row(
          id: 7,
          type: 'promotion',
          target: {'type': 'course', 'id': 12, 'courseId': 12},
        ),
      );
      final broadcast = NotificationModel.fromJson(
        _row(id: 8, type: 'promotion'),
      );

      expect(scoped.type, NotificationType.promotion);
      expect(NotificationDeepLink.canOpen(scoped.target), isTrue);
      expect(broadcast.target, isNull);
      expect(NotificationDeepLink.canOpen(broadcast.target), isFalse);
    });
  });

  group('NotificationPage paging', () {
    test('reads the documented top-level hasMore', () {
      final page = NotificationPage.fromJson({
        'data': [_row(id: 1, type: 'welcome')],
        'page': 1,
        'limit': 10,
        'hasMore': true,
      });

      expect(page.page, 1);
      expect(page.limit, 10);
      expect(page.hasNextPage, isTrue);
    });

    test('still accepts the older meta.hasNextPage nesting', () {
      final page = NotificationPage.fromJson({
        'data': [_row(id: 1, type: 'welcome')],
        'meta': {'page': 2, 'limit': 20, 'hasNextPage': false},
      });

      expect(page.page, 2);
      expect(page.hasNextPage, isFalse);
    });

    test('a full page implies another when no flag is sent', () {
      final page = NotificationPage.fromJson({
        'data': [_row(id: 1, type: 'welcome'), _row(id: 2, type: 'enrollment')],
        'page': 1,
        'limit': 2,
      });

      expect(page.hasNextPage, isTrue);
    });
  });

  group('push preference gating mirrors the server table', () {
    test('qaUpdates covers Q&A answers and forum replies', () {
      expect(NotificationPreferenceKey.qaUpdates.types, {
        NotificationType.qaAnswer,
        NotificationType.forumReply,
      });
    });

    test('the live-class types are never gated by a category switch', () {
      // `class_reminder` / `class_cancelled` are account-critical: they push
      // whenever `pushEnabled` is on, under no opt-out switch.
      for (final key in NotificationPreferenceKey.values) {
        expect(key.types, isNot(contains(NotificationType.classReminder)));
        expect(key.types, isNot(contains(NotificationType.classCancelled)));
      }
    });

    test('every gated type is one a student can actually receive', () {
      for (final key in NotificationPreferenceKey.values) {
        for (final type in key.types) {
          expect(
            NotificationType.studentFacing,
            contains(type),
            reason: '${key.wire} gates $type, which students never receive',
          );
        }
      }
    });
  });

  // The scheme the app *registers* is not just a string — App Store Connect
  // validates its shape and fails the upload during TestFlight processing:
  // "URL schemes need to begin with an alphabetic character, and be comprised
  // of alphanumeric characters, the period, the hyphen or the plus sign only"
  // (RFC1738). `linking_dreams` shipped with an underscore and was rejected
  // there, having worked fine on both devices at runtime — so the rule is
  // pinned here, where it fails in seconds instead of after an archive upload.
  group('registered URL schemes', () {
    // RFC1738 as Apple's validator applies it.
    final valid = RegExp(r'^[A-Za-z][A-Za-z0-9.+-]*$');

    test('the iOS scheme passes App Store Connect validation', () {
      final plist = File('ios/Runner/Info.plist').readAsStringSync();
      final schemes =
          RegExp(
                r'<key>CFBundleURLSchemes</key>\s*<array>(.*?)</array>',
                dotAll: true,
              )
              .allMatches(plist)
              .expand(
                (m) => RegExp(
                  r'<string>(.*?)</string>',
                ).allMatches(m.group(1)!).map((s) => s.group(1)!),
              )
              .toList();

      expect(schemes, isNotEmpty, reason: 'Info.plist claims no URL scheme');
      for (final scheme in schemes) {
        expect(
          valid.hasMatch(scheme),
          isTrue,
          reason:
              '`$scheme` is not RFC1738-shaped; App Store Connect rejects the '
              'upload. Underscores are the usual culprit.',
        );
      }
      // iOS registers the canonical spelling; the underscored one cannot be
      // claimed here at all, so Dart must agree on which one links now use.
      expect(schemes, contains(NotificationTarget.scheme));
    });

    test('the canonical scheme is one Android claims too', () {
      final manifest = File(
        'android/app/src/main/AndroidManifest.xml',
      ).readAsStringSync();
      expect(
        manifest,
        contains('android:scheme="${NotificationTarget.scheme}"'),
        reason: 'Android must claim the scheme iOS registers',
      );
      // Android is lenient about underscores, so the legacy spelling stays
      // claimed there for links the backend already minted.
      expect(manifest, contains('android:scheme="linking_dreams"'));
    });

    test('both spellings still parse, whichever the backend mints', () {
      expect(NotificationTarget.schemes, contains('linkingdreams'));
      expect(NotificationTarget.schemes, contains('linking_dreams'));
      for (final scheme in NotificationTarget.schemes) {
        final target = NotificationTarget.tryParseDeepLink(
          '$scheme://module/88?courseId=12',
        );
        expect(target?.type, NotificationTargetType.module);
        expect(target?.id, 88);
        expect(target?.courseId, 12);
      }
    });
  });
}
