# Course Fisher — Student App
## Scope Audit & Additional Work Statement

**Prepared:** 29 September 2026
**Project:** Course Fisher student mobile app (Android + iOS)
**Original quote:** 2 July 2026 — NPR 70,000 base + 20,000 revision buffer (NPR 70,000–90,000)
**Development period:** 6 July 2026 – 29 September 2026 (12 weeks, 166 commits)

---

## 1. Executive summary

The contracted scope has been delivered at approximately **78% complete**, with the
shortfall concentrated in four items that are either blocked by the backend or were
invalidated by the product's change of direction during development (detailed in §4).

Alongside that, a substantial body of work was built that appears nowhere in the original
requirements. Measured in code, **roughly one-third of the application (≈17,300 of 51,000
lines) implements features the requirements document never asked for** — plus an entire
automated test suite (9,876 lines, 328 tests) that was never contracted, plus the native
push-notification platform engineering, plus written API specifications produced *for the
client's backend team* even though backend work was explicitly excluded from the quote.

The single largest driver is that **the product changed shape mid-project**. The
requirements describe a self-paced, Udemy-style video course marketplace. What was built
and shipped is a **live cohort class platform** — scheduled classes with countdowns, join
links, per-class payment unlocking, assignments with submissions, instructor notes and
announcements, and a real-time class chat room. That is a different product, and it is
the reason two contracted items ("offline viewing of downloaded lectures", "self-paced
learning") no longer make sense as written.

| | Amount (NPR) |
|---|---|
| Additional work delivered beyond scope | **70,000 – 87,000** |
| Less: contracted items not delivered | (26,000 – 45,000) |
| **Recommended additional invoice** | **45,000 – 60,000** |

Two ways to settle this are set out in §7. Section 8 is internal preparation notes —
**delete section 8 before sending this to the client.**

---

## 2. Source documents and a discrepancy worth noting

Two documents define the contracted scope, and they do not agree with each other:

| | Requirements list | Quote PDF (2 July 2026) |
|---|---|---|
| Facebook login | Required | Not mentioned |
| Offline viewing | Required | Required |
| Q&A | Required | Required |
| Downloadable materials | "Course materials (PDFs, resources)" | "downloadable materials" |
| Store publishing | Not mentioned | Required |

This audit treats the **union** of both documents as the contracted scope — the
interpretation least favourable to the developer, so that nothing here can be read as
scope-shopping.

---

## 3. Contracted scope — compliance

Legend: **Done** = built, wired and reachable by a user · **Partial** = built but limited
or gated · **Blocked** = app side complete, waiting on the server · **Missing** = not built

### i. Account & Profile

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Login — Mobile number | **Missing** | Phone number is collected as an optional profile field only, never as a credential. The OTP system that exists is *email* OTP. The backend exposes no phone sign-in route either, so this needs an SMS provider + server endpoints before app work can start. | `signup_screen.dart:143`, `docs/student_api.md:40` |
| Login — Email | **Done** | Sign-up → mandatory email OTP → session; login with remember-me; unverified-email login recovers to the OTP screen with a fresh code. | `lib/feature/auth/` |
| Login — Google | **Partial** | Android path complete and working. **iOS is not configured** — no Google client ID exists in the iOS project, so the Google button is visible on iPhone but cannot complete. Small fix (create an iOS OAuth client, add the URL scheme). | `app_config.dart`, `GoogleService-Info.plist` |
| Login — Facebook | **Missing** | Only the brand icon is shipped. No SDK, no service, no native configuration, no Facebook developer app. | `assets/brands/facebook.svg` |
| Login — Apple ID | **Done** | Native sign-in, token exchange, entitlements across all three Xcode configurations, App ID capability and provisioning profile regenerated, ES256 key procedure documented. Two residual items sit on the **server**: the backend must set `appBundleIdentifier`, and there is nowhere in the login API to store Apple's one-shot user name. | `apple_sign_in_service.dart`, `test/apple_sign_in_test.dart` |
| Profile — bio | **Done** | Editable, persisted, reflected immediately in the profile header. | `profile_cubit.dart:97` |
| Profile — preferences | **Done** | Full interest-picker screen with save and skip. | `preferences_screen.dart` |
| Profile — photo | **Blocked** | No upload UI, because **the backend exposes no image field and no upload route**. Avatars currently come only from the Google/Apple account. Display name is read-only for the same reason. App-side work is small once an endpoint exists. | `docs/student_api.md` |
| Personalised progress + purchase tracking | **Done** | My Learning with per-course progress, All/In-progress/Completed filters, a Continue-learning card, plus a full My Transactions list and detail. | `lib/feature/learning/`, `lib/feature/wallet/` |
| Notification & recommendation preference settings | **Done** | Master push switch plus three category switches with optimistic update and rollback; separate recommendation-interest screen reachable from Profile. | `notification_settings_screen.dart` |

### ii. Course / Service Discovery

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Search (keyword) | **Done** | Server-side, debounced, race-guarded, reachable from three places. Limits: no autocomplete, no search history, no sort control, and results are capped at 50 with no paging. | `search_cubit.dart:26` |
| Filter — category | **Partial** | The filter works over the wire but there is **no category control inside the search screen** — a category can only be applied by arriving from the Explore browse list, and cannot be seen or cleared once set. | `explore_screen.dart` |
| Filter — price | **Missing** | Supported by the server and plumbed in the service layer; no UI control exists anywhere. | — |
| Filter — rating | **Missing** | No minimum-rating control. (The star filter on the reviews screen filters *reviews*, not courses.) | `reviews_screen.dart:35` |
| Filter — level | **Missing** | Level is parsed and displayed as a badge on every card, but is not filterable. | `course_model.dart` |
| Categories | **Done** | Three surfaces: Home chips, Explore browse list, Preferences interest picker. Category names come from the admin panel, so IT / Business / Language / Test Prep / Study Abroad are configuration, not code. | `home_dashboard_view.dart:114` |
| Personalised recommendations | **Done** | A genuine dedicated endpoint, with the app owning the full preference-capture loop that feeds it. Cache is cleared on sign-out so one account's recommendations never leak to another. | `home_service_impl.dart:26` |
| Recommendations from behaviour / enrollments | **Done** | *Note: this is the same delivered code as the line above — one implementation satisfying two requirement bullets, billed once.* The behaviour-ranking itself is server-side; the app contributes no click/view tracking and there is no endpoint to send it to. | `home_service_impl.dart:26` |
| Popular courses | **Done** | Genuinely server-ranked (`sortBy=popular`), not a relabelled generic list. "See all" currently drops the sort. | `home_dashboard_view.dart:224` |
| Trending courses | **Missing** | No trending rail exists. The backend supports it and the existing plumbing would carry it — this is a small missed item, roughly half a day. | — |

### iii. Course / Service Enrollment

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Purchase & enrollment | **Done** | Two complete checkout paths (eSewa SDK, manual QR), free-course fast path, guest gating, and a closed-cohort state that explains itself rather than opening a checkout the server would refuse. | `lib/feature/wallet/` |
| Wishlist | **Done** | Dedicated tab plus hearts on Home rails and course detail, all reading one shared source so a toggle anywhere updates everywhere; optimistic with rollback. Limits: first 20 items only, and no heart on search results. | `lib/feature/wishlist/`, `test/wishlist_load_test.dart` |
| Discount coupons & offers | **Partial** | **Offers: delivered** — struck original prices, computed "% off" banners, savings comparisons, free-trial badges, promo cards. **Coupons: half-delivered, and the missing half is the server's.** A code can be typed and is sent with the order, but there is **no coupon validate/preview endpoint in the backend at all**, so the student types a code blind and only learns whether it worked after the order attempt. One backend endpoint closes this; the app side is ready to consume it. | `payment_method_sheet.dart:1013` |

### iv. Learning Experience

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| YouTube video link/icon | **Done** | Full in-app IFrame player (not a raw embed, which YouTube blocks), plus a second Google Drive playback path, a full-screen video route, and branded thumbnails. Substantially more than "link/icon". | `learn_player.dart`, `lib/feature/webview/` |
| Course materials (PDFs, resources) | **Partial** | The path students actually use is complete — the in-class Resources tab lists materials by type and hands files to the OS. Two gaps: the course-level resources screen is built and routed but its entry point is commented out, and its tile still says "Download coming soon". No in-app PDF viewer; files open outside the app. | `resources_screen.dart` |
| Self-paced learning | **Partial** | Within an enrolled cohort a student moves freely — any unlocked class opens in any order, recordings persist, the player auto-resumes. But **the course is a scheduled cohort, not a self-paced library**: classes have fixed times, and enrollment closes once the cohort starts. A second, fully-built self-paced "Course Content" mode exists in the code but is deliberately switched off because the backend's curriculum returns no lessons. | `learn_screen.dart`, `showModeToggle` |
| Offline viewing of downloaded lectures | **Missing** | Not implemented at any layer. **This is an architecture consequence, not a skipped task:** lectures are served as YouTube and Google Drive *links*, not as files the app controls, so offline playback cannot be added on top of the current design. It would require the backend to host video itself, plus a download manager, encrypted local storage and a licence/expiry scheme. Worth a scope conversation rather than a bug report. | — |

### v. Progress Tracking

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Track completed lessons | **Partial** | The **display** side is complete in three places — a progress strip in the player, per-course bars and percentages in My Learning, and three stat tiles. What does not exist is any way for the student to **record** completion: there is no "mark as complete" control, and the server's `PUT /lessons/:id/progress` endpoint has zero call sites. Completion is entirely server-derived from the class schedule. The per-student completion flag *is* fetched and parsed but nothing reads it. | `module_content_state.dart:40`, `api_endpoints.dart:240` |
| Resume where you left off | **Done** | Two layers: a Continue-learning hero picking the most-progressed course, and a four-tier day-selection ladder in the player (live now → dated today → next due → most recent) that skips locked days so a returning student never lands on a paywall. Six dedicated regression tests. Caveat: resume is at class granularity, not video-playback position. | `learn_cubit.dart`, `premium_smoke_test.dart:3785` |
| Completion certificates | **Missing** | Nothing exists — no model, screen, route or download. The documented `GET /certificates` endpoints have zero call sites, and the app carries no PDF/share dependency. The Profile → Certificates tile is a "coming soon" stub. The notification system *does* already understand `certificate_issued` and routes it to the course with the comment "No certificate viewer yet" — an accurate description of the state. | `profile_screen.dart:333`, `notification_deep_link.dart:279` |

### vi. Interaction & Support

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Q&A with instructors | **Done** | Ask a question, reply, reply-to-reply, and — as the question's author — accept one reply as the answer. Instructors carry a verified tick. Built on the newer forums API; the older Q&A endpoints were deliberately superseded, not half-built. One limit: the only entry point is inside the course player, so a non-enrolled student cannot browse a course's Q&A from the sales page. | `lib/feature/forum/` |
| Reviews & ratings | **Done** | Full round trip — write, edit, delete with confirmation; ratings shown at three levels including a 5→1 histogram whose bars deep-link into a filtered reviews list. Two server-side limits: the ratings histogram data is not yet sent by the backend, and there is no "have I already reviewed this?" endpoint, so a review the admin has not published is invisible to the app and the student gets a duplicate error. | `write_review_test.dart`, `reviews_screen.dart` |
| Notifications (new lectures, new services, updates) | **Done** | All three named cases covered across 35+ notification types, delivered through three independent channels. See §5.4 — the great majority of this is beyond what the line asked for. | `lib/feature/notification/` |

### vii. Payments

| Requirement | Status | What was built | Evidence |
|---|---|---|---|
| Multiple payment options | **Partial** | Two rails are fully built: **eSewa** via the native SDK (with server-authoritative status polling and retry) and **manual QR** with proof upload. But **only one is reachable today** — the eSewa row is commented out of the payment sheet, so a student can currently pay one way only. **Khalti does not exist anywhere in the codebase.** The eSewa work is finished and tested; it is switched off, not unbuilt. | `payment_method_sheet.dart:745`, `test/checkout_cubit_test.dart` |
| Payment history | **Done** | Profile → My Transactions, newest first, each opening a read-only detail screen that re-fetches the authoritative copy. Limits: first page only, no status tabs. | `lib/feature/wallet/` |
| Invoice | **Partial** | An itemised on-screen receipt exists (order number, timestamps, list price, discount, paid amount) plus a "Bills & proof" card showing the student's upload and any official invoice **image** staff attach. The documented **PDF invoice download has zero callers** — there is no way to obtain a PDF. And if staff never attach an invoice image, nothing renders, because the app cannot generate one. | `api_endpoints.dart` |
| Refund | **Done** | Request → reason sheet → live status (Under review / Approved / Rejected) with the reviewer's response. The app checks eligibility locally first and says *which rule failed* rather than hiding the button. A rejected request deliberately does not lock the order, so a student can re-file. Note: the 7-day window is a client-side constant, so a policy change needs an app release. | `refund_section.dart`, `test/refund_policy_test.dart` |
| Discount coupons | **Partial** | As §iii — entry and submission work; validation, preview and revised-total do not exist because the backend has no coupon endpoint. | — |

### Quote PDF — platform & publishing

| Requirement | Status | Notes |
|---|---|---|
| Android build | **Done** | Fully configured and demonstrably builds. R8 minification with hand-written keep rules, Crashlytics mapping upload, and a project-local debug keystore solving a Google Sign-In registration collision. |
| iOS build | **Done** | Builds and is genuinely code-signed for a real device in Debug and Release — not a simulator-only project. |
| App icons | **Done** | Both platforms, with a separate white-silhouette notification icon at five densities and a documented regeneration pipeline. |
| Bundle IDs | **Done** | One identifier, consistent across Gradle, all three Xcode configurations, both Firebase registrations and the built binary. |
| Entitlements | **Done** | Verified present in the **compiled signed binary**, not just in source. |
| Signing | **Partial** | iOS complete. **Android cannot be completed by the developer** — the upload keystore is a client-held secret. The build prints an explicit warning rather than failing silently. |
| Splash screen | **Partial** | Both platforms have a valid, store-acceptable launch screen, but **neither is branded** — iOS shows white, Android shows flat white. Nothing will be rejected for it, but it is the one named store-readiness item not custom-built. |
| Privacy / permission strings | **Partial** | The in-app permission strings are complete and accurate. The **privacy policy is drafted but has unfilled bracketed fields, is not hosted at a public URL, and has no tappable in-app link** — all three are required by both stores. |
| Play Store publishing | **Partial** | Listing copy, content-rating answers, a source-cited data-safety declaration, a drafted privacy policy, a ranked rejection-risk analysis and a screenshot script were all produced. Outstanding items are **client-held or business decisions**: the upload keystore, hosting the privacy policy, registering the Play App Signing SHA-1, and the Play Billing vs. eSewa policy question. Three defects to fix: the 1024×500 feature graphic was never made, the listing advertises eSewa checkout the app does not currently offer, and the data-safety file still says account deletion does not exist (it does). |
| App Store publishing | **Partial** | The binary side is done and has been through the real App Store Connect pipeline — two classic first-upload blockers were hit and fixed. The **listing** half is thin: no iOS screenshots, no App Privacy answers, no privacy-policy URL. Unaddressed commercial risk: **Apple guideline 3.1.1** — the app sells in-app-consumed digital content via manual QR, which Apple does not permit. That is a business decision, not a code fix. |
| Connects to existing backend | **Done** | Every screen talks to the live production backend through one hardened client. No mock layer, no demo data, no placeholder screens. |

---

## 4. Contracted items not delivered — stated plainly

| Item | Why | Blocker | Effort to finish |
|---|---|---|---|
| Offline viewing of downloaded lectures | Lectures are YouTube/Drive links, not files the app controls. Cannot be added on the current architecture. | **Backend / product architecture** | 6–8 days *after* the backend hosts video |
| Completion certificates | Not built. Endpoints exist and are documented but unused; no PDF/share dependency in the app. | App | 2–3 days |
| Mobile number login | No phone-OTP route exists on the server; no SMS provider. | **Backend first** | 2–3 days after backend |
| Facebook login | No SDK, no native config, no Facebook developer app. | App + client's Facebook account | 1.5–2 days |
| Search filters — price, rating, level | Server supports all three; no UI controls were built. | App | 1.5–2 days |
| Trending rail | Small missed item; plumbing already exists. | App | 0.5 day |
| Khalti payments | Absent entirely. | App + client's merchant account | 2–3 days |
| PDF invoice download | Documented endpoint, zero callers. | App | 0.5–1 day |
| Profile photo upload | **No upload endpoint exists on the server.** | **Backend** | 0.5 day after backend |
| Coupon validate / preview | **No coupon endpoint exists on the server.** | **Backend** | 0.5 day after backend |
| Student-recorded lesson completion | No `mark complete` control; the server has no counterpart endpoint for the live-class model. | **Backend + app** | 1–2 days |

**Total remaining in-scope effort: approximately 12–16 developer-days**, of which about
half cannot start until the backend supplies endpoints.

---

## 5. Additional work delivered beyond the contracted scope

Each package below was checked against every line of the requirements document before
being listed. Items that merely represent *the normal way to build a contracted feature*
were excluded — see §6.

### 5.1 Live cohort class delivery system — **Large, ~5 days**
**NPR 11,000 – 14,000**

The requirements describe self-paced video courses. What was built is a live class
platform: a day-by-day class timeline, a live countdown to each class, class status
states (upcoming / live now / completed / cancelled), join links, per-class payment
locking, and a four-tier "which day should this student land on" resume engine. On top of
that sit four content types per class — instructor **announcements**, **notes**,
**resources**, and **assignments with student file submission**.

*Outside scope because:* none of it appears in the requirements. It also directly replaces
two contracted items ("self-paced learning", "offline viewing") that no longer apply to a
scheduled-cohort product.
*Evidence:* `lib/feature/learn/` — 33 files, 5,010 lines; `course_module_model.dart`

### 5.2 Real-time course chat room — **Medium, ~2.5 days**
**NPR 5,500 – 7,000**

A live group chat inside each course: send, edit, delete, quote-reply, load-older
pagination, read markers, unread counts, member count, and instructor role badges. Polls
every 20 seconds and pauses when the screen is hidden to save battery.

*Outside scope because:* the requirements ask for "Q&A section with instructors" — an
asynchronous question board, which the forum (§5.3) already satisfies. A synchronous chat
room is a separate product surface.
*Evidence:* `lib/feature/chat/` — 16 files, 1,576 lines

### 5.3 Discussion forum layer above basic Q&A — **Medium, ~2.5 days**
**NPR 5,500 – 7,000**

The contracted Q&A (ask, answer, instructor replies) is delivered and billed as contracted.
Built *on top of it*: three thread types, upvoting on both threads and replies with
optimistic rollback, nested reply threading, accepted-answer marking with answer-first
ordering, a report/moderation flow with four reasons, Latest/Top/Unanswered server sorting,
type filter chips, debounced search, and pagination.

*Outside scope because:* "Q&A section with instructors" describes a question board. Voting,
moderation, sorting and search are community-platform features.
*Evidence:* `lib/feature/forum/` — 29 files, 3,374 lines

### 5.4 Push notification platform + real-time feed + deep-link engine — **Large, ~4.5 days**
**NPR 10,000 – 12,500**

The requirement is one line: "Notifications (new lectures, new services, updates)" — which
an in-app list satisfies completely. Delivered instead:

- **Firebase Cloud Messaging + Apple APNs**, end to end: permission flow, token lifecycle
  (register on sign-in, refresh, unregister on sign-out, retry on resume), and a
  background-isolate handler. On the iOS side this required the `aps-environment`
  entitlement, an APNs auth key generated and uploaded to both Firebase environment rows,
  and portal capability work — a chain where any one missing link means silence.
- **Android presentation layer**: a high-importance notification channel created in native
  Kotlin so class reminders surface as heads-up banners, a white-on-transparent status-bar
  icon regenerated at five densities (Android re-tints icon alpha, so a colour icon renders
  as a white square), and a brand tint colour.
- **A live SSE feed** — a hand-written Server-Sent Events client on raw byte streams, with
  1s→30s exponential-backoff reconnect and a full re-sync after every reconnect so nothing
  is lost while the connection was down.
- **A deep-link routing engine**: 364 lines resolving 35+ notification types to the exact
  destination screen, working from all three app states including a cold start from
  terminated, with a custom URL scheme registered on both platforms.
- **Inbox features**: unread badge, date grouping, a server-driven filter sheet, unread-only
  toggle, mark-all-read, pagination.
- **Diagnostic tooling**: an in-app inspector that explains in plain English why a given
  notification's tap goes nowhere, and a debug-only payload logger.

*Outside scope because:* the line names *what* to notify about, not push infrastructure,
real-time streaming, or cross-screen routing. Notification **preferences** are contracted
and are excluded from this package.
*Evidence:* `lib/feature/notification/` — 35 files, 4,731 lines; `MainActivity.kt`;
`Runner.entitlements`; 37 tests across 2 files

### 5.5 Pay-by-installment plans — **Medium, ~2 days**
**NPR 4,500 – 5,500**

Students can buy a course in instalments, each unlocking a portion of the classes. Includes
a plan picker with owned/free-trial badges, a computed "Save Rs. X" comparison against
buying piecemeal, an "you already own everything" terminal state, and a second checkout
entry point inside the player that offers only the instalment covering the class the
student just hit.

*Outside scope because:* "Easy course purchase and enrollment" and "multiple payment
options" describe *how you pay*, not a partial-purchase commercial model.
*Evidence:* `course_bundle_model.dart`, `payment_method_sheet.dart` (1,047 lines),
`payment_slot_section.dart`

### 5.6 Manual / QR payment with proof upload and admin review — **Medium, ~2 days**
**NPR 4,500 – 5,500**

A complete out-of-band payment workflow: the platform QR is fetched, the student uploads a
payment screenshot and the phone number paid from, an admin reviews out of band, and the
course CTA tracks the whole lifecycle ("Payment under review" → "Check payment status").

*Outside scope because:* "multiple payment options" means payment gateways. This is a
manual reconciliation workflow with image upload and an approval lifecycle — and it is
currently the **only** way a student can pay.
*Evidence:* `manual_checkout_cubit.dart`, `bill_image_preview.dart`

### 5.7 eSewa SDK vendoring, forking and patching — **Medium, ~1.5 days**
**NPR 3,500 – 4,000**

eSewa's mobile SDK could not be used as published. It was forked into the repository (75
tracked files), its Android Kotlin build configuration repaired, and its iOS framework
incompatibility diagnosed to the exact Swift and SDK version, with a documented restore
procedure rather than being silently left broken.

