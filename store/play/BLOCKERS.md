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

## 2. In-app payments for digital content — high rejection risk

Course Fisher sells **digital course access, consumed inside the app**
(`youtube_player_flutter` lectures, server-gated `videoUrl`), and charges through
**eSewa's SDK** plus a **manual QR receipt upload**.

Google Play's Payments policy requires Google Play Billing for in-app digital
purchases. Third-party processors for digital goods are the specific thing that
policy exists to prevent, and a receipt-upload flow is conspicuous in review.

Android review is less immediately strict about this than Apple's, so you may
pass initial review and face enforcement later — which is worse, because by then
you have users.

This is a business decision, not a code fix. Options were laid out previously:
integrate Play Billing, move purchasing to the web and unlock in-app, or accept
the risk knowingly. **Decide before submitting**, and note that alternative and
user-choice billing programmes vary by region — confirm Nepal's current terms in
Play Console rather than relying on general guidance.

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
