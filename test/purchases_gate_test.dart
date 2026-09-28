// The single predicate every in-app purchase path is gated on.
//
// This is a store-compliance switch, not a feature flag. App Review guideline
// 3.1.1 requires in-app purchase for anything unlocking content, and names this
// app's mechanism outright — "license keys, augmented reality markers, QR
// codes, cryptocurrencies…". The person-to-person exception in 3.1.3(d) covers
// real-time services *between two individuals* and says plainly that
// "one-to-few and one-to-many real-time services must use in-app purchase";
// Course Fisher's live classes are cohorts, so it does not apply.
//
// Flipping this to true on iOS would not fail any other test — it would fail
// App Review instead, which is a far slower way to find out.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:course_fisher/core/utils/purchases.dart';

void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  group('inAppPurchasesAvailable', () {
    test('is false on iOS — guideline 3.1.1', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      expect(inAppPurchasesAvailable, isFalse);
    });

    test('is false on macOS — the Mac App Store reviews the same rule', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      expect(inAppPurchasesAvailable, isFalse);
    });

    test('is true on Android — Play has no equivalent bar here', () {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      expect(inAppPurchasesAvailable, isTrue);
    });

    test('defaults to available on other platforms', () {
      // Linux/Windows/Fuchsia are not shipped, but the predicate must not
      // accidentally disable purchasing everywhere if one is ever added.
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      expect(inAppPurchasesAvailable, isTrue);
    });
  });

  group('kPurchasesUnavailableMessage', () {
    test('does not steer the user to an external purchase', () {
      // 3.1.3(a): a reader app may not direct users to an outside purchase
      // without the External Link Account Entitlement. Saying "buy it on our
      // website" here is itself the rejection, so the copy must stay silent
      // about where else to pay.
      final lower = kPurchasesUnavailableMessage.toLowerCase();
      for (final banned in [
        'website',
        'browser',
        'online',
        'coursefisher.com',
        'http',
        'dashboard',
      ]) {
        expect(
          lower,
          isNot(contains(banned)),
          reason: 'must not point at an external purchase route',
        );
      }
    });

    test('still says something', () {
      expect(kPurchasesUnavailableMessage.trim(), isNotEmpty);
    });
  });
}