*Outside scope because:* integrating a payment gateway is contracted; repairing and
maintaining a fork of the vendor's SDK is not foreseeable work.
*Evidence:* `esewa_flutter_sdk/` (vendored package), `esewa_service.dart:36`

### 5.8 Checkout recovery and refund policy engine — **Medium, ~1.5 days**
**NPR 3,500 – 4,000**

A nine-state payment-verification machine with server-authoritative status polling on every
SDK callback, and **abandoned-order recovery** — when a checkout is interrupted, the app
finds the pending order and resumes it instead of dead-ending the student. Plus a
client-side refund eligibility engine with its own rules checklist, last-day urgency
notice, an "ineligible but visible" state that explains itself rather than hiding the
button, and an appeal-after-rejection carve-out. 14 dedicated unit tests.

*Outside scope because:* "Refund" is contracted and the basic request flow is billed as
contracted. The rules engine, the recovery machinery and their test suite are not.
*Evidence:* `checkout_cubit.dart`, `refund_policy.dart`, `test/refund_policy_test.dart`

### 5.9 In-app advertising and sponsored placements — **Medium, ~2 days**
**NPR 4,500 – 5,500**

An entire advertising module: an ad inventory fetched and cached in two tiers with time-based
throttling, six promo slots (three on Home, three on course detail), sponsored labelling on
every paid placement, a dedicated ad detail page that names the destination host before an
outbound tap, and defensive link-URL repair. Includes work to route around three broken
server query parameters that would otherwise have made published ads invisible. 55 tests.

