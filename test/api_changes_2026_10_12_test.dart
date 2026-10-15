import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/error/failure.dart';
import 'package:course_fisher/feature/home/models/index.dart';
import 'package:course_fisher/feature/wallet/models/enrollment_conflict.dart';

/// The mobile API changes of 12 October 2026.
void main() {
  group('§1 isCurrent', () {
    test('parses, defaults to false, survives mergeDetail', () {
      final row = CourseModuleModel.fromJson({
        'id': 33,
        'title': 'Past Tense',
        'isCurrent': true,
      });
      expect(row.isCurrent, isTrue);
      expect(CourseModuleModel.fromJson({'id': 1}).isCurrent, isFalse);
      final detail = CourseModuleModel.fromJson({'id': 33, 'title': 'x'});
      expect(row.mergeDetail(detail).isCurrent, isTrue);
    });
  });

  group('§3 lesson without a video', () {
    test('locked only when it has a video', () {
      final noVideo = CourseLessonSummary.fromJson({
        'id': 14,
        'title': 'Past Tense',
        'videoUrl': null,
        'isLocked': true,
        'hasVideo': false,
      });
      expect(noVideo.isLocked, isFalse);
      expect(noVideo.isPlain, isTrue);

      final lockedVideo = CourseLessonSummary.fromJson({
        'id': 15,
        'title': 'x',
        'isLocked': true,
        'hasVideo': true,
      });
      expect(lockedVideo.isLocked, isTrue);
      expect(lockedVideo.isPlain, isFalse);
    });

    test('older payload keeps the "no URL is locked" rule', () {
      final old = CourseLessonSummary.fromJson({'id': 1, 'title': 'x'});
      expect(old.isLocked, isTrue);
    });
  });

  group('§4 installments in order', () {
    CourseBundleModel bundle(Map<String, dynamic> extra) =>
        CourseBundleModel.fromJson({
          'id': 6,
          'title': 'Final installment',
          'price': '1000.00',
          'order': 2,
          ...extra,
        });

    test('blocked installment carries the reason text', () {
      final unpaid = bundle({
        'access': 'none',
        'isUnlocked': false,
        'canPurchase': false,
        'lockedReason': 'previous_unpaid',
      });
      expect(unpaid.isPurchaseBlocked, isTrue);
      expect(unpaid.lockedReasonText, 'Pay the earlier installment first');

      final pending = bundle({
        'isUnlocked': false,
        'canPurchase': false,
        'lockedReason': 'previous_classes_pending',
      });
      expect(
        pending.lockedReasonText,
        'Available after the current classes finish',
      );
    });

    test('only an installment waiting on an unpaid one is hidden', () {
      expect(
        bundle({
          'isUnlocked': false,
          'canPurchase': false,
          'lockedReason': 'previous_unpaid',
        }).isHiddenUntilEarlierPaid,
        isTrue,
      );
      expect(
        bundle({
          'isUnlocked': false,
          'canPurchase': false,
          'lockedReason': 'previous_classes_pending',
        }).isHiddenUntilEarlierPaid,
        isFalse,
      );
      expect(bundle({'canPurchase': true}).isHiddenUntilEarlierPaid, isFalse);
    });

    test('owned or purchasable bundles are not blocked', () {
      expect(
        bundle({'isUnlocked': true, 'canPurchase': false}).isPurchaseBlocked,
        isFalse,
      );
      expect(bundle({'canPurchase': true}).isPurchaseBlocked, isFalse);
      expect(bundle({}).isPurchaseBlocked, isFalse);
    });

    test('order 409s are recognised; other 409s are not', () {
      expect(
        isInstallmentOrderConflict(
          const ServerFailure(
            statusCode: 409,
            message: 'Pay the earlier installment first',
          ),
        ),
        isTrue,
      );
      expect(
        isInstallmentOrderConflict(
          const ServerFailure(
            statusCode: 409,
            message:
                'This installment opens after the classes of the earlier '
                'installment finish',
          ),
        ),
        isTrue,
      );
      expect(
        isInstallmentOrderConflict(
          const ServerFailure(
            statusCode: 409,
            message: 'Already enrolled in this course',
          ),
        ),
        isFalse,
      );
    });
  });

  group('§5 refund', () {
    test('access "none" overrides a stale purchasedAt', () {
      final b = CourseBundleModel.fromJson({
        'id': 4,
        'price': '0.00',
        'order': 0,
        'access': 'none',
        'purchasedAt': '2026-10-01T00:00:00Z',
      });
      expect(b.isOwned, isFalse);
    });

    test('free trial is selectable again after a refund', () {
      // Every bundle comes back `access: "none"` after a refund — even if the
      // trial still carries the `canPurchase: false` it had while held.
      for (final canPurchase in [true, false, null]) {
        final trial = CourseBundleModel.fromJson({
          'id': 4,
          'title': 'Free trial',
          'price': '0.00',
          'order': 0,
          'access': 'none',
          'isUnlocked': false,
          'canPurchase': ?canPurchase,
          'lockedReason': null,
        });
        expect(trial.isOwned, isFalse);
        expect(trial.isPurchaseBlocked, isFalse, reason: '$canPurchase');
      }
    });

    test('refunded/cancelled parse as ended, not enrolled', () {
      for (final raw in ['refunded', 'cancelled']) {
        final c = CourseModel.fromJson({
          'id': 1,
          'title': 'x',
          'myEnrollmentStatus': raw,
          'freeTrial': {'available': true, 'classCount': 2, 'used': false},
        });
        expect(c.myEnrollmentStatus.isEnded, isTrue);
        expect(c.myEnrollmentStatus.isEnrolled, isFalse);
        expect(c.freeTrial?.used, isFalse);
      }
    });
  });

  group('§6 ad link', () {
    test('an ad honours ctaUrl under the info layout', () {
      final data = ModuleOfferData.fromJson({
        'ctaUrl': 'https://coursefisher.com/ielts',
        'layout': 'info',
      });
      expect(data.linkFor(ModuleType.ad), 'https://coursefisher.com/ielts');
      // An offer still needs the cta layout.
      expect(data.linkFor(ModuleType.offer), isNull);
      expect(
        ModuleOfferData.fromJson({'layout': 'info'}).linkFor(ModuleType.ad),
        isNull,
      );
    });
  });

  group('§7 showcase rails', () {
    test('draws rails in order, hides empty ones, ignores unreadable keys', () {
      final course = {'id': 1, 'title': 'IELTS Prep', 'slug': 'ielts'};
      final showcase = ShowcaseModel.fromJson({
        'rails': [
          {'key': 'trending', 'title': 'Trending courses'},
          {'key': 'related1', 'title': 'Top courses in PTE'},
          {'key': 'weird', 'title': 'Unknown'},
        ],
        'trending': [course],
        'related1': <Object>[],
        'weird': {'not': 'a list'},
      });
      expect(showcase.rails.map((r) => r.key), [
        'trending',
        'related1',
        'weird',
      ]);
      expect(showcase.coursesFor(showcase.rails[0]), hasLength(1));
      expect(showcase.coursesFor(showcase.rails[1]), isEmpty);
      expect(showcase.coursesFor(showcase.rails[2]), isEmpty);
    });
  });
}
