import 'package:flutter/foundation.dart';

/// Whether this build may offer a way to buy course access from inside the app.
///
/// **False on Apple platforms, and that is a store rule, not a preference.**
/// App Review guideline 3.1.1 requires in-app purchase for anything that
/// unlocks content in the app, and names the mechanism this app uses:
///
/// > "Apps may not use their own mechanisms to unlock content or functionality,
/// > such as license keys, augmented reality markers, **QR codes**,
/// > cryptocurrencies and cryptocurrency wallets, etc."
///
/// The person-to-person exception (3.1.3(d)) does not rescue it: it covers
/// real-time services **between two individuals**, and states that
/// "one-to-few and one-to-many real-time services must use in-app purchase".
/// Course Fisher's live classes are cohorts — one instructor, many students.
///
/// The intended state is that every course and bundle is priced Rs. 0, so no
/// purchase path is ever reached on any platform. This predicate is the guard
/// behind that: pricing is backend data, one edit away from resurrecting the
/// QR flow in front of a reviewer. Data discipline holds until someone changes
/// a price; this holds always.
///
/// Reads [defaultTargetPlatform] rather than `dart:io`'s `Platform` for two
/// reasons: it does not throw on web, and tests can drive it with
/// `debugDefaultTargetPlatformOverride` — so the iOS behaviour is actually
/// exercised on a Mac rather than assumed.
///
/// macOS is included because a Mac App Store build is reviewed under the same
/// guideline.
bool get inAppPurchasesAvailable =>
    defaultTargetPlatform != TargetPlatform.iOS &&
    defaultTargetPlatform != TargetPlatform.macOS;

/// What to tell someone who reaches a paid course on a build that cannot sell.
///
/// Deliberately does not say "buy it on our website": guideline 3.1.3(a) bars a
/// reader app from steering users to an external purchase without the External
/// Link Account Entitlement, and that steer is itself a rejection.
const String kPurchasesUnavailableMessage =
    "This course isn't available for enrolment in the app right now.";