*Outside scope because:* advertising appears nowhere in the requirements. It is a revenue
surface for the client, not a student feature.
*Evidence:* `lib/feature/advertisement/` — 18 files, 1,468 lines; `promo_carousel.dart`;
2 test files

### 5.10 Automated test suite — **Medium, ~3 days**
**NPR 6,500 – 8,500**

**19 test files, 9,876 lines, 328 test cases.** Covers checkout, refund policy, deep links,
Apple and Google sign-in, password change, account deletion, wishlist loading, review
writing, advertisements, transaction detail, network interceptor failure, and a 137-case UI
smoke suite. Several tests were written specifically to pin down bugs that had already
shipped once.

*Outside scope because:* the requirements document does not mention testing. This is
protective engineering that reduces the client's future regression cost.
*Evidence:* `test/`

### 5.11 Onboarding flow and guest browsing mode — **Small, ~1.5 days**
**NPR 3,500 – 4,000**

An animated first-run introduction, plus a one-time post-signup interest picker folded into
the router's redirect logic so it triggers exactly once and never again. Separately, a full
**guest mode** — the entire catalogue is browsable without an account, with auth gates on
the actions that need one and a shared "sign in to continue" component.

*Outside scope because:* "Option to set preferences" is a settings screen, not a gated
onboarding funnel. Guest browsing is not mentioned at all, and it touches routing, every
auth-gated screen and the session lifecycle.
*Evidence:* `lib/feature/onboarding/` — 1,885 lines; `login_required.dart`; `app_router.dart`

