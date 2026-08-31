# Approval blockers

You asked for a package that gets approved. These are the things standing
between this listing and that outcome, hardest first. Ordered by how likely each
is to cause a rejection.

---

## 1. No account deletion — Play policy violation

**Status: not implemented. Verified — nothing in `lib/` matches
`deleteAccount`/`delete_account`, and the Profile screen has no such action.**

Play's User Data policy requires any app offering account **creation** to also
offer account **deletion**, via both:

- an **in-app** path, and
- a **publicly reachable web URL** that works without reinstalling the app.

The URL must be submitted in Play Console under Data safety. Course Fisher has
sign-up (email and Google) and neither deletion path.

This is a straightforward rejection. It also blocks a truthful Data safety
submission.

**To fix:** add a "Delete account" action under Profile → Account that calls a
backend deletion endpoint with confirmation, and publish a web deletion request
form. Both need backend work.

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
