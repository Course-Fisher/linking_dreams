# Approval blockers

You asked for a package that gets approved. These are the things standing
between this listing and that outcome, hardest first. Ordered by how likely each
is to cause a rejection.

---

## 1. Account deletion — RESOLVED

**Status: done.** Both halves now exist.

- **Web**: `https://dashboard.coursefisher.com/delete-account` — asks for the
  account email and mails a confirmation link. Reachable from a browser with no
  app installed, which is what Play requires. Submit this URL in Play Console
  under Data safety.
- **In-app**: Profile → Account → **Delete account**
  (`openDeleteAccount`, `lib/core/utils/delete_account.dart`). Confirms, states
  that deletion is permanent and finishes on the web, then opens that exact
  page.

**Apple and Google want different halves**, and both are covered. Apple's
guideline 5.1.1(v) requires the option to be *initiated inside the app* and, when
the flow completes on the web, that the app link "directly to the page on your
website where they can complete the process" — so the constant must stay the
deep `/delete-account` page, never the dashboard root. Google requires the
public web URL in addition. `test/delete_account_test.dart` pins the URL against
exactly that regression, because pointing it at the root would still build,
still open a real page, and still fail review.

Note there is still **no `DELETE /students/me`** — `docs/student_api.md` exposes
only `GET` and `PATCH` — so deletion genuinely happens on the web, not in the
app. That is compliant as written. If the endpoint ever ships, replace the
link-out with a real in-app call; the dialog copy already reads correctly for
both.

---

## 2. In-app payments — GATED ON iOS, still a decision for Android

**iOS: handled in code.** Every purchase entry point is now behind
`inAppPurchasesAvailable` (`lib/core/utils/purchases.dart`), which is false on
iOS and macOS. Four call sites, all gated:

| File | What it opened |
| --- | --- |
| `course_detail_screen.dart` | `PaymentMethodSheet` (the "Enroll now" CTA) |
| `course_detail_screen.dart` | `ManualPaymentSheet` on a resumed manual order |
| `learn_screen.dart` | `ManualPaymentSheet` on a resumed manual order |
| `learn_screen.dart` | `PaymentMethodSheet` for installment bundles |

Apple's guideline 3.1.1 names this app's exact mechanism — "license keys,
augmented reality markers, **QR codes**, cryptocurrencies…" — and the
person-to-person exception (3.1.3(d)) does not apply: it covers real-time
services *between two individuals* and states that "one-to-few and one-to-many
real-time services must use in-app purchase". Course Fisher's live classes are
cohorts.

**The intended state is that every course and every bundle is priced Rs. 0**, so
the free path runs and no purchase UI is reached on any platform. The free path
already existed and needed no changes: `course.isFree` returns before the gate,
`POST /enrollments/intent` answers `isFree: true`, and the student is enrolled.
The gate exists because pricing is backend data — one edit away from putting a
QR flow back in front of a reviewer.

**Bundles matter as much as courses.** `learn_screen.dart` opens the checkout
sheet for installment bundles independently of the course price, so a free
course with a priced installment still surfaces a purchase path on Android.

**`mode: "free"` is not a shortcut.** Per `docs/student_api.md`, a paid course
joined with `mode: "free"` grants **free-tier** access only — free sections and
previews, the rest stays locked — and a locked section leads back to a purchase.
Only a wholly-free course (Rs. 0) grants full access.

**Play is unaffected by 3.1.1** but has its own Payments policy requiring Play
Billing for in-app digital purchases. That decision is still open, and eSewa is
already switched off in the UI (`PaymentMethodSheet`), leaving manual/QR as the
only live method on Android.

**Left undone deliberately:** the eSewa SDK is still a dependency
(`pubspec.yaml`) and still registered in DI, so it ships in the binary although
nothing can reach it. Removing it means deleting `esewa_service.dart`, changing
`CheckoutCubit`'s constructor — the same cubit the *free* path runs through —
and updating `checkout_cubit_test.dart`. Worth doing, not worth doing hours
before a submission.

---

## 3. Privacy policy is not hosted

`privacy-policy.md` is a complete draft with accurate facts, but Play requires a
**public URL**. A markdown file in this repo does not satisfy it.

**To fix:** publish it (your Vercel dashboard is the obvious home), fill in every
`[BRACKETED]` field, and have counsel review it.

---

## 4. Screenshots do not exist yet

Not generated on purpose — see `screenshots/README.md`. Fabricated screenshots
are a listing-deception violation. Run `screenshots/capture.sh` against a real
build with a populated demo account. Minimum two, ideally eight.

---

## 5. Google Sign-In will break for Play users

The committed `google-services.json` has **zero `oauth_client` entries and no
SHA-1 hashes**. Android identifies your app by package name + signing SHA-1, and
Play App Signing re-signs your bundle with a key whose SHA-1 only appears in Play
Console *after* your first upload.

Register all three — debug, upload keystore, and Play App Signing — in Firebase,
then re-download `google-services.json`. Otherwise sign-in works on your machine
and fails for every real user. That is a functional-failure rejection, and a
1-star review generator if it slips through.

---

## 6. Upload keystore

`android/key.properties` still does not exist, so release builds fall back to the
debug key and Play will reject the upload outright. See the README's signing
section. **Back the keystore up** — losing it means never updating this listing.

---

## Cleared

- **Target API level** — targetSdk 36, minSdk 24. Meets Play's current requirement.
- **UGC reporting** — the forum has `reportPost` wired to a report action, with a
  `forum_moderated` notification from the backend. Confirm chat and reviews have
  the same before submitting.
- **Ads declaration** — no ad SDK present. `ModuleType.ad` is a slot type in your
  own course feed, not third-party advertising. Declare "no ads".
- **Crash reporting disclosure** — Crashlytics is declared in `data-safety.md`.