### 5.12 Crash reporting, app rename and signing diagnosis — **Small, ~1.5 days**
**NPR 3,500 – 4,000**

Three unbudgeted platform items: **Firebase Crashlytics** with global error capture and
release mapping upload so obfuscated crash traces stay readable; the **application rename
from Linking Dreams to Course Fisher**, carried through both native projects, both Firebase
registrations and ~15 source files, keeping the old deep-link scheme alive so URLs the
backend already minted still resolve; and diagnosing a **Google Sign-In signing collision**
where the machine's default debug key had already been registered against this package in a
Google Cloud project nobody controls — solved with a repository-local keystore and two
diagnostic scripts.

*Outside scope because:* crash reporting is not in the requirements; the rename was a
client-initiated change mid-project; the signing collision was unforeseeable.
*Evidence:* `crash_reporter.dart`, commit `05ba9ea`, `scripts/dev_signing_sha1.sh`

### 5.13 Backend specification and defect compensation — **Small, ~1.5 days**
**NPR 3,500 – 4,000**

The quote states backend/API development is **not included**. Nonetheless:

- **`docs/notifications_backend_contract.md`** — a 196-line, MUST-level payload specification
  written *for the client's backend team*, stating per notification type exactly which
  fields must be populated or the tap dead-ends. Written because the server was omitting
  them.
- **`docs/notifications_mobile.md`** (~3,000 words) and a standing gap register listing ~20
  fields the server does not send, with the JSON key aliases the app already accepts.
- **Client-side workarounds for server defects**: the featured rail filters in-app because
  there is no server filter; the ad module fetches the whole inventory and filters in memory
  to route around three broken query parameters; the review sheet scans the review list to
  substitute for a missing "have I reviewed this?" endpoint; the instructor profile merges
  responses because the endpoint returns no name or photo.

*Outside scope because:* the quote explicitly excludes backend work, and this is backend
analysis, specification, and compensation for server gaps.
*Evidence:* `docs/`, `CLAUDE.md` §7

---

## 6. Considered and deliberately **not** charged

Listed for transparency — each was examined and judged to be inside the contracted scope:

- **Design system, theme tokens and the 27-widget shared component library** — this is
  simply how the contracted app was built.
- **API client, dependency injection, routing, error handling, state management** — standard
  application architecture.
- **Sign in with Apple** — contracted (Apple ID is named in the requirements), despite the
  entitlement, portal and provisioning work being the expensive half.
- **Store submission documents** (listing copy, content rating, data safety, privacy policy
  draft, blocker analysis) — arguably part of the contracted "publishing to both stores",
  and conceded.
- **Explore tab, featured rail, instructor profile screen, announcements screen** — natural
  extensions of contracted discovery features.
- **Transaction list and detail screens** — contracted under "invoice and payment history".

---

## 7. Pricing

### Rate assumption — stated explicitly

The original quote of **NPR 70,000** (base) covers the contracted scope, which this audit
sizes at approximately **32 developer-days** of work. That implies a rate of about
**NPR 2,200 per developer-day**; including the NPR 20,000 revision buffer, about
**NPR 2,800 per developer-day**.

**All additional work below is priced at that same implied rate** — the client's own agreed
rate, not a market rate. No premium is applied.

### Additional work

| # | Work package | Size | Days | NPR |
|---|---|---|---|---|
| 5.1 | Live cohort class delivery system | Large | 5.0 | 11,000 – 14,000 |
| 5.4 | Push notifications, real-time feed, deep-link engine | Large | 4.5 | 10,000 – 12,500 |
| 5.10 | Automated test suite (328 tests) | Medium | 3.0 | 6,500 – 8,500 |
| 5.2 | Real-time course chat room | Medium | 2.5 | 5,500 – 7,000 |
| 5.3 | Discussion forum layer above basic Q&A | Medium | 2.5 | 5,500 – 7,000 |
| 5.5 | Pay-by-installment plans | Medium | 2.0 | 4,500 – 5,500 |
| 5.6 | Manual / QR payment with proof upload | Medium | 2.0 | 4,500 – 5,500 |
| 5.9 | In-app advertising and sponsored placements | Medium | 2.0 | 4,500 – 5,500 |
| 5.7 | eSewa SDK vendoring, forking and patching | Medium | 1.5 | 3,500 – 4,000 |
| 5.8 | Checkout recovery and refund policy engine | Medium | 1.5 | 3,500 – 4,000 |
| 5.11 | Onboarding flow and guest browsing mode | Small | 1.5 | 3,500 – 4,000 |
| 5.12 | Crash reporting, app rename, signing diagnosis | Small | 1.5 | 3,500 – 4,000 |
| 5.13 | Backend specification and defect compensation | Small | 1.5 | 3,500 – 4,000 |
| | **Gross additional work** | | **31.0** | **70,000 – 87,000** |

### Settlement options

**Option A — net settlement (recommended)**

| | NPR |
|---|---|
| Additional work delivered (§5) | 70,000 – 87,000 |
| Less: contracted items not delivered (§4, ~12–16 days) | (26,000 – 45,000) |
| **Net additional invoice** | **45,000 – 60,000** |
| *Suggested single figure* | **NPR 50,000** |

Under this option the outstanding contracted items in §4 are treated as settled — the
developer is not obliged to build certificates, Facebook login, the missing filters or the
trending rail.

**Option B — gross settlement with completion commitment**

| | NPR |
|---|---|
| Additional work delivered (§5) | **70,000 – 85,000** |
| *Suggested single figure* | **NPR 75,000** |

Under this option the full additional amount is invoiced, and the developer commits to
completing the genuinely-buildable outstanding items — completion certificates, price /
rating / level filters, the trending rail, PDF invoice download, Facebook login and the iOS
Google Sign-In configuration — within the existing contract, at no further charge. Items
blocked by the backend (profile photo upload, coupon validation, phone login, offline video)
remain out of scope until the server supports them.

**Option B is the stronger position** if the client values a finished product over a lower
invoice, and it removes the argument that work was left undone.

---

## 8. Internal notes — **DELETE THIS SECTION BEFORE SENDING**

**Your strongest items** (hardest for the client to dispute, put these first in conversation):

1. **§5.1 the cohort class system** — this is the clearest scope change on the project. The
   requirements describe a Udemy clone; you built a live-class platform. Ask the client
   *when* that decision was made and by whom. If it came from them (it almost certainly
   did), this package alone justifies the conversation.
2. **§5.9 advertising** — a revenue feature for *them*, appearing nowhere in the
   requirements. Zero student benefit, pure client benefit. Impossible to argue was implied.
3. **§5.6 manual/QR payments** — they asked for payment gateways. You built a manual
   reconciliation workflow, and it is currently the only way anyone can pay them money.
4. **§5.13 backend work** — the quote says backend is excluded in writing. You then wrote
   their backend team's specification. This one is in black and white.
5. **§5.12 the rename** — client-initiated mid-project change. Uncontroversial.

**Your weakest items** (expect pushback; be ready to trade them away):

- **§5.10 tests** — a client can say "quality is your job". True, but it is also 9,876 lines
  of work nobody asked for. Consider offering to halve this as a goodwill concession; it
  buys credibility for everything else.
- **§5.3 forum layer** — they did ask for Q&A, and the boundary between "Q&A" and "forum" is
  arguable. Hold the line on voting/moderation/search; concede if pressed.
- **§5.11 onboarding** — "option to set preferences" is genuinely close to this.

**Things you must not be caught out on** — they will find these if they look:

- **eSewa is commented out.** Only manual QR works today. If you bill for the eSewa
  integration (you should — it is finished and tested) you must volunteer *up front* that
  it is currently switched off and why. Do not let them discover it.
- **Google Sign-In does not work on iPhone.** The button is visible and cannot complete.
  Fix this before the meeting if you can — it is small — and then it is a non-issue.
- **Khalti is entirely absent**, and CLAUDE.md itself says the project is "eSewa / Khalti".
- **The Play listing advertises eSewa checkout** the app does not currently offer, and
  `data-safety.md` still states account deletion does not exist when it does. Fix both
  before this document goes out; they are five-minute edits that would otherwise undermine
  the "store package delivered" claim.
- **Offline viewing and certificates are the two items they are most likely to raise.**
  Offline viewing you can defend on architecture (their backend serves YouTube links, not
  files — you cannot download what you do not host). **Certificates you cannot defend** —
  the endpoints exist and are documented and you did not build it. Lead with an offer to
  build it; do not wait to be asked.

**Apple guideline 3.1.1 is the elephant.** The app sells in-app-consumed digital content and
charges via manual QR. Apple does not permit this and will reject it. That is a business
problem for the client, not a code defect — but it means "publishing to the Apple App Store"
may never complete regardless of what you do. Raise it as a risk *now*, in writing, so it
cannot later be characterised as an undelivered contracted item.

**Framing advice.** The original NPR 70,000–90,000 was a very aggressive price for this
scope — roughly NPR 2,200/day, well below a Nepal market rate for this work. Do not make
that argument in the invoice; it reads as regret about your own quote and invites a
renegotiation of the whole contract. Price the extras at the client's own implied rate
(§7), which is generous to them and very hard to argue with, and save the rate conversation
for the *next* engagement.
