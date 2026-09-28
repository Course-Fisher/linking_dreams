# Course Fisher — Web Frontend Build Brief

**One document, everything needed to build the Course Fisher website.**

This is the complete specification and build brief for a web frontend that
reproduces the Course Fisher Flutter app and, unlike the iOS app, **can sell
courses**. It was written by reading the production Flutter source line by line —
every screen, cubit, service, model and route — and cross-checking each claim
against the backend API documents. Nothing in it is aspirational unless it is
explicitly labelled as such.

| | |
| --- | --- |
| **Product** | Course Fisher — cohort-based online course marketplace, Nepal |
| **Backend** | NestJS + Better Auth, `https://api.coursefisher.com` (dev `http://localhost:3000`) |
| **Existing client** | Flutter app (iOS + Android), 454 Dart files, 15 feature modules |
| **Existing web** | Admin/instructor dashboard at `dashboard.coursefisher.com` — **out of scope** |
| **This brief covers** | The student-facing public website: full app parity **plus** web checkout |
| **Currency** | Nepalese Rupee, displayed `Rs.` |
| **Brand primary** | Pink `#E91E64` |

---

## What we are asking for

A production web application that does two things:

1. **Parity.** Every screen, flow, state and API call the mobile app has, on the
   web — catalog, course detail, the classroom, forum, chat, notifications,
   wishlist, My Learning, profile.
2. **Selling.** The website must be able to take payment and enrol a student.
   This is the reason the project exists: the iOS app **cannot** sell. Apple
   guideline 3.1.1 forbids its payment mechanism (it names QR codes explicitly),
   so every purchase entry point in the app is gated off on iOS and macOS and the
   student is shown *"This course isn't available for enrolment in the app right
   now."* The website is where money changes hands.

Treat the payments chapter as the critical path. A beautiful catalog that cannot
complete a purchase does not solve the problem we have.

### Scope decision: manual bank-QR only, for now

**Build the manual bank-QR checkout. Do not build the eSewa gateway path.**

This is a deliberate scope decision by the product owner, and it is good news for
the schedule: manual QR involves **no payment-gateway redirect**, so it needs
**zero backend changes** and carries none of eSewa's return-URL problems. It is
also the only method currently live in the mobile app — the eSewa row is commented
out of the app's payment sheet and manual is the default.

eSewa is still fully documented in *Enrolment, Payments, Transactions & Refunds*,
because the backend already supports it and it is the obvious phase-two addition.
Read that material as reference, not as work in this scope. Where eSewa imposes a
requirement that manual QR does not — a hosted-form submission, a gateway return
route, an authoritative status poll — that requirement **does not apply to this
build**. Build the manual flow on its own terms.

---

## How to use this document

- **Read the first three parts before writing any code**: *Start Here* (product,
  glossary, entity model, route map), *Architecture & API Foundation* (auth
  transport, error taxonomy, endpoint index), and *Enrolment, Payments,
  Transactions & Refunds*.
- Each subsequent part is a **self-contained chapter for one surface**. Assign
  them to whoever builds that surface. They are peers; they cross-reference by
  part number.
- *Web Build Spec* is the engineering plan — stack, project structure, auth on the
  web, rendering strategy, SEO, accessibility, deployment, and a phased delivery
  plan. Start there once the domain chapters have been skimmed.
- *Backend Requests & Open Questions* is the list to send the backend team. Some
  items block checkout. Send it on day one, not in week three.
- The final part is a **paste-ready prompt set for an AI coding agent**, one prompt
  per milestone, if the team wants to accelerate with Claude Code / Cursor / v0.
  It is optional and additive — the brief stands on its own without it.

### Notation used throughout

| Marker | Meaning |
| --- | --- |
| *(plain statement)* | Verified behaviour of the shipping app or a documented API contract. Build it exactly as written. |
| **Recommendation** | A web-specific proposal, not existing app behaviour. Yours to accept, change, or reject. |
| **UNVERIFIED** | Nobody has confirmed this. Do not guess — raise it. Every instance is collected in *Backend Requests & Open Questions*. |
| **P0 / P1 / P2** | P0 blocks the web build · P1 degrades it · P2 nice to have. |

---

## Read this before you write a line of checkout code

Seven facts that are each one wrong assumption away from a week of rework. Every
one was verified directly against the Flutter source.

1. **Course detail is `GET /courses/:id/preview`, not `GET /courses/:id`.** The
   preview payload is the whole marketing page — sections with lessons,
   instructors, the rating breakdown — plus `myEnrollmentStatus` for the signed-in
   caller. `GET /courses/:id` exists but is not what the detail page uses.

2. **Manual checkout sends `provider: "manual"`, and the response has no payment
   object.** `POST /enrollments/intent { courseId, mode: "full", provider: "manual" }`
   answers with a `transaction` — the order — and **no `payment` field at all**.
   There is no gateway form, no redirect, no SDK. Do not go looking for one; the
   presence of `payment` is what distinguishes a gateway flow, and manual never
   has it. The order's `transaction.id` is what the rest of the flow hangs off.

3. **The whole flow is five steps, and step 3 happens outside your app.**

   ```
   1. POST /enrollments/intent   { courseId, mode:"full"|bundleIds:[…], couponCode?, provider:"manual" }
                                 → { transaction, status:"pending", isFree:false }
   2. GET  /settings/payment-qr  → { paymentQrImageUrl }          ← show this to the student
   3. …the student pays from their banking / wallet app, off-site…
   4. POST /transactions/:id/payment-proof   (multipart: phoneNumber, file)
                                 → the updated transaction, still status "pending"
   5. …a staff member approves it in the admin dashboard, out of band…
   ```

   Submitting proof is **not** payment confirmation. The transaction stays
   `pending` after step 4. Your UI must say so plainly.

4. **Access is granted by a human, elsewhere, and you find out by re-reading the
   course.** There is no status endpoint for manual payments — `GET /payments/:provider/status/:ref`
   belongs to the gateway path and does not apply here. The site learns that a
   payment was approved from **`myEnrollmentStatus` on `GET /courses/:id/preview`**,
   which moves `payment_pending` → `active` (or the enrolment simply appears).
   Build a *"Check payment status"* affordance that re-fetches the course. Never
   unlock anything client-side.

5. **409 recovery is the main path, not an edge case.** A student who starts
   checkout and comes back later — new tab, next day, different device — hits
   `POST /enrollments/intent` again and gets **`409`**, and the 409 body does **not**
   contain the transaction id. Recover it: `GET /transactions?status=pending`, take
   the first row whose `courseId` matches and whose `status` is `pending`, then
   `GET /transactions/:id`. If that row already has a `paymentProofUrl`, skip the
   upload form entirely and show "under review". Skip this and a returning student
   is permanently stuck re-clicking Enrol and getting an error. A `409` with no
   matching pending row means "already enrolled" — re-check the course instead.

6. **Rejection is not terminal.** Staff can reject a proof: `status` becomes
   `failed` and `adminRemarks` carries the reason. Show the reason, and let the
   student start a **fresh `intent`** — that is the documented retry for manual,
   not `POST /payments/:provider/initiate` (which is the gateway's retry and is
   irrelevant here).

7. **Every file URL on a transaction is signed and time-limited.**
   `paymentProofUrl`, `billImage`, `invoiceImage` and `contactPhone` expire. Never
   cache them, never persist them in your own store, never put them in a static
   build — re-fetch the transaction each time the view opens.

8. **`mode: "free"` is not a discount.** A wholly free course (Rs. 0) returns
   `isFree: true` with no `payment` object — unlock immediately. But `mode: "free"`
   on a *paid* course grants **free-tier** access only: free sections and previews,
   everything else locked, and a locked section leads straight back to a purchase.
   Do not use it as a shortcut past checkout.

Two more that cost an afternoon each rather than a week:

- Paginated list endpoints answer `{ data, page, limit, hasMore }` — there is **no
  `total`**. Build infinite scroll or "load more", never a page-count.
- Money arrives as **decimal strings** (`"1125.00"`), not numbers. Parse
  deliberately and format through one shared helper so `Rs.` output matches the
  app everywhere.

---

## What "done" means

- Every route in the route map renders, with correct auth gating, on mobile and
  desktop widths.
- A signed-out visitor can find a course through search or category browse, read
  its full detail page server-rendered, and see it indexed by Google.
- A new user can sign up, verify by email OTP, and sign in — including with Google.
- A student can enrol in a free course, and **complete a paid purchase by manual
  bank-QR** — QR shown, proof uploaded, "under review" state, approval reflected
  on the course page — including the interrupted-then-resumed case (the `409`
  recovery) and the rejected-then-retried case.
- An enrolled student can work through the classroom: modules, lessons, notes,
  resources, assignments, progress, live-class join.
- Forum, chat, notifications (list + live SSE feed), wishlist, My Learning,
  profile and preferences all function.
- No price, discount validity, or access decision is ever computed in the browser.
- The design tokens match the app exactly: pink `#E91E64` primary, Inter for UI,
  Lora for hero headlines, 4px interactive radius, **0px radius on all media**.

---

## Provenance

Generated from the Flutter codebase at commit `8d912ab` (branch `ios_pay_blocker`)
together with the backend references `docs/student_api.md`, `docs/payment_api.md`,
`docs/payment_api_2.md`, `docs/notifications_mobile.md` and
`docs/notifications_backend_contract.md`. Where those documents disagree with the
shipping app, the app's actual behaviour is documented and the discrepancy is
recorded in *Backend Requests & Open Questions*.

---

## Contents

- [Part 0 — Architecture & API Foundation](#part-0-architecture-api-foundation)
  - [Scope](#scope)
  - [1. Runtime configuration](#1-runtime-configuration)
  - [2. The HTTP client](#2-the-http-client)
  - [3. Auth transport](#3-auth-transport)
  - [4. Request & response envelope conventions](#4-request-response-envelope-conventions)
  - [5. The Failure taxonomy](#5-the-failure-taxonomy)
  - [6. `Result<T>` and consumption patterns](#6-resultt-and-consumption-patterns)
  - [7. Cubits, `safeEmit`, and the web equivalent](#7-cubits-safeemit-and-the-web-equivalent)
  - [8. Dependency-injection graph](#8-dependency-injection-graph)
  - [9. Connectivity, retries, caching and what the user sees](#9-connectivity-retries-caching-and-what-the-user-sees)
  - [10. Error reporting and logging](#10-error-reporting-and-logging)
  - [11. Master endpoint index](#11-master-endpoint-index)
  - [12. Backend gaps, traps and rules the web build must obey](#12-backend-gaps-traps-and-rules-the-web-build-must-obey)
  - [13. Open questions and UNVERIFIED items](#13-open-questions-and-unverified-items)
- [Part 1 — Auth, Session & Account](#part-1-auth-session-account)
  - [Scope](#scope-1)
  - [1. Wire basics — base URL, headers, token capture](#1-wire-basics-base-url-headers-token-capture)
  - [2. Endpoint inventory — defined vs. actually called](#2-endpoint-inventory-defined-vs-actually-called)
  - [3. Endpoint reference — requests and responses](#3-endpoint-reference-requests-and-responses)
  - [4. Data models — `AuthUser`, `AuthSession`, `StudentModel`](#4-data-models-authuser-authsession-studentmodel)
  - [5. Session storage and caches](#5-session-storage-and-caches)
  - [6. Session lifecycle state machine](#6-session-lifecycle-state-machine)
  - [7. The router redirect guard](#7-the-router-redirect-guard)
  - [8. Guest mode and login gates](#8-guest-mode-and-login-gates)
  - [9. Screen specs — the auth flow](#9-screen-specs-the-auth-flow)
  - [10. Social sign-in: Google and Apple (and the web equivalents)](#10-social-sign-in-google-and-apple-and-the-web-equivalents)
  - [11. Profile](#11-profile)
  - [12. Learning preferences](#12-learning-preferences)
  - [13. Account deletion](#13-account-deletion)
  - [14. Onboarding tour](#14-onboarding-tour)
  - [15. Validation rules — every field, every form](#15-validation-rules-every-field-every-form)
  - [16. Error codes and user-facing copy](#16-error-codes-and-user-facing-copy)
  - [17. Backend gaps and UNVERIFIED items](#17-backend-gaps-and-unverified-items)
  - [18. Rules the web build must obey](#18-rules-the-web-build-must-obey)
- [Part 2 — Catalog — Home, Explore, Search, Categories, Instructors](#part-2-catalog-home-explore-search-categories-instructors)
  - [1. Surfaces, routes and ownership](#1-surfaces-routes-and-ownership)
  - [2. Endpoint inventory](#2-endpoint-inventory)
  - [3. Endpoint reference — requests and responses](#3-endpoint-reference-requests-and-responses-1)
  - [4. Envelopes, pagination, errors and timeouts](#4-envelopes-pagination-errors-and-timeouts)
  - [5. CourseModel — the complete field table](#5-coursemodel-the-complete-field-table)
  - [6. Derived values computed on the client](#6-derived-values-computed-on-the-client)
  - [7. Supporting models](#7-supporting-models)
  - [8. Card anatomy](#8-card-anatomy)
  - [9. Home page composition, in order](#9-home-page-composition-in-order)
  - [10. Home vertical-space rules (two rules, both load-bearing)](#10-home-vertical-space-rules-two-rules-both-load-bearing)
  - [11. Home state machine, caching and refresh](#11-home-state-machine-caching-and-refresh)
  - [12. Explore tab](#12-explore-tab)
  - [13. Search screen](#13-search-screen)
  - [14. Instructor profile](#14-instructor-profile)
  - [15. Permissions, gating and guest behaviour](#15-permissions-gating-and-guest-behaviour)
  - [16. Design tokens used by this surface](#16-design-tokens-used-by-this-surface)
  - [17. Traps checklist — do not "fix" these](#17-traps-checklist-do-not-fix-these)
  - [18. Backend gaps](#18-backend-gaps)
  - [19. Notes for the web build](#19-notes-for-the-web-build)
- [Part 3 — Course Detail, Curriculum, Reviews, Announcements, Resources](#part-3-course-detail-curriculum-reviews-announcements-resources)
  - [Scope](#scope-2)
  - [1. Routes and entry points](#1-routes-and-entry-points)
  - [2. Endpoint inventory](#2-endpoint-inventory-1)
  - [3. How the page loads (CourseDetailCubit)](#3-how-the-page-loads-coursedetailcubit)
  - [4. Endpoint reference with examples](#4-endpoint-reference-with-examples)
  - [5. Model field tables](#5-model-field-tables)
  - [6. Derived values and formatters](#6-derived-values-and-formatters)
  - [7. The course detail page, top to bottom](#7-the-course-detail-page-top-to-bottom)
  - [8. Access state, `hasPurchased`, and the CTA](#8-access-state-haspurchased-and-the-cta)
  - [9. Modules and bundles](#9-modules-and-bundles)
  - [10. Sections and lessons sub-pages](#10-sections-and-lessons-sub-pages)
  - [11. Reviews](#11-reviews)
  - [12. Announcements](#12-announcements)
  - [13. Resources](#13-resources)
  - [14. Promo and ad slots on this page](#14-promo-and-ad-slots-on-this-page)
  - [15. State machines, consolidated](#15-state-machines-consolidated)
  - [16. Edge cases and traps the web build must obey](#16-edge-cases-and-traps-the-web-build-must-obey)
  - [17. Backend gaps](#17-backend-gaps)
  - [18. Web-specific additions](#18-web-specific-additions)
- [Part 4 — Enrolment, Payments, Transactions, Refunds — and Web Checkout](#part-4-enrolment-payments-transactions-refunds-and-web-checkout)
  - [Scope](#scope-3)
  - [1. The three-record model — enrolments, transactions, payments](#1-the-three-record-model-enrolments-transactions-payments)
  - [2. Endpoint inventory](#2-endpoint-inventory-2)
  - [3. Auth, conventions, and error shapes](#3-auth-conventions-and-error-shapes)
  - [4. `POST /enrollments/intent` — the single entry point to checkout](#4-post-enrollmentsintent-the-single-entry-point-to-checkout)
  - [5. Access tiers, and what `mode` actually buys](#5-access-tiers-and-what-mode-actually-buys)
  - [6. Payment method A — eSewa](#6-payment-method-a-esewa)
  - [7. Payment method B — manual / bank-QR](#7-payment-method-b-manual-bank-qr)
  - [8. Payment method C — Khalti](#8-payment-method-c-khalti)
  - [9. Installment bundles, and the checkout sheet](#9-installment-bundles-and-the-checkout-sheet)
  - [10. Idempotency, 409 recovery, and resuming an interrupted checkout](#10-idempotency-409-recovery-and-resuming-an-interrupted-checkout)
  - [11. Transactions — list, detail, and the by-course addressing variant](#11-transactions-list-detail-and-the-by-course-addressing-variant)
  - [12. Invoices, receipts, bills and proof images](#12-invoices-receipts-bills-and-proof-images)
  - [13. Refunds](#13-refunds)
  - [14. Money formatting](#14-money-formatting)
  - [15. Enrolments — history, detail, status changes](#15-enrolments-history-detail-status-changes)
  - [16. The purchase gate — `inAppPurchasesAvailable`](#16-the-purchase-gate-inapppurchasesavailable)
  - [17. Permissions and gating matrix](#17-permissions-and-gating-matrix)
  - [18. Notifications that land on a payment](#18-notifications-that-land-on-a-payment)
  - [19. Payments on the website — design guidance](#19-payments-on-the-website-design-guidance)
  - [20. Compliance note](#20-compliance-note)
  - [21. Backend gaps and open questions](#21-backend-gaps-and-open-questions)
- [Part 5 — The Classroom: Learn Screen, Modules, Quizzes, Assignments, Attendance](#part-5-the-classroom-learn-screen-modules-quizzes-assignments-attendance)
  - [Scope](#scope-4)
  - [1. Implementation matrix — what exists, what does not](#1-implementation-matrix-what-exists-what-does-not)
  - [2. Route, entry points and access control](#2-route-entry-points-and-access-control)
  - [3. Endpoint inventory](#3-endpoint-inventory)
  - [4. Load order and the request fan-out](#4-load-order-and-the-request-fan-out)
  - [5. `LearnCubit` state machine](#5-learncubit-state-machine)
  - [6. The modules feed — `GET /courses/:courseId/modules`](#6-the-modules-feed-get-coursescourseidmodules)
  - [7. Module detail — `GET /courses/:courseId/modules/:moduleId` and the merge rules](#7-module-detail-get-coursescourseidmodulesmoduleid-and-the-merge-rules)
  - [8. Which day opens — the auto-selection algorithm](#8-which-day-opens-the-auto-selection-algorithm)
  - [9. The day strip](#9-the-day-strip)
  - [10. The class hero card](#10-the-class-hero-card)
  - [11. The class countdown](#11-the-class-countdown)
  - [12. Slot cards and `POST .../respond`](#12-slot-cards-and-post-respond)
  - [13. The payment slot and in-classroom checkout](#13-the-payment-slot-and-in-classroom-checkout)
  - [14. Locked classes and the unlock path — bundles](#14-locked-classes-and-the-unlock-path-bundles)
  - [15. Per-module content — `ModuleContentCubit`](#15-per-module-content-modulecontentcubit)
  - [16. Notes](#16-notes)
  - [17. Resources](#17-resources)
  - [18. Announcements](#18-announcements)
  - [19. Assignments and submissions](#19-assignments-and-submissions)
  - [20. Progress](#20-progress)
  - [21. Course Content mode — the curriculum](#21-course-content-mode-the-curriculum)
  - [22. The "Course content" picker sheet](#22-the-course-content-picker-sheet)
  - [23. Media playback](#23-media-playback)
  - [24. HTML rendering](#24-html-rendering)
  - [25. Quizzes — not implemented](#25-quizzes-not-implemented)
  - [26. Live classes, sessions and attendance — not implemented](#26-live-classes-sessions-and-attendance-not-implemented)
  - [27. Q&A `/questions` — not implemented](#27-qa-questions-not-implemented)
  - [28. Lesson progress — not implemented](#28-lesson-progress-not-implemented)
  - [29. Layout, spacing and motion tokens](#29-layout-spacing-and-motion-tokens)
  - [30. Complete copy inventory](#30-complete-copy-inventory)
  - [31. Edge cases and traps the web build must obey](#31-edge-cases-and-traps-the-web-build-must-obey)
  - [32. Backend gaps](#32-backend-gaps)
- [Part 6 — My Learning, Enrolments, Wishlist & Certificates](#part-6-my-learning-enrolments-wishlist-certificates)
  - [Scope](#scope-5)
  - [1. Surfaces, routes and ownership](#1-surfaces-routes-and-ownership-1)
  - [2. Endpoint inventory — defined vs. actually called](#2-endpoint-inventory-defined-vs-actually-called-1)
  - [3. `GET /enrollments/history` — request, envelope, real response](#3-get-enrollmentshistory-request-envelope-real-response)
  - [4. `EnrollmentModel` — complete field tables](#4-enrollmentmodel-complete-field-tables)
  - [5. Values the client derives from an enrolment](#5-values-the-client-derives-from-an-enrolment)
  - [6. The My Learning screen, top to bottom](#6-the-my-learning-screen-top-to-bottom)
  - [7. `MyLearningCubit` — state machine, filters, refresh](#7-mylearningcubit-state-machine-filters-refresh)
  - [8. Rating a finished enrolment](#8-rating-a-finished-enrolment)
  - [9. Wishlist endpoints — requests, responses, and the four shapes the parser accepts](#9-wishlist-endpoints-requests-responses-and-the-four-shapes-the-parser-accepts)
  - [10. `WishlistItemModel` — field table and key precedence](#10-wishlistitemmodel-field-table-and-key-precedence)
  - [11. `WishlistCubit` — the app-wide store, session binding, optimistic toggle, rollback](#11-wishlistcubit-the-app-wide-store-session-binding-optimistic-toggle-rollback)
  - [12. The wishlist heart — where it appears, how it animates, the guest path](#12-the-wishlist-heart-where-it-appears-how-it-animates-the-guest-path)
  - [13. The Wishlist screen, top to bottom](#13-the-wishlist-screen-top-to-bottom)
  - [14. Certificates — what exists today, and what the web should build](#14-certificates-what-exists-today-and-what-the-web-should-build)
  - [15. Permissions and gating matrix](#15-permissions-and-gating-matrix)
  - [16. Design tokens used by these surfaces](#16-design-tokens-used-by-these-surfaces)
  - [17. Copy index — every user-visible string on these surfaces](#17-copy-index-every-user-visible-string-on-these-surfaces)
  - [18. Traps checklist — do not "fix" these](#18-traps-checklist-do-not-fix-these)
  - [19. Backend gaps](#19-backend-gaps)
  - [20. Recommendations for the web build](#20-recommendations-for-the-web-build)
  - [21. UNVERIFIED items](#21-unverified-items)

---

## Part 0 — Architecture & API Foundation

### Scope

This document specifies the **transport layer** that every other document in
this set sits on: the base URL and timeouts, how the bearer token is obtained
and stored and exactly when it is written and cleared, the shape of every
request and response envelope, the complete error taxonomy with the exact
user-facing string for each variant, the `Result` / cubit contract that all
feature state machines follow, the full dependency graph of services and state
containers, offline and retry behaviour, and a master index of **every**
endpoint the mobile app calls. It does not specify individual screens or
features — each sibling document in `docs/web/` does that for its own domain —
but every one of them assumes the rules below. Read this first, implement it
once, and every feature doc becomes a description of *which* endpoints to call
and *what* to draw.

Everything here is derived from the Flutter app's source (paths cited in
parentheses are provenance only; the behaviour is restated in full so this file
stands alone). Where the repository does not answer a question it is marked
`UNVERIFIED`.

### 1. Runtime configuration

There is exactly one configuration object, initialised once at startup and read
through a static singleton (`lib/config/env/app_config.dart`). It is
**hard-coded** — there is no `.env`, no `--dart-define`, no build flavour. Every
value below is already committed to the repository; nothing is redacted here
because nothing is secret in the repo either.

| Field | Value | Notes |
|---|---|---|
| `baseUrl` | `https://api.coursefisher.com` | No trailing slash. All relative paths in this document are appended to it verbatim. |
| `connectTimeout` | `Duration(minutes: 3)` = **180 000 ms** | Time allowed to establish the TCP/TLS connection. |
| `receiveTimeout` | `Duration(minutes: 3)` = **180 000 ms** | Idle gap allowed between received bytes. |
| `sendTimeout` | **not set** (null) | No send timeout is enforced. A stalled upload hangs until the OS gives up. |
| `enableLogging` | `kDebugMode` (true in debug, false in release) | Gates both the HTTP logger and `AppLogger`. |
| `isProduction` | `kReleaseMode` | Currently read by nothing on the request path. |
| `googleServerClientId` | `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com` | Audience the Google ID token must be minted for. |
| `googleIosClientId` | `null` | iOS uses the plist-provided client id. |
| `esewaClientId` | `JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R` | eSewa SDK (mobile only; see the payments sibling doc). |
| `esewaSecretId` | `BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==` | Same. |

Access rules in code, worth mirroring on the web so that "config not ready" is
never a crash:

- `AppConfig.init()` must be called before anything reads config. It is the
  **first** statement inside the app's bootstrap, before Firebase, before DI.
- `AppConfig.instance` asserts `_instance != null` with the message
  `AppConfig.init() must be called before use.`
- `AppConfig.maybeInstance` returns null instead of asserting. The logger uses
  this form deliberately (`AppConfig.maybeInstance?.enableLogging ?? false`) so
  that logging during very early startup or in tests is simply *off* rather
  than throwing.

#### Dev URL

`docs/student_api.md` and `docs/payment_api_2.md` both document the development
host as **`http://localhost:3000`**. The app's `AppConfig` does **not** contain
it — there is only the production URL. A web build should take the base URL from
an environment variable defaulting to `https://api.coursefisher.com`, with
`http://localhost:3000` as the documented local value.

#### Auth mount point

Auth is served by [Better Auth](https://www.better-auth.com/) mounted under
**`/api/auth/*`**. Everything else is rooted directly at the host (`/courses`,
`/students/me`, …) — there is **no `/api` prefix** on the non-auth API
(`lib/core/network/api_endpoints.dart`). This asymmetry is real and must be
reproduced exactly.

---

### 2. The HTTP client

One client instance wraps the whole API surface
(`lib/core/network/api_client.dart`). No feature ever talks to HTTP directly;
each feature has a *service* that calls this client and returns a
`Result<T>` (see §6).

#### 2.1 Base request options

```
baseUrl:        https://api.coursefisher.com
connectTimeout: 180000 ms
receiveTimeout: 180000 ms
contentType:    application/json
responseType:   json
validateStatus: 200 ≤ status < 300   (library default — everything else throws)
listFormat:     multi                (library default — see §4.5)
```

`contentType: application/json` is the default for every request; when a body is
`FormData` (multipart upload) the library replaces it with
`multipart/form-data; boundary=…` automatically. The only multipart request in
the app is `POST /transactions/:id/payment-proof`.

#### 2.2 Interceptor stack, in order

The order is load-bearing. Reproduce it.

| # | Interceptor | Present when | Responsibility |
|---|---|---|---|
| 1 | **Connectivity guard** | a connectivity service was supplied | Rejects the request *before it leaves the process* if the device is offline. |
| 2 | **Auth interceptor** | a token store was supplied | Attaches `Authorization: Bearer …`, captures `set-auth-token` from responses, detects a dead session on 401. |
| 3 | **Pretty HTTP logger** | `kDebugMode && enableLogging` | `requestHeader: true, requestBody: true, responseHeader: false, responseBody: true, error: true, compact: true, maxWidth: 120`. |
| 4 | **Debug-deck network recorder** | `kDebugMode && DebugTools.enabled` | In-app network inspector. Added last so it records the fully decorated request. Absent from release builds. |

Two consequences of the ordering that the web build must preserve:

- **An offline request never reaches the auth interceptor or the logger.** It is
  rejected at step 1, so no token is read and nothing is logged.
- **A rejection from an `onRequest` hook does not run the later interceptors'
  error hooks.** (The library's `handler.reject(error)` defaults
  `callFollowingErrorInterceptor` to `false`.) So an offline failure, or a
  failure of the token store itself, can never trigger the session-expiry
  teardown in step 2 — which is correct: being offline is not being signed out.

#### 2.3 The five request methods

Every method takes a `parser` callback and returns `Result<T>`; none of them
throw.

| Method | Accepts | Notes |
|---|---|---|
| `get(path, {queryParameters, parser, cancelToken})` | query | |
| `post(path, {data, queryParameters, parser, cancelToken})` | body + query | |
| `put(path, {data, parser, cancelToken})` | body | **No query parameter support.** |
| `patch(path, {data, queryParameters, parser, cancelToken})` | body + query | |
| `delete(path, {data, parser, cancelToken})` | body | **No query parameter support.** A body on DELETE is supported but currently unused. |

The single execution path is:

```dart
try {
  final response = await send();
  return Result.success(parser(response.data));
} catch (e) {
  return Result.failure(mapErrorToFailure(e));
}
```

Three properties follow, all deliberate:

1. **The parser runs inside the `try`.** A parse error is therefore not an
   exception the caller has to handle — it becomes a `Failure` exactly like a
   500 would. On the web, wrap deserialisation inside the same try/catch as the
   fetch, never outside it.
2. **Anything at all can be thrown and it still becomes a `Failure`** — HTTP
   errors, JSON shape errors, programming errors.
3. **A parser may throw a `Failure` directly and it passes through untouched**
   (the mapper's first case is `Failure f => f`). This is how
   `GET /api/auth/get-session` turns a 200-with-no-user into an
   *unauthorized* failure rather than a generic one (§3.6).

#### 2.4 Cancellation

Cancel tokens are plumbed through every method but are used in exactly one
place: the notifications SSE stream, which cancels its token on disconnect. No
screen cancels a request on unmount — the app instead relies on `safeEmit`
(§7). A web build has a better option (`AbortController`) and should use it, but
must still implement the unmount guard, because a cancel and an unmount are not
the same event.

#### 2.5 Timeout summary

| Operation | Bound | Source |
|---|---|---|
| Connect | 180 s | `AppConfig.connectTimeout` |
| Receive (per idle gap) | 180 s | `AppConfig.receiveTimeout` |
| Send | none | not configured |
| SSE receive | **disabled** (`Duration.zero`) | the stream is idle by design between 25 s heartbeats; the app-wide receive timeout would kill it |
| Secure-storage token read | 3 s per attempt, 2 attempts, 150 ms apart | `SecureTokenStorage` |
| Secure-storage user-cache read | 3 s | `SecureAuthUserCache` |
| Secure-storage delete | 3 s | `SecureTokenStorage._delete` |
| Connectivity DNS probe | 2 s | `ConnectivityServiceImpl` |
| Sign-out server revoke | 5 s, then continue regardless | `AuthServiceImpl._revokeTimeout` |
| Native Google sign-out | 5 s, then continue regardless | same |

Three minutes is a very long connect timeout for a browser. It is what the app
ships, and it exists so a slow Nepali mobile connection is not cut off
mid-request. **NOTE (web-side design choice):** a web client should keep the
receive timeout generous but may lower the connect timeout — a browser tab shows
a spinner, and 180 s of spinner reads as a broken page. Whatever you pick, the
timeout must map to the same `timeout` failure variant so the copy stays
consistent.

---

### 3. Auth transport

#### 3.1 The credential, and where it comes from

The session credential is an **opaque bearer token string** issued by Better
Auth. It is delivered **two ways on the same response**, and both must be
handled:

1. **The `set-auth-token` response header.** Any response from any endpoint may
   carry it. This is the authoritative copy.
2. **The response body's `token` field**, on the sign-in / sign-up /
   verify-email / change-password responses.

The app prefers the header and falls back to the body. The precise algorithm
(`ApiInterceptor.onResponse` plus `AuthServiceImpl._authenticate`) is:

```
1. read the currently stored token            → tokenBefore
2. send the auth request
3. (interceptor) if the response has a non-empty `set-auth-token` header:
       await store.write(header)
4. on success, read the stored token again    → tokenAfter
5. if tokenAfter != tokenBefore:
       the header was captured — it is authoritative; do nothing more
   else if body.token is non-empty:
       await store.write(body.token)
   else:
       log "No token in <path> body" and carry on
```

Step 5's third branch is *not* always an error: `POST /api/auth/sign-up/email`
legitimately returns `token: null` because email verification is mandatory and
the session is only minted by `POST /api/auth/email-otp/verify-email`.

#### 3.2 Where the token is stored

On mobile: the platform keychain / keystore (`flutter_secure_storage`) under the
key **`session_token`**, mirrored in memory (`SecureTokenStorage`). The store
exposes four operations — `read()`, `write(token)`, `clear()`, `clearAll()` —
and has three hardening behaviours worth copying in spirit:

- **Single-flight reads.** At cold start the session bootstrap and the router
  guard both ask for the token in the same instant. Without de-duplication each
  spawned its own platform read, and concurrent first-reads are exactly where
  the plugin flakes: one caller got the token, another got a transient `null`,
  and a signed-in user briefly looked signed out.
- **One retry, 150 ms apart, 3 s deadline each.** A transient `null` here signs
  the user out, so it is worth a second look — but only one, so a genuinely
  broken store still resolves instead of holding the splash screen hostage. A
  missed deadline resolves as "no token", which is recoverable; never leaving
  the splash is not.
- **A stale read never clobbers a fresh write.** If a `write()` or `clear()`
  landed while a read was in flight, the read discards its disk snapshot and
  returns the newer in-memory value.
- **Writes are verified.** After writing, the value is read back and compared;
  a mismatch is logged as `Token write did NOT persist!`.
- **Deletes swallow their errors.** Both `clear()` and `clearAll()` are on the
  sign-out path, where the caller has already decided the session is over. An
  unguarded platform failure used to escape all the way out of sign-out,
  aborting the rest of it — and because the in-memory copy is dropped first,
  leaving the app signed out while the token stayed on disk for the next launch
  to find. It is swallowed instead: this session is genuinely signed out either
  way, and a token that survives on disk is reconciled at next launch by
  `get-session`.

`clear()` removes only `session_token`. `clearAll()` wipes the whole secure
namespace and is what the explicit sign-out path uses.

A second key, **`session_user`**, holds the last resolved profile as JSON
(`SecureAuthUserCache`, 3 s read deadline). Its purpose: the token answers *"is
this device signed in?"* (a local read) while `get-session` answers *"who is
it?"* (a network round-trip that can fail or hang). Caching the profile lets the
app enter the signed-in UI immediately with a real name and avatar and reconcile
afterwards, instead of blocking the splash on a request that may never land. A
corrupt or unreadable cache is treated as "no cached user", never as a launch
failure.

#### 3.3 Why the token write is awaited

`ApiInterceptor.onResponse` is declared `async` on a `void` override
specifically so the write can be awaited before the response is handed on. The
comment in the code states the failure mode it prevents, and it is worth
restating because it is silent:

> `TokenStorage.write` sets its in-memory copy synchronously but persists
> asynchronously, so firing this off unawaited leaves every in-process request
> working off the cached value while the encrypted write races login
> navigation — and any error it throws lands in the zone unobserved. The result
> is a session that works perfectly until the process dies, then vanishes:
> signed in warm, signed out cold.

**Web equivalent:** if your token persistence is asynchronous (IndexedDB, a
server round-trip to set a cookie), you must `await` it before you navigate away
from the login screen. If it is synchronous (`document.cookie`,
`localStorage.setItem`) the hazard does not arise.

#### 3.4 Attaching the token

On every outgoing request:

```
token = await store.read()
if (token != null && token.isNotEmpty)
    headers['Authorization'] = 'Bearer ' + token
```

There is **no** `Authorization` header when there is no token — the header is
omitted entirely rather than sent empty. This matters for the 401 rule in §3.5
and for the public endpoints in §11.

If the token store *throws* while reading, the request is rejected with a
generic transport error rather than being allowed to hang. This is pinned by a
regression test (`test/interceptor_failure_test.dart`): a token store that
always throws must produce a failed `Result` within 2 seconds, never a request
that never returns. The same test covers a connectivity probe that throws.

#### 3.5 401 handling: credential endpoints vs session endpoints

A 401 means one of two completely different things depending on where it came
from, and conflating them signs innocent users out.

The app tears the session down **only** when all three of these hold
(`ApiInterceptor.onError`):

1. `status == 401` — **and not 403.** A 401 means the token itself was rejected
   ("we don't know who you are"), which is a dead session. A 403 means the token
   was accepted and the *user* lacks permission for that particular resource — a
   paid section, an instructor-only route. Signing out on 403 logs a perfectly
   valid session out for browsing to a page they simply are not entitled to.
2. The request **actually carried** an `Authorization` header. Only a token we
   sent can be rejected; an anonymous request that 401s says nothing about the
   stored session.
3. The path is **not a credential endpoint.**

**Credential endpoints** are those where a 401 is an answer about the
*submitted credentials* — wrong password, unverified email, bad OTP — not about
the stored session. Signing the user out on these would be nonsense (they are
not signed in) and would wipe the token of whoever *is*. The test is a
substring match on the request path:

| Matched substring | Covers |
|---|---|
| `/api/auth/sign-in` | `/api/auth/sign-in/email`, `/api/auth/sign-in/social` |
| `/api/auth/sign-up` | `/api/auth/sign-up/email` |
| `/api/auth/email-otp` | all four OTP routes (request-password-reset, reset-password, send-verification-otp, verify-email) |
| `/api/auth/forget-password` | link-based reset request |
| `/api/auth/reset-password` | link-based reset completion |

Paths **not** on that list, where a 401 therefore *does* end the session:

- `/api/auth/get-session` — though in practice it answers 200 with a null body
  instead (§3.6).
- `/api/auth/sign-out` — harmless, the session is ending anyway.
- `/api/auth/change-password` — a 401 here means the stored token is dead, which
  is correct to act on. (A *wrong current password* comes back as 400, not 401.)
- `/api/auth/send-verification-email` — **a trap.** This is called with no
  session in hand from the sign-up flow, so a 401 from it would sign out whoever
  is signed in. Verify the status the backend actually returns before relying on
  it; treat it as a credential endpoint on the web.
- every business endpoint (`/courses`, `/students/me`, `/wishlists`, …).

When the teardown fires it is **fire-and-forget**: the error still propagates to
the caller as an ordinary `unauthorized` failure, while the session teardown
happens alongside it. The caller does not wait for, or know about, the teardown.

The teardown itself (`AuthCubit.onSessionExpired`) does, in order:

1. Return immediately if already unauthenticated (idempotent).
2. Increment a **session generation** counter, so any `get-session` response
   still in flight from the old session is discarded when it lands.
3. Emit `status: unauthenticated, user: null, sync: idle`.
4. Clear the cached user (`session_user`).
5. Clear the token — **with no server call**, because the token is already
   rejected and POSTing sign-out with it would just fail. The native Google
   session is dropped too, otherwise the next sign-in silently reuses the
   account whose session just died.

The router then moves the user to `/login` (§3.9).

#### 3.6 `GET /api/auth/get-session` returns 200 with a null body

This is the single most important transport quirk in the app. Better Auth
returns `{ session, user }` — **or HTTP 200 with a null/empty body** when the
bearer token maps to no session. It does **not** 401 here. An empty 200 is
therefore the *only* signal that a stored token is dead.

The parser handles it by throwing a `Failure` directly:

```dart
parser: (json) {
  if (json is! Map<String, dynamic> || json['user'] == null) {
    throw const Failure.unauthorized('No active session.');
  }
  return AuthUser.fromJson(json['user'] as Map<String, dynamic>);
}
```

It must be an **unauthorized** failure and not a generic one. A generic failure
is treated by the session cubit as a flaky-network blip, which leaves the user in
a signed-in shell backed by a token the server has already forgotten,
permanently.

#### 3.7 When the token is written and cleared — the complete list

**Written:**

| Trigger | Source of value |
|---|---|
| Any response carrying a non-empty `set-auth-token` header | the header |
| `POST /api/auth/sign-in/email` success, if no header was captured | `body.token` |
| `POST /api/auth/sign-in/social` success (Google or Apple), if no header | `body.token` |
| `POST /api/auth/sign-up/email` success | usually nothing — `token` is `null` by design |
| `POST /api/auth/email-otp/verify-email` success | header or `body.token` |
| `POST /api/auth/change-password` success | header, else `body.token` |

**Cleared:**

| Trigger | Which clear | Server call? |
|---|---|---|
| Explicit sign-out | `clearAll()` (whole secure namespace) | yes — `POST /api/auth/sign-out`, 5 s budget, result ignored |
| A 401 on a non-credential endpoint with a token attached | `clear()` | no |
| `get-session` answering with no user | `clear()` | no |
| Session bootstrap throwing | `clear()` | no |
| `refreshSession()` finding the stored token empty while status is not `guest` | (nothing to clear; cached user is cleared) | no |

Sign-out ordering detail: the server revoke is attempted **first** with a 5 s
budget and its result is ignored; the request is *not* cancelled on timeout
because it may still land and revoke the session — the app just stops waiting.
Then the native Google session is dropped (also 5 s, errors swallowed), then all
local storage is wiped. The user ends up fully signed out even if every network
call failed.

#### 3.8 The session state machine

The app-wide session is one singleton state container (`AuthCubit`,
`lib/feature/auth/cubit/`) holding three fields:

```
status : unknown | authenticated | unauthenticated | guest
user   : AuthUser?          (may be a cached copy)
sync   : idle | refreshing | stale | fresh
```

`status` and `sync` are deliberately separate. Whether we are signed in, and
whether we last managed to reach `get-session`, are different facts; collapsing
them is what makes an offline launch look like a sign-out.

| `sync` | Meaning |
|---|---|
| `idle` | No refresh attempted — signed out, or browsing as a guest. |
| `refreshing` | A `get-session` call is in flight. |
| `stale` | The user on screen came from cache or an earlier fetch, and the most recent refresh failed for a reason that does *not* imply the session is dead (offline, timeout, 5xx). **The user stays signed in.** The UI may show a subtle "showing offline data" affordance. Never gate access on this. |
| `fresh` | The server confirmed the user on the last refresh. |

Derived predicates the UI uses:

- `isResolved` = `status != unknown` — the splash screen waits on this.
- `isAuthenticated` = `status == authenticated`.
- `isGuest` = `status == guest` — browsing without an account; login is optional.
- `isStale` = authenticated && `sync == stale`.
- `isAwaitingProfile` = authenticated && `user == null` → **show skeletons, not
  an empty state**, because a user *is* on the way.

`AuthStatus.unknown` is the pre-bootstrap state and never reappears once
resolved.

**Bootstrap** (runs during DI setup, before the first frame):

```
token = await store.read()
if (token is null or empty):
    clear cached user
    emit (unauthenticated, sync: idle)
    return                              # get-session is NOT called
cachedUser = await userCache.read()
emit (authenticated, user: cachedUser, sync: refreshing)   # optimistic
await refreshSession()
```

If bootstrap throws anywhere, it resolves as **signed out everywhere**: emit
`unauthenticated`, then clear the cached user *and* the token. Emitting alone
used to leave the token on disk while the router read that token to decide who
may be in the app — so the app let the user in while every login-gated screen
showed its signed-out gate, and the login screen itself bounced back to home.

**`refreshSession()`** is single-flight: concurrent callers join the in-flight
future rather than starting a second request.

```
token = await store.read()
if (token is null or empty):
    if (status != guest):
        sessionGeneration++
        emit (unauthenticated, sync: idle); clear cached user
    return
if (sync != refreshing): emit (sync: refreshing)
generation = sessionGeneration
result = await GET /api/auth/get-session
if (generation != sessionGeneration): discard the result entirely
switch (result):
  success(user)        -> write user to cache; emit (authenticated, user, sync: fresh)
  failure(unauthorized)-> onSessionExpired()          # see §3.5
  failure(anything)    -> emit (sync: stale)          # stay signed in
```

`refreshSession()` is called on: bootstrap, app-root mount (which is
foreground-resume revalidation — a session can die while backgrounded), and
after `onAuthenticated`. It is deliberately **not** called again from the root
widget at launch: the bootstrap already does it, and calling both raced — the
root one started while the token read was still in flight, and bootstrap then
joined the request it had started instead of making its own.

**`onAuthenticated(user)`** (called by the login / signup / OTP screens on
success): write the user to cache, emit `(authenticated, user, refreshing)`,
then `refreshSession()`.

**`continueAsGuest()`**: increment the generation, emit
`(guest, user: null, idle)`. Nothing is stored — guest mode is in-memory only
and does not survive a reload. **NOTE (web-side design choice):** on the web a
reload is cheap and frequent, so a guest who reloads would be bounced into the
onboarding/login flow. Persist a `guest` flag in `localStorage` if you want
guest browsing to survive a refresh.

**`signOut()`**: increment the generation, run the service sign-out (§3.7),
clear the cached user, emit `(unauthenticated, user: null, idle)`.

#### 3.9 The route guard

The app's guard re-runs on every session change (plus two persisted gates:
onboarding-completed and a one-shot "show the preferences onboarding" flag). Its
decision function is pure and is the behaviour a web router must reproduce
(`AppRouter.resolveRedirect`):

```
onSplash     = location == '/'
onOnboarding = location == '/onboarding'
onAuthFlow   = location ∈ { '/login', '/signup', '/forgot-password',
                            '/verify-otp', '/reset-password' }

1. if (!onboardingFlagLoaded)      -> stay on '/' ; redirect everything else to '/'
2. if (location is the in-app browser or the video player) -> allow, in every
      auth state (a signed-out user opens the browser from Login; free-preview
      lectures must play for guests)
3. if (isGuest)                    -> redirect '/' and '/onboarding' to '/home';
                                      allow everything else
4. signedIn = sessionResolved ? isAuthenticated : hasStoredToken
5. if (signedIn):
       if (preferencesPending && location != '/preferences')
           -> '/preferences?onboarding=true'
       if (onSplash || onOnboarding || onAuthFlow) -> '/home'
       else -> allow
6. if (!onboardingCompleted)       -> '/onboarding' (allow if already there)
7. otherwise                       -> allow if onAuthFlow, else '/login'
```

Line 4 is the subtle one and was a real bug. The stored token is trusted **only
until the session container has answered** — during the launch path it is the
only signal available, and using it is what keeps a returning user off a flash of
the login screen. The moment the session resolves, it becomes the only signal
that counts. Reading the token unconditionally meant that any drift between the
two (a token still on disk after a sign-out whose delete failed) put the app in a
state where every tab showed the "Log in" gate but `/login` itself redirected
back to `/home` — tapping **Log in** could never reach the login screen.

Line 7's "anywhere else → `/login`" is also deliberate and covers more than the
splash: it covers **every in-app screen the user can be sitting on when the
session ends** — the profile tab they just logged out from, or whatever screen a
401 expired the session under. Returning `null` there left the user parked
inside the tab shell staring at a login gate the guard was supposed to have moved
them past. Guests never reach line 7 (they return at line 3), so this cannot
strand someone who deliberately chose to browse without an account.

#### 3.10 NOTE — the web build's own auth-transport decision

**This subsection is a web-side design choice, not app behaviour.** The app
stores a bearer token in the OS keychain and attaches it as a header. A browser
has no keychain, and the two realistic options differ in ways that matter:

| Option | How it works | Pros | Cons |
|---|---|---|---|
| **A. httpOnly cookie via your own server route** (recommended) | Your web app proxies the auth calls through a small server route (e.g. `/api/session`). The route calls Better Auth, reads `set-auth-token`, and sets it as an `HttpOnly; Secure; SameSite=Lax` cookie. Subsequent API calls go through the same server, which reads the cookie and adds `Authorization: Bearer …`. | The token is unreachable from JavaScript, so an XSS bug cannot exfiltrate a session. Works with SSR. | Needs a server component. Every API call is proxied, adding a hop. |
| **B. `localStorage` + `Authorization` header from the browser** | Mirror the mobile app exactly: read `set-auth-token`, put it in `localStorage`, attach it as a header from client code. | Simplest; identical to the app; no server needed; direct to `api.coursefisher.com`. | Any XSS reads the token. Requires CORS to expose `set-auth-token` (see below). Not available during SSR. |

If you choose **B**, note a hard requirement: a browser can only read a
non-safelisted response header if the server sends
`Access-Control-Expose-Headers: set-auth-token`. **`UNVERIFIED`** — whether
`api.coursefisher.com` does this is not observable from this repository, and the
mobile app never needed it. Confirm before building on option B. Better Auth also
sets its own session cookie; if that cookie is usable cross-site it may make the
whole question moot, which is again `UNVERIFIED`.

Whichever you choose, the rules from §3.5–§3.7 are **not** optional:

- A 401 from a credential endpoint must never sign the user out.
- A 403 must never sign the user out.
- A 401 on a request that carried no credential must never sign the user out.
- `get-session` answering 200-with-no-user **is** a dead session.
- A network or 5xx failure of `get-session` must leave the user signed in and
  mark the profile stale.

---

### 4. Request & response envelope conventions

#### 4.1 Pagination

Documented contract (`docs/student_api.md` §2): list endpoints accept

| Param | Type | Default | Bounds |
|---|---|---|---|
| `page` | integer | `1` | min `1` |
| `limit` | integer | `10` | max `100` — above it the server answers `400` |

and return

```json
{
  "data": [ /* items */ ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

**There is no `total` and no `pageCount`.** You cannot render "page 3 of 12" or a
numeric pager anywhere in this product. Pagination is strictly forward: request
`page + 1` while `hasMore` is true. Build infinite scroll or a "Load more"
button, never a page-number strip.

Client-side page sizes actually sent by the app — these are the real defaults a
web build should match unless it has a reason not to:

| Call | `limit` | `page` |
|---|---|---|
| `GET /courses` (popular rail) | `10` (plus `sortBy=popular`) | not sent |
| `GET /courses` (featured rail) | `20` | not sent |
| `GET /courses` (search / browse) | `10` | `1` |
| `GET /courses/:id/sections` | `10` | `1` |
| `GET /sections/:id/lessons` | `10` | `1` |
| `GET /courses/:id/reviews` | `10` | `1` |
| `GET /courses/:id/chat/messages` | `30` | `1` |
| `GET /courses/:id/chat/members` | `50` | `1` |
| `GET /courses/:id/forum/threads` | `15` | `1` |
| `GET /enrollments/history` | `20` | `1` |
| `GET /wishlists` | `20` | `1` |
| `GET /notifications` | `20` | `1` |
| `GET /advertisements` | `100`, clamped to `1..100`, `page` clamped to `>= 1`, at most **3 pages** | `1..3` |
| `GET /refunds` | `100` (one page is the whole history) | not sent |

#### 4.2 List-vs-envelope tolerance

Some endpoints return the paginated envelope, some return a bare JSON array, and
the API is not consistent about which. Every list parse in the app goes through
one tolerant helper (`lib/core/network/json_list_parser.dart`):

```dart
List<T> parseJsonList<T>(dynamic json, T Function(Map<String, dynamic>) fromJson) {
  final list = json is List
      ? json
      : (json is Map<String, dynamic> ? json['data'] as List<dynamic>? : null)
        ?? const [];
  return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
}
```

Semantics to reproduce exactly:

- A bare array → used as-is.
- An object with `data` as an array → that array.
- An object without `data`, or `data` that is not an array, or any other JSON
  type (including `null`) → **empty list, not an error.** An empty section, not
  a failed one.
- A row that is not an object throws, which the client turns into a `Failure`
  for the whole call. (One list — advertisements — hardens against this; see
  §4.4.)

Known shapes, verified from the code and docs:

| Endpoint | Shape |
|---|---|
| `GET /courses` | envelope `{ data, page, limit, hasMore }` |
| `GET /courses/recommended` | **bare array**, not paginated, up to 10 items |
| `GET /banners`, `GET /categories` | envelope |
| `GET /advertisements` | envelope, **no `total`** |
| `GET /transactions`, `GET /refunds` | envelope or bare array — both tolerated |
| `GET /notifications` | envelope with paging at the top level, or the older `{ data, meta: { page, limit, … } }` nesting, or a bare array — all three tolerated |

#### 4.3 Single-object envelope tolerance

Write endpoints are equally inconsistent, so several parsers unwrap defensively
before deserialising. Accept **all** of these for the same logical object:

| Endpoint(s) | Unwraps |
|---|---|
| `POST`/`PATCH /courses/:id/reviews[/:id]` | `data` → `review` → the body itself |
| `POST`/`PATCH` chat messages, forum threads & posts | `data` → the body itself |
| `POST /courses/:cid/modules/:mid/respond` | `data` → the body itself |
| `GET /advertisements/:id` | `data` → the body itself (bare today) |
| `GET /transactions/:id` | `data` → the body itself |
| `POST /transactions/:id/payment-proof`, `GET /transactions/:id` (manual path) | `transaction` → the body itself |
| `POST`/`GET /refunds/:id` | `data` → `refund` → the body itself |
| `POST /payments/:provider/initiate` | `payment` → the body itself |

Ad-hoc scalar shapes that are also tolerated:

- `GET /courses/:id/chat/unread` — **undocumented shape.** Accepts a bare
  number, `{ count }`, `{ unread }`, `{ unreadCount }`, or `{ meta: { total } }`.
  Anything else reads as `0`.
- `GET /notifications/unread` — reads `unreadCount` as a number; anything else
  reads as `0`.
- `GET /students/me/preferences` — accepts a bare `[1, 4]`, a
  `{ "categoryIds": [1, 4] }` wrapper, a `{ "data": [...] }` wrapper, or a list
  of category objects `[{ "id": 1 }, …]`. Non-integer entries are dropped.

#### 4.4 Row-level resilience

One list in the app parses each row in isolation so that a single bad row costs
that row and not the page (`AdvertisementPage`). Both guards there matter and
neither subsumes the other: a type check catches a row that is not an object at
all, and a try/catch catches a row that is one but holds a surprise (a
non-string key, a field the parser cannot coerce). Without the second, one odd
row made the whole call fail and the entire ad inventory vanished.

**Rule for the web build:** apply per-row resilience to any list where a partial
render is better than none — ads, notifications, reviews, course rails. Do *not*
apply it to a single-object fetch, where a missing object genuinely is a failure.

#### 4.5 Query-parameter encoding

- Repeatable parameters are encoded **`multi`** style — one key per value:
  `?type=enrollment&type=announcement`. The notifications filter relies on this.
- A parameter whose value is `null` is **omitted entirely**, never sent as an
  empty string. This matters: `?screen=` with no value is a filter for the empty
  string and matches nothing; `?search=` likewise.
- Booleans are sent as the bare literals `true` / `false`.
- The app trims user-entered search text and omits it if it trims to empty.
- A path parameter that can contain URL-unsafe characters is percent-encoded —
  the only such case is `DELETE /notifications/device-tokens/:token`, where the
  FCM token is encoded as a single path component.

#### 4.6 Identifier types

| Entity | Id type | Notes |
|---|---|---|
| Course, category, banner, section, lesson, module, bundle, review, resource, announcement, enrollment, transaction, refund, wishlist entry, notification, advertisement, quiz, question, answer, chat message, forum thread, forum post, class session | **integer** | Parsed as `int` and interpolated into paths directly. |
| User / student / instructor / teacher | **string** | e.g. `"usr_abc123"`. The session user's `id` is read with `json['id']?.toString()`, so it tolerates a numeric id too. |
| Certificate | **string UID** | `GET /certificates/verify/:uid`. |
| Payment provider reference | **string** | e.g. `"ESEWA-3300-9f3ac1b2"`. |
| Module offer choice | **string** | `choiceId` in the offer-response body. |
| Device token | **string** | Percent-encoded in the path. |

Course ids are parsed from route path parameters with a tolerant integer parse;
a non-numeric id renders a "Not found" screen (app bar title `Not found`, body
text `Page not found`) rather than firing a request.

#### 4.7 Dates, money and enums

- **Dates** are ISO-8601 UTC strings: `"2026-05-12T09:30:00.000Z"`. Fields seen:
  `createdAt`, `updatedAt` / `lastUpdated`, `discountEndsAt` / `saleEndsAt` /
  `discountExpiresAt`, `reviewedAt`, `purchasedAt`, `startTime`, `endTime`.
- **Class times** (`startHour` / `endHour`, aliases `start_hour` / `end_hour` /
  `startTime` / `endTime`) are *not* strictly typed: the parser accepts
  `"06:00"`, `"06:00:00"`, `"6:00 AM"`, a bare hour (`6`), or a full ISO
  timestamp. Anything unreadable hides the row rather than rendering junk.
- **Money** is a **decimal string**, not a number: `"1500.00"`, `"999.00"`, or
  `null` for a free course. Parse it as a decimal string and never as a float for
  display. Prices render as `Rs.` amounts.
- **Signed URL expiries** are Unix epoch **seconds** as a number
  (`"expiresAt": 1751520000`).
- **Enum wire values** are lowercase snake/kebab-free single words unless noted.
  The full set relevant to transport:
  - `level`: `beginner` | `intermediate` | `advanced`
  - `type` (course): `online` | `offline` | `private`
  - `sortBy`: `newest` | `popular` | `trending`
  - transaction `status`: `pending` | `completed` | `failed` | `refunded`
  - enrollment `status`: `active` | `completed` | `cancelled` | `refunded`
  - enrollment `accessType`: `free` | `partial` | `full`
  - enrollment intent `mode`: `free` | `full` (default `full`)
  - payment `provider` on mobile: always `esewa_sdk`
  - device `platform`: `ios` | `android` | `web` (anything that is not iOS or
    Android registers as `web` — a browser client sends `web`)
  - notification types: `announcement`, `review`, `enrollment`,
    `course_published`, `course_unpublished`, `course_completed`,
    `transaction_initiated`, `transaction_completed`, `welcome`,
    `instructor_application`, `instructor_approved`, `certificate_issued`,
    `quiz_passed`, `qa_question`, `qa_answer`
  - OTP `type` for `send-verification-otp`: `email-verification`
  - social `provider`: `google` | `apple` (also `facebook` per the docs, unused)
  - `accountType` on sign-up: always `student` from this client

#### 4.8 Error body shape

```json
{
  "statusCode": 404,
  "message": "Course not found",
  "error": "Not Found"
}
```

Documented status meanings (`docs/student_api.md` §2):

| Status | Meaning |
|---|---|
| `400` | Validation failed / bad input |
| `401` | Missing or invalid session token |
| `403` | Authenticated but not allowed (e.g. not enrolled) |
| `404` | Resource not found |
| `409` | Conflict (e.g. duplicate enrollment / review) |
| `429` | Rate limited (throttled endpoints) |

**Request bodies are validated strictly — unknown fields are rejected.** Never
send a field the endpoint does not document. This is why every request builder in
the app omits null optionals rather than sending them as `null`.

Some 4xx bodies also carry a **`code`** string (e.g. `EMAIL_NOT_VERIFIED`,
`INVALID_OTP`, `OTP_EXPIRED`, `TOO_MANY_ATTEMPTS`). The client preserves it so
callers can branch on it; see §5.2.

---

### 5. The Failure taxonomy

Everything that can go wrong is normalised into exactly **nine** variants before
it reaches any screen (`lib/core/error/failure.dart`). No screen ever sees an
HTTP status, a socket error or a JSON exception. Reproduce this taxonomy
verbatim — the copy, the icons, the titles and the retry rule are all keyed off
it, and every feature doc in this set assumes it exists.

#### 5.1 The nine variants

| Variant | Payload | Default `displayMessage` (used when `message` is null) |
|---|---|---|
| `network` | `message?` | `No internet connection. Please check your network.` |
| `timeout` | `message?` | `The request timed out. Please try again.` |
| `server` | `statusCode` (int, required), `message` (String, **required**), `code?` | the `message` itself — never a default |
| `validation` | `errors` (`Map<String, List<String>>`, required), `message?` | `Please correct the highlighted fields.` |
| `unauthorized` | `message?` | `Your session has expired. Please sign in again.` |
| `notFound` | `message?` | `We couldn't find what you were looking for.` |
| `cancelled` | `message?` | `Request cancelled.` |
| `cache` | `message?` | `Couldn't read locally stored data.` |
| `unknown` | `message?` | `Something went wrong. Please try again.` |

#### 5.2 What maps to what

Single mapping boundary (`lib/core/network/failure_mapper.dart`). The order of
these cases is the order they are tested in.

| Thrown thing | Becomes |
|---|---|
| A `Failure` (thrown directly by a parser) | **itself, untouched** |
| HTTP error, `connectionTimeout` | `timeout()` |
| HTTP error, `sendTimeout` | `timeout()` (unreachable in practice — no send timeout is configured) |
| HTTP error, `receiveTimeout` | `timeout()` |
| HTTP error, `transformTimeout` | `timeout()` |
| HTTP error, `cancel` | `cancelled()` |
| HTTP error, `connectionError` (socket errors, DNS failure, **and the offline guard's own rejection**) | `network()` — with **no** message, so the default copy is used |
| HTTP error, `badCertificate` | `network('Invalid server certificate.')` |
| HTTP error, `badResponse` (any status outside 200–299) | see the status table below |
| HTTP error, `unknown` (any other transport failure, including a throwing token store) | `unknown(<transport message, often null>)` |
| A parse exception | `unknown(<its message>)`, default text `Failed to parse data.` |
| A cache exception | `cache(<its message>)`, default text `A local storage error occurred.` |
| A precondition exception | `unknown(<its message>)` |
| Anything else | `unknown(error.toString())` |

Status-code mapping for a `badResponse`:

| Status | Becomes |
|---|---|
| `401` | `unauthorized(message)` |
| `403` **with** a `code` field in the body | `server(statusCode: 403, message, code)` — so callers can branch on e.g. `EMAIL_NOT_VERIFIED` |
| `403` **without** a `code` | `unauthorized(message)` |
| `404` | `notFound(message)` |
| `422` | `validation(errors: <extracted>, message)` |
| anything else (incl. `400`, `409`, `429`, `5xx`) | `server(statusCode, message, code)` |

`message` extraction, in order: `data['message']`, then `data['error']`, then
`data['detail']` — the first one that is a non-empty string wins. If none is,
the message becomes **`Request failed (<status>).`** — and if there is no
response object at all the status reads `0`, producing the literal string
`Request failed (0).`

`code` extraction: `data['code']?.toString()` when the body is a JSON object.

Field-error extraction for `422` normalises both common server shapes:

```json
{ "errors": { "email": ["is invalid"] } }     →  { "email": ["is invalid"] }
{ "errors": { "email": "is invalid" } }       →  { "email": ["is invalid"] }
```

Anything else under `errors` is stringified into a single-element list. If
`errors` is absent, the map is empty and the failure still carries its message.

> **Note the gap:** `400` and `409` both land in `server`, not `validation`. The
> OTP flows return `400` with a `code`, and a duplicate review returns
> `400`/`409` — so form screens must read `code` off a `server` failure, not
> expect `validation`. Only a literal `422` produces field errors.

#### 5.3 Presentation: icon, title, retryability

Each variant maps to a fixed icon and title (`lib/core/extensions/failure_extension.dart`).
Use these for a consistent error surface; substitute your own icon set.

| Variant | Title | Icon (Material) | `isRetryable` |
|---|---|---|---|
| `network` | `No connection` | `wifi_off_rounded` | **true** |
| `timeout` | `Timed out` | `timer_off_rounded` | **true** |
| `unauthorized` | `Session expired` | `lock_outline_rounded` | false |
| `notFound` | `Not found` | `search_off_rounded` | false |
| `validation` | `Check your input` | `rule_rounded` | false |
| `cache` | `Storage error` | `sd_card_alert_outlined` | false |
| `cancelled` | `Cancelled` | `cancel_outlined` | false |
| `server` | `Server error` | `error_outline_rounded` | **only when `statusCode >= 500`** |
| `unknown` | `Something went wrong` | `error_outline_rounded` | **true** |

`isRetryable` decides whether a **Try again** button is offered by default. A
409 duplicate or a 404 gets no retry button; a 503 does. Note that `unknown` is
retryable — which includes parse errors, on the theory that a malformed response
may be transient.

A `validation` failure also exposes a per-field lookup: the **first** error
string for a given field name, or null. That is what form fields bind their
inline error text to.

#### 5.4 The message constants

A separate, small set of reusable copy (`lib/config/utils/constants/app_messages.dart`):

| Constant | Exact string |
|---|---|
| `genericError` | `Something went wrong. Please try again.` |
| `noInternet` | `No internet connection. Please check your network.` |
| `noData` | `No data available.` |
| `sessionExpired` | `Your session has expired. Please sign in again.` |

Three of the four duplicate the `Failure` defaults exactly, by design — the
strings must stay identical whether they come from a mapped failure or from a
hard-coded empty state. `noData` has no `Failure` counterpart and is the generic
empty-state line.

Other exact strings produced by the transport and auth layers:

| String | When |
|---|---|
| `No internet connection.` | the offline guard's internal message — **discarded**, the user sees the `network` default instead |
| `Invalid server certificate.` | TLS validation failure |
| `No active session.` | `get-session` answered 200 with no user |
| `The sign-out request timed out.` | server revoke exceeded 5 s |
| `Google sign-in was cancelled.` | native picker dismissed |
| `Apple sign-in was cancelled.` | native sheet dismissed |
| `The server started a browser OAuth redirect instead of returning a session.` | a social sign-in answered `{ url, redirect: true }` |
| `The response contained no user.` | an auth response parsed to a user with an empty id |
| `No transaction found for this course.` | `GET /transactions?courseId=` returned nothing |
| `Failed to parse data.` | default parse-exception text |
| `A local storage error occurred.` | default cache-exception text |

#### 5.5 The three error surfaces

Every failure is shown through one of exactly three components. Match the
behaviour, not necessarily the pixels.

**Full-screen error** (`AppErrorView`) — used when the whole screen has no data:

- Failure icon at 56 px in the theme's error colour.
- Failure **title** in the large-title style, centred.
- Failure **`displayMessage`** in body style, muted colour, centred.
- A filled **`Try again`** button with a refresh icon, shown when a retry
  handler is supplied.
- Padding: 24 px all round.
- Crucially it **scrolls to fill its viewport**, so the screen's pull-to-refresh
  still answers a drag while the error is showing — which is precisely when a
  user reaches for it. On the web the equivalent is: do not `overflow: hidden`
  your error state, and keep whatever refresh affordance the page has alive.

**Per-section error** (`SectionErrorView`) — used when one section of a screen
failed and the rest is fine:

- A bordered card (1 px outline-variant border, 4 px radius, 16 px padding, a
  faintly raised surface colour).
- Failure icon at 28 px in the error colour.
- Failure `displayMessage` in body style, muted, centred.
- A text **`Try again`** button with an 18 px refresh icon.
- Never takes over the page.

**Transient error** — a floating snackbar carrying `displayMessage` on the
theme's error background, 4 s default duration. There is also a variant that
shows the message, waits 1 s so it can be read, and *then* navigates — use it
instead of firing a snackbar and navigating in the same frame, otherwise the
message is lost behind the new screen.

And one non-error surface that belongs here because it replaces a 401:

**Login gate** (`LoginRequiredView`) — shown to guests on login-only surfaces
(My Learning, Wishlist, Profile) *instead of* letting the request 401:

- Lock icon, default title **`Sign in to continue`**, a per-surface message, and
  a **`Log in`** button.
- The button **replaces** the navigation stack rather than pushing login on top,
  because the auth flow is redirect-driven: pushing login onto the shell leaves
  it stranded on top after sign-in.

For a login-only *action* taken by a guest (tapping a wishlist heart), the app
shows a snackbar — default copy **`Log in to continue`** — then routes to login
after 1 s.

---

### 6. `Result<T>` and consumption patterns

Every service method returns `Result<T>`, a closed two-case union
(`lib/core/utils/result.dart`). **No service throws.**

```
Result<T> = Success<T>(T data) | ResultFailure<T>(Failure failure)
```

API surface:

| Member | Behaviour |
|---|---|
| `isSuccess` / `isFailure` | booleans |
| `dataOrNull` | the value, or `null` on failure |
| `when({success, failure})` | exhaustive fold to a single value |
| pattern matching | `switch (result) { case Success(:final data): … case ResultFailure(:final failure): … }` |

Three consumption patterns appear throughout the app; a web build should adopt
the same three so error handling is uniform:

**1. Fold straight into state** — the common case:

```dart
final result = await _service.fetchWishlist();
safeEmit(result.when(
  success: (items)   => state.copyWith(status: success, items: items),
  failure: (failure) => state.copyWith(status: failure_, failure: failure),
));
```

**2. Keep the `Result` itself in state, per section.** A screen whose sections
can fail independently stores one `Result` per section rather than one status for
the screen. The Home dashboard does exactly this: banners, categories, featured,
recommended and popular are five concurrent requests, each landing as its own
`Result`, each with its own retry. One failing section shows a
`SectionErrorView`; the rest of the page renders normally. **This is the pattern
to copy for any dashboard.** The five calls are started together and awaited in
sequence, so they run concurrently, and one emit publishes all five results.

**3. Match on the failure variant to branch.** Only two places need this, both
in the session layer: `ResultFailure(failure: UnauthorizedFailure())` means the
session is dead, and every other failure means "keep the user signed in and mark
the profile stale".

A pattern worth calling out because it is a **transport-level workaround, not a
feature**: two methods fetch a *list* and then pick from it in memory because
there is no endpoint for the single thing they want.

- `GET /transactions?courseId=<id>` returns every order for a course; the client
  picks one — a **settled** order beats an in-flight one, and among equals the
  most recent wins (by `createdAt`, falling back to descending `id`). If nothing
  matches, the client synthesises `notFound('No transaction found for this
  course.')`.
- `GET /refunds?limit=100` returns the caller's whole refund history; the client
  picks the newest refund whose `transactionId` matches.

Neither is a preference. Reproduce them until the backend grows the endpoints
(§12).

---

### 7. Cubits, `safeEmit`, and the web equivalent

Every state container in the app extends one base class whose entire purpose is a
single guard (`lib/core/base/app_cubit.dart`):

```dart
void safeEmit(State state) {
  if (!isClosed) emit(state);
}
```

The rule is: **call it after every `await`, immediately before emitting.** The
hazard it prevents is the classic one — a container that awaits a network call
and then emits can be disposed mid-flight (the user navigated away while the
request was in flight), and emitting after disposal throws, which then surfaces
as an "uncaught error" report for an ordinary user action.

It is race-free rather than merely "usually works" because Dart is
single-threaded: the `isClosed` check and the `emit` it guards run as one
uninterruptible step with no `await` between them.

**Web equivalent — required, not optional.** In React the identical hazard is
setting state after unmount; in any framework it is writing to a store whose
owner is gone. Implement one of:

- An `AbortController` per screen, aborted on unmount, with the fetch's
  rejection swallowed when `signal.aborted`.
- A mounted flag (`isMounted.current`) checked immediately before every state
  write that follows an `await`.
- A per-request generation counter checked before the write — this additionally
  solves the *stale response* problem, which the app also has and solves the same
  way (the session container's generation counter, §3.8: a `get-session` response
  that lands after the session changed is discarded outright).

Prefer all three together: abort to stop the work, the mounted flag to stop the
write, the generation counter to stop the *wrong* write.

Other conventions every feature state machine follows, and the web build should
too:

- **State is immutable with a `copyWith`.** A field that must be *cleared* needs
  an explicit flag, because `value ?? this.value` can never set null — the
  session state carries a `clearUser` flag for exactly this reason, and without
  it a signed-out state silently leaked the previous account's name.
- **`ensureLoaded()` vs `load()`.** `ensureLoaded()` is idempotent and safe to
  call from render: it returns immediately if the data is already loaded or a
  load is in flight. `load()` always fetches and is what pull-to-refresh calls.
  The distinction exists because shared singletons are resolved on every shell
  rebuild.
- **A previous *failure* is worth retrying by `ensureLoaded()`.** A network blip
  at launch would otherwise leave stale UI until the user found the right screen
  and pulled to refresh. (One exception: the ad inventory bounds its automatic
  retries at 2, because it is called from render on every course page and an
  unbounded rule turns a down backend into one failed request per screen for the
  whole session.)
- **Singletons must reset on sign-out.** Any shared container holding
  per-account data drops back to its initial state when the session ends, so the
  next account does not inherit the previous one's feed, wishlist or badge count,
  and so a fresh sign-in refetches instead of finding a non-initial status. The
  home dashboard, wishlist and notification containers all do this, driven by
  subscribing to the session stream rather than by anything in the view tree.
- **Session-driven loading, not render-driven.** The wishlist used to load only
  if someone called `ensureLoaded()` from a render pass, which meant the fetch
  happened only if the navigation shell happened to rebuild after sign-in — so on
  the runs where it did not, every heart in the app read "not saved". It now
  subscribes to the session stream *and* fires immediately at construction if a
  session is already live, because the stream only reports *changes* and a lazily
  constructed singleton usually arrives after the change it was waiting for.
- **Optimistic writes roll back.** The wishlist toggle inserts a placeholder row
  with a temporary negative id (`-courseId`), fires the request, then swaps the
  placeholder for the server row on success (so a later delete has a real id) or
  removes it on failure. Copy the shape: optimistic insert → replace with the
  authoritative row → rollback + error snackbar on failure.

---

### 8. Dependency-injection graph

The app uses a service locator with two lifetimes. The distinction maps cleanly
onto web idioms and the *reason* for each choice matters more than the mechanism.

| Lifetime | App mechanism | What it means | Web analogue |
|---|---|---|---|
| **Lazy singleton** | `registerLazySingleton` | One instance for the process, created on first use. Used for anything stateless (services) or anything whose state must be shared app-wide. | Module-level singleton, or a root-level context/store provider. |
| **Factory** | `registerFactory` | A fresh instance per resolution. Used for short-lived, screen-scoped state. | A hook / component-scoped store created on mount. |
| **Parameterised factory** | `registerFactoryParam` | A fresh instance constructed with arguments the caller supplies. | A store factory taking props. |
| **Eager singleton** | `registerSingleton` | Constructed during setup. Only `AppInfo` (version string). | Build-time constant. |

#### 8.1 Infrastructure

| Registration | Lifetime | Depends on |
|---|---|---|
| `AppInfo` | eager singleton | — (loaded from the platform package before DI) |
| `ErrorReporter` | lazy singleton | — |
| `ConnectivityService` | lazy singleton | — |
| `TokenStorage` | lazy singleton | platform secure storage |
| `ApiClient` | lazy singleton | `TokenStorage`, `ConnectivityService`, and a session-expiry callback |

The session-expiry callback is wired as `() => locator<AuthCubit>().onSessionExpired()`
and is resolved **lazily inside the closure**, not captured at registration
time. `ApiClient → AuthCubit → AuthService → ApiClient` is a genuine cycle, and
it only stays acyclic because the closure runs long after registration, on a real
401. **Reproduce this deferral** — a web build that constructs its HTTP client
with a direct reference to the auth store will hit the same cycle.

#### 8.2 Services (all lazy singletons, all stateless apart from the two noted)

| Service | Constructed with | Endpoints it owns |
|---|---|---|
| `GoogleSignInService` | — | native SDK. **Singleton because the Google SDK allows exactly one `initialize`.** |
| `AppleSignInService` | — | native sheet. Stateless; singleton only to match its neighbour. |
| `AuthService` | `ApiClient`, `TokenStorage`, `GoogleSignInService`, `AppleSignInService` | all `/api/auth/*` |
| `AuthUserCache` | platform secure storage | local only (`session_user`) |
| `AdvertisementService` | `ApiClient` | `/advertisements`, `/advertisements/:id` |
| `HomeService` | `ApiClient` | `/banners`, `/categories`, `/courses`, `/courses/recommended`, `/courses/:id/preview`, `/courses/:id/related`, `/courses/:id/modules`, `/courses/:id/modules/:mid`, `/courses/:id/modules/bundles`, `/courses/:cid/modules/:mid/respond`, `/instructors/:id` |
| `CourseService` | `ApiClient` | `/courses/:id/sections`, `/courses/:cid/sections/:id`, `/sections/:id/lessons`, `/sections/:sid/lessons/:id`, `/courses/:id/reviews[/:id]`, `/courses/:id/announcements`, `/courses/:id/resources` |
| `LearningService` | `ApiClient` | `/enrollments/history` |
| `LearnService` | `ApiClient` | `/courses/:id/modules`, `/courses/:cid/modules/:mid`, `/courses/:cid/modules/:mid/respond`, `/courses/:id/modules/bundles`, `/courses/:id/curriculum`, `/courses/:id/progress`, `/modules/:id/{notes,resources,assignments,announcements,progress/me}`, `/courses/:id/module-assignments/submissions/mine`, `/module-assignments/:id/submissions` |
| `ChatService` | `ApiClient` | `/courses/:id/chat/*` |
| `ForumService` | `ApiClient` | `/courses/:id/forum/threads`, `/forum/threads/:id[/vote|/report|/posts]`, `/forum/posts/:id[/vote|/report]` |
| `EsewaService` | — | native payment sheet (mobile only) |
| `PaymentService` | `ApiClient` | `/enrollments/intent`, `/payments/:provider/initiate`, `/payments/:provider/status/:ref`, `/transactions`, `/transactions/:id` |
| `ManualPaymentService` | `ApiClient` | `/settings/payment-qr`, `/transactions/:id/payment-proof`, `/transactions/:id` |
| `RefundService` | `ApiClient` | `/refunds`, `/refunds/:id` |
| `WishlistService` | `ApiClient` | `/wishlists`, `/wishlists/:id` |
| `NotificationService` | `ApiClient` | `/notifications*`, `/notifications/device-tokens[/:token]` |
| `NotificationStreamService` | `ApiClient` | `/notifications/stream` (SSE). **Stateful** — owns the connection. |
| `PushService` | — | FCM registration. **Stateful.** No web counterpart needed unless you add web push. |
| `ProfileService` | `ApiClient` | `/students/me`, `/students/me/preferences` |
| `OnboardingStore` | platform secure storage | local only |

#### 8.3 State containers

| Container | Lifetime | Depends on | Why that lifetime |
|---|---|---|---|
| `AuthCubit` | **lazy singleton** | `AuthService`, `AuthUserCache` | the app-wide session source of truth; drives the router |
| `LoginCubit` | factory | `AuthService`, `AuthCubit` | one form per screen |
| `SignupCubit` | factory | `AuthService` | |
| `ForgotPasswordCubit` | factory | `AuthService` | |
| `ChangePasswordCubit` | factory | `AuthService` | |
| `OtpVerificationCubit` | **factory with params** (`email`, `purpose`) | `AuthService`, `AuthCubit` | one OTP screen, parameterised by which flow opened it |
| `ResetPasswordCubit` | **factory with params** (`email`, `otp`) | `AuthService`, `AuthCubit` | carries the verified OTP |
| `OnboardingGate` | lazy singleton | `OnboardingStore` | folded into the router's refresh listenable; loaded at startup so the router can decide before leaving the splash |
| `AdvertisementCubit` | **lazy singleton** | `AdvertisementService` | Home and every course page read the same inventory and do the screen/course matching client-side; one fetch, shared |
| `AdvertisementDetailCubit` | factory | `AdvertisementService` | |
| `HomeCubit` | **lazy singleton** | `HomeService` | the navigation shell hands the same instance to the Home and Explore tabs so `ensureLoaded()` can actually be a no-op. **As a factory this was a bug**: every shell rebuild handed out a fresh initial container, so every auth change and every return from a non-shell route re-ran the whole dashboard fetch and dropped Home back to skeletons while the previous instance leaked |
| `SearchCubit` | factory | `HomeService` | |
| `InstructorCubit` | factory | `HomeService` | |
| `CourseDetailCubit` | factory | `HomeService`, `AuthCubit` | |
| `SectionsCubit` | factory | `CourseService` | |
| `SectionDetailCubit` | factory | `CourseService` | |
| `LessonDetailCubit` | factory | `CourseService` | |
| `ReviewsCubit` | factory | `CourseService` | |
| `WriteReviewCubit` | factory | `CourseService`, `AuthCubit` | needs the signed-in user id to find the caller's own review |
| `AnnouncementsCubit` | factory | `CourseService` | |
| `ResourcesCubit` | factory | `CourseService` | |
| `MyLearningCubit` | factory | `LearningService` | |
| `LearnCubit` | factory | `LearnService` | |
| `ModuleContentCubit` | factory | `LearnService` | |
| `ChatCubit` | factory | `ChatService` | one per chat screen; polls the thread while open |
| `ForumListCubit` | factory | `ForumService` | |
| `ForumThreadCubit` | factory | `ForumService` | |
| `CheckoutCubit` | factory | `PaymentService`, `EsewaService` | one checkout per course screen |
| `ManualCheckoutCubit` | factory | `PaymentService`, `ManualPaymentService` | |
| `RefundRequestCubit` | factory | `RefundService` | one sheet, one request |
| `TransactionDetailCubit` | factory | `PaymentService`, `RefundService` | one fetch per opened screen — the row's status is exactly what the notification that opened it is about, so it must always be fresh |
| `TransactionsListCubit` | factory | `PaymentService` | one fresh fetch per opened screen |
| `WishlistCubit` | **lazy singleton** | `WishlistService`, `AuthCubit` | Home cards and the Wishlist tab toggle one source of truth |
| `NotificationCubit` | **lazy singleton** | `NotificationService`, `NotificationStreamService`, `PushService`, `AuthCubit` | the bell badge and the list must never disagree: marking read in the list drops the badge, an SSE arrival bumps it. It owns both live channels for the same reason — one session, one stream, one device token |
| `NotificationPreferencesCubit` | factory | `NotificationService` | |
| `ProfileCubit` | **lazy singleton** | `ProfileService`, `AuthCubit` | the Profile tab, Edit Profile and Preferences screens share and mutate one profile state. Takes the session container so the header can paint from the cached user while `/students/me` refreshes behind it |
| `PreferencesCubit` | factory | `HomeService` | reads `/categories` for the picker |
| `PreferencesPromptGate` | lazy singleton | — | in-session flag: sign-up requests the one-time preferences onboarding, the router redirects to it, the preferences screen clears it |

#### 8.4 Startup order

1. `AppConfig.init()`.
2. Firebase init — **non-fatal**: a failure disables push and is logged, the app
   still runs. No web counterpart is required.
3. Register the FCM background message handler **before the app renders**.
   (Mobile-only; irrelevant on the web, but the *principle* — register
   background handlers on the path to first render, not lazily from a
   signed-in screen — applies to a service worker too.)
4. Load `AppInfo` (version string) once, up front.
5. `setupLocator()` — register everything above, then, **without awaiting**,
   kick off `AuthCubit.bootstrap()` and `OnboardingGate.load()`.
6. Render the root, which shows a splash while the session resolves.

Steps 5 and 6 are the important shape: the session resolve is started before the
first frame but **not awaited**, and the router holds on the splash until the
session (and the onboarding flag) have answered. A web build should do the same —
start the session probe during app initialisation, render a skeleton shell, and
gate route resolution on `isResolved`.

---

### 9. Connectivity, retries, caching and what the user sees

#### 9.1 The offline guard

There is exactly one app-wide "no internet" check, sitting in front of every
request so offline is handled in one place rather than per call.

The probe is a **bounded DNS lookup of `one.one.one.one` with a 2 s deadline**:

| Outcome | Result |
|---|---|
| Lookup returns at least one address with a non-empty raw address | `connected` |
| Socket exception (no route, DNS failure) | `offline` |
| Timeout after 2 s | **`connected`** — fail *open* |

Failing open on a timeout is deliberate. On a slow or uncertain connection the
request proceeds and the HTTP timeouts decide, surfacing a `timeout` failure
rather than a misleading "you're offline". This method **never throws**; the
interceptor nevertheless guards against a throw, because a throw there must
surface as a failure and not a hang.

When the probe says offline, the request is rejected immediately with a
connection error, which maps to `network()` — so the UI shows the standard **No
connection** state *without waiting out a 180 s connect timeout*. That is the
whole point of the guard.

**NOTE (web-side design choice):** a DNS probe is not available in a browser.
Use `navigator.onLine` plus the `online`/`offline` events as the cheap
pre-flight, and keep the same two rules: (a) when you are confident the client
is offline, fail fast with the `network` variant rather than waiting out a
timeout; (b) when you are *not* confident, let the request go and let the
timeout decide. Do not treat a single failed fetch as "offline" — it maps to
`network` only when the transport says connection error.

#### 9.2 Retry policy

**There is no automatic transport-level retry.** No exponential backoff, no
retry interceptor, no idempotency keys. A failed request fails, and the user
retries it by tapping **Try again** (full-screen or per-section) or pulling to
refresh. This keeps every retry user-initiated and visible.

The four places that retry without the user asking, and their exact bounds:

| Where | Policy |
|---|---|
| Secure token read | 1 retry, 150 ms apart, 3 s deadline each; then resolve as "no token" |
| Notifications SSE reconnect | backoff schedule **1 s, 2 s, 5 s, 10 s, 30 s**, capped at the last entry, indefinitely while the stream is wanted. Resets to the start on a successful connect |
| Ad inventory auto-load | at most **2** automatic attempts per process; after that only an explicit refresh tries again |
| Session refresh on foreground resume | one attempt per resume; single-flight so concurrent callers join |

Two polling loops exist (these are *refresh* loops, not retries):

| Where | Interval |
|---|---|
| Course chat message thread, while the screen is on top | **20 s** |
| Payment status poll after checkout | **3 s** |

#### 9.3 Cache freshness windows

| Cache | Window | Behaviour on a failed refresh |
|---|---|---|
| Advertisement inventory, and each `?screen=` slice independently | **10 minutes** | Keep the ads already on screen; re-check after the window. Never blank a slot over a dropped request |
| Session user (`session_user`) | no expiry | Serves the signed-in UI until `get-session` answers; a failed answer marks the profile `stale` but keeps the user signed in |
| Home dashboard | no expiry — loaded once per process, refreshed only by pull-to-refresh, reset on sign-out | |
| Wishlist | no expiry — loaded once per session, reset on sign-out | |

The ad window's rationale generalises: *a window rather than a fetch per visit.*
Opening five course pages in a minute is the same handful of rows five times.
Without a window the ads were whatever the app fetched at launch for as long as
the process lived, so a campaign could end mid-session and keep showing.

Two throttling mechanics worth copying verbatim:

- **Stamp the attempt, not the success.** The "last attempt" timestamp is set
  when a load *finishes*, success or handled failure alike, so a backend that is
  down is retried on the window schedule rather than on every render.
- **An in-flight set de-duplicates concurrent callers.** Three ad slots on one
  page all ask in the same frame; the in-flight marker collapses them to one
  request.

#### 9.4 What the user sees, by failure and by context

| Context | Loading | Empty | Failed |
|---|---|---|---|
| Whole screen, no data yet | a skeleton that **mirrors the real layout** so the swap does not jump | empty-state component with an icon, title, message and optional action | `AppErrorView` (§5.5) with `Try again` when retryable |
| One section of a dashboard | that section's skeleton; siblings render normally | that section renders nothing, or its own empty line | `SectionErrorView` in place, siblings unaffected |
| A write (toggle, submit, vote) | inline spinner on the control; the optimistic result is already drawn | — | rollback + error snackbar carrying `displayMessage` |
| A login-only surface viewed by a guest | — | — | **`LoginRequiredView`, never a 401.** Guard client-side; do not fire the request |
| Advertisements, in every state | **nothing** | **nothing** | **nothing** |
| Session refresh failure (non-401) | — | — | stay signed in, mark `stale`, optionally show an "offline data" affordance |
| Session refresh 401 / no-user | — | — | tear the session down and redirect to `/login` |

The advertisement row is the deliberate exception and the rule behind it is worth
stating: **a missing course rail is the user's problem; a missing ad is only the
advertiser's.** The ad strip renders nothing when empty, loading or failed — the
one section in the app with no skeleton and no retry.

#### 9.5 The SSE stream

One streaming endpoint exists: `GET /notifications/stream`, the live in-app
notification feed, scoped to the signed-in caller. It is called through the raw
HTTP client rather than the `Result` wrapper because the response is a byte
stream.

Request specifics:

```
GET /notifications/stream
Accept: text/event-stream
Cache-Control: no-cache
Authorization: Bearer <token>
receiveTimeout: 0  (disabled)
```

`Cache-Control: no-cache` is sent because proxies that buffer would defeat the
point of an event stream. The receive timeout is **disabled** because the
connection is idle by design between heartbeats and the app-wide 180 s receive
timeout would kill it.

Two event names come down the wire:

| `event:` | `data:` | Handling |
|---|---|---|
| `notification` | one notification object in the user shape | parse and publish; the badge and list update instantly |
| `heartbeat` | empty, every **25 s** | swallowed — it exists only to hold the socket open |

Frame parsing rules implemented by hand, and all five matter:

1. A blank line terminates a frame and dispatches what was collected.
2. A line starting with `:` is a comment (some servers use them as keep-alives)
   and is ignored.
3. A line with no colon at all is ignored.
4. `field: value` — a **single** optional space after the colon is part of the
   SSE framing and is stripped, not part of the value.
5. Multiple `data:` lines in one frame are joined with `\n`.

Only `event` and `data` fields are read; `id` and `retry` are ignored, so there
is **no `Last-Event-ID` resumption**.

Resilience contract:

- The stream is in-process **per server instance**, so it is best-effort live
  delivery and **never a guarantee**. `GET /notifications` is always the source
  of truth.
- After every *re*connect (never the first connect, which the caller has already
  paired with a fresh load) a "resubscribed" signal fires so the caller re-fetches
  the list and picks up anything that happened while the socket was down.
  **Implement this.** Without it, every notification delivered during a
  disconnect is lost.
- Reconnect backoff: 1 s, 2 s, 5 s, 10 s, 30 s, capped, forever while wanted.
- A cancellation caused by an explicit disconnect is not treated as a dropped
  connection.
- A malformed frame is dropped with a log, never crashing the stream.
- `connect()` is idempotent — a second call while connected is a no-op.

**NOTE (web-side design choice):** the browser's native `EventSource` handles
framing, reconnection and `Last-Event-ID` for you, but it **cannot send an
`Authorization` header**. Your options are a `fetch`-based reader (which is what
the mobile app effectively does, so the parsing rules above transfer directly), a
cookie-based session so `EventSource` authenticates implicitly, or a short-lived
token in the query string. Whichever you choose, keep the two behavioural
guarantees: re-fetch the list on every reconnect, and treat the list as
authoritative over the stream.

---

### 10. Error reporting and logging

#### 10.1 The four error sinks

The app is booted inside a guarded zone so that *every* error is captured in one
place (`lib/core/bootstrap.dart`):

| Sink | Catches | Reported as |
|---|---|---|
| Framework error handler | errors in the UI build/render pipeline | non-fatal, reason = the error's context or `FlutterError` |
| Platform dispatcher handler | errors outside framework callbacks | **fatal**, reason `PlatformDispatcher` |
| Guarded zone | async errors that escape both | **fatal**, reason `Zone` |
| State-container observer | errors thrown inside cubits | (documented intent; the concrete wiring is `UNVERIFIED`) |

The reporter interface takes `(error, stackTrace, {reason, fatal, context})`
where `context` is a map of custom keys.

The shipping implementation always logs to the console **first and
unconditionally**, so a crash is never lost to a reporting failure, then:

- returns immediately in debug builds — debug crashes are the ones already on
  screen in front of you, and uploading them buries the real ones under noise
  from every hot reload;
- returns immediately if Firebase has no initialised app — init is allowed to
  fail, and a throw *inside* the error handler would replace the original crash
  with a confusing second one;
- otherwise sets each `context` entry as a custom key and records the error,
  with `fatal` deciding whether it lands in the crash-free-users metric or the
  non-fatal tab;
- swallows any failure of the upload itself, because the caller is usually an
  error handler.

**Web equivalent:** register `window.onerror`, `window.onunhandledrejection`,
and your framework's error boundary; log to the console unconditionally first;
gate upload on production; never let the reporter throw.

#### 10.2 Logging

A thin wrapper with three levels (`d`, `i`, `e`) and a `name` tag, behind **two
gates in this order**: a compile-time debug check and the runtime
`enableLogging` flag. The compile-time gate means that in a release build the
entire body of every method folds away — **no log strings are left in the
shipped binary to read.** The runtime gate never throws, so if config is not
initialised yet (tests, very early startup) logging is simply off rather than
crashing the caller.

It writes to **both** the VM-service log and stdout, because the VM-service log
alone is invisible for anything logged during startup — and the session bootstrap
runs before the first frame, which is precisely the window most worth seeing.

Tags in use on the transport path: `AUTH`, `NOTIFY`, `ADS`, `ERROR`, `FATAL`,
`INFO`, `DEBUG`.

Two things are logged that a web build should replicate, because they are the
only way to diagnose the two silent auth failures:

- `Captured set-auth-token from <path>` / `Failed to persist set-auth-token: …`
- `Token PERSISTED + verified (<n> chars)` / `Token write did NOT persist! wrote
  <n> chars, read back <m> chars` — a write that silently does not stick is the
  "signed in warm, signed out cold" bug from §3.3, and this is what makes it
  visible.

Tokens are logged **by length only**, never by value. Keep that.

> **Security note carried over from the app:** the router's own diagnostic
> logging is gated on debug mode, because left on it prints every redirect and
> route change — ids and query strings included — to the device console in a
> shipped build. Apply the same discipline to any client-side route logging on
> the web.

---

### 11. Master endpoint index

Every endpoint the mobile app actually calls, extracted from
`lib/feature/*/services/*.dart`. **Auth** column: `bearer` = the app always has a
session when it calls this; `optional` = documented as working with or without a
token, where a token personalises the response; `public` = no token needed.

The **Specified in** column names the sibling document in `docs/web/` that owns
the request/response detail, by domain. (This document is `01`; the numbering of
the others follows the file order in `docs/web/` — match by domain title if a
number differs.)

#### 11.1 Auth — Better Auth, mounted at `/api/auth`

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `POST` | `/api/auth/sign-up/email` | public | Register. Returns **no session** (`token: null`) and emails a 6-digit OTP | Auth & onboarding |
| `POST` | `/api/auth/sign-in/email` | public | Email + password sign-in | Auth & onboarding |
| `POST` | `/api/auth/sign-in/social` | public | Google / Apple ID-token exchange | Auth & onboarding |
| `POST` | `/api/auth/sign-out` | bearer | Revoke the session (best-effort, 5 s budget) | Auth & onboarding |
| `GET` | `/api/auth/get-session` | bearer | Current session + user. **200 with null body = dead token** | this document, §3.6 |
| `POST` | `/api/auth/forget-password` | public | Link-based reset (web dashboard flow; wired but unused by mobile UI) | Auth & onboarding |
| `POST` | `/api/auth/send-verification-email` | public | Resend the verification *email* (link flow) | Auth & onboarding |
| `POST` | `/api/auth/change-password` | bearer | Re-authenticating password change; may rotate the session | Auth & onboarding |
| `POST` | `/api/auth/email-otp/request-password-reset` | public | Step 1 of the OTP reset — always answers `{ success: true }` whether or not the email exists | Auth & onboarding |
| `POST` | `/api/auth/email-otp/reset-password` | public | Step 2 — verify OTP + set the new password in one call | Auth & onboarding |
| `POST` | `/api/auth/email-otp/send-verification-otp` | public | Resend the sign-up OTP. **Rate-limited 3 / 60 s** | Auth & onboarding |
| `POST` | `/api/auth/email-otp/verify-email` | public | Verify the sign-up OTP — **this is what mints the session** | Auth & onboarding |

Request bodies (exact keys, optional keys omitted when null):

```jsonc
// POST /api/auth/sign-up/email
{ "name": "Asha Sharma", "email": "student@example.com", "password": "••••••••",
  "accountType": "student",          // always "student" from this client
  "phoneNumber": "+9779800000000",   // omitted if empty
  "bio": "Aspiring developer" }      // omitted if empty

// POST /api/auth/sign-in/email
{ "email": "student@example.com", "password": "••••••••", "rememberMe": true }

// POST /api/auth/sign-in/social  — idToken MUST be nested
{ "provider": "google", "idToken": { "token": "<jwt>" } }
{ "provider": "apple",  "idToken": { "token": "<jwt>" } }

// POST /api/auth/forget-password
{ "email": "…", "redirectTo": "https://…" }   // redirectTo omitted if null

// POST /api/auth/email-otp/request-password-reset
{ "email": "…" }

// POST /api/auth/email-otp/reset-password
{ "email": "…", "otp": "123456", "password": "••••••••" }

// POST /api/auth/email-otp/send-verification-otp
{ "email": "…", "type": "email-verification" }

// POST /api/auth/email-otp/verify-email
{ "email": "…", "otp": "123456" }

// POST /api/auth/change-password
{ "currentPassword": "…", "newPassword": "…", "revokeOtherSessions": true }
```

Session response shape, and the exact parse rules:

```jsonc
// 200 from sign-in / verify-email
{
  "token": "eyJ…",           // may be absent — the set-auth-token header is authoritative
  "user": {
    "id": "usr_abc123",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": null,
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": null
  }
}
```

| Field | Nullable | If absent |
|---|---|---|
| `token` | yes | Not an error — the header copy is used. On sign-up it is `null` by design |
| `user` | no (see below) | The user object is looked for at `user`, then at `data.user`, then the **whole body** is tried as a user |
| `user.id` | — | Defaults to `""`, and an **empty id is the tell that the response described no user at all** → `ParseException('The response contained no user.')` |
| `user.email`, `user.name` | — | Default to `""` |
| `user.emailVerified` | — | Defaults to `false` |
| `user.image`, `accountType`, `phoneNumber`, `bio` | yes | stay null |

Two rejections the parser performs **before** looking for a user, both of which
must be reproduced:

- If the body has `redirect: true` **or** a `url` string, throw. A social
  sign-in with no verifiable credential makes Better Auth *start* a browser OAuth
  flow and answer `{ url, redirect: true }`. That is not a session, and it must
  not parse into one — otherwise the router sends a signed-out user to home. A
  bare `idToken: "<jwt>"` string (instead of the nested object) is exactly what
  triggers this.
- The `change-password` response's token is read from `json['token']` only.

#### 11.2 Profile & preferences

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/students/me` | bearer | The signed-in student's profile | Profile & settings |
| `PATCH` | `/students/me` | bearer | Update profile — body `{ "phoneNumber"?, "bio"? }`, ≤ 32 / ≤ 1000 chars, nulls omitted | Profile & settings |
| `GET` | `/students/me/preferences` | bearer | Preferred category ids | Profile & settings |
| `PUT` | `/students/me/preferences` | bearer | **Replace** them — body `{ "categoryIds": [1, 4, 7] }`, non-empty | Profile & settings |

#### 11.3 Home & catalogue

| Method | Path | Auth | Query sent by the app | Specified in |
|---|---|---|---|---|
| `GET` | `/banners` | optional | none | Home & discovery |
| `GET` | `/categories` | optional | none | Home & discovery |
| `GET` | `/courses` | optional | popular rail: `sortBy=popular&limit=10`; featured rail: `limit=20`; search: `search`, `categoryId`, `isFeatured`, `level`, `type`, `sortBy`, `minPrice`, `maxPrice`, `minRating`, `page=1`, `limit=10` (nulls omitted) | Home & discovery / Search |
| `GET` | `/courses/recommended` | optional | none — returns a **bare array**, max 10, not paginated | Home & discovery |
| `GET` | `/courses/:id/preview` | optional | none. **This, not `/courses/:id`, is what the app calls for course detail** | Course detail |
| `GET` | `/courses/:id/related` | optional | none — "Students also bought" | Course detail |
| `GET` | `/instructors/:id` | optional | none | Instructor profile |

#### 11.4 Cohort modules & bundles

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/modules` | bearer | Flat, display-ordered cohort curriculum (live/recorded classes plus promo `offer` cards), each with `isUnlocked` | Course detail / Learn |
| `GET` | `/courses/:cid/modules/:mid` | bearer | One module, including `joinClassUrl` and `recordedClassUrl` | Learn |
| `GET` | `/courses/:id/modules/bundles` | bearer | Installment bundles with the caller's ownership (`isUnlocked`, `ownedModuleIds`, `pricePaid`, `purchasedAt`) | Learn / Payments |
| `POST` | `/courses/:cid/modules/:mid/respond` | bearer | Record a response to a promo `offer` module. Body is **omitted entirely** for a plain acknowledgement, or `{ "choiceId": "<id>" }` when the card offers choices | Learn |

#### 11.5 Sections, lessons, reviews, announcements, resources

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/sections` | bearer | `search?`, `page=1`, `limit=10` | Curriculum |
| `GET` | `/courses/:cid/sections/:id` | bearer | — | Curriculum |
| `GET` | `/sections/:id/lessons` | bearer | `search?`, `page=1`, `limit=10` | Curriculum |
| `GET` | `/sections/:sid/lessons/:id` | bearer | — **access-gated**: `videoUrl` / `content` withheld unless enrolled or the lesson is free-preview | Curriculum |
| `GET` | `/courses/:id/curriculum` | bearer | Sections → lessons for the player's "Course Content" tab | Learn |
| `GET` | `/courses/:id/reviews` | optional (`UNVERIFIED`) | `rating?`, `page=1`, `limit=10`. Also called with `limit=100` as the "have I reviewed this?" workaround (§12.5) | Reviews |
| `POST` | `/courses/:id/reviews` | bearer + enrolled | `{ "rating": 1..5, "comment"? }` — **`comment` is omitted when empty** so nothing stores `""` | Reviews |
| `PATCH` | `/courses/:cid/reviews/:id` | bearer + author | `{ "rating", "comment" }` — **`comment` is always sent, even empty**, because an emptied box means "remove my comment" and omitting the key would leave the old text | Reviews |
| `DELETE` | `/courses/:cid/reviews/:id` | bearer + author | — | Reviews |
| `GET` | `/courses/:id/announcements` | bearer | — | Course detail |
| `GET` | `/courses/:id/resources` | bearer + enrolled | — unpurchased paid resources `403` | Course detail |

#### 11.6 Per-module content (the course player)

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/progress` | bearer | Course-wide completion header (`totalModules`, `completedModules`, percent) | Learn |
| `GET` | `/modules/:id/notes` | bearer | — | Learn |
| `GET` | `/modules/:id/resources` | bearer | — | Learn |
| `GET` | `/modules/:id/assignments` | bearer | — | Learn |
| `GET` | `/modules/:id/announcements` | bearer | — | Learn |
| `GET` | `/modules/:id/progress/me` | bearer | — | Learn |
| `GET` | `/courses/:id/module-assignments/submissions/mine` | bearer | The caller's submissions across the course | Learn |
| `POST` | `/module-assignments/:id/submissions` | bearer | `{ "files": [ … ], "metadata": { "notes": "…" } }` — creates or overwrites | Learn |

#### 11.7 Course chat

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/chat/messages` | bearer | `page=1`, `limit=30` | Chat |
| `POST` | `/courses/:id/chat/messages` | bearer | `{ "body": "…", "parentId"? }` | Chat |
| `PATCH` | `/courses/:cid/chat/messages/:mid` | bearer | `{ "body": "…" }` | Chat |
| `DELETE` | `/courses/:cid/chat/messages/:mid` | bearer | — | Chat |
| `POST` | `/courses/:id/chat/read` | bearer | `{ "lastReadMessageId": 123 }` | Chat |
| `GET` | `/courses/:id/chat/unread` | bearer | — **undocumented response shape**, see §4.3 | Chat |
| `GET` | `/courses/:id/chat/members` | bearer | `page=1`, `limit=50` | Chat |

`GET /chat/unread` (cross-room counts) is defined in the app's endpoint list but
**never called**.

#### 11.8 Course forums (Q&A / discussions)

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/forum/threads` | bearer | `page=1`, `limit=15`, `sort` (always sent), `type?`, `search?` (trimmed, omitted if empty) | Forums |
| `POST` | `/courses/:id/forum/threads` | bearer | `{ "type", "title", "body", "sectionId"?, "lessonId"? }` | Forums |
| `GET` | `/forum/threads/:id` | bearer | Thread with its posts | Forums |
| `PATCH` | `/forum/threads/:id` | bearer | `{ "title"?, "body"?, "type"? }` | Forums |
| `DELETE` | `/forum/threads/:id` | bearer | — | Forums |
| `POST` | `/forum/threads/:id/vote` | bearer | **no body** — upvote | Forums |
| `DELETE` | `/forum/threads/:id/vote` | bearer | **no body** — remove the upvote | Forums |
| `POST` | `/forum/threads/:id/report` | bearer | `{ "reason", "details"? }` | Forums |
| `POST` | `/forum/threads/:id/posts` | bearer | `{ "body", "parentId"? }` | Forums |
| `PATCH` | `/forum/posts/:id` | bearer | `{ "body"?, "isAnswer"? }` | Forums |
| `DELETE` | `/forum/posts/:id` | bearer | — | Forums |
| `POST` / `DELETE` | `/forum/posts/:id/vote` | bearer | **no body** | Forums |
| `POST` | `/forum/posts/:id/report` | bearer | `{ "reason", "details"? }` | Forums |

Note the vote idiom: a toggle is expressed as `POST` to add and `DELETE` to
remove the *same* path, with no body either way.

#### 11.9 Enrollment, payments, refunds

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `POST` | `/enrollments/intent` | bearer | see below | Payments & checkout |
| `GET` | `/enrollments/history` | bearer | `page=1`, `limit=20` — this is "My Learning" | My Learning |
| `POST` | `/payments/:provider/initiate` | bearer | `{ "transactionId": 128 }`. **Retry only** — never the first call | Payments & checkout |
| `GET` | `/payments/:provider/status/:providerRef` | bearer | The authoritative post-payment check | Payments & checkout |
| `GET` | `/transactions` | bearer | `status?` (`pending`/`completed`/`failed`/`refunded`) **or** `courseId?` | Payments & checkout |
| `GET` | `/transactions/:id` | bearer | One order | Payments & checkout |
| `POST` | `/transactions/:id/payment-proof` | bearer | **`multipart/form-data`** with `phoneNumber` (text) + `file` (the image, filename and media type inferred) | Payments & checkout |
| `GET` | `/settings/payment-qr` | `UNVERIFIED` — likely public | One platform-wide QR image for manual checkout | Payments & checkout |
| `POST` | `/refunds` | bearer | `{ "transactionId": 128, "reason": "…" }` — reason is **trimmed**, ≥ 3 chars | Payments & checkout |
| `GET` | `/refunds` | bearer | `limit=100`, `status?` | Payments & checkout |
| `GET` | `/refunds/:id` | bearer | One refund | Payments & checkout |

`POST /enrollments/intent` body, exactly as the app builds it — **the three
purchase shapes are mutually exclusive and the order of the checks matters**:

```jsonc
{
  "courseId": 42,
  // exactly one of the next three, chosen in this priority order:
  "sectionIds": [3, 4],     // if non-empty → partial purchase; `mode` is OMITTED
  "bundleIds": [7],         // else if non-empty → bundle purchase; `mode` is OMITTED
  "mode": "full",           // else → "free" | "full" (default "full")
  "couponCode": "WELCOME10",// omitted when null or empty
  "provider": "esewa_sdk"   // REQUIRED, always sent
}
```

On mobile `provider` is always `esewa_sdk`. **A web build that sells courses must
send whatever provider value the web checkout uses** — this is the single most
important open question in the whole spec set, because the entire reason the
website exists is that the iOS app cannot sell (see §12.6). `UNVERIFIED`: the
accepted `provider` values beyond `esewa_sdk`.

#### 11.10 Wishlist

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/wishlists` | bearer | `page=1`, `limit=20` | Wishlist |
| `POST` | `/wishlists` | bearer | `{ "courseId": 42 }` | Wishlist |
| `DELETE` | `/wishlists/:id` | bearer | — **the wishlist *entry* id, not the course id** | Wishlist |

The entry-vs-course id distinction is why the optimistic insert needs a
placeholder id and must be swapped for the server row: without the real entry id
a later removal cannot address the row.

#### 11.11 Notifications

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/notifications` | bearer | `page=1`, `limit=20`, `isRead?` (bool), `category?`, `type?` (**repeatable**: `?type=a&type=b`) | Notifications |
| `GET` | `/notifications/:id` | bearer | — | Notifications |
| `GET` | `/notifications/unread` | bearer | — reads `unreadCount` | Notifications |
| `GET` | `/notifications/filters` | bearer | Advisory chip set for the filter UI — categories + types worth offering | Notifications |
| `PATCH` | `/notifications/:id/read` | bearer | **no body**; returns the updated notification | Notifications |
| `PATCH` | `/notifications/read-all` | bearer | **no body** | Notifications |
| `GET` | `/notifications/stream` | bearer | **SSE**, see §9.5 | Notifications |
| `GET` | `/notifications/preferences` | bearer | — | Notifications |
| `PATCH` | `/notifications/preferences` | bearer | all-optional booleans: `pushEnabled`, `courseUpdates`, `transactionUpdates`, `qaUpdates` | Notifications |
| `POST` | `/notifications/device-tokens` | bearer | `{ "token": "<fcm-token>", "platform": "ios"\|"android"\|"web" }` | Notifications |
| `DELETE` | `/notifications/device-tokens/:token` | bearer | token is **percent-encoded** as one path segment | Notifications |

#### 11.12 Advertisements

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/advertisements` | **public** | `page` (≥ 1), `limit` (clamped 1–100), `screen?` (omitted when empty). **`courseId` and `isPublished` are never sent — see §12.2** | Advertisements |
| `GET` | `/advertisements/:id` | **public** | — returns the *identical* object the list returns; there is no richer detail payload | Advertisements |

#### 11.13 Defined but never called

These paths exist in the app's endpoint registry and are unreferenced by any
service. Treat them as documented-but-unexercised: the web build may need them,
but **nothing in this repository verifies their behaviour.**

`/banners/:id` · `/categories/:id` · `/courses/:id` (the non-preview detail
route) · `/courses/:cid/sections/:id` via the alias helper ·
`/sections/:sid/lessons/:id` via the alias helper · `/resources/:id` ·
`/enrollments/:id` · `/transactions/:id/invoice` · `/transactions/:id/receipt` ·
`/lessons/:id/progress` · `/courses/:id/quizzes` · `/quizzes/:id` ·
`/quizzes/:id/attempts` · `/courses/:id/questions` · `/questions/:id` ·
`/questions/:id/answers` · `/answers/:id` · `/courses/:id/sessions` ·
`/sessions/:id` · `/courses/:id/attendance/me` · `/certificates` ·
`/certificates/verify/:uid` (public) · `/wishlists/:id` via the alias helper ·
`/chat/unread` · `/api/auth/reset-password`.

Also present and **dead**: a hard-coded absolute URL to
`https://jsonplaceholder.typicode.com/users/1`, a leftover from an early theme
showcase. Do not port it.

Documented in `docs/student_api.md` but **absent from the app entirely** —
verify before use: `GET /enrollments/course/:courseId`,
`PATCH /enrollments/:id`, `GET /transactions/my` (the app uses
`GET /transactions`), `POST /transactions/:id/receipt` (the app uses
`POST /transactions/:id/payment-proof`).

---

### 12. Backend gaps, traps and rules the web build must obey

Each item below was verified against the source in this pass. They are *not*
preferences — every one of them is a workaround for real server behaviour, and a
web build that "fixes" them reintroduces the bug named alongside.

#### 12.1 `GET /api/auth/get-session` answers 200 with a null body for a dead token

Covered in full in §3.6. The consequence for the web: **you cannot rely on a 401
to discover an expired session.** You must check for the absence of `user` in a
200 response, and you must classify that as *unauthorized*, not as a generic
error.

#### 12.2 Three server-side traps on `GET /advertisements`, all handled client-side

1. **`?courseId=<id>` is an exact match**, so it returns only the ads pinned to
   that course and drops every global (`courseId: null`) one — the opposite of
   what a course page needs. **It is never sent.** Pinned-vs-global is decided
   client-side, and `courseId` means two different things: on a course page it
   *filters* (null = every course, set = that course only); on every other
   surface it is only the ad's *destination*, the thing the ad page turns into a
   "View course" button. Filtering on it everywhere made a home ad that named a
   course match nothing at all — so it was published, paid for, and invisible.
2. **`?isPublished=` is a no-op** — `true` and `false` return the same rows. It
   is never sent.
3. **`?screen=` is a literal string match** against a free-form token the admin
   panel writes. `screen=course-detail` works (verified live); `course_detail`
   and `courseDetail` both return `[]`. So the filtered response is only ever
   *added to* the unfiltered inventory, never trusted alone, and `screen`,
   `placement` and `type` are parsed through a normaliser that strips `_`, `-`
   and spaces and lowercases, with an `unknown` fallback. An unrecognised
   `screen` is placed **nowhere** rather than guessed.

Because of 1 and 3, the client fetches the **whole inventory** (paged, hard-capped
at 3 pages of 100) into one app-wide cache and every surface selects from it in
memory. Ordering is **bucketed, not sorted**, because the platform's sort is not
stable and a promo strip that reshuffles between rebuilds is a visible bug.

The list response carries **no `total`.**

`GET /advertisements/:id` returns the identical object as the list, so a detail
page can be seeded from the tapped row and needs nothing before painting.

#### 12.3 Link URLs in ad payloads are repaired, not just validated

The admin panel's link box is free text, and a live ad ships with
`"google.com"`. A **bare hostname is promoted to `https://`.** Everything else
without an `http`/`https` scheme — a relative `/uploads/x`, `javascript:`,
`intent://` — is **dropped**. `data:` is allowed for a creative image only. Copy
this exactly; the `javascript:` case is a real XSS vector on the web, where it is
considerably more dangerous than it was in a Flutter app.

#### 12.4 `GET /instructors/:id` returns no identity fields

Verified live: the response carries
`{ headline, bio, rating, reviewsCount, studentsCount, coursesCount, courses[] }`
and **no `id`, `name` or `image` at all.** The photo and name exist only on the
course payload (`course.instructors[].image` / `teacher.image`).

So the response is **merged onto a seed** passed from the course page rather than
replacing it: identity stays with the seed, everything else is the endpoint's to
answer. Swapping the model wholesale blanked the instructor's photo and name the
instant the fetch landed. Without a seed (a deep link) identity falls back to
`courses[0].teacher`, which gives a name but still no photo.

**Ask the backend to send `id`, `name` and `image` on `GET /instructors/:id`** —
then the seed is purely a speed optimisation again. Until then a web build must
implement the same merge, and a direct link to an instructor page will show a
name but no avatar.

#### 12.5 There is no way to ask "have I already reviewed this course?"

There is no `GET /courses/:id/reviews/mine`, and the course preview carries no
`myReview`. As a stopgap the app fetches the review list with `limit: 100` and
matches each review's author id against the signed-in user's id.

**The hole:** a review the admin has not **published** is invisible in that
list, so the student is shown a blank form and the `POST` comes back as a
duplicate (`400`/`409`). Handle that duplicate gracefully — it is a normal
outcome, not an exception.

**Ask the backend for `myReview` on the course preview.** One nullable field
removes the extra request and closes the hole.

#### 12.6 The iOS app cannot sell, which is why the website must

App Review guideline 3.1.1 requires in-app purchase for anything that unlocks
content in the app, and it names this app's exact mechanism:

> "Apps may not use their own mechanisms to unlock content or functionality, such
> as license keys, augmented reality markers, **QR codes**, cryptocurrencies and
> cryptocurrency wallets, etc."

The person-to-person exception (3.1.3(d)) does not rescue it: it covers real-time
services *between two individuals* and states that "one-to-few and one-to-many
real-time services must use in-app purchase" — and Course Fisher's live classes
are cohorts, one instructor and many students. So on iOS and macOS every purchase
entry point is gated off, and the copy shown instead is exactly:

> `This course isn't available for enrolment in the app right now.`

That string deliberately does **not** say "buy it on our website": guideline
3.1.3(a) bars steering users to an external purchase without the External Link
Account Entitlement, and that steer is itself a rejection.

**Consequences for the website, which are the whole point of this spec set:**

- The web is the **only** surface that may run a real checkout. Build it fully:
  the intent, the provider handoff, the status poll, the manual/QR path with
  proof upload, the order list, the refund request.
- The **intended backend state is that every course and every bundle is priced
  Rs. 0**, so the free path runs and no purchase UI is reached anywhere. The
  gate exists because pricing is backend data, one edit away from resurrecting a
  QR flow in front of a reviewer. A web build should expect Rs. 0 pricing in
  practice and still implement the paid path correctly.
- **`mode: "free"` is not a shortcut to full access.** On a *paid* course it
  grants **free-tier** access only — free sections and previews, the rest stays
  locked, and a locked section leads back to a purchase. Only a wholly-free
  (Rs. 0) course grants full access.
- **Bundles matter as much as courses.** An installment bundle can be priced even
  when the course is free, so a free course can still surface a purchase path.
  Gate and implement both.

#### 12.7 Fields the app reads that the backend does not always send

The course-detail UI is built so that **every one of these hides its section
when the data is absent** — no placeholders, no "N/A", no empty rows. The parser
accepts any of the listed aliases.

| UI element | Field | Accepted JSON keys |
|---|---|---|
| Subtitle under the title | `subtitle` | `subtitle` / `shortDescription` / `headline` |
| "(N ratings)" | `ratingsCount` | `ratingsCount` / `reviewsCount` / `totalRatings` |
| "N students" | `studentsCount` | `studentsCount` / `enrollmentsCount` / `totalStudents` |
| "Last updated MM/YYYY" | `updatedAt` | `updatedAt` / `lastUpdated` |
| Language | `language` | `language` |
| Captions | `captions` | `captions` / `subtitles` (array of strings) |
| "X left at this price" | `discountEndsAt` | `discountEndsAt` / `saleEndsAt` / `discountExpiresAt` |
| What you'll learn | `whatYouWillLearn` | `whatYouWillLearn` / `learningOutcomes` / `objectives` |
| Requirements | `requirements` | `requirements` / `prerequisites` |
| "N lectures" | `lecturesCount` | `lecturesCount` / `lessonsCount` / `totalLectures` |
| "Xh Ym total length" | `totalDurationMinutes` | `totalDurationMinutes` / `durationMinutes` |
| "This course includes" | `articlesCount`, `resourcesCount`, `hasCertificate` | `articlesCount`; `resourcesCount` / `supportFilesCount`; `hasCertificate` / `certificate` |
| Rich instructors | `instructors[]` | `instructors` / `teachers`; per item `name`, `headline`/`title`, `image`/`avatarUrl`, `bio`/`about`, `rating`, `reviewsCount`, `studentsCount`, `coursesCount` |
| Student-feedback bars | `ratingDistribution` | `ratingDistribution` / `ratingBreakdown` → `{ "5": 57, "4": 33, … }` |
| "Students also bought" | `relatedCourses[]` | `relatedCourses` / `alsoBought` / `studentsAlsoBought` — **note this moved to `GET /courses/:id/related`** |

Two card-level fields that must be sent on the **list** endpoints
(`/courses`, `/courses/recommended`, `/wishlists`, `/enrollments/history`), not
only on detail, and which `docs/student_api.md`'s documented list shape omits:

- **Class schedule** — `startHour` / `endHour` (aliases `start_hour`,
  `end_hour`, `startTime`, `endTime`), the cohort's recurring daily window. See
  §4.7 for the tolerant parse. Unreadable values hide the row.
- **Course length** — `durationValue` + `durationUnit`
  (`day`/`week`/`month`/`year`, singular or plural, any case). These are
  **null on every course today**, so the rendered value is measured from the
  course's `startTime`/`endTime` span instead. An **unknown unit** (e.g.
  `"sessions"`) falls back to the date span rather than printing junk, and a
  course with neither hides the badge.

Derived rather than fetched: the **discount percentage** is computed from
`price` / `discountedPrice`; there is no backend field and none is needed.

#### 12.8 Curriculum lessons are missing from the sections payload

`sections[]` currently carries only `id`, `slug` and `title`. To render the
expandable lecture rows (title, Video/Article, duration) the sections need
embedded `lessons[]` with `{ title, type, durationSeconds }`, or at minimum a
per-section `lessonsCount`. Until then the expandable curriculum cannot be
rendered from that payload.

#### 12.9 The featured rail has no server-side filter

`?isFeatured=true` exists as a documented filter, but the app does **not** use it
for the featured rail: it fetches `/courses?limit=20` and keeps the items where
`isFeatured == true` client-side. Reproduce or improve at your discretion, but
know that the client-side filter means the rail can come back empty even though
featured courses exist beyond the first 20 rows.

#### 12.10 Apple's one-shot name is dropped

Apple releases `givenName` / `familyName` on the **first authorization only** and
never again. Better Auth's `/sign-in/social` body has nowhere to put a name (it
accepts only `provider` and `idToken`), and `PATCH /students/me` takes only
`phoneNumber` and `bio`. So the app requests the name scope, assembles the name,
logs it, and **discards it** — the display name falls back to whatever the
backend derives from the token, often a private
`@privaterelay.appleid.com` email.

**Ask the backend to accept a `name` on `/api/auth/sign-in/social`, or to add
`name` to `PATCH /students/me`.** Either one closes it. This is mobile-specific
(Apple sign-in on the web needs a Services ID and a hosted redirect, which the
app deliberately does not implement), but the missing `name` on
`PATCH /students/me` blocks the web too: **there is no way for a user to change
their display name.**

#### 12.11 There is no `DELETE /students/me`

Account deletion is not an API operation. `/students/me` exposes only `GET` and
`PATCH`. Deletion happens on the web dashboard at
`https://dashboard.coursefisher.com/delete-account`, which asks for the account
email and mails a confirmation link. The app links directly to that page.

A website in this product family should own that flow properly (it is the surface
Apple's guideline 5.1.1(v) and Google both point at), and if
`DELETE /students/me` ever ships, replace the link-out with a real call.

#### 12.12 Rate limits to respect

| Endpoint | Limit | Source |
|---|---|---|
| `POST /api/auth/email-otp/send-verification-otp` | **3 / 60 s** | endpoint registry comment |
| `POST /transactions/:id/receipt` | **5 / minute** | `docs/student_api.md` §6 |
| `GET /advertisements` | `limit` above **100** returns `400` | ad service clamps to 1–100 |
| `GET /refunds` | `limit` capped at **100** server-side | refund service comment |
| Everything else | `429` is a documented status; no specific limits are recorded | `docs/student_api.md` §2 |

Surface a `429` as a `server` failure carrying the server's message. Because
`isRetryable` is false for a 4xx below 500, the default UI shows **no** retry
button on a 429 — which is the right behaviour, but a resend button with its own
cooldown is better where one exists.

#### 12.13 Public vs gated, as a single rule

`docs/student_api.md` states that **every** endpoint below the auth section
requires a session unless marked public, and `docs/payment_api_2.md` refines
that: the pre-enrollment catalogue (`/courses`, `/courses/recommended`,
`/courses/:id`) is *optional-auth* — a token personalises the response but is not
required — and those routes never expose paid lesson content, resources or
assignments.

Verified public (no token): `/advertisements`, `/advertisements/:id`,
`/certificates/verify/:uid`.

Called without a session by the app today: `/banners`, `/categories`,
`/courses`, `/courses/recommended`, `/courses/:id/preview`, plus the ad
endpoints. `UNVERIFIED`: whether `/banners` and `/categories` are formally
optional-auth or merely unenforced. The app's own release notes flag the risk —
if the backend ever enforces auth on them, the Home screen surfaces a
full-screen error until sign-in.

Access tiers, which every gated read endpoint resolves consistently:

| Tier | How you get it | Lesson content | Resources / assignments |
|---|---|---|---|
| **Anonymous** (no token) | — | preview only, via the course preview | none — `401` |
| **Signed in, not enrolled** | logged in | preview + any free section | free sections' resources only; everything else `403` |
| **Free tier** (`mode: "free"`) | free join of a paid course | free sections + preview lessons | free sections' resources |
| **Partial** (`sectionIds`) | bought specific sections | those sections' lessons | those sections' resources |
| **Full** (`mode: "full"`, or a free course) | full purchase / Rs. 0 course | the whole course | all course & section resources |

Plus these rules:

- Access is granted while the enrollment status is **`active` or `completed`**.
  **`cancelled` and `refunded` grant nothing.**
- Lesson **list** and **detail** withhold `videoUrl` / `content` for lessons the
  caller cannot access. Unpurchased paid resources return `403`.
- Course-level **quizzes** and non-free **resources** require **full** access — a
  free-tier or section-only purchase unlocks section lessons but not
  course-wide extras.
- **Completion and certificates are earned by full-access students only.**
- A free-tier member can later upgrade, and on approval the **same** enrollment
  becomes full access.
- A second intent is blocked with **`409`** if the caller already has full
  access, a matching free-tier row, or a pending transaction for the course.
- `couponCode` and `sectionIds` are rejected on free-tier and wholly-free
  courses.

**Gate client-side.** The app never fires a request it knows will 401 — a guest
sees the login gate instead. Do the same: a 401 in the console is a bug in your
gating, not a user-facing state.

---

### 13. Open questions and UNVERIFIED items

Ranked by how much they block the build.

1. **What `provider` value does a web checkout send to `POST /enrollments/intent`
   and `POST /payments/:provider/initiate`?** The app hard-codes `esewa_sdk`
   because it drives the native eSewa sheet. A browser cannot. The accepted set
   of provider values, and the web redirect contract for each, is `UNVERIFIED`
   and is the single largest gap in this spec set — it is the reason the website
   exists (§12.6).
2. **Does `api.coursefisher.com` send `Access-Control-Expose-Headers:
   set-auth-token`?** Without it a browser cannot read the token from the
   response and option B in §3.10 is impossible. `UNVERIFIED`.
3. **Is the Better Auth session *cookie* usable from a browser client
   cross-site (`SameSite`, `Secure`, `Domain`)?** If it is, cookie-based auth may
   remove the whole bearer-token question, including for SSE. `UNVERIFIED`.
4. **What is the full CORS configuration** — allowed origins, methods, headers,
   `credentials`? Nothing in this repository observes it, because a native client
   is not subject to CORS. `UNVERIFIED`, and it blocks the first request a
   browser makes.
5. **Is `GET /settings/payment-qr` public or session-protected?** The app only
   ever calls it with a session in hand, so its auth requirement is
   `UNVERIFIED`.
6. **Is `POST /api/auth/send-verification-email` a credential endpoint?** It is
   *not* in the app's credential list, so a 401 from it signs the user out —
   which is wrong if it is called without a session (§3.5). Verify the status it
   returns for an unknown email.
7. **What does `GET /courses/:id/chat/unread` actually return?** The shape is
   undocumented and the client accepts five different forms (§4.3).
8. **Are `/banners` and `/categories` formally optional-auth?** The app calls
   them unauthenticated and it works today; the documentation says otherwise
   (§12.13). `UNVERIFIED`.
9. **Does `GET /courses/:id` (without `/preview`) still exist, and how does it
   differ?** The app calls only `/courses/:id/preview`; `docs/payment_api_2.md`
   documents `/courses/:id` as "the whole preview in one response" and states
   there are *no* standalone `:id/sections` / `:id/reviews` / `:id/resources`
   routes — yet the app calls all three successfully. The two disagree.
   `UNVERIFIED`; treat `/preview` plus the standalone routes as the working
   contract since that is what ships.
10. **Where is the cubit-error observer wired?** The bootstrap documents a
    state-container error observer as one of its four sinks, but no concrete
    assignment is present in the bootstrap code path read for this document.
    `UNVERIFIED` — it may simply be unimplemented, in which case an error thrown
    inside a state container reaches the guarded zone instead.
11. **Backend fields and endpoints to request**, collected from §12 — none of
    these block the build, but each one removes a workaround:
    - `myReview` on the course preview (§12.5)
    - `id`, `name`, `image` on `GET /instructors/:id` (§12.4)
    - `name` accepted on `/api/auth/sign-in/social` **or** added to
      `PATCH /students/me` (§12.10) — the latter also unblocks "change your
      display name" on the web
    - `startHour`/`endHour` and `durationValue`/`durationUnit` on every **list**
      endpoint, not just detail (§12.7)
    - `lessons[]` (or `lessonsCount`) embedded in `sections[]` (§12.8)
    - a single-transaction-for-a-course endpoint, to replace
      `GET /transactions?courseId=` + client-side picking (§6)
    - a single-refund-for-a-transaction endpoint, same reason (§6)
    - a `total` on paginated responses, if numeric pagination is ever wanted
      (§4.1)
    - `DELETE /students/me` (§12.11)


---

## Part 1 — Auth, Session & Account

### Scope

Everything about identity in Course Fisher: every authentication endpoint and its
exact request/response body, the two OTP flows (sign-up email verification and
password reset), Google and Apple native sign-in and what a website must do
instead, the `AuthUser` / `AuthSession` / `StudentModel` data models, the session
lifecycle from cold start to expiry, the router's redirect guard and the precise
set of paths it lets through unauthenticated, guest mode and the copy of every
login gate, the profile screen and its `GET`/`PATCH /students/me` surface,
learning preferences, account deletion, the first-launch onboarding tour, and the
validation rule behind every field on every form.

This document is derived entirely from the Flutter app's source (`lib/feature/auth/`,
`lib/feature/profile/`, `lib/feature/onboarding/`, `lib/config/router/`,
`lib/core/network/`) and its tests. File paths appear only as provenance. Anything
the repo does not answer is marked **UNVERIFIED**.

Siblings: `01-overview-and-architecture.md`, `03-catalogue-and-discovery.md`,
**Part 3**, `05-enrolment-payments-and-web-checkout.md`,
`06-learning-and-progress.md`, `07-notifications.md`, `08-design-system.md`,
`09-build-spec.md`.

### 1. Wire basics — base URL, headers, token capture

| Thing | Value |
|---|---|
| Production base URL | `https://api.coursefisher.com` |
| Dev base URL | `http://localhost:3000` |
| Auth mount point | `/api/auth/*` (Better Auth) |
| Everything else | rooted at the host (`/students/me`, `/courses`, …) |
| Content type | `application/json` (except documented multipart uploads) |
| Connect timeout | 3 minutes |
| Receive timeout | 3 minutes |
| Auth scheme | `Authorization: Bearer <session-token>` |
| Error languages | Nepali (`ne`) and English (`en`) via the backend's i18n plugin. The app never sends a locale header, so responses come back in the server default. **UNVERIFIED**: the header name the backend reads for locale. |

Provenance: `lib/config/env/app_config.dart`, `lib/core/network/api_endpoints.dart`,
`docs/student_api.md` §1.

#### The bearer token arrives two ways, and the header wins

Better Auth returns the session token in **both**:

1. a `set-auth-token` **response header**, on any auth response that mints or
   rotates a session, and
2. the response **body** as `"token": "<opaque-string>"`.

The mobile client captures the header in a Dio interceptor that runs on *every*
response, not just auth ones, and persists it before the response is handed to
the caller. The body copy is only used as a fallback when no header was present.

**Why the header wins:** Better Auth's bearer plugin can send a *signed* variant
in the header that the raw body token would clobber. The rule the app follows and
the web build must copy:

```
tokenBefore = storage.read()
response    = POST <auth endpoint>
tokenAfter  = storage.read()          // the interceptor may already have written
if tokenAfter != tokenBefore:         // header was captured — authoritative
    keep it, ignore response.body.token
else if response.body.token is a non-empty string:
    storage.write(response.body.token)
else:
    write nothing (this is normal for sign-up, which mints no session)
```

Pinned by `test/change_password_test.dart` ("adopts the rotated token from the
set-auth-token header", "falls back to the body token when no header is sent").

**Web note.** A browser client can let the backend's `Set-Cookie` session carry
this instead, but only if the API and the site are same-site or CORS is configured
with `credentials: 'include'` plus `Access-Control-Allow-Credentials`. If the web
build keeps the bearer model, it must read `set-auth-token` from the response,
which requires the server to send `Access-Control-Expose-Headers: set-auth-token`
— otherwise `fetch` cannot see it and the web app will silently fall back to the
body token. **UNVERIFIED**: whether the backend currently exposes that header for
cross-origin requests, and whether it sets a session cookie at all.

#### A 401 means the session is dead — a 403 does not

The interceptor tears the session down on a 401, and only when all three hold:

* status is exactly **401** (never 403),
* the request actually **carried** an `Authorization` header (an anonymous request
  that 401s says nothing about the stored session), and
* the path is **not** a credential endpoint.

Credential endpoints — where a 401 is an answer about the *submitted credentials*,
not about the stored session — are matched by substring:

```
path contains '/api/auth/sign-in'
path contains '/api/auth/sign-up'
path contains '/api/auth/email-otp'
path contains '/api/auth/forget-password'
path contains '/api/auth/reset-password'
```

Signing the user out on those would be nonsense (they are not signed in) and would
wipe the token of whoever *is*.

403 is deliberately excluded: a 403 means the token was accepted and the *user*
lacks permission for that particular resource (a paid course, an instructor route).
Signing out on 403 logs a perfectly valid session out for browsing to a page it
isn't entitled to.

A coded 403 is preserved as a `ServerFailure` with its `code` so callers can
branch (this is how `EMAIL_NOT_VERIFIED` reaches the login screen); an uncoded 403
collapses to a generic unauthorized failure.

Provenance: `lib/core/network/api_interceptor.dart`,
`lib/core/network/failure_mapper.dart`.

#### Error envelope and status mapping

The backend's error body:

```json
{
  "statusCode": 404,
  "message": "Course not found",
  "error": "Not Found"
}
```

Better Auth adds a `code` on many 4xx responses:

```json
{ "code": "INVALID_PASSWORD", "message": "Invalid password" }
```

The client maps a response to a failure type as follows. The message is taken from
`message`, else `error`, else `detail`, else the literal `"Request failed (<status>)."`

| Status | Failure type | Default display message when the body carries none |
|---|---|---|
| 401 | unauthorized | `Your session has expired. Please sign in again.` |
| 403 **with** `code` | server (code preserved) | the body message |
| 403 **without** `code` | unauthorized | `Your session has expired. Please sign in again.` |
| 404 | notFound | `We couldn't find what you were looking for.` |
| 422 | validation (field errors extracted from `errors`) | `Please correct the highlighted fields.` |
| anything else | server (`statusCode`, `message`, `code`) | the body message |
| no response — socket/DNS | network | `No internet connection. Please check your network.` |
| no response — timeout | timeout | `The request timed out. Please try again.` |
| bad TLS certificate | network | `Invalid server certificate.` |
| request cancelled | cancelled | `Request cancelled.` |
| parse/unknown | unknown | `Something went wrong. Please try again.` |

Field errors are normalised from either shape:
`{"errors": {"email": ["is invalid"]}}` or `{"errors": {"email": "is invalid"}}`.

"Retryable" (the app shows a Retry button) is true for network, timeout, unknown,
and any server failure with `statusCode >= 500`. It is **false** for 4xx, 401/403,
404, validation and cancellation.

Provenance: `lib/core/error/failure.dart`, `lib/core/network/failure_mapper.dart`.

---

### 2. Endpoint inventory — defined vs. actually called

Every auth path the app knows about. "Wired" means a service method exists; "Called"
means a screen or cubit actually reaches it in the shipped app.

| Method | Path | Wired | Called | Purpose |
|---|---|:-:|:-:|---|
| `POST` | `/api/auth/sign-up/email` | ✅ | ✅ | Register. Returns **no session**; emails a 6-digit OTP. |
| `POST` | `/api/auth/sign-in/email` | ✅ | ✅ | Email + password sign-in. |
| `POST` | `/api/auth/sign-in/social` | ✅ | ✅ | Native Google / Apple identity-token exchange. |
| `POST` | `/api/auth/sign-out` | ✅ | ✅ | Revoke this session (best-effort, 5s budget). |
| `GET` | `/api/auth/get-session` | ✅ | ✅ | Who is this token? Also the liveness probe. |
| `POST` | `/api/auth/change-password` | ✅ | ✅ | Signed-in password change; revokes all other sessions. |
| `POST` | `/api/auth/email-otp/send-verification-otp` | ✅ | ✅ | Send/resend the sign-up verification code. |
| `POST` | `/api/auth/email-otp/verify-email` | ✅ | ✅ | Redeem the sign-up code **and** receive a session. |
| `POST` | `/api/auth/email-otp/request-password-reset` | ✅ | ✅ | Step 1 of password reset — email a code. |
| `POST` | `/api/auth/email-otp/reset-password` | ✅ | ✅ | Step 2 — verify code + set new password in one call. |
| `POST` | `/api/auth/forget-password` | ✅ | ❌ | Link-based reset (web dashboard). `ForgotPasswordCubit` exists and is registered in DI but **no screen constructs it** — the app's Forgot-password screen navigates straight to the OTP screen instead. |
| `POST` | `/api/auth/reset-password` | path constant only | ❌ | The link-based completion step. No service method, no caller. |
| `POST` | `/api/auth/send-verification-email` | ✅ | ❌ | `AuthService.sendVerificationEmail(email)` exists and posts `{"email": "..."}`; nothing in the UI calls it. The OTP resend path is used instead. |
| `GET` | `/students/me` | ✅ | ✅ | The student profile. |
| `PATCH` | `/students/me` | ✅ | ✅ | Update `phoneNumber` and/or `bio` — **nothing else**. |
| `GET` | `/students/me/preferences` | ✅ | ✅ | Preferred category ids. |
| `PUT` | `/students/me/preferences` | ✅ | ✅ | Replace preferred category ids. |
| `DELETE` | `/students/me` | — | — | **Does not exist.** See §13. |

Also referenced by the wider app but documented elsewhere:
`/api/auth/*` is public; **every other endpoint requires a bearer token unless
explicitly marked public** (`docs/student_api.md`). A missing or invalid token
returns 401.

**A website should implement the two `forget-password` / `reset-password` link
endpoints as a first-class flow** — they are the natural web equivalent of the
mobile OTP dance, and the backend already exposes them. Keep the OTP flow too if
you want parity with the app's copy and behaviour, but the link flow is strictly
better on a device with a mail client one tab away. Both are specified in §3.

Provenance: `lib/core/network/api_endpoints.dart`,
`lib/feature/auth/services/auth_service.dart`,
`lib/feature/auth/services/auth_service_impl.dart`,
`lib/core/di/service_locator.dart`.

---

### 3. Endpoint reference — requests and responses

Request bodies below are exactly what the app sends: keys in this order, optional
keys **omitted entirely** when null or empty (never sent as `null` or `""` — the
API validates strictly and rejects unknown/empty fields).

#### 3.1 `POST /api/auth/sign-up/email`

Public. Creates the account. **Does not sign the user in.**

Request:

```json
{
  "name": "Asha Sharma",
  "email": "student@example.com",
  "password": "hunter2hunter2",
  "accountType": "student",
  "phoneNumber": "+9779800000000",
  "bio": "Aspiring developer"
}
```

* `name` — trimmed before sending. Required.
* `email` — trimmed. Required.
* `password` — sent verbatim (never trimmed). Required.
* `accountType` — **always the literal `"student"`**, hardcoded by the client. Passing
  `"instructor"` on this endpoint auto-creates an instructor organization, which a
  student app/site must never do.
* `phoneNumber` — optional; omitted if null or empty.
* `bio` — optional; omitted if null or empty. *The mobile sign-up form has no bio
  field, so the app never sends it — the request model supports it.*

Response (200):

```json
{
  "token": null,
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": false,
    "image": null,
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": null
  }
}
```

The client parses this with the same `AuthSession` parser as sign-in, and the null
token is expected and fine: the token write is a no-op for a null/empty token.
Email verification is **mandatory**, so the app immediately routes to the OTP
screen, which sends the code.

Failure cases the app surfaces as a snackbar (`state.failure.displayMessage`):
duplicate email (**UNVERIFIED** status and code — likely 400/409 with a Better Auth
`code`), weak/short password (`PASSWORD_TOO_SHORT`), malformed email.

#### 3.2 `POST /api/auth/sign-in/email`

Public.

Request:

```json
{
  "email": "student@example.com",
  "password": "hunter2hunter2",
  "rememberMe": true
}
```

`email` is trimmed; `password` is not. `rememberMe` defaults to `true` in the
request model and the login screen's "Keep me signed in" checkbox starts **checked**.

Response (200):

```json
{
  "token": "eyJ0eXAi….opaque-session-token",
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": "https://cdn.coursefisher.com/avatars/ck9x1a2b3c4d.png",
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": "Learning Flutter"
  }
}
```

Also sends `set-auth-token: <token>` as a response header.

Failure cases:

| Condition | Status / body | What the client does |
|---|---|---|
| Wrong password / unknown email | 401 (credential endpoint, so **no** session teardown) | snackbar with the server message |
| Email not verified | **403** with `"code": "EMAIL_NOT_VERIFIED"` | shows `Please verify your email to continue.`, waits 1 second, then pushes the OTP screen with `purpose = signup` and the typed email — which sends a fresh code |
| Rate limited | 429 | snackbar with the server message |

The `EMAIL_NOT_VERIFIED` branch is the only place the login screen navigates; every
other success is handled by the router's redirect (see §7). The login cubit never
navigates on success.

#### 3.3 `POST /api/auth/sign-in/social`

Public. The native identity-token exchange. **The nesting is the single easiest
thing to get wrong in this entire document.**

Request — Google:

```json
{"provider":"google","idToken":{"token":"header.payload.signature"}}
```

Request — Apple:

```json
{"provider":"apple","idToken":{"token":"header.payload.signature"}}
```

The full request model also supports, though nothing currently sends them:

* `idToken.accessToken` — added inside the `idToken` object when an access token is
  available.
* `callbackURL` — a top-level key, for the browser-redirect OAuth flow.

Serialisation rules, exactly:

* `provider` is always present.
* `idToken` is present **only** when a token exists, and always as an **object**
  `{"token": "<jwt>"}`, never a bare string.
* `nonce` is **never** sent (see §10.2).
* With no token, the `idToken` key vanishes entirely and the body is just
  `{"provider":"google"}`.

**Why a bare string silently fails.** Better Auth reads the credential from
`idToken.token`. Given `"idToken": "<jwt>"` it finds no credential, decides this is
a browser OAuth start, and answers **200** with a redirect payload:

```json
{
  "url": "https://accounts.google.com/o/oauth2/auth?client_id=...",
  "redirect": true
}
```

That is a 200 with no error, which is how this bug survives code review. The
client's session parser **rejects it** rather than fake a session — if it parsed,
the router would send a signed-out user to Home. Pinned by
`test/google_sign_in_test.dart` and `test/apple_sign_in_test.dart`.

Successful response: identical shape to `sign-in/email` (token + user), with the
`set-auth-token` header.

#### 3.4 `GET /api/auth/get-session`

Session-protected. Answers "who is this token?".

Response (200) when the session is alive:

```json
{
  "session": {
    "id": "sess_9f2c",
    "userId": "ck9x1a2b3c4d",
    "expiresAt": "2026-10-28T09:14:00.000Z"
  },
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": null,
    "accountType": "student",
    "phoneNumber": null,
    "bio": null
  }
}
```

The client only reads `user`; the `session` object is ignored entirely (its exact
fields are **UNVERIFIED** — the shape above is illustrative).

**The trap.** When the bearer token maps to no session, Better Auth answers
**200 with a null/empty body** — it does **not** 401 here. So an empty 200 is the
*only* signal that a stored token is dead. The client therefore treats
"`json` is not an object, or `json.user` is null" as a **401-equivalent** and
tears the session down. Treating it as a generic parse error instead leaves the
user in a signed-in shell backed by a token the server has already forgotten,
permanently.

Provenance: `AuthServiceImpl.currentUser`; pinned by `test/change_password_test.dart`
("reports sessionEnded when the probe finds no session", which stubs `get-session`
as `{}`).

#### 3.5 `POST /api/auth/sign-out`

Session-protected. Body: **none**. Response body: ignored.

The app treats this as **best effort**:

* It is given a **5-second** budget. On timeout the app logs
  `sign-out revoke timed out after 5s — continuing with the local wipe` and moves
  on. The request is **not cancelled** — it may still land and revoke the session;
  the client just stops waiting.
* The native Google session is dropped next (also 5-second budget, errors
  swallowed). Without this the SDK silently reuses the last account and the picker
  never reappears.
* **All local storage is wiped regardless of what failed** (`clearAll()`, a
  full `deleteAll` of the secure namespace).

So a user is always fully signed out locally even when the network call fails.

#### 3.6 `POST /api/auth/change-password`

Session-protected. The app always asks for other sessions to be revoked — a
password change is the one moment where kicking every other device off is the point.

Request (exactly this, pinned by test "sends exactly the documented body"):

```json
{
  "currentPassword": "hunter2hunter2",
  "newPassword": "correct-horse-battery",
  "revokeOtherSessions": true
}
```

Response (200):

```json
{ "token": "new-opaque-session-token", "user": { "...": "..." } }
```

**The trap.** Better Auth implements `revokeOtherSessions` by dropping **all** of
the user's sessions — *including the caller's* — and minting a fresh one. On mobile
there is no cookie jar to absorb that: if the replacement token does not reach
storage, the session dies silently and the next request 401s the user out of a
password change that actually succeeded. A browser with a session cookie is mostly
insulated, but a web client using the bearer model has exactly the same problem.

The resolution algorithm, in order:

1. Read the stored token before the call (`tokenBefore`).
2. POST. If it fails, **return the failure and leave the stored token untouched**.
3. Read the stored token again. If it **changed**, the interceptor captured a
   `set-auth-token` header → outcome `sessionKept`. Log:
   `change-password: session rotated via set-auth-token header`.
4. Else if the response body carries a non-empty `token` → write it → outcome
   `sessionKept`. Log: `change-password: session rotated via body`.
5. Else if `revokeOtherSessions` was **false** → nothing was revoked, the arriving
   token is still the session → `sessionKept`.
6. Else **probe `GET /api/auth/get-session`**. Log:
   `change-password: no replacement token — probing get-session`.
   * Probe comes back unauthorized (including the empty-200 case) → outcome
     `sessionEnded`. Log: `change-password: this session was revoked too`.
   * Probe still resolves a user → `sessionKept` (the token is demonstrably alive,
     so the user must **not** be pushed back to login).

All six branches are pinned in `test/change_password_test.dart`.

Rejections — 400 with a `code` (older builds send only a message, so the client
matches both, case-insensitively, against `"<code> <message>"` uppercased):

| Signal contains | Copy shown | Attached to field |
|---|---|---|
| `INVALID_PASSWORD` / `INVALID PASSWORD` / `INCORRECT PASSWORD` | `That current password is incorrect.` | Current password |
| `CREDENTIAL_ACCOUNT_NOT_FOUND` / `DOES NOT HAVE A PASSWORD` | `This account signs in with Google, so there's no password to change.` | — (form-level) |
| `PASSWORD_TOO_SHORT` | `That password is too short. Please choose a longer one.` | New password |
| `PASSWORD_TOO_LONG` | `That password is too long. Please choose a shorter one.` | New password |
| anything else | the failure's `displayMessage` | — |

Note the Google-only copy names Google specifically even though Apple accounts hit
the same server condition. An Apple-only account changing its password would see
copy about Google. A web build should generalise this to *"This account signs in
with Google or Apple, so there's no password to change."*

#### 3.7 `POST /api/auth/email-otp/send-verification-otp`

Public. Sends (or resends) the sign-up verification code.

Request:

```json
{ "email": "student@example.com", "type": "email-verification" }
```

`type` is the Better Auth OTP kind and defaults to the literal
`"email-verification"` in the request model; the app never overrides it.

Response: `{ "success": true }` — the client ignores the body entirely and only
cares that it was not an error.

Rate limit: **3 requests per 60 seconds** per the endpoint's own throttle
(`api_endpoints.dart` comment). The client additionally enforces its own
30-second cooldown (§9.4), so it cannot trip this in normal use. A 429 surfaces as
a snackbar with the server message.

#### 3.8 `POST /api/auth/email-otp/verify-email`

Public. Verifies the sign-up code **and returns a session** — this is what actually
signs a new account in.

Request:

```json
{ "email": "student@example.com", "otp": "419273" }
```

Response (200): identical shape to `sign-in/email` (token + user), plus the
`set-auth-token` header. No separate `get-session` call is needed.

Rejections (400) carry a `code`, mapped to copy:

| `code` | Copy |
|---|---|
| `INVALID_OTP` | `Incorrect code. Please try again.` |
| `OTP_EXPIRED` | `Code expired. Request a new one.` |
| `TOO_MANY_ATTEMPTS` | `Too many attempts. Request a new code.` |
| anything else | the failure's `displayMessage` |

#### 3.9 `POST /api/auth/email-otp/request-password-reset`

Public. Step 1 of the password reset.

Request:

```json
{ "email": "student@example.com" }
```

Response: `{ "success": true }` — **always**, whether or not the email is
registered. This is deliberate account-enumeration protection, and it means the UI
can never tell the user "no such account". The app's copy reflects that: it says a
code *was sent* and moves on.

#### 3.10 `POST /api/auth/email-otp/reset-password`

Public. Step 2 — verifies the code and sets the new password **in one call**. There
is no standalone "verify this reset code" endpoint, which is why the OTP screen for
this purpose carries the code forward instead of redeeming it (§9.4).

Request:

```json
{
  "email": "student@example.com",
  "otp": "419273",
  "password": "correct-horse-battery"
}
```

Response: success envelope; the client ignores the body. **It does not return a
session** — the app immediately calls `POST /api/auth/sign-in/email` with the new
password to establish one (§9.5).

Rejections: 400 with `INVALID_OTP` / `OTP_EXPIRED` / `TOO_MANY_ATTEMPTS`, mapped to
the same copy as §3.8.

#### 3.11 `POST /api/auth/forget-password` — wired, never called

Public. Link-based reset, used by the web dashboard.

Request:

```json
{ "email": "student@example.com", "redirectTo": "https://dashboard.coursefisher.com/reset" }
```

`redirectTo` is optional and omitted when null. The app's
`ForgotPasswordCubit.submit(email)` trims the email and sends `{ "email": … }` with
no `redirectTo`, but **no screen ever constructs that cubit** — the Forgot-password
screen navigates straight to the OTP screen. The cubit is nonetheless registered in
DI, so this is dead-but-maintained code.

Response: **UNVERIFIED** (the client parses nothing).

#### 3.12 `POST /api/auth/reset-password` — path constant only

Public. The completion step of the link flow. Only a path constant exists in the
app; there is no service method, no request model and no caller. Request/response
shape is **UNVERIFIED** — consult Better Auth's own docs, which specify
`{ "newPassword": "...", "token": "<from the emailed link>" }`.

#### 3.13 `POST /api/auth/send-verification-email` — wired, never called

Session-protected or public (**UNVERIFIED**). Request as the app would send it:

```json
{ "email": "student@example.com" }
```

Response: ignored. No caller.

#### 3.14 `GET /students/me`

Session-protected.

Response (200) — the documented shape:

```json
{
  "id": "ck9x1a2b3c4d",
  "name": "Asha Sharma",
  "email": "student@example.com",
  "phoneNumber": "+9779800000000",
  "bio": "Learning Flutter",
  "accountType": "student",
  "image": "https://cdn.coursefisher.com/avatars/ck9x1a2b3c4d.png"
}
```

The client's parser is **defensive about wrapping**: if the body has a
`user` object it parses that; else if it has a `student` object it parses that;
else it parses the body itself. Field names beyond
`name`/`email`/`phoneNumber`/`bio` are not fully specified by the backend docs, so
`id` is coerced with `toString()` (it may arrive as a number) and the avatar is read
from `image` **or** `avatarUrl`.

#### 3.15 `PATCH /students/me`

Session-protected. **This is the entire mutable surface of a student profile.**

Request — the app sends only the keys it has values for:

```json
{ "phoneNumber": "+9779800000000", "bio": "Learning Flutter" }
```

Constraints from `docs/student_api.md`: `phoneNumber` ≤ 32 characters, `bio` ≤ 1000
characters. Both optional.

Response: the updated student, same shape as `GET /students/me`. The client replaces
its cached profile with the response wholesale.

**`name`, `email` and `image` cannot be changed.** There is no avatar upload
endpoint anywhere in the student API. See §11.3 and §17.

#### 3.16 `GET /students/me/preferences`

Session-protected. Returns the student's preferred category ids.

The client accepts **four** shapes, because the backend's is not pinned:

```json
[1, 4, 7]
```
```json
{ "categoryIds": [1, 4, 7] }
```
```json
{ "data": [1, 4, 7] }
```
```json
[ { "id": 1 }, { "id": 4 } ]
```

Parsing: take the list (bare array, or the array under `categoryIds`, or the array
under `data`, else empty), map each element to `element.id` if it is an object else
the element itself, keep only `int` values. Anything non-integer is silently
dropped.

**UNVERIFIED**: which of the four the backend actually returns.

#### 3.17 `PUT /students/me/preferences`

Session-protected. **Replaces** the set (not a merge).

Request:

```json
{ "categoryIds": [1, 4, 7] }
```

The array must be **non-empty** per `docs/student_api.md`. The app enforces this
client-side: saving an empty selection skips the request entirely and just leaves
the screen (§12).

Response: parsed with the same four-shape tolerance as the GET, and the result
replaces the in-memory preference list.

---

### 4. Data models — `AuthUser`, `AuthSession`, `StudentModel`

#### 4.1 `AuthUser` — the signed-in student as Better Auth describes them

Parsed from the `user` object on sign-in / sign-up / verify-email /
`get-session` responses.

| Field | JSON key | Type | Null? | Default when absent | Notes |
|---|---|---|---|---|---|
| `id` | `id` | string | no | `""` | Coerced with `toString()` — may arrive as a number. **An empty id is the tell that the response described no user at all.** |
| `email` | `email` | string | no | `""` | |
| `name` | `name` | string | no | `""` | |
| `emailVerified` | `emailVerified` | bool | no | `false` | Read but never gated on client-side; the *server* enforces verification via `EMAIL_NOT_VERIFIED` on sign-in. |
| `image` | `image` | string | yes | `null` | Avatar URL. |
| `accountType` | `accountType` | string | yes | `null` | `"student"` in practice. |
| `phoneNumber` | `phoneNumber` | string | yes | `null` | |
| `bio` | `bio` | string | yes | `null` | |

**No aliases.** Every key is exact; there is no tolerant fallback on this model.
`fromJson` never throws — missing fields default as above — which is exactly why an
empty `id` is used as the sentinel for "this body had no user in it".

`copyWith` can change only `name`, `image`, `phoneNumber`, `bio`, `emailVerified`;
`id`, `email` and `accountType` are carried through unchanged.

`toJson` is an exact mirror of `fromJson` (all eight keys, nulls included) so a
resolved user can be cached verbatim and rehydrated next launch.

#### 4.2 `AuthSession`

| Field | JSON key | Type | Null? |
|---|---|---|---|
| `token` | `token` | string | **yes** — sign-up legitimately returns null |
| `user` | `user`, else `data.user`, else **the whole body** | `AuthUser` | no |

Parsing, in order:

1. **If `json.redirect == true` OR `json.url` is a string → throw a parse error**
   with the message `The server started a browser OAuth redirect instead of
   returning a session.` This is the token-less-social-sign-in case (§3.3) and it
   must never parse into a session.
2. Find the user object: `json["user"]`, else `json["data"]["user"]`, else fall back
   to treating the whole body as the user.
3. Parse it as `AuthUser`. **If `user.id` is empty → throw** with the message
   `The response contained no user.`
4. Return `{ token: json["token"], user }`.

Both throws are pinned in `test/google_sign_in_test.dart`.

#### 4.3 `StudentModel` — the profile

| Field | JSON keys accepted | Type | Null? | Default |
|---|---|---|---|---|
| `id` | `id` | string | no | `""` (coerced with `toString()`) |
| `name` | `name` | string | no | `""` |
| `email` | `email` | string | no | `""` |
| `phoneNumber` | `phoneNumber` | string | yes | `null` |
| `bio` | `bio` | string | yes | `null` |
| `accountType` | `accountType` | string | yes | `null` |
| `avatarUrl` | **`image`, else `avatarUrl`** | string | yes | `null` |

Wrapper tolerance: the parser first looks for a `user` object, then a `student`
object, then uses the body directly.

Derived:

* `initials` — split `name` on whitespace, drop empties, take the **first two**
  parts, uppercase each part's first character, join. `"Asha Sharma"` → `"AS"`.
  Empty name → the literal `"?"`.
* `StudentModel.fromAuthUser(user)` — maps `id`, `name`, `email`, `phoneNumber`,
  `bio`, `accountType`, and `avatarUrl` ← `user.image`. This is how the profile
  header paints instantly (§11.1).

`copyWith` accepts only `phoneNumber` and `bio` — everything else is immutable,
mirroring the `PATCH` surface.

---

### 5. Session storage and caches

Two separate stores, answering two different questions at two different speeds.

#### 5.1 Token storage — "is this device signed in?"

Key: `session_token`, in the platform secure store (iOS Keychain / Android
Keystore-backed encrypted prefs).

Behaviours the web build must reproduce in spirit:

* **Single-flight reads.** At cold start, the bootstrap and the session refresh both
  ask for the token in the same instant. Each spawning its own read is how a
  signed-in user briefly looked signed out at launch — one caller got a transient
  null while another got the token. All concurrent readers share one in-flight read;
  once loaded, reads are synchronous from memory.
* **3-second read timeout, one retry, 150 ms apart.** A wedged platform channel
  *blocks* rather than throwing, so only a deadline can rescue it. After two failed
  attempts the read resolves as "no token" — recoverable, in a way that never
  leaving the splash screen is not.
* **An empty string on disk reads as `null`.**
* **A write that lands mid-read wins.** If a `write()`/`clear()` completed while a
  read was in flight, the fresher value is kept rather than clobbered by the disk
  snapshot.
* **Writes verify.** After writing, the value is read back and a mismatch is logged
  loudly (`Token write did NOT persist!`).
* **Clears never throw.** Both `clear()` (this key) and `clearAll()` (the whole
  namespace) drop the in-memory copy *first*, then delete with a 3-second deadline
  and swallow any failure. An unguarded failure used to escape `signOut()` /
  `onSessionExpired()` and abort the rest of the sign-out — leaving the cubit signed
  out while the token stayed on disk for the next launch to find. A token that
  survives on disk is reconciled at next launch by `get-session`.

Web equivalent: a session cookie set by the API is strictly better than
`localStorage` (XSS-exfiltratable) or `sessionStorage` (lost per tab). If the bearer
model is kept, keep the token in memory plus a `httpOnly`-impossible fallback and
accept the XSS exposure knowingly. The single-flight and "empty reads as null" rules
still apply.

#### 5.2 User cache — "who is it?"

Key: `session_user`, same secure store, holding the JSON of `AuthUser.toJson()`
(all eight keys). Mirrored in memory so repeated reads on the launch path don't pay
a platform round-trip.

Why it exists: the token is a local read, the profile is a network round-trip that
can fail or hang. Caching the profile lets the app enter the signed-in UI
immediately — with a real name and avatar — and reconcile with the server
afterwards, instead of blocking the splash on a request that may never land.

* Read timeout: **3 seconds**, same reason as the token. A wedged read would
  otherwise strand the app in the pre-resolution state forever.
* A corrupt or unreadable cache is treated as "no cached user" — never a launch
  failure. `get-session` repopulates it.
* Written on **every** successful session resolve; cleared on sign-out and on a
  server-confirmed dead session.
* Writes are best-effort: the in-memory copy still serves the session if the disk
  write fails.

Only non-sensitive display fields live here, but it uses the same encrypted store as
the token so nothing about the user sits in plaintext on disk.

Web equivalent: `localStorage` under a versioned key is fine for this — it is
display data the user already sees. It must be cleared on sign-out.

#### 5.3 The onboarding flag

Key: `onboarding_completed`, value the literal string `"true"`. Deliberately in its
**own Android preferences file** so the token store's `clearAll()` (a full
`deleteAll`, fired on explicit sign-out) never wipes it — a returning, signed-out
student must not be dragged back through the tour. On iOS the keychain is app-wide,
so a full sign-out there *does* re-show the tour; that is accepted as a deliberate
"start fresh" action.

3-second read timeout; **any** failure or timeout resolves as "not completed",
because the router holds the splash until this flag is known and the worst case
(re-showing the tour) beats never launching.

Web equivalent: `localStorage['onboarding_completed'] === 'true'`. Sign-out must
**not** clear it.

---

### 6. Session lifecycle state machine

#### 6.1 The two orthogonal axes

The app deliberately keeps *whether we are signed in* and *whether we last managed
to reach the server* as **separate** facts. Collapsing them is what makes an offline
launch look like a sign-out.

**`AuthStatus`** — who the user is:

| Value | Meaning |
|---|---|
| `unknown` | Pre-bootstrap. The router shows a splash. **Never reappears once resolved.** |
| `authenticated` | Signed in. |
| `unauthenticated` | Signed out, and not browsing as a guest. |
| `guest` | "Skipped login" — browsing the app without an account. Login is optional. |

**`SessionSync`** — how the in-memory user relates to the server:

| Value | Meaning |
|---|---|
| `idle` | No refresh attempted (signed out, or guest). |
| `refreshing` | A `get-session` call is in flight. |
| `stale` | The user came from cache or a previous fetch, and the most recent refresh failed for a reason that does **not** imply a dead session (offline, timeout, 5xx). **The user stays signed in.** The UI may show a subtle "offline data" affordance. |
| `fresh` | The user was confirmed by the server on the last refresh. |

Derived flags the UI reads:

* `isResolved` = `status != unknown`
* `isAuthenticated` = `status == authenticated`
* `isGuest` = `status == guest`
* `isStale` = `isAuthenticated && sync == stale` — for an offline banner, **never**
  for gating access
* `isAwaitingProfile` = `isAuthenticated && user == null` — show skeletons, not an
  empty state, since a user *is* on the way

`copyWith` has an explicit `clearUser` flag, because `user ?? this.user` alone can
never clear the user — which silently leaks the previous account's name into a
signed-out state.

#### 6.2 Cold start (`bootstrap`)

Kicked off from dependency setup, before the first frame, and **not awaited**.

```
bootstrap():
  try:
    token = tokenStorage.read()
    log "Launch: stored token = NULL | <n> chars"
    if token is null or empty:
      log "Launch: no token, skipping get-session"
      userCache.clear()
      emit { status: unauthenticated, user: null, sync: idle }
      return
    cachedUser = userCache.read()
    emit { status: authenticated, user: cachedUser, sync: refreshing }   # may be null
    refreshSession()
  catch e:
    log "Bootstrap failed, resolving as signed out: <e>"
    emit { status: unauthenticated, user: null, sync: idle }
    try: userCache.clear(); authService.clearSession()
    catch: log "Bootstrap cleanup failed"
```

**Resolving as signed out must mean signed out *everywhere*.** Emitting alone left
the token on disk, and the router used to read that token to decide who may be in
the app — so the app let the user in while every login-gated screen showed its
signed-out gate, and the login screen itself bounced back to Home. The router no
longer trusts the token over the session state, but the two must not drift apart in
the first place.

Note the app enters the signed-in UI with `sync: refreshing` and a possibly-null
user. That is the whole point: the shell paints immediately.

#### 6.3 `refreshSession`

**Single-flight**: concurrent callers await the same future. The root widget's
`initState` calls `refreshSession()` at launch, which *joins* the request bootstrap
already started rather than racing it.

```
refreshSession():
  token = tokenStorage.read()
  if token is null or empty:
    log "No stored token — skipping get-session"
    if status != guest:
      sessionGeneration++
      emit { status: unauthenticated, user: null, sync: idle }
      userCache.clear()
    return

  if sync != refreshing: emit(sync = refreshing)
  generation = sessionGeneration
  result = GET /api/auth/get-session
  log "get-session -> SUCCESS | FAILURE <type>"

  if generation != sessionGeneration:
    log "Discarding get-session: session changed"
    return                                    # a sign-out/guest switch raced us

  switch result:
    Success(user):        userCache.write(user)
                          emit { status: authenticated, user, sync: fresh }
    Failure(unauthorized): onSessionExpired()
    Failure(other):       log "Session refresh failed, keeping current status: <type>"
                          emit(sync = stale)   # STAY SIGNED IN
```

The generation counter is the guard against a stale response overwriting a newer
decision: `signOut`, `onSessionExpired` and `continueAsGuest` each increment it, so
an in-flight `get-session` that lands afterwards is discarded.

**There is no resume-time refresh.** A comment in the root widget describes one, but
no lifecycle listener is constructed there — `refreshSession()` runs once, in
`initState`. (The notifications cubit *does* have an `AppLifecycleListener`, for
push-token retry; that is a different concern.) A web build in a long-lived tab
should refresh on `visibilitychange` → visible, or on a focus event, which is the
browser's equivalent of resume.

#### 6.4 The other transitions

| Call | Trigger | Effect |
|---|---|---|
| `onAuthenticated(user)` | email sign-in, social sign-in, verify-email, password-reset auto-sign-in | `userCache.write(user)`; emit `{ authenticated, user, refreshing }`; then `refreshSession()` |
| `onSessionExpired()` | a 401 on any session-protected endpoint, an empty-200 `get-session`, or a change-password that revoked this device | **No-op if already `unauthenticated`.** Else: generation++; emit `{ unauthenticated, user: null, idle }`; `userCache.clear()`; `authService.clearSession()` — which drops the native Google session and deletes the token **without** POSTing sign-out (the token is already rejected, so posting it just fails) |
| `continueAsGuest()` | the login screen's "Skip" pill | generation++; emit `{ guest, user: null, idle }`. **Synchronous** — no I/O, nothing persisted. |
| `signOut()` | the Profile → Log out dialog | generation++; `authService.signOut()` (§3.5); `userCache.clear()`; emit `{ unauthenticated, user: null, idle }` |

**Guest mode is not persisted.** Relaunching the app after choosing Skip returns the
user to `unauthenticated`, which means the router sends them to `/login` again (the
onboarding flag is already set, so they do not see the tour). A web build faces the
same choice; if it persists guest mode, note that this is a deliberate *divergence*
from the app.

#### 6.5 Sign-out, in full

The Profile screen's teardown, in this exact order, because the order matters:

1. **Unregister this device's push token first**, with a **5-second** budget. It is a
   session-protected request, so it has to go out while the bearer token is still
   valid — otherwise the device keeps receiving the previous account's push. Both
   bounded *and* wrapped in try/catch: this used to be an unprotected await, so a
   throw here (or a request inheriting the 3-minute HTTP timeout) abandoned the rest
   of the sign-out entirely, leaving the user signed in with push already torn down.
   On timeout it logs `Push unregister timed out — continuing the sign-out`.
2. `AuthCubit.signOut()` — revoke server-side, wipe all local storage, flip state.
3. Reset the singleton caches so the next account starts clean: the profile cubit,
   the wishlist cubit, and the **Home** cubit (because `recommended` is
   personalised).

The router's guard then sees the signed-out state and routes to `/login`
automatically; the sign-out path never navigates itself.

Web equivalent: same order. Unregister the push subscription (if any) before
dropping the session, then clear the token, then clear every personalised cache
(profile, wishlist, home/recommendations, notifications).

---

### 7. The router redirect guard

The app uses a single, centralised redirect. Every route in the app passes through
it, and it re-runs whenever any of three sources change: the session state, the
onboarding gate, or the preferences-prompt gate.

#### 7.1 Inputs

```
location              the path being navigated to
onboardingLoaded      has the persisted onboarding flag been read yet?
onboardingCompleted   has the tour been finished/skipped?
isGuest               session status == guest
isAuthenticated       session status == authenticated
sessionResolved       session status != unknown
hasToken              a non-empty token exists on disk
preferencesPending    the one-time post-sign-up preferences prompt is owed
```

The token read is the only asynchronous step, and **any failure is treated as "no
token"**: if it threw, the redirect would complete with an error and the router
would sit on a blank splash with nothing to explain it. It logs
`Redirect token read FAILED: <e>`.

#### 7.2 The decision, in order

```
onSplash      = location == '/'
onOnboarding  = location == '/onboarding'
onAuthFlow    = location ∈ authFlowPaths

1. if !onboardingLoaded:
       return onSplash ? stay : '/'

2. if location == '/webview' or location == '/video':
       return stay                       # reachable in EVERY auth state

3. if isGuest:
       return (onSplash or onOnboarding) ? '/home' : stay

4. signedIn = sessionResolved ? isAuthenticated : hasToken

5. if signedIn:
       if preferencesPending and location != '/profile/preferences':
           return '/profile/preferences?onboarding=true'
       return (onSplash or onOnboarding or onAuthFlow) ? '/home' : stay

6. if !onboardingCompleted:
       return onOnboarding ? stay : '/onboarding'

7. return onAuthFlow ? stay : '/login'
```

#### 7.3 The exact unauthenticated path set

```
authFlowPaths = {
  '/login',
  '/signup',
  '/forgot-password',
  '/verify-otp',
  '/reset-password',
}
```

These are the only paths a signed-out non-guest may occupy. The OTP and
reset-password screens are in the set because they are the steps *before* the
session exists.

Two paths are allowed through in **every** auth state, checked before any auth
branch: `'/webview'` and `'/video'`. The in-app browser is opened from Login
("Become an instructor") by a signed-out user and from Profile by a signed-in one;
the video player must play free-preview lectures for guests.

`'/profile/change-password'` is deliberately **not** in `authFlowPaths`: it needs a
live session, and the guard must send the user to login the moment a password change
ends this device's session.

#### 7.4 The two regressions encoded here — do not "simplify" them away

**Step 4 — trust the session state, not the token, once resolved.** While the
session is still resolving (`unknown`, i.e. the launch path) the stored token is the
only signal available, and using it is what keeps a returning user off a flash of
the login screen. The moment the session *has* resolved, it becomes the only signal
that counts.

Reading `hasToken` unconditionally caused a real bug: every screen gates its content
on the session state, while the guard gated *app access* on the token. Any drift
between the two — a token still on disk after a sign-out whose delete failed, or a
session rejected without the storage wipe landing — put the app in a state where
every tab showed the "Log in" gate but `/login` itself was an auth-flow path with
`hasToken` true, and so bounced straight back to `/home`. **Tapping Log in could
never reach the login screen.**

**Step 7 — "anywhere else" includes in-app screens.** A signed-out non-guest is
redirected to `/login` from *any* path outside the auth flow, not just from
splash/onboarding. That includes every screen they can be sitting on when the
session ends: the Profile tab they just logged out from, or whatever screen a 401
expired the session under. Returning "stay" there left the user parked inside the
tab shell in a signed-out state, staring at a login gate the guard was supposed to
have moved them past. Guests return at step 3, so this cannot strand someone who
deliberately chose to browse without an account.

#### 7.5 Deep links and where a signed-out user lands

**There is no deep-link preservation.** A signed-out non-guest who opens any
non-auth-flow path is sent to `/login`, and after signing in the guard sends them to
`/home` — the originally requested location is **not** remembered and **not**
restored. The same is true of the preferences prompt: it hijacks every location
until it is cleared, then the user lands wherever the guard's step 5 puts them
(`/home` if they were on splash/onboarding/auth, otherwise they stay).

This is a genuine gap on mobile and a much more visible one on the web, where users
share and bookmark URLs. **A website should capture the requested path and restore
it after sign-in** (e.g. `/login?next=/courses/42`), validating `next` against an
allowlist of internal paths to avoid an open redirect. Note this as an intentional
improvement, not a behaviour copied from the app.

#### 7.6 Navigation idioms that matter

* Login is entered with a **replace**, never a push. Pushing the login screen onto
  the shell leaves it stranded on top after sign-in — the guard swaps the underlying
  route to `/home` but cannot pop an imperatively-pushed page. Replacing the stack
  lets the redirect cleanly move login → home on success.
* The OTP and reset-password screens receive their arguments **out of band** (not in
  the URL), specifically so the email never appears in a URL. A route reached with
  the wrong argument type renders a "Not found" screen titled `Not found` with the
  body `Page not found`. A web build has no equivalent of out-of-band route state
  across a reload, so it must either keep the email in component state (and handle
  reload by bouncing to the start of the flow) or accept it as a query parameter and
  live with it appearing in history. **Do not** put the OTP itself in the URL.

---

### 8. Guest mode and login gates

#### 8.1 What a guest can reach

Guest mode is entered from a small floating **"Skip"** pill in the top-right of the
login screen's hero (label `Skip` plus a forward arrow). It calls
`continueAsGuest()` and navigates to `/home`.

The guard (step 3) lets a guest go **anywhere** except splash and onboarding, both
of which bounce to `/home`. Access control then happens *inside* each screen, which
checks `isAuthenticated` and renders a gate instead of its content.

| Surface | Guest sees |
|---|---|
| Home (`/home`) | Full dashboard. The greeting falls back to `Welcome back` (no name) with the subtitle `What do you want to learn today?` and a person icon instead of an avatar. The notification bell renders **nothing**. |
| Explore, Search, Categories | Full content. |
| Course detail (`/courses/:id`) | Full content, including free previews. |
| Advertisement pages | Full content — ads are public. |
| Video player (`/video`) | Works — free-preview lectures must play for guests. |
| In-app browser (`/webview`) | Works. |
| My Learning (`/my-learning`) | Gate. |
| Wishlist (`/wishlist`) | Gate. |
| Profile (`/profile`) | Gate. |
| Notifications (`/notifications`) | Gate. |
| My Transactions (`/transactions`) | Gate. |
| Enrol / buy | Action prompt (below). |
| Save to wishlist (heart) | Action prompt (below). |

#### 8.2 The full-screen gate

One shared component: a 96 px circular medallion with a pink gradient wash
(primary at 18 % → 6 % alpha) holding a 44 px icon in the brand pink, a centred
bold title, a centred grey message, and a filled **`Log in`** button. The body is
scrollable so it never overflows on a short viewport.

Exact copy per surface:

| Surface | Icon | Title | Message |
|---|---|---|---|
| Profile | person outline | `Your profile` | `Log in to manage your account, preferences and certificates.` |
| My Learning | school outline | `Start learning` | `Log in to enroll in courses and track your progress here.` |
| Wishlist | heart outline | `Save your favourites` | `Log in to add courses to your wishlist and pick up where you left off.` |
| Notifications | bell outline | `Stay in the loop` | `Log in to get course announcements, payment updates and Q&A replies.` |
| My Transactions | receipt outline | `Track your payments` | `Log in to see every order and its payment status.` |
| *(component default, unused)* | lock outline | `Sign in to continue` | — |

The Notifications and Transactions gates keep their screen's app bar (`Notifications`
/ `My Transactions`); the three tab gates render behind the bottom nav bar.

#### 8.3 The action prompt

For login-only **actions** rather than whole screens: show a snackbar, hold it for
**1 second** so it can be read, then navigate to login (replace, not push).
Firing a snackbar and navigating in the same frame loses the snackbar behind the new
screen.

| Action | Message |
|---|---|
| Tapping "Enroll now" on a course | `Log in to enroll in this course` |
| Tapping the wishlist heart | `Log in to save courses` |
| *(helper default, unused)* | `Log in to continue` |

Snackbars app-wide: floating behaviour, 4-second default duration, the previous
snackbar is dismissed first, and error snackbars use the theme's error colour.

---

### 9. Screen specs — the auth flow

Route table for this domain:

| Screen | Path | Route arguments |
|---|---|---|
| Splash | `/` | — |
| Onboarding | `/onboarding` | — |
| Login | `/login` | — |
| Sign up | `/signup` | — |
| Forgot password | `/forgot-password` | — |
| OTP verification | `/verify-otp` | out-of-band: `{ email, purpose }` |
| Reset password | `/reset-password` | out-of-band: `{ email, otp }` |
| Change password | `/profile/change-password` | — (session required) |
| Profile | `/profile` | — |
| Edit profile | `/profile/edit` | — |
| Learning preferences | `/profile/preferences` | `?onboarding=true` for the one-time flow |

#### 9.1 Splash (`/`)

Centred column: a 76×76 rounded square (22 px radius) in the brand pink with a soft
pink drop shadow, holding a white "play lesson" glyph; 24 px gap; the app name
**Course Fisher** in bold; 28 px gap; a 24 px pink circular spinner (2.4 px stroke).

It is only ever visible while the onboarding flag and the session are resolving. The
guard holds here until `onboardingLoaded`, so on a healthy launch it flashes for a
few frames. Worst case it is bounded by the storage deadlines: 3 s (+150 ms +3 s) for
the token and 3 s for the onboarding flag, with a 5-second hard ceiling on the
onboarding load.

#### 9.2 Login (`/login`)

Layout: a full-bleed hero illustration at the top that paints **behind** the status
bar, with the form below it in a scroll view.

* Hero height animates (250 ms, ease-out) between
  `clamp(viewportHeight * 0.36, 200, 260)` when idle and
  `clamp(viewportHeight * 0.24, 188, 240)` when the keyboard is open. When the
  keyboard opens the *form* area shrinks and scrolls to the focused field; the hero
  stays put.
* Form gutter: 24 px each side. 24 px above the first field.
* The **Skip** pill is positioned over the hero at `topInset + 8` from the top and
  16 from the right: a translucent surface pill (72 % alpha) with a hairline border,
  `Skip` in bold plus a 16 px forward arrow.

Fields and controls, top to bottom:

1. **Email** — label `Email`, hint `student@example.com`, mail-outline prefix icon,
   email keyboard, "next" action.
2. 14 px gap.
3. **Password** — label `Password`, hint `Enter your password`, lock-outline prefix,
   obscured with a reveal toggle, "done" action; submitting from the keyboard
   submits the form.
4. 4 px gap.
5. A row: a 24×24 checkbox (**checked by default**), 10 px gap, the label
   `Keep me signed in`, then a right-aligned text button `Forgot?` → `/forgot-password`.
6. 16 px gap.
7. Primary button **`Log in`** — full width, 54 px tall, filled in **ink**
   (`onSurface`) rather than brand pink, with white-on-ink label. Shows a 22 px
   spinner while the *email/password* request is in flight — **not** while a social
   sign-in is in flight (that spinner belongs on the provider tile).
8. 12 px gap.
9. Outlined secondary button **`Become an instructor`** — full width, 52 px tall,
   with a "cast for education" icon. Opens
   `https://dashboard.coursefisher.com/signup` in the **system browser**, not an
   in-app WebView: signup ends in an email verification link and, for Google signup,
   a Play-Services consent screen — both of which leave or are refused inside a
   WebView, stranding the user on a dead page. On failure:
   `Couldn't open the signup page` (error snackbar).
10. 20 px gap.
11. A labelled hairline divider: `or continue with`.
12. The social row (§10.4). While **any** sign-in is in flight the row is
    pointer-inert; it additionally fades to 40 % opacity (150 ms) only when the
    *email* flow is the one running — when a provider is pending, its own tile spins
    and dimming would bury that spinner.
13. 16 px gap.
14. Footnote, centred and wrapping: `New to Course Fisher?` + text button
    `Create an account` → `/signup`.
15. 12 px gap.

Status bar is forced transparent with dark icons.

**Failure handling.** On a status change to failure with a non-null failure:

* if it was `EMAIL_NOT_VERIFIED` → `Please verify your email to continue.`, 1-second
  hold, then push `/verify-otp` with `{ email: <trimmed input>, purpose: signup }`
* otherwise → an error snackbar with the failure's display message

**Success is never handled here.** The login cubit hands the session to the session
owner and the router redirects.

**State machine (login cubit).**

```
idle
  ├─ signInWithEmail  → submitting (failure cleared, pendingProvider = null)
  │     ├─ Success    → success        (+ onAuthenticated(user) → router → /home)
  │     └─ Failure    → failure        (+ emailNeedsVerification = code == 'EMAIL_NOT_VERIFIED')
  └─ signInWithProvider(p)
        ├─ p ∉ {google, apple} → failure, message
        │     'Only Google and Apple sign-in are available right now.'
        │     (no request is made)
        └─ submitting (pendingProvider = p)
              ├─ Success           → success (+ onAuthenticated)
              ├─ Failure(cancelled)→ idle, failure cleared   # a dismissed sheet is not an error
              └─ Failure(other)    → failure
```

Both `emailNeedsVerification` and `pendingProvider` **reset unless explicitly
carried** on every state change — a request that ends, however it ends, is no longer
pending.

#### 9.3 Sign up (`/signup`)

App bar: transparent, no elevation, a back arrow that pops.

Body, 24 px gutters, scrollable:

1. 4 px, then the **brand header**: a 52×52 pink rounded square (16 px radius) with
   a soft pink shadow and a white "play lesson" glyph; 14 px gap; the app name in
   bold with the tagline `Skills that move your career forward` beneath it in small
   grey text.
2. 28 px gap.
3. Headline `Create your student account` (bold, tight leading, −0.4 letter-spacing)
   with the subtitle
   `Join Course Fisher to enroll in courses, take quizzes and earn certificates.`
4. 24 px gap, then the form — fields separated by 16 px:
   * **Full name** — hint `Asha Sharma`, person-outline icon, name keyboard.
   * **Email** — hint `student@example.com`, mail-outline icon.
   * **Phone number (optional)** — hint `+9779800000000`, phone-outline icon, phone
     keyboard. *That literal "(optional)" is part of the label.*
   * **Password** — hint `At least 8 characters`, lock-outline icon, obscured.
   * **Confirm password** — hint `Re-enter your password`, lock-outline icon,
     obscured, "done" action submits.
5. 6 px gap, then a row: a 24×24 checkbox (**unchecked by default**), 10 px gap, and
   the text `I agree to the Terms of Service and Privacy Policy.` in small grey type
   with 1.4 line height. **This is plain text with no links** — a website must link
   both documents here.
6. 18 px gap, then the primary button **`Create account`** (same ink-filled style,
   spinner while submitting).
7. 16 px gap, then the footnote `Already have an account? ` + `Log in`, which **pops**
   back.

**Submit** unfocuses, validates the form, then — separately — checks the terms
checkbox. An unchecked box shows the error snackbar
`Please accept the Terms to continue.` and makes no request. Note the ordering:
field validation runs first, so a form with both problems shows field errors and no
snackbar.

**Success routes onward, it does not sign in.** On success the screen pushes
`/verify-otp` with `{ email: <trimmed>, purpose: signup }`. On failure, an error
snackbar with the display message.

The screen sends `name`, `email`, `password`, `phoneNumber` — **never `bio`**, even
though the request model supports it.

#### 9.4 OTP verification (`/verify-otp`)

One screen serving both flows, driven by a `purpose` of `signup` or `passwordReset`.
Digit count: **6**. Resend cooldown: **30 seconds**.

**What the arguments carry.** `{ email: String, purpose: signup | passwordReset }`.
The email is passed out of band so it never appears in a URL, and it is the value the
send/verify calls use — the screen has no email input.

**Copy by purpose:**

| | `signup` | `passwordReset` |
|---|---|---|
| Title | `Verify your email` | `Verify it's you` |
| Lead sentence | `Enter the 6-digit code we sent to confirm your account at` | `Enter the 6-digit code we just sent to` |
| Primary CTA | `Verify` | `Continue` |

The lead is rendered as rich text: the sentence in grey, then a space, then the
**email in bold ink**, then a literal `.` — so the user can sanity-check where the
code went.

Layout: transparent app bar with a back arrow; 24 px gutters; 4 px, brand header,
32 px, headline block, 28 px, the code field, 24 px, the CTA, 14 px, the resend row.

**The code field.** One real, visually-hidden input behind a row of six styled
boxes:

* The hidden input is the tap target (60 px tall, matching the boxes), carries the
  one-time-code autofill hint, is numeric-only, hard-capped at 6 characters, and is
  autofocused. It renders transparent text with no cursor and no border.
* The boxes are pure presentation and ignore pointer events, so every tap falls
  through to focus the input. Each box is 60 px tall, `Expanded` to share the width,
  10 px apart, with 4 px corners and a 150 ms ease-out animated container: 1.2 px `outlineVariant`
  border normally, 1.2 px pink-at-45 %-alpha when filled, **1.8 px solid pink plus a
  soft pink glow** (12 px blur, 4 px down) when active. Disabled boxes take a muted
  fill.
* The "active" box is the next slot to type, and only while the field has focus. It
  shows a 2×26 px pink caret that fades in and out on a **550 ms** loop.
* Digits render in bold `headlineSmall`.
* Because there is one real field, digits auto-advance, backspace goes back, and a
  pasted or autofilled code fans across all six boxes instantly — for free.

**Autofill matters.** The one-time-code hint is what lets iOS QuickType and Android
SMS autofill drop the code straight in. A website's equivalent is
`autocomplete="one-time-code"` on a single `inputmode="numeric"` input — the same
architecture (one real input, N presentational boxes) is the right web design too.

**Sending.**

```
sendInitialCode():            # called once when the screen opens
  if hasRequestedCode: no-op  # idempotent — a rebuild cannot duplicate the request
  _send()

resend():
  if isSending or resendSeconds > 0: no-op
  _send()

_send():
  emit { isSending: true, hasRequestedCode: true, failure: null }
  result = purpose == signup
      ? POST /api/auth/email-otp/send-verification-otp { email, type: 'email-verification' }
      : POST /api/auth/email-otp/request-password-reset { email }
  Success → emit { isSending: false }; startCooldown()
  Failure → emit { isSending: false, failure }      # NO cooldown, so retry is immediate
```

`startCooldown()` sets `resendSeconds = 30` and ticks it down once per second,
cancelling the timer at zero. Note that a **failed** send starts no cooldown, so the
user can retry at once.

**Submitting.**

* `signup` — `verify(code)`: ignored unless the code is exactly 6 digits and no
  verify is already in flight (so the auto-submit-on-complete cannot double-fire).
  It POSTs `email-otp/verify-email`. On success it **first** sets the
  preferences-prompt flag and **then** hands the session over — in that order, so
  the very first redirect already routes to the preferences onboarding and there is
  no flash of Home.
* `passwordReset` — **`verify` is never called**; there is no standalone verify
  endpoint. The screen pushes `/reset-password` with `{ email, otp: code }`, and the
  code is verified together with the new password.

**Auto-submit** fires on completion for `signup` only. Password-reset waits for an
explicit `Continue` tap so a mistyped code is not lost to an immediate navigation.

**The CTA** is enabled only when the field holds all 6 digits, and shows a spinner
while a verify is in flight.

**The resend row** is left-aligned and swaps between two states:

* cooldown running → grey text `Resend code in 30s` … `Resend code in 1s`
* cooldown elapsed → a compact, zero-padded text button `Resend code` in bold pink,
  disabled (greyed to 60 % alpha) during the brief in-flight send

**Failure handling.** Any non-null failure shows a snackbar with the OTP-specific
copy (§16) or the generic display message. Additionally, a failed **verify** clears
the code field and refocuses it for a clean retry; a failed **send** leaves whatever
the user has typed untouched.

#### 9.5 Forgot password (`/forgot-password`)

The simplest screen here, and deliberately so: **it makes no network request at
all.** It collects the email and hands off to the OTP screen, which owns both send
and resend — one consistent send path for this flow and sign-up alike.

Layout: transparent app bar with back arrow; 24 px gutters; 4 px, brand header,
32 px, headline, 28 px, field, 24 px, CTA.

* Headline `Reset your password`, subtitle
  `Enter the email tied to your account and we'll send you a 6-digit verification code.`
* One field: label `Email`, hint `student@example.com`, mail-outline icon, email
  keyboard, "done" action submits.
* CTA `Send verification code` — full width, ink-filled. **No loading state**, since
  nothing is awaited.

Submit → unfocus → validate → push `/verify-otp` with
`{ email: <trimmed>, purpose: passwordReset }`.

Because `request-password-reset` always answers `{ success: true }`, the user is
taken to the code screen whether or not the address exists. That is correct
behaviour, not a bug to fix.

#### 9.6 Reset password (`/reset-password`)

Arguments: `{ email, otp }` — the address from the forgot screen and the code the
user just typed. Both are submitted **with** the new password; the code is verified
here.

Layout: transparent app bar with back arrow; 24 px gutters; 4 px, brand header,
32 px, headline, 28 px, form, 24 px, CTA.

* Headline `Set a new password`, subtitle
  `Create a new password for your account. Make it at least 8 characters.`
* **New password** — hint `At least 8 characters`, lock-outline icon, obscured,
  "next".
* 16 px gap.
* **Confirm password** — hint `Re-enter your password`, lock-outline icon, obscured,
  "done" submits.
* CTA `Reset password` — ink-filled, spinner while submitting.

**Submit sequence.**

```
if already submitting: no-op
emit submitting, clear failure

reset = POST /api/auth/email-otp/reset-password { email, otp, password }
if reset failed:
    emit { failure }                      # and the listener decides what to say
    return

# the reset succeeded — now establish a session with the new password
signIn = POST /api/auth/sign-in/email { email, password, rememberMe: true }
Success → onAuthenticated(user); emit success            # router routes /home
Failure → emit { success, needsManualLogin: true }       # do NOT swallow the success
```

The auto-sign-in failing is rare but must not be reported as a failed reset. When
`needsManualLogin` is set the screen shows
`Password updated. Please log in with your new password.`, holds 1 second, and
replaces the stack with `/login`.

**Failure handling.** If the failure is a recognised OTP rejection, show that copy
as an error snackbar, hold 1 second, then **pop back to the OTP screen** so the user
can re-enter or resend the code. Anything else is a plain error snackbar and the user
stays on the reset screen.

#### 9.7 Change password (`/profile/change-password`)

Session-required, reached from Profile → Account → Change password. App bar title
`Change password`. Content is a 16 px vertically-padded list inside the standard
screen wrapper (which supplies the horizontal gutters).

1. Explanatory paragraph, grey, 1.5 line height:
   `Enter your current password, then choose a new one. Changing it signs you out everywhere else.`
2. 24 px gap.
3. **Current password** — lock-outline icon, obscured, "next".
4. 16 px gap. **New password** — hint `At least 8 characters`, "lock reset" icon,
   obscured, "next".
5. 16 px gap. **Confirm new password** — hint `Re-enter your new password`,
   lock-outline icon, obscured, "done" submits.
6. 24 px gap. A filled button **`Update password`** with 16 px vertical padding,
   showing a 20 px white spinner while submitting.

**Server-side field errors.** A wrong current password is only knowable after the
round trip, so the screen keeps a map of server-rejected messages per field, merges
them into that field's validator, and **clears a field's server error as soon as the
field is edited** — a stale error must not outlive the value it was about. On a
failure with a field attached, the screen stores the message, re-runs validation so
it appears under the right field, **and** shows it as an error snackbar.

**The button stays disabled after success**, not just during submission: the screen
is on its way out (a pop, or a trip to login) and the old password no longer exists
to submit again.

**Success handling** splits on whether this device's session survived:

* survived → `Password changed. Other devices have been signed out.`, hold 1 second,
  then pop.
* ended → `Password changed. Please log in again with your new password.`, hold
  1 second, then tear the session down locally (which makes the guard route to
  `/login`). Tearing down here is deliberate: letting the next request 401 instead
  would show the user a broken screen first.

---

### 10. Social sign-in: Google and Apple (and the web equivalents)

#### 10.1 The shared shape

Both providers do exactly one thing natively: mint an **identity token** for the
backend's audience. The app then exchanges it at `POST /api/auth/sign-in/social`
(§3.3) and never performs a browser OAuth redirect. Better Auth verifies the token
server-side and answers with a session.

```
1. native SDK → idToken (or null if the user dismissed the sheet)
2. if null → CancelledFailure  ('Google sign-in was cancelled.' / 'Apple sign-in was cancelled.')
3. POST /api/auth/sign-in/social  { provider, idToken: { token } }
4. any SDK throw → mapped to a readable failure; no session can escape
```

A cancelled result drops the login form back to **idle with no error message** —
a dismissed picker is not a failure worth shouting about.

#### 10.2 Apple specifics

* **Scopes requested: `email` and `fullName`.** The name is requested even though the
  backend cannot currently accept one, because Apple releases `givenName` /
  `familyName` on the **first authorization only** and never again — a build that
  never asks can never be fixed retroactively for users who already signed in.
* **No nonce is sent, deliberately.** Apple embeds the SHA-256 of whatever nonce is
  passed, so echoing the raw value back fails verification every time; Better Auth
  only checks `nonce` when the request carries one. The token is still verified
  server-side against Apple's public keys and the app's bundle id. Pinned by
  `test/apple_sign_in_test.dart` ("sends no nonce").
* **The one-shot name is assembled, logged, and discarded.** The display name is the
  non-empty trimmed halves of `givenName` / `familyName` joined with a space, or
  `null` when Apple sent neither (which is every sign-in after the first, and also
  the case when the user hid their name and Apple sent empty strings). The app logs
  `Apple returned a one-time display name ("<name>") that the backend cannot
  currently accept.` and throws it away, because
  `/api/auth/sign-in/social` accepts only `provider` and `idToken`, and
  `PATCH /students/me` accepts only `phoneNumber` and `bio`. The user's display name
  therefore falls back to whatever the backend derives from the token — often a
  private `@privaterelay.appleid.com` address.
* **Platform gating.** Available on iOS and macOS only. Reaching the service on any
  other platform throws immediately with
  `Sign in with Apple is only available on iOS and macOS.` — a wiring mistake worth
  saying out loud rather than a flow to half-support. The tile is hidden off Apple
  platforms in the first place.
* **Availability check.** If the platform reports the flow unavailable:
  `Sign in with Apple is not available on this device. It needs iOS 13 or later with an Apple Account signed in.`
* **Error classification.** A `canceled` authorization code returns null (treated as
  a dismissal). Everything else keeps its real diagnosis:
  `Apple sign-in failed (<code>): <message>`, or for unclassifiable plugin errors
  `Apple sign-in failed: <error>`. A missing Sign-in-with-Apple capability on the
  provisioning profile lands here as `failed` / `unknown`.
* **Missing token.** If Apple returns no identity token:
  `Apple returned no identity token. Check that the Sign in with Apple capability is enabled for this bundle id in the Apple Developer portal and in Runner.entitlements.`
* **There is no Apple sign-out counterpart** to Google's — Apple's sheet keeps no
  reusable session.

**Native-token audience — the single most likely reason a correct build still cannot
sign in.** A *native* Apple token's `aud` claim is the **app bundle id**
(`com.coursefisher.app`), **not** the web Services ID. The backend's Better Auth
Apple provider must therefore set `appBundleIdentifier: 'com.coursefisher.app'`
alongside its web `clientId`. A backend configured only for the web client rejects
every mobile sign-in with `JWTClaimValidationFailed: unexpected "aud" claim value`.

Verified iOS project facts (re-check after any Xcode capability edit):

* `ios/Runner/Runner.entitlements` declares
  `com.apple.developer.applesignin = ["Default"]` and `aps-environment = development`.
* The bundle id is `com.coursefisher.app`.
* The capability must **also** be enabled on that App ID in the Apple Developer
  portal and the provisioning profile regenerated; the entitlement file alone does
  not grant it (without the portal half the sheet fails as
  `authorization-error/unknown`).

Apple Developer credentials recorded for the **backend's** Better Auth Apple
provider — a website needs the same three values:

| Better Auth field | Value |
|---|---|
| `clientId` | `com.coursefisher.signin` — a **Services ID**, not the App ID |
| `clientSecret` | An ES256 JWT, **generated not downloaded**: `iss` = `K445353975`, `sub` = the Services ID, `aud` = `https://appleid.apple.com`, `kid` = `LG8K2L2VF8`, `exp` ≤ 6 months (use 180 days) |
| `appBundleIdentifier` | `com.coursefisher.app` (for the native app; a web-only backend still needs the Services ID above) |

Apple team: **K445353975** (ICODIFY TECHNOLOGY PRIVATE LIMITED). Creating any of
this needs Account Holder / Admin / App Manager; the Developer role cannot see Keys
at all. The `.p8` private key is **never** in the repo (`*.p8` is gitignored) —
password vault only. Apple deletes its copy on first download; revoking to get a new
one invalidates every existing session.

The Services ID is configured against primary App ID `com.coursefisher.app`, domain
`api.coursefisher.com`, return URL
`https://api.coursefisher.com/api/auth/callback/apple`.

**This last part is what a website changes.** In the mobile app none of that return
URL is on the path a user travels — the app sends a native identity token, so the
callback is never hit and Apple only requires the fields to save the form. **A web
build travels exactly that path**, so the domain and return URL must be correct and
registered, and the Services ID becomes load-bearing rather than ceremonial. If the
website is served from a different host than `api.coursefisher.com`, that host must
be added to the Services ID's domains and a matching return URL registered.

#### 10.3 Google specifics

* **Two client ids are involved.** The `serverClientId` is a **web** OAuth client id
  and becomes the token's `aud`; it must equal the backend's Better Auth Google
  client id or the server rejects the token. Currently:
  `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com`.
  The iOS client id is `null` in config, so iOS/macOS fall back to the value in the
  platform plist; Android ignores it entirely.
* **The SDK must be initialised exactly once, and the initialisation awaited**,
  before any other call. The app caches the initialisation *future* (not a boolean)
  so concurrent callers await the same work instead of racing.
* **Unsupported platform:** `Google sign-in is not supported on this device.`
* **Cancellation is ambiguous on Android, and that ambiguity is handled.** Android's
  Credential Manager reports some *misconfigurations* with the same "canceled" code
  as a user dismissal. The app inspects the description (lowercased) and treats it as
  a misconfiguration if it contains `[28444]`, `developer console`,
  `account reauth failed`, or `[10]`. Those become:
  `Google sign-in is not set up for this build (<description>). The app's package name and signing SHA-1 must be registered as an Android OAuth client; see scripts/play_installed_signer.sh.`
  Anything else with a `canceled` code is a genuine dismissal → null. Pinned by
  `test/google_sign_in_test.dart`.
* **Other SDK errors** keep their diagnosis:
  `Google sign-in failed (<code>): <description or 'no detail'>`.
* **Signed in but no ID token** — in practice the server client id is not a valid
  *web* OAuth client in the same project as the app's mobile client:
  `Google returned no ID token. Check that the server client id is a web OAuth client in the same Google Cloud project as this app.`
* **`signOut()` exists and is called on every app sign-out.** Without it the SDK
  silently reuses the last account and a signed-out user never sees the picker again.
  It is best-effort — the app's own token is cleared either way, so a failure here
  must never keep the user signed in.

A known deployment hazard recorded in `store/play/BLOCKERS.md` §5: the committed
`google-services.json` has **zero `oauth_client` entries and no SHA-1 hashes**.
Android identifies the app by package name + signing SHA-1, and Play App Signing
re-signs the bundle with a key whose SHA-1 only appears in Play Console *after* the
first upload. All three SHA-1s (debug, upload keystore, Play App Signing) must be
registered in Firebase and `google-services.json` re-downloaded, or sign-in works
locally and fails for every real user.

#### 10.4 The provider row

* Providers shown: **Google everywhere**, **Apple only on iOS/macOS** (where Apple's
  guidelines require it when other social sign-in is offered). Facebook is defined in
  the enum but commented out.
* Icon-only, centred, equally weighted, 14 px apart. At this size the brand marks
  alone read cleaner than logo + text and keep the row calm next to the primary CTA.
* Each tile: a 24×24 mark inside 16 px padding, tappable with a 28 px ink radius. The
  Google mark renders in full colour; the Apple mark is monochrome and adopts the
  current text colour.
* While a tile is loading it shows a 20 px spinner **inside the same 24×24 box**, so
  the row does not reflow mid-sign-in. The tile is not tappable while loading.
* Accessibility: each tile is a button labelled `Continue with Google` /
  `Continue with Apple`, changing to `Signing in with Google` / `Signing in with Apple`
  while loading.

#### 10.5 What a **website** must do instead

Neither native path exists in a browser. The equivalents:

**Google — Google Identity Services.** Load GIS, render either the One Tap prompt or
the standard button, and receive a **JWT credential** in the callback. That credential
is an ID token with the web client id as its `aud` — which is exactly what the backend
already expects. So:

```js
// pseudo-code
google.accounts.id.initialize({
  client_id: '881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com',
  callback: ({ credential }) =>
    api.post('/api/auth/sign-in/social', {
      provider: 'google',
      idToken: { token: credential },   // SAME nesting as the app
    }),
});
```

The website's origin must be added to that OAuth client's **Authorized JavaScript
origins**. No client secret is involved, and the nesting rule from §3.3 applies
verbatim.

**Apple — Apple JS (Sign in with Apple for the Web).** This *does* use the Services
ID `com.coursefisher.signin` and *does* travel the redirect/popup path the app never
touches. Two shapes work:

* **Popup / JS response mode** — `AppleID.auth.signIn()` returns
  `{ authorization: { id_token, code, state }, user? }`. Post `id_token` as
  `idToken: { token: id_token }` to the same social endpoint. Note the **`aud` of a
  web token is the Services ID**, not the bundle id — so the backend must accept
  both audiences (its `clientId` covers the web one; `appBundleIdentifier` covers the
  native one).
* **Full redirect** — Apple `POST`s a form to the registered return URL
  (`https://api.coursefisher.com/api/auth/callback/apple`), and Better Auth's own
  callback handles it. This is the simplest path if the website can hand off to the
  API host.

Apple JS requirements a website must satisfy that the app did not: the site's domain
must be listed on the Services ID, a matching return URL registered, and the domain
verified with Apple's association file. **A nonce may and should be used on the web**
— the reason the app omits it (Apple hashes it and the native flow has nothing to
compare against) does not apply when the library manages the nonce round-trip.
**UNVERIFIED**: whether the backend's Better Auth configuration currently validates a
nonce on web tokens.

**The dropped name is fixable on the web.** Apple's web flow returns `user.name` on
first authorization in the same one-shot way — and a website can hold it in the
session while it asks the backend to accept it. The same backend change unblocks both
(see §17).

---

### 11. Profile

#### 11.1 The profile screen (`/profile`)

Guest → the gate (§8.2). Signed in → the content below, in a pull-to-refresh
scrolling list. The refresh action re-runs the profile load.

Order, with 24 px between sections:

1. Screen title `Profile` in bold `headlineSmall`.
2. **The header card** — a full-bleed gradient hero: pink at the top-left easing to
   pink darkened by 20 % black at the bottom-right, 24 px padding, **16 px**
   corners (the app's 4 px base radius + 12), and a soft pink shadow (22 px blur,
   10 px down).
   * A 64×64 circular avatar with a 2 px white-at-60 % border on a white-at-22 %
     backing. The fallback — used for both "no image" and "image failed" — is the
     student's **initials** in bold white.
   * Name in bold white; the literal fallback `Your name` when the name is empty.
   * Email in small white-at-85 % text, **hidden entirely when empty**.
   * An account-type badge: a white-at-20 % pill with a white verified glyph and the
     account type capitalised (first letter uppercased, rest as-is).
     **Empty or null → the literal `Student`.**
   * The bio, in white-at-90 %, left-aligned — **only when non-empty**.
   * A full-width outlined **`Edit profile`** button (white outline at 60 %, white
     label, pencil icon) → `/profile/edit`.
3. **Two stat tiles**, side by side with a 16 px gap: `Saved` (the wishlist count,
   read live from the shared wishlist state) and `Interests` (the number of chosen
   preference ids). Each is a `surfaceContainerLow` card with a hairline border, a
   40×40 pink-at-12 % icon square, the value in bold, and the label in small grey.
4. **Account** section: Edit profile · Learning preferences · Change password ·
   Delete account.
5. **Teaching** section: Become an instructor.
6. **Activity** section: My Learning · Wishlist · My Transactions · Certificates.
7. **Settings** section: Notifications · Help & support · About.
8. **Session** section: Log out.
9. The version footer.

Every menu row: a tinted icon square, a title, an optional subtitle, and a trailing
chevron. A `destructive` row tints its icon with the error colour.

| Section | Title | Subtitle | Destination |
|---|---|---|---|
| Account | `Edit profile` | `Name, phone and bio` | `/profile/edit` |
| Account | `Learning preferences` | `Personalize your recommendations` | `/profile/preferences` |
| Account | `Change password` | `Signs you out on other devices` | `/profile/change-password` |
| Account | `Delete account` | `Permanently remove your account and data` | the deletion dialog (§13), destructive |
| Teaching | `Become an instructor` | `Create courses and start earning` | system browser → `https://dashboard.coursefisher.com/signup` |
| Activity | `My Learning` | — | `/my-learning` |
| Activity | `Wishlist` | — | `/wishlist` |
| Activity | `My Transactions` | `Orders and payment status` | `/transactions` |
| Activity | `Certificates` | — | snackbar `Certificates is coming soon` |
| Settings | `Notifications` | `Choose what gets pushed to this device` | `/profile/notifications` |
| Settings | `Help & support` | — | snackbar `Help & support is coming soon` |
| Settings | `About` | `Version <version>+<build>` | the platform About dialog |
| Session | `Log out` | — | the logout dialog, destructive, **no chevron** |

Note the `Edit profile` subtitle says "Name, phone and bio" but **name is
read-only** — the `PATCH` surface has no `name`. That subtitle is inaccurate; a web
build should say `Phone and bio` unless the backend gains a name field.

"Delete account" sits in **Account**, deliberately *not* in "Session" next to Log
out: the two read as neighbours there, and the whole point is that they are not.
Apple names "the app's account settings" as the expected home for it.

The version footer: a tappable centred block with a 44 px rounded app icon (white
backing, hairline border), the app name in bold, and `Version <version>+<build>` in
small grey with **tabular figures** so the digits do not jitter. Tapping it opens the
About dialog.

#### 11.2 Profile load — why the header appears instantly

The header renders name, email, avatar, account type and bio, and the cached session
user already carries **every one of them**, restored from disk during launch before
any request goes out. So the profile paints from the session user first and treats
`GET /students/me` as a **refresh**, not a gate. The screen used to sit on a 232 px
shimmer for the length of two round trips while holding the answer the whole time.

```
ensureLoaded():  if status == initial → load()          # called on every screen entry
reset():         → initial state                        # called on sign-out

load():
  seed = session.user
  hasContent = state.profile != null or seed != null
  emit hasContent
    ? { status: success,
        profile: state.profile ?? StudentModel.fromAuthUser(seed),
        isSeeded: state.profile == null,
        isRefreshing: true }
    : { status: loading, isRefreshing: true }           # genuinely nothing to show

  fire GET /students/me            and GET /students/me/preferences  TOGETHER

  # preferences fold in whenever they arrive; a failure is non-fatal and silent
  preferences.then(r => if r.data != null: emit { preferences: r.data })

  # the header is released the moment the PROFILE lands — it doesn't render
  # preferences, so waiting on them was pure added latency
  profileResult:
    Success(p) → emit { success, profile: p, isSeeded: false, isRefreshing: false }
    Failure(f) → state.profile != null
                   ? emit { isRefreshing: false }        # keep what's on screen
                   : emit { failure, status: failure, isRefreshing: false }
```

Two state flags exist for the UI's benefit: `isRefreshing` (a network refresh is in
flight behind content already on screen — keep the header visible instead of
collapsing back to a shimmer) and `isSeeded` (the profile came from the cached
session user rather than the endpoint — real data, just possibly seconds stale).

**A refresh failing behind visible content must not replace it with an error.** The
seeded profile stays and the next pull-to-refresh tries again. All five behaviours
are pinned in `test/profile_header_load_test.dart`.

States rendered:

| State | UI |
|---|---|
| `initial` / `loading` | The header's **own** skeleton — the real gradient, padding and element sizes, with translucent white bars breathing between 45 % and 80 % opacity on a 1-second loop. A generic grey shimmer cannot do this: its surface tones are built for a light background and would fight the gradient. Only reached on a fresh install with an empty session cache. |
| `success` | The header card. |
| `failure` | A bordered `surfaceContainerLow` card: a 28 px circular avatar with a "person off" glyph, the title `Couldn't load your profile`, the centred grey line `Sign in to see your profile details.`, and an outlined **`Retry`** button with a refresh icon. |

State swaps cross-fade with a lift rather than cutting.

Note the failure copy says "Sign in to see your profile details" even though the user
*is* signed in (a signed-out user would have hit the gate instead). A web build
should say something truer, e.g. *"We couldn't reach your profile. Check your
connection and try again."*

#### 11.3 Edit profile (`/profile/edit`)

App bar title `Edit profile`. A 16 px vertically-padded list:

1. When a profile is loaded, two **read-only** blocks — `Name` and `Email` — each a
   small bold grey label above a bordered `surfaceContainerLow` box holding the value
   in grey, or the literal **`—`** when the value is empty. Then a 24 px gap.
2. Label `Phone number` (bold), 8 px, a phone-keyboard text field with the hint
   `+9779800000000`, a phone-outline prefix icon, and **`maxLength: 32`** (which
   renders a character counter).
3. 16 px gap. Label `Bio` (bold), 8 px, a 4-line text field with the hint
   `Tell us a little about yourself` and **`maxLength: 1000`**.
4. 24 px gap. A filled **`Save changes`** button with 16 px vertical padding; a 20 px
   white spinner while saving.

Both fields are pre-filled from the cached profile (`phoneNumber ?? ''`,
`bio ?? ''`).

Save: unfocus, set saving, `PATCH /students/me` with **both** values trimmed. On
success: snackbar `Profile updated`, then pop immediately. On failure: an error
snackbar with the failure's display message, and the screen stays.

**Note the trim-to-empty behaviour.** The screen always passes both values, so
clearing a field sends `""` — which the request builder *does* include (it only omits
`null`, not empty strings). Whether the backend accepts `""` as "clear this field" is
**UNVERIFIED**. A web build should either send `null` to clear or confirm the
semantics.

**There is no avatar upload.** No field, no endpoint. The avatar comes from whatever
`image` the backend has (from the social provider, typically) and the initials
fallback covers its absence everywhere. See §17.

There is **no client-side validation on this form at all** — no length check beyond
the input caps, no format check on the phone number.

---

### 12. Learning preferences

One screen, two modes, reached three ways:

| Entry | Mode | Exit |
|---|---|---|
| Profile → Learning preferences | edit | pops back |
| Home → the link `Edit occupation and interests` | edit | pops back |
| The router's one-time post-sign-up redirect (`/profile/preferences?onboarding=true`) | onboarding | clears the prompt gate and replaces the stack with `/home` |

Both modes render the **same** layout; they differ only in how they leave.

#### 12.1 The one-time prompt gate

An in-session flag, **deliberately not persisted**.

* **Set** by the sign-up OTP verification, the instant the new account is
  authenticated — and *before* the session is handed over, so the very first redirect
  already routes here and there is no flash of Home.
* **Read** by the router's guard (step 5): while pending, every location other than
  `/profile/preferences` redirects to `/profile/preferences?onboarding=true`.
* **Cleared** by the preferences screen on every exit path — saving, "Save & exit",
  the back arrow, and the system back gesture.

Not persisting it is the whole design: it lives only for the session in which the
account was created, which is exactly "once, after sign-up". Logging in later never
re-triggers it, and preferences stay editable any time from Home and Profile.

#### 12.2 Layout and behaviour

App bar: in onboarding mode, a back arrow wired to the *exit* action and a right-hand
text button **`Save & exit`** in bold pink. In edit mode, the default back button and
no action. In onboarding mode the **system back gesture also acts like "Save & exit"**
— neither discards anything, because nothing is saved until the CTA is pressed;
"Save & exit" is really "skip".

Body:

1. An info strip: a `surfaceContainerLow` box with 16 px padding and 4 px corners, a person-outline
   icon in the **rating orange**, 16 px gap, and the text
   `Answer a few questions to improve your content recommendations`. Shown in **both**
   modes, so the screen always matches the design.
2. 24 px gap.
3. The question, in the **serif** family at `headlineLarge` metrics, bold, 1.2 line
   height: **`What field are you learning for?`**
4. 24 px gap, then the expanding list of categories (below).
5. 16 px gap, then the CTA **`Start learning`** — a filled button in **ink**
   (`onSurface`), not brand pink, because the design it mirrors uses a near-black
   neutral here. 16 px vertical padding, a 20 px white spinner while saving,
   **disabled until the categories have loaded** and while saving.
6. 16 px bottom gap.

The category list loads `GET /categories` (the shared catalogue endpoint — see
`03-catalogue-and-discovery.md`) and seeds the selection from the profile's current
preference ids.

| State | UI |
|---|---|
| loading | a centred circular progress indicator |
| failure | the full-screen error view with a **Retry** that reloads, preserving the current selection |
| success, no categories | centred grey text `No categories available.` |
| success | the rows below |

**Rows.** Only the first **6** are shown; if more exist, a left-aligned, zero-padded
text button **`Show more`** in `titleMedium` pink appears below and expands the list
permanently (there is no "show less"). Rows are 8 px apart.

Each row is a full-width tappable box: `surface` fill, **4 px** corners (the app's
base radius), a **1.2 px
`onSurface` border** (a uniform near-black hairline, selected or not — selection is
signalled only by the indicator), 16 px horizontal and 10 px vertical padding. Inside:
a 24×24 circle with a 2 px `onSurface` ring; when selected, a 12 px solid `onSurface`
dot scales in over 150 ms. Then a 16 px gap and the category title in `titleMedium`.

The indicator looks like a radio button but the selection is **multi-select** — the
API takes a `categoryIds` array. Tapping toggles.

#### 12.3 Saving

```
selected = the toggled set, as a list
if selected.isEmpty:
    finish()                      # PUT requires a non-empty array — an empty save IS a skip
    return
saving = true
failure = PUT /students/me/preferences { categoryIds: selected }
saving = false
if failure == null:  snackbar 'Preferences saved';  finish()
else:                error snackbar with the display message;  stay on the screen
```

`finish()` = onboarding ? (clear the prompt gate; replace the stack with `/home`) :
pop.

The saved ids replace the in-memory preference list, which is what the Profile
screen's `Interests` stat counts and what the Home dashboard's recommendations are
personalised by.

#### 12.4 What each preference key does

**There is exactly one preference key: `categoryIds`.** It is an array of integer
category ids and it has exactly one documented effect — it "drives course
recommendations" (`docs/student_api.md` §3). The app's only consumer beyond the
recommendation endpoint is the `Interests` count on the Profile screen.

Do not confuse this with **notification** preferences, which are a separate endpoint
family (`GET`/`PATCH /notifications/preferences`) documented in
`07-notifications.md`. The Profile screen's "Notifications" row leads there, not
here.

---

### 13. Account deletion

**There is no `DELETE /students/me`.** The student API exposes only `GET` and
`PATCH` on that path. Deletion genuinely happens on the web, and the app links out
to it.

#### 13.1 The in-app dialog

Tapping Profile → Account → **Delete account** opens a confirmation dialog:

* Icon: a "delete forever" glyph in the **error** colour.
* Title: **`Delete your account?`**
* Body (exactly, including the blank line):

  ```
  This permanently removes your account and personal data, including your enrolments, progress and certificates. It cannot be undone.

  You'll finish on our website — we email you a confirmation link to prove it's really you.
  ```
* Primary button: **`Continue`**
* Secondary button: **`Cancel`**

A barrier tap counts as a cancel, like any other. The confirmation is not ceremony:
the tap leaves the app for a browser, and an unexplained hand-off to a page titled
"Delete my account" is alarming in a way that costs support tickets.

Only **after** the dialog has closed does the app open the URL, so the browser
hand-off never races the dismissal. If it fails to open:
`Couldn't open the deletion page` (error snackbar).

#### 13.2 The URL, and why the deep page is mandatory

```
https://dashboard.coursefisher.com/delete-account
```

**It must stay this exact page, never the dashboard root.** Apple's guideline
5.1.1(v) requires the option to be *initiated inside the app* and, where the flow
finishes on the web, that the app link "directly to the page on your website where
they can complete the process" — not to a site root the reviewer then has to
navigate. Google additionally requires the same page to be reachable from a browser
without the app installed, which it is.

Pointing it at the root would still build, still open a real page, and still fail App
Review — which is why `test/delete_account_test.dart` pins the constant.

**A logout does not satisfy either store.** Wiping local storage leaves the account,
enrolments, posts and reviews all intact.

#### 13.3 What the page does, and what the website must provide

The page asks for the account email and **mails a confirmation link**. That is a
stronger ownership check than a bearer token on an already-unlocked phone, which is
the other reason deletion is not performed in-app.

A **website** reproducing this app is the natural home for the real flow, so it
should own deletion end to end rather than link out to a second property. Whatever it
builds must keep the two store-facing properties intact: the page must remain
reachable at a stable, linkable URL (the app in the store links to
`https://dashboard.coursefisher.com/delete-account` and that link must not break),
and it must be usable without the app installed.

**UNVERIFIED**: the backend endpoint the deletion page itself calls, the contents of
the confirmation email, and what the page does after confirmation. If a
`DELETE /students/me` ever ships, the app's link-out should become a real in-app call
— the dialog copy already reads correctly for both.

---

### 14. Onboarding tour

Shown **once**, on first launch, before the app opens. Three swipeable pages
introducing the product to a new adult student.

#### 14.1 When it is shown

The router holds on the splash until the persisted flag has been read, so a returning
user never sees a flash of the tour they already finished. Then (guard step 6): a
**signed-out non-guest** who has not completed onboarding is redirected to
`/onboarding` from anywhere. A guest or a signed-in user on `/onboarding` is
redirected to `/home`.

Because the flag lives in its own storage namespace on Android, a sign-out does not
reset it there. On iOS the app-wide keychain means a full sign-out *does* re-show the
tour.

Finishing (either way) marks the flag complete — which triggers the guard — **and**
navigates explicitly to `/login`, so the hand-off is immediate rather than waiting on
the redirect. The flag notifies listeners before it finishes persisting, for a snappy
transition.

#### 14.2 The pages

| # | Illustration | Title (with its line break) | Body |
|---|---|---|---|
| 1 | `assets/onboarding/languages.svg` | `Speak the world’s` / `languages` | `From French to Mandarin, start any language with a path built around the way adults actually learn.` |
| 2 | `assets/onboarding/mentors.svg` | `Learn from` / `expert mentors` | `Structured courses and live classes led by qualified instructors — guidance at every step, not just a stack of videos.` |
| 3 | `assets/onboarding/progress.svg` | `Reach real,` / `certified fluency` | `Track your progress against recognised levels and earn certificates that show how far you’ve come.` |

Note the curly apostrophes (`world’s`, `you’ve`) and the em-dash in page 2 — these
are the literal strings.

#### 14.3 Chrome and behaviour

* An ambient background wash fills the screen behind everything, its tint easing
  teal → pink → gold as the user swipes, so the whole screen feels like one
  breathing surface.
* Top bar: the brand mark on the left, a **`Skip`** text button on the right in grey
  bold. On the last page it fades to zero opacity (200 ms) and is disabled — the
  primary CTA already finishes the tour.
* The pages themselves are a horizontal pager; each page's illustration and copy
  stagger their own entrances.
* Bottom controls: a page indicator, 28 px, the primary CTA, 4 px, then a centred row
  `Already have an account?` + a text button **`Log in`** (which also finishes the
  tour).
* The CTA reads **`Next`** on pages 1–2 and **`Get Started`** on page 3. On the last
  page it sits inside a slow "breathing" pink glow (1600 ms, reversing) that invites
  the finishing tap.
* Haptics: a light selection tick on every settled page change; a firmer medium
  impact plus a **one-shot confetti burst** the first time the last page is reached,
  and a medium impact on the finishing tap.
* The chrome (top bar and bottom controls) does a one-shot 700 ms reveal on first
  build — the top bar easing down 14 px, the bottom controls easing up 22 px.
* **Reduce-motion is honoured**: the intro reveal jumps to its end state, the CTA
  glow stops, and neither the confetti nor its haptic fires.
* Status bar icons follow the theme's brightness.

#### 14.4 Failure handling — the tour must never block launch

The router holds the splash until the flag is known, so the load must never leave it
unknown. Two things could strand it and both are handled, twice over (the store
swallows its own errors *and* enforces a 3-second read deadline; the gate wraps the
whole load in a 5-second timeout and its own try/catch):

* the read **throws** → fall back to "not completed"
* the read **never returns** (a wedged Android Keystore channel is a real failure
  mode) → the timeout resolves it the same way

Either way the app launches. The worst case is re-showing the tour.

---

### 15. Validation rules — every field, every form

Client-side only. The server validates independently and its rejections surface as
snackbars or field errors (§16).

#### 15.1 Email

Every email field in the app uses the **same** rule, and it is deliberately loose:

```
email = value.trim()
if email.isEmpty                 → 'Enter your email'
if !email.contains('@')          → 'Enter a valid email'
otherwise                        → valid
```

**There is no regex.** `a@` passes. The server is the real validator. Used on: login,
sign-up, forgot-password.

#### 15.2 Password

| Form | Field | Rules, in order |
|---|---|---|
| Login | Password | empty → `Enter your password`; `length < 8` → `Password must be at least 8 characters` |
| Sign up | Password | empty → `Create a password`; `length < 8` → `Password must be at least 8 characters` |
| Reset password | New password | empty → `Create a password`; `length < 8` → `Password must be at least 8 characters` |
| Change password | Current password | empty → `Enter your current password`; then any stored server error for this field |
| Change password | New password | empty → `Create a new password`; `length < 8` → `Password must be at least 8 characters`; equal to the current-password field → `Choose a password you haven't used here before`; then any stored server error for this field |

**Minimum length is 8 characters everywhere.** There is no maximum, no character-class
requirement, no strength meter, and passwords are never trimmed. `PASSWORD_TOO_LONG`
exists as a server code, so a maximum does exist server-side — its value is
**UNVERIFIED**.

#### 15.3 Confirm-password fields

Sign up, reset password and change password each have one. All three use exact string
equality against the corresponding password field, with the single message
`Passwords do not match`. There is no empty-check — an empty confirm field fails the
equality check unless the password is also empty.

#### 15.4 Name

Sign up only: `value.trim().isEmpty` → `Enter your name`. No length limit, no
character restriction. Trimmed before sending.

#### 15.5 Phone number

| Form | Rules |
|---|---|
| Sign up | Optional — empty passes. `length > 32` → `Phone number is too long`. Measured on the **trimmed** value. **No format check at all.** |
| Edit profile | **No validator.** A hard input cap of 32 characters (`maxLength`), which renders a counter and prevents typing past it. |

The hint everywhere is `+9779800000000` (Nepal). `docs/student_api.md` documents the
`PATCH` constraint as "≤ 32 chars". There is no country-code requirement, no digit
check, and no normalisation.

#### 15.6 Bio

Edit profile only. No validator; a hard input cap of **1000** characters, matching
the documented `PATCH` constraint. Trimmed before sending.

#### 15.7 OTP code

Exactly **6 digits**. Enforced three ways: a digits-only input filter, a
length-limiting filter at 6, and a `maxLength` of 6. Submission is refused unless
`code.length == 6`. There is no client-side format validation beyond that.

#### 15.8 Terms checkbox

Sign up only. Must be checked. Unchecked → error snackbar
`Please accept the Terms to continue.` and no request. Checked by default: **no**.

#### 15.9 Preferences

At least one category must be selected for a save to happen at all; an empty
selection is silently treated as a skip. No maximum.

---

### 16. Error codes and user-facing copy

#### 16.1 Server codes the app branches on

| Code | Status | Where | Copy shown |
|---|---|---|---|
| `EMAIL_NOT_VERIFIED` | 403 | sign-in | `Please verify your email to continue.` then routes to the OTP screen |
| `INVALID_OTP` | 400 | verify-email, reset-password | `Incorrect code. Please try again.` |
| `OTP_EXPIRED` | 400 | verify-email, reset-password | `Code expired. Request a new one.` |
| `TOO_MANY_ATTEMPTS` | 400 | verify-email, reset-password | `Too many attempts. Request a new code.` |
| `INVALID_PASSWORD` *(also matched as plain text `INVALID PASSWORD` / `INCORRECT PASSWORD`)* | 400 | change-password | `That current password is incorrect.` — under the Current password field |
| `CREDENTIAL_ACCOUNT_NOT_FOUND` *(also `DOES NOT HAVE A PASSWORD`)* | 400 | change-password | `This account signs in with Google, so there's no password to change.` |
| `PASSWORD_TOO_SHORT` | 400 | change-password | `That password is too short. Please choose a longer one.` — under New password |
| `PASSWORD_TOO_LONG` | 400 | change-password | `That password is too long. Please choose a shorter one.` — under New password |

The change-password matcher is tolerant by design: it uppercases
`"<code> <message>"` and substring-matches, because older backend builds send only
the message.

Codes the backend may send that the app does **not** branch on — it shows the server's
message verbatim: duplicate-email on sign-up, rate limits (429), and everything else.

#### 16.2 Client-generated messages

| Situation | Message |
|---|---|
| A provider other than Google/Apple is tapped | `Only Google and Apple sign-in are available right now.` |
| Google sign-in dismissed | `Google sign-in was cancelled.` (never displayed — the form drops silently to idle) |
| Apple sign-in dismissed | `Apple sign-in was cancelled.` (same) |
| Apple on a non-Apple platform | `Sign in with Apple is only available on iOS and macOS.` |
| Apple unavailable on device | `Sign in with Apple is not available on this device. It needs iOS 13 or later with an Apple Account signed in.` |
| Apple SDK error | `Apple sign-in failed (<code>): <message>` |
| Apple plugin error | `Apple sign-in failed: <error>` |
| Apple returned no token | `Apple returned no identity token. Check that the Sign in with Apple capability is enabled for this bundle id in the Apple Developer portal and in Runner.entitlements.` |
| Google unsupported | `Google sign-in is not supported on this device.` |
| Google OAuth client missing (Android) | `Google sign-in is not set up for this build (<description>). The app's package name and signing SHA-1 must be registered as an Android OAuth client; see scripts/play_installed_signer.sh.` |
| Google SDK error | `Google sign-in failed (<code>): <description or 'no detail'>` |
| Google returned no ID token | `Google returned no ID token. Check that the server client id is a web OAuth client in the same Google Cloud project as this app.` |
| Social sign-in answered with a redirect | `The server started a browser OAuth redirect instead of returning a session.` |
| A response described no user | `The response contained no user.` |
| `get-session` returned no session | `No active session.` (an unauthorized failure, so it tears the session down) |
| Sign-out timed out | `The sign-out request timed out.` (logged, not shown) |

#### 16.3 Success and transitional copy

| Situation | Copy |
|---|---|
| Profile saved | `Profile updated` |
| Preferences saved | `Preferences saved` |
| Password changed, session survived | `Password changed. Other devices have been signed out.` |
| Password changed, session revoked | `Password changed. Please log in again with your new password.` |
| Reset done but auto-sign-in failed | `Password updated. Please log in with your new password.` |
| Logout dialog title | `Log out?` |
| Logout dialog body, idle | `You can sign back in anytime.` |
| Logout dialog body, in progress | `Signing you out of this device…` (note the ellipsis character) |
| Logout dialog actions | `Cancel` and `Log out` |
| Unimplemented menu rows | `Certificates is coming soon` / `Help & support is coming soon` |

#### 16.4 The logout dialog's behaviour

Worth specifying precisely, because it is pinned by `test/logout_dialog_test.dart`
and because the naive implementation is visibly worse:

* **The work happens while the dialog is still on screen.** Signing out makes two
  network calls; dismissing first left the user tapping "Log out" and then staring at
  an unchanged Profile screen until the router finally moved.
* The moment "Log out" is tapped, the button becomes a **spinner** and the body copy
  changes to `Signing you out of this device…`.
* Both actions are disabled while it runs, **and the barrier tap and the system back
  gesture are blocked too** — mid-sign-out there is nothing to go back to.
* The disabled filled button keeps its **brand fill, dimmed to 70 %** rather than
  taking the default disabled grey, which reads as "broken" rather than "working".
* A second tap cannot start a second sign-out.
* The dialog **always closes**, even if the teardown throws. The error is logged, not
  rethrown (a tap handler has nowhere to throw to), and the local session is gone
  regardless — a dialog stranded over the login screen would be the worse failure.
* `Cancel` and `Log out` sit **side by side, as equal halves**, sized to the taller
  of the two so their tap targets match.

---

### 17. Backend gaps and UNVERIFIED items

#### 17.1 Confirmed gaps the backend should close

**1. `POST /api/auth/sign-in/social` cannot accept a name.** Its body takes only
`provider` and `idToken`, and `PATCH /students/me` takes only `phoneNumber` and
`bio`. Apple releases the user's name on the **first authorization only**, so it is
available exactly once and there is nowhere to put it. The app requests the
`fullName` scope anyway (a build that never asks can never be fixed retroactively),
assembles the name, logs it, and **discards it**. The user's display name falls back
to whatever the backend derives from the token — often a private
`@privaterelay.appleid.com` address.

**Ask for either**: a `name` field accepted on `/api/auth/sign-in/social`, **or**
`name` added to `PATCH /students/me`. Either one closes this, and the value is
already in hand at the call site. The same fix serves the web build, where Apple JS
returns the name the same one-shot way.

**2. There is no `DELETE /students/me`.** Deletion runs entirely on the web
dashboard. See §13.

**3. There is no avatar upload.** `PATCH /students/me` accepts no image, and no
multipart upload endpoint exists in the student API. The avatar is whatever `image`
the backend holds. Every surface that shows one already has an initials fallback, so
this degrades gracefully — but a website that lets users edit their profile will look
incomplete without it.

**4. `name` and `email` are immutable.** The `PATCH` surface has no field for either.
The Profile menu's subtitle "Name, phone and bio" is therefore wrong.

**5. `POST /api/auth/change-password` with `revokeOtherSessions: true` may return no
replacement token.** The app compensates with a `get-session` probe (§3.6), which
costs an extra round trip on every password change that does not rotate. Ask the
backend to **always** return the replacement token in the body (or the
`set-auth-token` header) and the probe can go.

**6. `GET /api/auth/get-session` answers 200-with-an-empty-body for a dead token
instead of 401.** Every client must special-case this or leave users stranded in a
signed-in shell forever. A 401 would be correct and would delete a class of bug.

**7. `GET /students/me/preferences` has no pinned response shape.** The client
accepts four. Pin one.

#### 17.2 UNVERIFIED — the repo does not answer these

* The exact status code and `code` for a **duplicate email** on sign-up.
* The `PASSWORD_TOO_LONG` threshold.
* The rate limits on `/api/auth/sign-in/email`, `/api/auth/email-otp/reset-password`
  and `/api/auth/email-otp/verify-email`. Only
  `send-verification-otp`'s **3 per 60 seconds** is recorded.
* The **OTP expiry window** — how long a 6-digit code is valid. The client never
  displays one, only reacts to `OTP_EXPIRED`.
* The **attempt limit** behind `TOO_MANY_ATTEMPTS`, and whether it resets on a resend.
* The full shape of the `session` object on `get-session` (the app ignores it), and
  **session/token lifetime** — including what `rememberMe: false` actually changes.
* Whether `rememberMe` is accepted on any endpoint other than `sign-in/email`.
* The request/response shape of `POST /api/auth/reset-password` (link flow) and of
  `POST /api/auth/forget-password`'s response.
* Whether `POST /api/auth/send-verification-email` requires a session.
* Whether the backend sets a **session cookie** and whether it sends
  `Access-Control-Expose-Headers: set-auth-token` for cross-origin requests — both
  decisive for how a website holds its session.
* Whether the backend's Better Auth Apple provider validates a **nonce** on web
  tokens.
* Whether `PATCH /students/me` treats `""` as "clear this field".
* Which of the four preference response shapes the backend actually returns.
* The locale header the i18n plugin reads for `ne` / `en` error messages.
* The backend endpoint the web deletion page calls, and what the confirmation email
  contains.
* Whether any endpoint returns 429 with a `Retry-After` header (the client never
  reads one).

---

### 18. Rules the web build must obey

A checklist of the non-obvious decisions above. Each one exists because the obvious
alternative broke something real.

1. **Nest the social credential.** `{"provider":"google","idToken":{"token":"<jwt>"}}`.
   A bare string token gets a **200** with a redirect payload, not an error.
2. **Reject a redirect payload.** If a session response has `redirect: true` or a
   `url` string, throw — never parse it into a session.
3. **Reject a user with an empty `id`.** It is the only signal that a body described
   no user.
4. **Treat `get-session` 200-with-no-user as a 401.** Tear the session down. Anything
   softer leaves a permanent zombie session.
5. **Prefer the `set-auth-token` header over the body token.** Detect the header
   capture by comparing the stored token before and after the request. (Cross-origin,
   this needs `Access-Control-Expose-Headers`.)
6. **After a password change, resolve the session in six steps** (§3.6), including the
   `get-session` probe. Never assume the change kept the session; never assume it
   ended it.
7. **Sign out locally no matter what the server says.** Wipe everything, with a
   5-second budget on the revoke call, and never cancel that call — it may still land.
8. **Unregister push before dropping the session**, bounded and guarded.
9. **Keep "signed in" and "last reached the server" as separate facts.** A failed
   refresh that is not a 401 must leave the user signed in and merely mark the data
   stale. An offline launch is not a sign-out.
10. **Single-flight the session refresh**, and guard it with a generation counter so a
    late response cannot overwrite a newer sign-out or guest switch.
11. **Trust the resolved session over any persisted token.** Use the token only while
    the session is still unresolved. Reading it unconditionally is what made "Log in"
    unreachable.
12. **Redirect a signed-out user to login from *every* non-auth path**, not just the
    entry points — including whatever screen a 401 just expired under.
13. **Let `/webview` and `/video` through in every auth state**, before any auth
    branch.
14. **Enter login by replacing the history entry, not pushing** — otherwise the login
    view strands itself on top after sign-in.
15. **Never put the email or the OTP in the URL.**
16. **Set the preferences-prompt flag *before* handing the session over**, so the first
    redirect already routes there and Home never flashes.
17. **Don't persist the preferences prompt.** It is "once, after sign-up", not "once
    ever".
18. **An empty preferences save is a skip**, not a `PUT` — the array must be non-empty.
19. **Keep the onboarding flag out of the sign-out wipe.** A returning signed-out user
    must not be dragged through the tour again.
20. **Paint the profile header from the cached session user and treat `GET /students/me`
    as a refresh.** A failed refresh behind visible content keeps the content.
21. **Release the profile header when the profile lands, not when preferences do.**
    They are independent requests; a preferences failure is silent and non-fatal.
22. **Never start a resend cooldown on a failed send.** The user needs to retry
    immediately.
23. **Auto-submit the OTP on completion for sign-up only.** Password reset waits for an
    explicit tap so a mistype is not lost to navigation.
24. **Use one real input with `autocomplete="one-time-code"` behind presentational
    boxes.** N separate inputs fight autofill and make caret/backspace handling
    brittle.
25. **Keep the deletion link pointed at `/delete-account`, never the dashboard root.**
    Both stores depend on it, and the wrong URL still builds and still opens a real
    page.
26. **Delay navigation behind a snackbar by ~1 second.** Firing a message and
    navigating in the same frame loses the message.
27. **A cancelled social sign-in is not an error.** Drop to idle silently.
28. **On Android, some Google "cancellations" are misconfigurations.** The web has no
    equivalent, but the lesson generalises: do not silently swallow an ambiguous
    cancel.
29. **Sign out on 401 only — never on 403.** A 403 means the session is fine and the
    resource is not theirs.
30. **Never sign out on a 401 from a credential endpoint** (`sign-in`, `sign-up`,
    `email-otp`, `forget-password`, `reset-password`) or from a request that carried no
    `Authorization` header.
31. **Do the sign-out work while the confirmation dialog is still up**, with the button
    as a spinner, and close it even if the teardown throws.
32. **Restore the requested path after sign-in.** This is the one place the website
    should *improve* on the app, which discards it — validate `next` against internal
    paths to avoid an open redirect.


---

## Part 2 — Catalog — Home, Explore, Search, Categories, Instructors

**Scope.** This document specifies the entire *browse* surface of Course Fisher: the
Home dashboard, the Explore tab, the course Search screen, categories, the course
card/list components every surface shares, and the instructor profile page. It
covers every HTTP call these surfaces make (`GET /courses`, `GET /courses/recommended`,
`GET /categories`, `GET /banners`, `GET /instructors/:id`), the complete `CourseModel`
field set with every accepted JSON alias, the per-section state machines, the exact
copy strings, spacing and colours, and the backend gaps that currently hide parts of
the UI. Course **detail** (`GET /courses/:id/preview`, modules, bundles, reviews),
**enrollment/checkout**, **wishlist**, **My Learning** and **advertisements** are
peers of this document and are only cross-referenced here. Everything needed to
rebuild these screens on the web is restated in full below; file paths appear only in
parentheses as provenance. Anything the repository does not answer is marked
`UNVERIFIED`.

### 1. Surfaces, routes and ownership

The mobile app hosts five bottom-tab branches in one stateful shell, each keeping its
own navigation stack and scroll position. Two of them belong to this document.

| Surface | App route name / path | Shell tab? | Session required? |
|---|---|---|---|
| Home dashboard | `home` → `/home` | tab 0 | No — guests see it fully |
| Explore | `explore` → `/explore` | tab 1 | No |
| Search | `search` → `/search` | No (pushed over the shell) | No |
| Course detail (target of every card tap) | `course-detail` → `/courses/:id` | No | No |
| Instructor profile | `instructor` → `/instructors/:id` | No | No |
| Interests/preferences (from the Home welcome header) | `preferences` → `/profile/preferences` | No | Yes |
| Notifications (from the Home bell) | `notifications` → `/notifications` | No | Yes |

Tab order and icons (labels are accessibility-only in the app; the web should show
them): Home, Explore, My Learning, Wishlist, Profile.

**Cubit ownership and lifetime** (`lib/core/di/service_locator.dart`,
`lib/feature/navigation/presentation/screens/main_navigation_screen.dart`):

| Cubit / store | Lifetime | Provided where | Notes |
|---|---|---|---|
| `HomeCubit` | **lazy singleton** | above the whole tab shell | Home *and* Explore read it, so `/categories` is fetched once for both. Must be a singleton: the shell's `build` re-runs on every router refresh, and a per-build instance would restart the fetch each time. |
| `SearchCubit` | **factory** (new per screen) | inside `SearchScreen` | Disposed with the screen; its debounce timer is cancelled on close. |
| `InstructorCubit` | **factory** | inside `InstructorProfileScreen` | |
| `HomeService` (the HTTP layer for all of the above) | lazy singleton | — | Also used by `PreferencesCubit` to list categories. |
| `WishlistCubit` | lazy singleton | above the tab shell | Supplies the heart state on every card. |
| `AdvertisementCubit` | lazy singleton | bound directly by `AdvertisementStrip` | See the advertisements doc. |

On **sign-out** the app calls `HomeCubit.reset()` alongside `ProfileCubit.reset()` and
`WishlistCubit.reset()`, dropping the dashboard back to its `initial` state so the next
account refetches. This matters because `/courses/recommended` is personalised — without
the reset the next user would inherit the previous user's feed
(`lib/feature/profile/presentation/screens/profile_screen.dart`).

---

### 2. Endpoint inventory

Base URL: `https://api.coursefisher.com` (dev `http://localhost:3000`). Auth, when a
session exists, is `Authorization: Bearer <session-token>`; every call below is made
**with the token if one exists and without it otherwise** — the app never withholds
these calls from guests.

| Method | Path | Called by | Query parameters the app sends | Auth |
|---|---|---|---|---|
| `GET` | `/courses` | Home "Popular courses" | `sortBy=popular`, `limit=10` | optional |
| `GET` | `/courses` | Home "Featured courses" | `limit=20` (then filtered client-side on `isFeatured`) | optional |
| `GET` | `/courses` | Search screen | `search=<term>` (omitted when blank), `categoryId=<int>` (only when carried in from Explore), `page=1`, `limit=50` | optional |
| `GET` | `/courses/recommended` | Home "Recommended for you" | none | optional (personalised only with a session) |
| `GET` | `/categories` | Home "Categories" chips **and** Explore "Browse categories" (one fetch, both tabs) | none | optional |
| `GET` | `/banners` | Home banner carousel | none | optional |
| `GET` | `/instructors/:id` | Instructor profile | none | optional |
| `GET` | `/categories/:id` | **no caller** — path exists in the app's endpoint table, nothing uses it | — | — |
| `GET` | `/banners/:id` | **no caller** — same | — | — |

Server-side filters the backend documents for `GET /courses` that the app **never
sends**: `isFeatured`, `level`, `type`, `minPrice`, `maxPrice`, `minRating`, and any
`sortBy` other than `popular`. The service method accepts all of them
(`HomeService.searchCourses`) and they are wired into the query map, but no caller
passes them. `sortBy` has three documented values — `newest`, `popular`, `trending` —
and only `popular` is ever used.

There is **no instructor list endpoint** (no `GET /instructors`), so there is no
instructor directory to browse; instructors are reachable only from a course.

There is **no trending-searches endpoint**, so Explore's "Top searches" is a hardcoded
list (§12).

---

### 3. Endpoint reference — requests and responses

#### 3.1 `GET /courses` — browse / search

Documented filters (backend contract, `docs/student_api.md`):

| Param | Type | Notes |
|---|---|---|
| `search` | string | full-text over title/description |
| `categoryId` | number | exact category |
| `isFeatured` | boolean | featured only |
| `level` | `beginner` \| `intermediate` \| `advanced` | |
| `type` | `online` \| `offline` \| `private` | |
| `sortBy` | `newest` \| `popular` \| `trending` | |
| `minPrice` / `maxPrice` | number | |
| `minRating` | number 0–5 | |
| `page` | number | default `1`, min `1` |
| `limit` | number | default `10`, max `100` |

Three call shapes the app actually issues:

```
GET /courses?sortBy=popular&limit=10          # Home → "Popular courses"
GET /courses?limit=20                          # Home → "Featured courses" (client filter)
GET /courses?search=python&page=1&limit=50     # Search screen
GET /courses?search=Design&categoryId=4&page=1&limit=50   # Search seeded from Explore
```

**Response** `200 OK`, a paginated envelope. Realistic body:

```json
{
  "data": [
    {
      "id": 42,
      "slug": "flutter-from-scratch",
      "title": "Flutter From Scratch",
      "description": "<p>Build cross-platform apps with Flutter and Dart.</p>",
      "isFree": false,
      "level": "beginner",
      "type": "online",
      "price": "1500.00",
      "discountedPrice": "999.00",
      "isFeatured": true,
      "thumbnail": "https://res.cloudinary.com/coursefisher/image/upload/v1/thumb.jpg",
      "promotionalVideo": "https://res.cloudinary.com/coursefisher/video/upload/v1/promo.mp4",
      "createdAt": "2026-05-12T09:30:00.000Z",
      "category": {
        "id": 4,
        "slug": "mobile-development",
        "title": "Mobile Development",
        "description": "iOS, Android and cross-platform courses."
      },
      "teacher": { "id": "usr_abc123", "name": "Ram Karki" },
      "sectionsCount": 8,
      "avgRating": 4.6
    }
  ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

`page`, `limit` and `hasMore` are **parsed and thrown away** by the mobile client
(§4). The list item field set is exactly the `CourseModel` table in §5; `sections` is
detail-only, and the schedule/duration fields (`startHour`, `endHour`, `startTime`,
`endTime`, `durationValue`, `durationUnit`) are read from list items when present but
are *not* in the documented list shape — see §18.

#### 3.2 `GET /courses/recommended`

No query parameters. Personalised from the student's preferred category IDs and prior
enrollments, **excluding already-enrolled courses**, capped by the server at 10 items,
falling back to newest/featured for brand-new accounts. For a guest (no bearer token)
the practical result is the fallback set. `UNVERIFIED`: whether the backend 401s this
route for anonymous callers — the app calls it either way and renders a section error
if it fails.

**Response** `200 OK` — a **plain array, not an envelope**, with the same course fields
as a list item minus `sectionsCount` / `avgRating`:

```json
[
  {
    "id": 51,
    "slug": "advanced-dart",
    "title": "Advanced Dart",
    "description": "Isolates, generics, and metaprogramming in Dart.",
    "isFree": true,
    "level": "advanced",
    "type": "online",
    "price": null,
    "discountedPrice": null,
    "isFeatured": false,
    "thumbnail": "https://res.cloudinary.com/coursefisher/image/upload/v1/dart.jpg",
    "promotionalVideo": null,
    "createdAt": "2026-06-01T12:00:00.000Z",
    "category": { "id": 4, "slug": "mobile-development", "title": "Mobile Development",
                  "description": "iOS, Android and cross-platform courses." },
    "teacher": { "id": "usr_abc123", "name": "Ram Karki" }
  }
]
```

The client's list parser accepts *either* a bare array or a `{ "data": [...] }`
envelope for every list endpoint, so a backend that later paginates this route needs no
client change.

#### 3.3 "Featured courses" — client-side filter, no server filter

`HomeService.fetchFeatured()` issues `GET /courses?limit=20` and keeps the items where
`isFeatured == true`, in the order the server returned them
(`lib/feature/home/services/home_service_impl.dart`). It deliberately does **not** send
`?isFeatured=true`. Consequences the web build must reproduce or consciously change:

* the rail can only ever contain featured courses drawn from the **first 20** rows of
  the default `/courses` ordering — a featured course ranked 21st never appears;
* an empty result is indistinguishable from "no featured courses exist", and the
  section hides itself either way (§9);
* `isFeatured` is also what drives the yellow **Bestseller** badge on cards (§8), so a
  card in the Featured rail always carries the badge.

`UNVERIFIED`: whether `?isFeatured=true` works server-side. It is documented; the app
simply never sends it. A web build that wants a real featured feed should try it and
fall back to this client filter if the response looks wrong.

#### 3.4 `GET /categories`

No query parameters. Returns every category. Realistic body (the app's parser accepts a
bare array or a `{data:[…]}` envelope):

```json
{
  "data": [
    { "id": 4, "slug": "mobile-development", "title": "Mobile Development",
      "description": "iOS, Android and cross-platform courses." },
    { "id": 7, "slug": "data-science", "title": "Data Science", "description": null }
  ],
  "page": 1, "limit": 10, "hasMore": false
}
```

Create/update/delete exist but are platform-admin only and unavailable to students.
`GET /categories/:id` exists and is unused — the app never needs a category page because
tapping a category goes to `/search` with `categoryId` set.

#### 3.5 `GET /banners`

No query parameters sent. The backend documents `search`, `category` and pagination on
this route; the app sends none of them. **This inventory is empty in practice** — every
layout decision on Home assumes the section collapses (§10).

The exact banner shape is not documented, so the client parses defensively:

```json
{
  "data": [
    { "id": 1, "title": "Winter sale — 40% off", "image": "https://…/banner1.jpg",
      "link": "https://coursefisher.com/sale" }
  ],
  "page": 1, "limit": 10, "hasMore": false
}
```

| Field | Accepted JSON keys (first non-null wins) | Type | Null behaviour |
|---|---|---|---|
| `id` | `id` | int, defaults `0` | — |
| `title` | `title` | string? | no scrim, no headline drawn over the image |
| `imageUrl` | `image` → `imageUrl` → `thumbnail` | string? | pink gradient fallback card with the title, or the literal app name `Course Fisher` if there is no title either |
| `link` | `link` → `url` → `actionUrl` | string? | banner is not tappable |

`/banners` is a **different inventory from `/advertisements`** — that one is populated,
carries placement/screen targeting and a `Sponsored` label, and is specified in the
advertisements doc. Both share the same visual slot on Home.

#### 3.6 `GET /instructors/:id`

No query parameters. `:id` is a **string** id (e.g. `usr_abc123`), matching
`teacher.id` / `instructors[].id` on a course payload.

**Verified live response** — note what is *missing*:

```json
{
  "headline": "I build devs, not just apps.",
  "bio": "15 years shipping mobile apps across Nepal and the UK…",
  "rating": 4.7,
  "reviewsCount": 1284,
  "studentsCount": 77166,
  "coursesCount": 6,
  "courses": [
    {
      "id": 42, "slug": "flutter-from-scratch", "title": "Flutter From Scratch",
      "description": "…", "isFree": false, "level": "beginner", "type": "online",
      "price": "1500.00", "discountedPrice": "999.00", "isFeatured": true,
      "thumbnail": "https://…/thumb.jpg",
      "teacher": { "id": "usr_abc123", "name": "Ram Karki" },
      "category": { "id": 4, "slug": "mobile-development", "title": "Mobile Development" }
    }
  ]
}
```

**There is no `id`, no `name` and no `image` in this response.** That single fact drives
the whole seed-plus-merge design in §14. The client's parser is tolerant of aliases and
of `courses` arriving as a count instead of a list:

| Field | Accepted keys | Fallback when absent |
|---|---|---|
| `id` | `id` (stringified) | `courses[0].teacher.id`, else `''` |
| `name` | `name` | `courses[0].teacher.name`, else `''` |
| `headline` | `headline` → `title` → `tagline` | null → headline line hidden |
| `avatarUrl` | `image` → `avatarUrl` → `avatar` → `courses[0].teacher.image` | null → initials avatar |
| `bio` | `bio` → `about` | null → "About me" block hidden |
| `rating` | `rating` → `avgRating` | null → Rating stat hidden |
| `reviewsCount` | `reviewsCount` → `reviews` | null → Reviews stat hidden |
| `studentsCount` | `studentsCount` → `students` → `totalStudents` | parsed but **never displayed** (§14) |
| `coursesCount` | `coursesCount`, else `courses` when it is an int, else `courses.length` | null → Courses stat hidden; the "My courses (N)" count falls back to the list length |
| `courses` | `courses` → `myCourses` (array of course objects) | null/empty → "My courses" block hidden |

---

### 4. Envelopes, pagination, errors and timeouts

**One list parser for every list route** (`lib/core/network/json_list_parser.dart`):
if the JSON body is an array, use it; if it is an object, use `body["data"]` when that
is an array; otherwise use an empty list. Consequences:

* `page`, `limit` and `hasMore` are discarded. **The catalog has no pagination
  anywhere in the mobile app.** Search asks for `limit=50` and shows at most 50
  results; Popular shows at most 10; Featured filters at most 20. There is no
  infinite scroll, no "load more", no page control. (A web build should add real
  pagination — §19.)
* A `200` with a body shape the parser cannot read degrades to an **empty list**, which
  the UI renders as an empty section rather than an error.
* A per-item parse failure *throws* and is caught one level up, turning the whole call
  into `Failure.unknown(<exception text>)`. This matters because several fields are
  hard-cast (§5, "type strictness").

**Failure taxonomy** (`lib/core/error/failure.dart`,
`lib/core/network/failure_mapper.dart`). Every thrown error becomes exactly one of
these, and the UI only ever sees the normalised variant:

| Variant | Produced by | Title shown | Default message | Icon | Retryable? |
|---|---|---|---|---|---|
| `network` | Dio `connectionError`; bad certificate → `Invalid server certificate.` | `No connection` | `No internet connection. Please check your network.` | wifi-off | yes |
| `timeout` | connect/send/receive/transform timeout | `Timed out` | `The request timed out. Please try again.` | timer-off | yes |
| `server` | any non-401/403-coded/404/422 status | `Server error` | server's `message`, else `Request failed (<status>).` | error-outline | only when status ≥ 500 |
| `validation` | HTTP 422 | `Check your input` | `Please correct the highlighted fields.` | rule | no |
| `unauthorized` | HTTP 401, and 403 without a `code` | `Session expired` | `Your session has expired. Please sign in again.` | lock | no |
| `notFound` | HTTP 404 | `Not found` | `We couldn't find what you were looking for.` | search-off | no |
| `cancelled` | request cancelled | `Cancelled` | `Request cancelled.` | cancel | no |
| `cache` | local storage error | `Storage error` | `Couldn't read locally stored data.` | sd-card-alert | no |
| `unknown` | parse errors, Dio `unknown` | `Something went wrong` | `Something went wrong. Please try again.` | error-outline | yes |

A 403 that carries a `code` field is kept as `server(statusCode: 403, code: …)` so
callers can branch on it; a plain 403 collapses into `unauthorized`. Server messages are
read from `message` → `error` → `detail`.

An **offline** request is rejected by a connectivity interceptor *before* it reaches the
network, so the failure is `network`, not a timeout.

**Timeouts**: connect **3 minutes**, receive **3 minutes** (`AppConfig`). That is very
long by web standards; a web client should use something on the order of 15–30 s and
still map the outcome to the `timeout` variant above.

Error copy in the UI:

* **Full-screen** (`AppErrorView`): failure icon 56 px in the error colour, the failure
  `title` in `titleLarge`, the `displayMessage` in `bodyMedium` grey, and a filled
  **`Try again`** button with a refresh icon when a retry callback exists. The whole
  block is centred inside an always-scrollable viewport so pull-to-refresh still
  answers a drag while the error is showing.
* **Per section** (`SectionErrorView`): a bordered card (background `surfaceContainerLow`
  `#F5F5F5`, hairline `#D1D7DC`, radius 4, padding 16) with the icon at 28 px, the
  message centred in `bodyMedium` grey, and a text button **`Try again`** with an 18 px
  refresh icon.

---

### 5. CourseModel — the complete field table

This is the single most important table in the spec set: every browse surface, the
wishlist, My Learning and course detail all render this one model. Aliases are listed in
the order they are tried. "List" means the field arrives on `/courses` and
`/courses/recommended`; "Detail" means it only arrives on `GET /courses/:id/preview`
(specified in the course-detail doc) — the web build should nevertheless accept all of
them everywhere, exactly as the app does.

#### 5.1 Core identity and content

| Field | Accepted JSON keys | Type | Default / nullability | What the UI does when absent |
|---|---|---|---|---|
| `id` | `id` | int | **defaults to `0`** if missing | a card still renders and links to `/courses/0`; treat a 0 id as a data bug |
| `slug` | `slug` | String | defaults to `''` | unused by the app's routing (routes are by numeric id) |
| `title` | `title` | String | defaults to `''` | empty title line; card still lays out |
| `description` | `description` | String (may be HTML) | defaults to `''` | detail page shows nothing; cards never show it |
| `isFree` | `isFree` | bool | defaults to `false` | priced as a paid course |
| `level` | `level` | enum `beginner` \| `intermediate` \| `advanced`, anything else → `unknown` | `unknown` | the level badge on the thumbnail is **not drawn** |
| `type` | `type` | enum `online` \| `offline` \| `private`, anything else → `unknown` | `unknown` | the delivery row hides rather than printing "Unknown" |
| `isFeatured` | `isFeatured` | bool | defaults to `false` | no **Bestseller** badge; excluded from the Featured rail |
| `thumbnail` | `thumbnail` | String? | null | grey `surfaceContainerHigh` block with a centred outlined play-circle glyph |
| `promotionalVideo` | `promotionalVideo` | String? | null | detail page hides the preview player |
| `category` | `category` (object) | `CategoryModel`? | null | card shows no category; the Home category chip filter can never match this course |
| `teacher` | `teacher` (object) | `TeacherModel`? | null | byline's left half is empty (the row survives if a duration exists) |
| `sectionsCount` | `sectionsCount` | int? | null | curriculum count hidden |
| `avgRating` | `avgRating` | double (from number) | null | **the whole rating row is not drawn** (no stars, no number) |
| `sections` | `sections` (array) | `List<CourseSectionSummary>`? | null | detail-only |

#### 5.2 Prices

| Field | Keys | Type | Notes |
|---|---|---|---|
| `price` | `price` | **String** decimal, e.g. `"1500.00"`; `null` for free courses | hard-cast as a string — see "type strictness" |
| `discountedPrice` | `discountedPrice` | **String** decimal or `null` when no active discount | |

Rules (all client-side, `CourseModel`):

* `displayPrice = double.tryParse(discountedPrice ?? price ?? '')` — the number shown
  front and centre. `null` (unparseable or both missing) ⇒ **the price element renders
  nothing at all**.
* `originalPrice = double.tryParse(price ?? '')` — the struck-through number.
* `hasDiscount = discountedPrice != null && discountedPrice != price`. This is a **string
  comparison**: a backend that sends `price: "999.00"` and `discountedPrice: "999.0"`
  produces a phantom discount that renders `Rs. 999  Rs. 999` with the second struck
  through. Send byte-identical strings, or compare numerically on the web.
* `discountPercent` = `round((originalPrice - displayPrice) / originalPrice * 100)`,
  returned only when `hasDiscount`, both numbers parse, `originalPrice > 0` and the
  result is `> 0`. **No backend field is needed or read for the percentage.** Cards do
  not show it; the course-detail page does.
* `hasActiveSale = discountEndsAt != null && discountEndsAt.isAfter(now)` — drives the
  detail page's urgency line only.
* Formatting on cards: `Rs. ` + the value with **zero decimals** (`toStringAsFixed(0)`,
  which rounds: `999.50` → `Rs. 1000`). No thousands separator. `isFree == true` short-
  circuits everything and renders the word **`Free`** in the success green.

#### 5.3 Class schedule — `startHour` / `endHour`

The cohort's **recurring daily class window** — a timetable ("class runs 6:00–8:00
every day"), not a date. The same pair the backend fires `class_reminder` notifications
from. Shown as a pill on **every** course card so a student can judge the timetable
before opening the course.

| Field | Accepted keys (first non-null wins) |
|---|---|
| `startHour` | `startHour` → `start_hour` → `startTime` |
| `endHour` | `endHour` → `end_hour` → `endTime` |

Accepted value shapes, all normalised to 24-hour `HH:mm` (`_hourFromJson`):

| Input | Result | Rule |
|---|---|---|
| `18` or `"18"` (number or bare hour) | `18:00` | minute assumed `0` |
| `"06:00"` | `06:00` | |
| `"06:00:00"` | `06:00` | seconds ignored |
| `"06:00:00.000"` | `06:00` | fractional seconds ignored |
| `"6:00 AM"`, `"6:00am"`, `"6:00 a.m."`, `"6 PM"` | `06:00`, `06:00`, `06:00`, `18:00` | meridiem letter `p` with hour < 12 adds 12; `a` with hour 12 becomes `0` |
| `"2026-01-12T06:00:00Z"` (contains `T`) | wall-clock hour **in the viewer's local zone** | parsed as a timestamp, converted to local, then `HH:mm` |
| `"soon"`, `"25:00"`, `"06:75"`, `""`, `null` | `null` | out-of-range (hour > 23, minute > 59) and unparseable values are rejected so a stray value **hides the row** instead of printing junk |

Regex actually used: `^(\d{1,2})(?::(\d{2}))?(?::\d{2})?(?:\.\d+)?\s*([AaPp])?\.?[Mm]?\.?$`.

Rendering (`classTimeLabel`): 12-hour, zero-padded minutes, uppercase meridiem —
`"6:00 AM - 8:00 AM"`. If only the start parses → `"6:00 AM"`. If only the end parses →
that end alone, with no dash. If neither → `null` and **the pill is not drawn**.

**Trap:** `startTime` / `endTime` feed *both* the hour pair *and* the date pair (§5.4).
An ISO `startTime` therefore produces a class hour (local wall clock) **and** a cohort
start date from the same value. Both readings are deliberate and must agree about which
day they mean, which is why the date formatting also converts to local time.

#### 5.4 Cohort dates and course length

| Field | Accepted keys | Type |
|---|---|---|
| `startDate` | `startTime` → `startDate` → `start_date` | ISO date-time string → `DateTime?` (`DateTime.tryParse`, null on anything unparseable or non-string) |
| `endDate` | `endTime` → `endDate` → `end_date` | same |
| `durationValue` | `durationValue` → `duration_value` → `duration` | int; accepts a **number** (rounded) or a **numeric string** (`"8"`); anything else (e.g. `"8 weeks"`) → null |
| `durationUnit` | `durationUnit` → `duration_unit` | String? |

**`durationLabel`** — the quiet grey "how long does this run" text on the byline row:

1. If `durationValue > 0` **and** `durationUnit` normalises to a known unit, print
   `"<value> <unit>"` with English pluralisation (`1 week`, `8 weeks`).
   Unit vocabulary: `hour`, `day`, `week`, `month`, `year` — matched after `trim()`,
   `toLowerCase()` and stripping one trailing `s`. So `"Weeks"`, `"week"`, `"WEEKS"` all
   work. **Anything else (`"sessions"`, `"lessons"`, a typo) is treated as unknown and
   falls through to step 2** rather than printing junk.
2. Otherwise measure the span: `days = endDate - startDate` in whole days.
   * `days <= 0`, or either date missing → `null`, and **the element is not drawn**;
   * `days < 14` → `"N days"`;
   * `days < 60` → `"N weeks"` (`round(days / 7)`);
   * `days < 365` → `"N months"` (`round(days / 30)`);
   * else → `"N years"` (`round(days / 365)`).

Today `durationValue`/`durationUnit` are null on every live course, so **the date span
is what actually renders** (§18).

**`dateRangeLabel`** (course detail only, not on cards): both dates → `"12 Jan - 9 Mar 2026"`
(the year is dropped from the left side when both share one, otherwise both carry it);
start only → `"Starts 12 Jan 2026"`; end only → `"Ends 9 Mar 2026"`; neither → `null`.
All formatting is done **after converting to local time**, for the same reason as the
hour parsing.

#### 5.5 Detail-oriented fields (nullable; each hides its own section)

Accepted on every endpoint, populated in practice only by `GET /courses/:id/preview`.

| Field | Accepted keys | Type | When absent |
|---|---|---|---|
| `subtitle` | `subtitle` → `sub_title` → `shortDescription` → `short_description` → `headline` → `tagline` | String? | the line under the detail title is omitted |
| `ratingsCount` | `ratingsCount` → `reviewsCount` → `totalRatings` | int? | the `(N ratings)` suffix is omitted |
| `studentsCount` | `studentsCount` → `enrollmentsCount` → `totalStudents` | int? | the `N students` line is omitted |
| `updatedAt` | `updatedAt` → `lastUpdated` | DateTime? | `Last updated …` row hidden |
| `language` | `language` | String? | language row hidden |
| `captions` | `captions` → `subtitles` | List&lt;String&gt;? | captions row hidden |
| `discountEndsAt` | `discountEndsAt` → `saleEndsAt` → `discountExpiresAt` | DateTime? | no urgency line |
| `whatYouWillLearn` | `whatYouWillLearn` → `learningOutcomes` → `objectives` | List&lt;String&gt;? | section hidden |
| `requirements` | `requirements` → `prerequisites` | List&lt;String&gt;? | section hidden |
| `lecturesCount` | `lecturesCount` → `lessonsCount` → `totalLectures` | int? | count omitted from the curriculum header |
| `totalDurationMinutes` | `totalDurationMinutes` → `durationMinutes` | int? | `Xh Ym total length` omitted |
| `articlesCount` | `articlesCount` | int? | row omitted from "This course includes" |
| `resourcesCount` | `resourcesCount` → `supportFilesCount` | int? | row omitted |
| `hasCertificate` | `hasCertificate` → `certificate` | bool? | row omitted |
| `instructors` | `instructors` → `teachers` (array) | List&lt;InstructorModel&gt;? | falls back to the single lightweight `teacher` |
| `ratingDistribution` | `ratingDistribution` → `ratingBreakdown` | Map&lt;int,double&gt; from `{"5":57,"4":33,…}` | feedback bars hidden |
| `relatedCourses` | `relatedCourses` → `alsoBought` → `studentsAlsoBought` (array) | List&lt;CourseModel&gt;? | served by `GET /courses/:id/related` instead |
| `myEnrollmentStatus` | `myEnrollmentStatus` | enum, see below | `none` |
| `enrolledCount` | `enrolledCount` | int? | omitted |
| `reviewsCount` | `reviewsCount` | int? | omitted |

`myEnrollmentStatus` wire values → client enum: `"active"` → `active`;
`"payment_pending"` **or** `"paymentPending"` → `paymentPending`;
`"pending_verification"` **or** `"pendingVerification"` → `pendingVerification`; any
other value, including `null` (which is what guests get), → `none`.

**List parsing for bullet fields** (`whatYouWillLearn`, `requirements`, `captions`):
accepts a JSON array of strings (trimmed, blanks dropped), **or** an HTML string — real
`<li>` items are extracted first, otherwise the markup is stripped and the text split on
newlines. An empty result becomes `null`, which hides the section.
`description` is also rich text: `descriptionText` strips tags, converts
`</p> </div> </li> </h1-6> </tr> <br>` to line breaks, collapses 3+ blank lines to one,
and decodes `&nbsp; &amp; &lt; &gt; &quot; &#39; &rsquo; &mdash;`.

**Type strictness — a real fragility.** Most scalars are hard-cast, not coerced:
`json['price'] as String?`, `json['id'] as int?`, `json['sectionsCount'] as int?`,
`json['isFree'] as bool?`, and every `…Count` field. If the backend sends a **number**
for `price`/`discountedPrice`, or a **string** for any count or boolean, the cast throws
and the entire request becomes `Failure.unknown` — one bad row takes down a whole
section, not just that card. Only `durationValue` (numbers *and* numeric strings),
`teacher.id` / instructor `id` (stringified from anything) and the date/hour helpers are
tolerant. Exceptions worth noting: `avgRating` and `rating` come through `as num?` and
so accept both ints and doubles; `id` fields are stringified with `.toString()`.

**Why aliases at all?** The backend shipped several of these fields under more than one
spelling during development, and `_firstNonEmpty` exists because `??`-chaining is wrong
for strings: a backend that sends `"subtitle": ""` next to a populated
`shortDescription` would let the empty string win, since `""` is not null. Every string
alias is checked for actual content instead.

---

### 6. Derived values computed on the client

No backend field exists for any of these; a web implementation must compute them the
same way or the cards will disagree with the app.

| Getter | Formula | Used by |
|---|---|---|
| `displayPrice` | `discountedPrice ?? price`, parsed | price element |
| `originalPrice` | `price`, parsed | struck-through price |
| `hasDiscount` | `discountedPrice != null && discountedPrice != price` (string compare) | whether to strike |
| `discountPercent` | `round((orig − display) / orig × 100)`, gated as in §5.2 | detail page badge |
| `hasActiveSale` | `discountEndsAt > now` | detail urgency line |
| `classTimeLabel` | 12-hour render of the `HH:mm` pair | schedule pill |
| `durationLabel` | §5.4 | byline right half |
| `dateRangeLabel` | §5.4 | detail page |
| `formattedDuration` | `totalDurationMinutes` → `"32h 34m"` / `"3h"` / `"45m"`; `null` when ≤ 0 | detail curriculum header |
| `typeLabel` | `online`→`Online course`, `offline`→`In-person course`, `private`→`Private course`, `unknown`→`null` | detail page |
| `descriptionText` | HTML-stripped `description` | detail page |

---

### 7. Supporting models

#### 7.1 `CategoryModel`

| Field | Key | Type | Default |
|---|---|---|---|
| `id` | `id` | int | `0` |
| `slug` | `slug` | String | `''` |
| `title` | `title` | String | `''` |
| `description` | `description` | String? | null — never rendered by any catalog surface |

Used as the Home filter chips, the Explore "Browse categories" rows, the nested
`course.category`, and the interests picker on the preferences screen.

#### 7.2 `TeacherModel` — the lightweight instructor embedded in course payloads

| Field | Key | Type | Notes |
|---|---|---|---|
| `id` | `id` (stringified from anything) | String | `''` when absent |
| `name` | `name` (trimmed) | String | `''` when absent → byline left half empty |
| `image` | `image` | String? | list endpoints send this; the instructor endpoint does not |
| `bio` | `bio` | String? | preview endpoint only |
| `coursesCount` | `stats.coursesCount` | int? | flattened out of a nested `stats` object |
| `studentsCount` | `stats.studentsCount` | int? | same |
| `avgRating` | `stats.avgRating` | double? | same |

List endpoints send the minimal `{id, name, image}`; the preview endpoint adds `bio` and
`stats`. A missing `stats` object is treated as empty, not an error.

#### 7.3 `InstructorModel`

Fields and aliases are in §3.6. Two behaviours belong to the model rather than the
screen:

* `initials` — uppercase first letters of the first two whitespace-separated name parts
  (`"Hitesh Choudhary"` → `HC`); `?` when the name is blank. Used for the avatar
  fallback.
* `hasProfile` — true when there is more than a bare id + name (any of headline, bio,
  rating, reviewsCount, studentsCount, coursesCount, or a non-empty course list). The
  course-detail page uses it to decide whether "View profile" is worth offering.
* `mergedWith(other)` — the asymmetric merge specified in §14.

#### 7.4 `CourseSectionSummary` / `CourseLessonSummary` (detail-only, summarised here)

`CourseSectionSummary`: `id` (int, `0`), `slug` (String, `''` — **not always sent**),
`title` (String, `''`), `description?`, `order?`, `isFree` (bool, false), `isUnlocked`
(bool, false — sent by the curriculum feed, omitted by the preview), `lessons` (list,
defaults empty).

`CourseLessonSummary`: `id`, `title`, `description?`, `order?`, `type?` (`video` |
`article` | …), `isFreePreview` (bool, false), `videoUrl?`, `videoDuration?` (seconds).
`isPlayable` is derived purely from a non-blank `videoUrl` — **the server strips the URL
for lessons the caller may not access, so URL presence *is* the unlock signal; never
infer playability from `isFreePreview` or the sign-in state.** `formattedDuration` is
`"m:ss"`, null when ≤ 0.

#### 7.5 `HomeData` — the dashboard aggregate

Five independent results, each fetched and failing on its own:

```
HomeData {
  banners:     Result<List<BannerModel>>
  categories:  Result<List<CategoryModel>>
  featured:    Result<List<CourseModel>>
  recommended: Result<List<CourseModel>>
  popular:     Result<List<CourseModel>>
}
```

`Result<T>` is a two-case union: `Success(data)` or `ResultFailure(failure)`. One
endpoint 500ing does not fail the page — it renders a retry inside that section only.

---

### 8. Card anatomy

Three card layouts share one set of meta elements. Every measurement below is a logical
pixel at a 375 pt-wide design width (the app's design size is 375 × 812 and scales
type with the viewport; the web can treat these as CSS px at ~375 px and scale up).

#### 8.1 Shared meta elements

| Element | Rendering | Hidden when |
|---|---|---|
| **Thumbnail** | `16 / 9` aspect ratio, `object-fit: cover`, **square corners (radius 0)**, 200 ms fade-in once decoded. Loading → grey `#E9E9E9` block with a 2 px-stroke spinner. No URL, or a load error → the same grey block with a centred outlined play-circle glyph in `#6A6F73`. | never (the placeholder always occupies the space) |
| **Level badge** | overlay pinned to the thumbnail's top-left. Capitalised enum name (`Beginner` / `Intermediate` / `Advanced`), `labelSmall` (11 px, w600 → w700, letter-spacing 0.3) in white on a diagonal black gradient (55% → 40% opacity), radius 6, 0.8 px white-18% border, padding 8 × 3. | `level == unknown` |
| **Wishlist heart** | overlay pinned to the thumbnail's top-right, icon 18 px. Saved → filled heart in brand pink `#E91E64`; not saved → outline heart in `#1C1D1F`. Sits on a white-90% circular chip, padding 6, drop shadow (black 15%, blur 6, y+2). Taps scale 1.0 → 0.85 → 1.0 over 220 ms. | only on `CourseListTile`, which has a generic `trailing` slot instead and passes nothing in search |
| **Title** | `titleSmall` 14 px **w700**, line-height 1.25 (list tile and featured card: 1.2), **max 2 lines, ellipsis** | never |
| **Byline row** | one row: instructor name on the left, course length on the right (§8.2) | both halves absent |
| **Schedule pill** | `classTimeLabel` in a pink-tinted pill: background primary at 7%, 1 px border primary at 18%, radius 4, padding 6 × 2; 12 px clock glyph, 4 px gap, `labelSmall` w700 in primary. The label shrinks to fit (scale-down) rather than ellipsising — a half-shown time is worse than a slightly smaller one. On dark/photo backgrounds the tint switches to white (18% fill, 35% border). | `classTimeLabel == null` |
| **Rating row** | `avgRating` to one decimal in `labelMedium` w700 `#B4690E`, 3 px gap, then five 14 px glyphs in `#E59819`: filled when `rating ≥ i+1`, half when `rating ≥ i+0.5`, outline otherwise | `avgRating == null` — **but the 5 px gap above it is unconditional in the app, so a rating-less card carries 5 px of slack** |
| **Price** | `Free` in `titleSmall` w700 green `#006C45` when `isFree`; otherwise `Rs. <display>` in `titleSmall` w700 `#1C1D1F`, then (when discounted) a 4 px gap and `Rs. <original>` in `bodySmall` grey with a line-through. The pair shrinks to fit rather than overflowing. | `isFree == false` and `displayPrice == null` |
| **Bestseller badge** | the word `Bestseller` in `labelSmall` w700, colour `#3D3C0A` on `#ECEB98`, radius 4, padding 8 × 3 | `isFeatured == false` |

#### 8.2 Why the course length shares the byline row

`CourseByline` puts the instructor name and `durationLabel` on **one** row: name in an
`Expanded` (1 line, ellipsis, `bodySmall` grey `#6A6F73`), then an 8 px gap, then the
duration as a 12 px calendar glyph + 3 px + `bodySmall` **w600** grey. If there is no
teacher, the left side becomes a spacer so the duration stays right-aligned; if both are
missing the row collapses entirely.

This is deliberate: these cards sit in rails and grid cells that are as tall as their
tallest card, and giving the length a line of its own pushed the price out of the bottom
of the card. The length is a useful fact, not a headline, which is why it is quiet grey
meta text rather than a badge.

#### 8.3 `CourseCard` — the rail card (Recommended, Popular, and the wishlist grid)

Fixed width **172**, height = content (`min` sizing, never stretches to fill a bounded
parent), left-aligned column:

```
[ 16:9 thumbnail 172×96.75 ]   level badge @ (6,6)   heart @ (6,6 from right)
  8
  title (2 lines max)
  3
  byline (instructor · length)
  5   ← only when a schedule exists
  schedule pill
  5
  rating row            ← nothing drawn when avgRating is null
  4
  price
  6   ← only when isFeatured
  Bestseller badge
```

Measured heights on real data: **208 px** on the live catalogue (no ratings anywhere) and
**252 px** at its tallest (two-line title + schedule + rating + badge).

#### 8.4 `FeaturedCourseCard` — the large-photo rail card

Fixed width **300**, otherwise identical in structure with three differences: badges sit
at `(8,8)`, the title is `titleMedium` (15 px) **w800** at line-height 1.2, and the
schedule gap is 6 instead of 5. The whole card is an ink-well with radius 4. Measured
heights: **290 px** live, **334 px** at its tallest.

#### 8.5 `CourseListTile` — the vertical row (Search results, instructor "My courses", course detail, related courses)

```
[ thumb 120×76 ]  16  [ title (2 lines) ]
  level badge @ (4,4)       3
                            byline
                            5  schedule pill
                            4  rating row
                            4  [ price ] 8 [ Bestseller ]
                                                   ← optional trailing slot, 4 px gap
```

Row padding is 16 top and bottom; the whole row is an ink-well with radius 4. The price
is `Flexible` so it scales down instead of overflowing next to the badge. There is **no
heart overlay** on this layout — the `trailing` slot exists for it, and the search
screen passes nothing.

#### 8.6 `CourseRail` — the horizontal rail container

A horizontally scrolling row whose height is **exactly its tallest child**. Children are
top-aligned (`align-items: flex-start`) so a card with less to say sits at the top of the
rail next to a taller one and every thumbnail stays on one line. Gap between cards: 16.
It builds all of its children eagerly (no virtualisation) — deliberate, because a rail
holds one section's courses and anything longer belongs behind "See all".

---

### 9. Home page composition, in order

The screen is a single vertically scrolling list inside the shell. Screen-level
horizontal padding of **16** is applied once by the scaffold wrapper — no section adds
its own. Content extends behind the floating nav pill, and the list's bottom padding is
`16 + bottom-safe-area` so the last item can scroll clear. Pull-to-refresh is available
everywhere, including in empty and error states (the list keeps an always-scrollable
physics so a short page still answers the drag).

Top-level state switch (`HomeScreen`): `initial` **or** `loading` → the skeleton;
`success` → the dashboard. There is **no page-level error state** — failures live inside
sections. The swap is a 350 ms cross-fade with a small upward slide (ease-out-cubic in,
ease-in-cubic out).

Order of children, with every gap exactly as written:

| # | Element | Data | Gap above | Behaviour |
|---|---|---|---|---|
| 1 | spacer | — | 8 | |
| 2 | **Welcome header** | `AuthCubit` (reactive) | — | fade-slide-in, delay 0. §9.1 |
| 3 | **Banner carousel** | `HomeData.banners` | **24, inside the branch** | Success non-empty → carousel. Success **empty → renders nothing, gap included**. Failure → section error card + `Try again` → refetch `/banners` only. |
| 4 | **Sponsored strip (top)** | `/advertisements`, screen `home`, placement `top` | 24, only when it has ads | Shares the banner slot; renders nothing when empty, loading or failed — the one section in the app with no skeleton and no retry. See the advertisements doc. |
| 5 | spacer | — | 24 | Safe as a plain sibling because the hero below always draws. |
| 6 | **Serif hero** | fixed copy | — | fade-slide-in, delay 70 ms. Title **`Boost your value`**, subtitle **`Level up your skills for today and tomorrow.`** |
| 7 | **Search entry** | — | 24 | fade-slide-in, delay 140 ms. Tap → push `/search` with no arguments. §9.2 |
| 8 | **Categories** | `HomeData.categories` | 24, inside the branch | Success non-empty → `Categories` header + 16 + chip rail. Success empty → nothing. Failure → section error + retry `/categories`. §9.3 |
| 9 | **Sponsored strip (inline)** | ads, placement `inline` | 24 when non-empty | Mid-page, after the user has picked a category and before the rails. |
| 10 | **Recommended for you** | `HomeData.recommended` | 24, inside the branch | Success non-empty → header with a pink **`See all`** (→ `/search`) + 16 + rail of `CourseCard` with hearts. Success empty → **the whole section including its header disappears**. Failure → section error + retry. |
| 11 | **Featured courses** | `HomeData.featured` | 24, inside the branch | Same pattern, `FeaturedCourseCard`s, header **`Featured courses`** + `See all`. |
| 12 | **Popular courses** | `HomeData.popular`, filtered by the selected chip | 24 (plain sibling) | Header title is **`Popular courses`**, or **`Courses in this category`** when a category chip is selected; `See all` → `/search`. Then a single 16 px gap, then: Failure → section error + retry; Success but nothing after filtering → the line **`No courses to show yet.`** in `bodyMedium` grey with 24 px of trailing padding; Success → rail of `CourseCard` with hearts. **This section keeps its header even when empty**, because the chips filter it and "nothing matched" is an answer that needs a heading to say which question it answers. |
| 13 | **Sponsored strip (bottom)** | ads, placement `bottom` | 24 when non-empty | Every documented placement needs a slot: the ad selector filters on exact placement, so a `bottom` ad with nowhere to land is fetched, kept, and drawn nowhere — a paid impression that never happens. |

Every course section on Home scrolls **horizontally**. "Popular courses" used to be a
vertical column of list tiles and grew the page with the catalogue, pushing the bottom ad
slot past the end of the page; it is a rail now. (`CourseListTile` still serves search,
course detail and the instructor profile, where a vertical list is the point.)

#### 9.1 Welcome header

Reads the app-wide auth state reactively, so it updates the moment a session resolves.

```
[avatar 48×48 circle]  16  Welcome, {name}            [bell]
                           {subtitle}
                           Edit occupation and interests
```

* **Avatar**: `user.image` when non-empty, else uppercase initials (first letters of the
  first two name parts) in `titleMedium` w700 white on a near-black `#1C1D1F` circle,
  else a 26 px person glyph on the same circle.
* **Greeting**: `Welcome, {user.name}` when the trimmed name is non-empty, otherwise the
  literal **`Welcome back`**. `titleLarge` w800, one line, ellipsis.
* **Subtitle**: the user's trimmed `bio` when non-empty, otherwise the literal
  **`What do you want to learn today?`**. `bodyMedium` grey, one line, ellipsis. 2 px
  below the greeting.
* **Action**: 4 px below, **`Edit occupation and interests`** in `labelLarge` w700 brand
  pink → pushes `/profile/preferences` (session-only screen; see §15).
* **Bell**: unread-badge notification bell. **Renders nothing for guests** (it watches
  `isAuthenticated`). Counts above 99 render as `99+`.

A guest therefore sees: person glyph, `Welcome back`, `What do you want to learn today?`,
the pink interests link, and no bell.

#### 9.2 Search entry (Home)

A tappable field, not a real input: white surface, 1.4 px `#D1D7DC` border, radius 4,
padding 16 × 13, a 22 px search glyph in `#1C1D1F`, 8 px gap, the placeholder
**`Search for courses`** in `bodyMedium` grey. Tapping pushes the search screen, which
autofocuses its own input.

#### 9.3 Category chips

A horizontally scrolling row, fixed height **40**, gap 8. Each pill: horizontal padding
18, fully rounded (radius 100), centred `labelLarge`. Unselected — white fill, 1.2 px
`#D1D7DC` border, w500 text in `#1C1D1F`. Selected — a pink diagonal gradient (primary →
primary blended with 15% black), no border, white w700 text with 0.1 letter-spacing, and
a pink glow shadow (primary at 30%, blur 10, y+3). Transition 220 ms ease-in-out.

**Selection semantics — read carefully.** Tapping a chip sets it as the selected
category; tapping the **same** chip again clears the selection. The selection:

* filters **only** the "Popular courses" rail, **client-side**, by
  `course.category.id == selectedId`;
* does **not** refetch anything;
* does **not** filter Recommended or Featured;
* changes the Popular header's title to `Courses in this category`;
* a course with no `category` object can never match any chip.

#### 9.4 Banner carousel

A paged, auto-advancing viewport shared with the sponsored strip so the two cannot drift
apart: height **180**, viewport fraction 0.98, auto-advance every **4 s** (disabled with
fewer than two pages), page transition 400 ms ease-out. Dots underneath, 8 px below:
active `18×6` in brand pink, inactive `6×6` in `#D1D7DC`, radius 3, 3 px horizontal
margins; the row is hidden with a single page.

Each page: 4 px horizontal inset, square corners, image covering the box. When a title
exists, a bottom-up scrim (transparent → `#CC000000`, stops 0.4 → 1.0) plus the title in
`titleMedium` w800 white, max 2 lines, 8 px black-54% text shadow, inset 16 from left,
right and bottom.

Tapping a banner with a non-blank `link` opens it **in a new browser context**
(`LaunchMode.externalApplication` on mobile → `target="_blank" rel="noopener"` on the
web). URLs are repaired, not just validated: a value with no `://` is prefixed with
`https://`, so a bare `google.com` works. An unparseable URL or a platform that cannot
handle it shows the snackbar **`Could not open this link`**. A banner with no link is
not tappable at all.

#### 9.5 Loading skeleton

Mirrors the real layout so the swap does not jump. Shimmer blocks sweep a highlight
(base `#E9E9E9`, highlight = 5% `onSurface` over base) across each box every 1200 ms;
radius 4 unless stated.

```
top padding 8
row: circle 48  •  16  •  column[ 140×20 · 8 · 200×14 · 8 · 160×14 ]
24    full-width 180 block, square corners        (banner)
24    240×30                                       (hero title)
8     260×16                                       (hero subtitle)
24    full-width 48, radius 4                      (search field)
24    140×22                                       ("Categories")
16    row of 5 × (110×40, radius 4), gap 8         (chips)
24    180×22                                       ("Recommended for you")
16    row of 3 × (172×208), gap 16                 (rail)
24    160×22                                       ("Featured courses")
16    row of 2 × (300×290), gap 16                 (featured rail)
24    140×22                                       ("Popular courses")
16    row of 3 × (172×208), gap 16                 (rail)
bottom padding 16 + safe area
```

The rail heights are **208** and **290** — measured from the real cards on the live
catalogue, *not* from their worst case (252 / 334). A skeleton sized for the worst case
leaves the layout jumping *up* when content arrives, which is the same dead space these
numbers were chosen to remove. Popular is a rail here too; three stacked 80 px rows
would have collapsed the page to a third of its height the moment data landed.

---

### 10. Home vertical-space rules (two rules, both load-bearing)

A web implementer will otherwise reintroduce exactly the dead space these rules removed,
so both are stated with their evidence. Both are covered by widget tests
(`test/premium_smoke_test.dart`: *"a rail is exactly as tall as its tallest card"* and
*"a promo slot that hides itself leaves no gap behind"*), and both were verified to fail
against the previous code before being kept.

**Rule 1 — a rail measures itself.** Never `fixed-height container + horizontal list`.
That height has to be picked for the worst case a card can reach (two-line title +
schedule pill + rating row + Bestseller badge), so every rail whose cards fall short of
it leaves the difference as empty space underneath. Measured on the live catalogue, where
no course carries a rating yet, "Recommended for you" ended **108 logical pixels** above
the bottom of its own rail: the cards stopped drawing at y = 207 inside a box 316 tall.
The rail is therefore a scroll container whose height is its tallest child, and cards
size to their content instead of stretching.

The cost is eager building — every child renders up front. That is the right trade for a
rail (one section's courses, each a thumbnail and five lines of text); anything longer
belongs behind "See all".

*Web equivalent*: `display: flex; align-items: flex-start; overflow-x: auto;` with no
height on the track and no `height: 100%` on the cards.

**Rule 2 — a gap belongs to the widget below it, and a section that can vanish owns its
own gap.** Never write a spacer as a *sibling* of a section that can collapse to
nothing: the gap outlives the section. `/banners` is empty in practice and the ad
inventory often is too, so on Home the separators once written around those two slots
were drawn over nothing on every single load — the hero sat two extra 24 px gaps down the
page. The fix is to put the gap **inside** the branch that renders (a leading
`padding-top`), which is also how the sponsored strip's padding works: it applies only
when there is an ad. A plain sibling spacer is fine only when the thing after it always
draws (the hero, the Popular header).

*Web equivalent*: `margin-top` on the section element itself, or a flex `gap` on a
container whose empty children render **no element at all** (not an empty `div`) — and
do not use `gap` on a list that contains conditionally-empty wrappers.

A third, smaller rule from the same cleanup: **one header-to-content gap, 16 px, for
every section.** The Popular section once used a 4 px gap plus a per-branch padding,
which handed the rail 12, the error card 4 and the empty line 28 — three different
answers to one question, none of them the house measurement.

---

### 11. Home state machine, caching and refresh

```
             ┌──────────┐  ensureLoaded() (first time only)
             │ initial  │──────────────────────────────┐
             └──────────┘                              ▼
                  ▲                             ┌──────────┐
   reset()        │                             │ loading  │  → skeleton
   (on sign-out)  │                             └──────────┘
                  │                                    │ all five requests settle
             ┌──────────┐   loadDashboard()            ▼
             │ success  │◀───────────────────────┌──────────┐
             └──────────┘   (pull-to-refresh)    │ success  │  → dashboard
                                                 └──────────┘
                                                  data = 5 independent Results
```

States: **`initial`**, **`loading`**, **`success`**. There is no `failure` state —
failures are per-section `Result`s inside `success`.

* **`ensureLoaded()`** returns immediately unless the status is `initial`. It is
  idempotent and called on every rebuild of the navigation shell, which is what lets Home
  and Explore share one fetched dataset (categories included) instead of each hitting
  `/categories`. **Note the consequence**: once the dashboard has settled — even with all
  five sections failed — `ensureLoaded()` will never refetch. Recovery is via a section's
  own `Try again` or via pull-to-refresh.
* **`loadDashboard()`** sets `loading` (keeping the previous `data` in state), fires all
  five requests **concurrently**, awaits all of them, and emits one `success` state with
  all five results. There is **no progressive reveal**: the skeleton stays until the
  slowest of the five settles. On a refresh this means content is replaced by the
  skeleton while the refresh runs. A web build may reasonably keep the stale content and
  show only the refresh spinner — but if it does, it must still render each section from
  its own result.
* **Per-section retry**: `retryBanners()`, `retryCategories()`, `retryFeatured()`,
  `retryRecommended()`, `retryPopular()`. Each refetches exactly one endpoint and
  replaces only that `Result`; they no-op when there is no data object yet. The status
  stays `success`, so the rest of the page never flickers.
* **Pull-to-refresh on Home** runs `loadDashboard()` **and** the advertisement
  inventory reload in parallel, and the indicator holds until both finish. Without the
  ad half, the promos would be whatever was fetched at launch for the rest of the
  session, since the ad cubit otherwise loads once.
* **Pull-to-refresh on Explore** runs the same `loadDashboard()` — one fetch, both tabs.
* **`reset()`** returns the cubit to `initial` with no data, so the next `ensureLoaded()`
  refetches. Called on sign-out only.
* There is **no cache freshness window and no disk cache** for the dashboard: it is an
  in-memory singleton that loads once per app session (plus explicit refreshes). The
  advertisement cubit, by contrast, does have a 10-minute freshness window — see that
  doc.

---

### 12. Explore tab

A discovery surface with no app bar and no network call of its own — it reads the shared
`HomeCubit` for categories. Content order (screen padding 16 comes from the scaffold;
bottom padding `16 + safe area`):

| # | Element | Gap above | Notes |
|---|---|---|---|
| 1 | spacer | 8 | |
| 2 | **Search entry** | — | fade-slide-in delay 0. Same component as Home's but the placeholder is the single word **`Search`**. Tap → push `/search` with **no** query and **no** category. |
| 3 | **Top searches** | 24 | fade-slide-in delay 70 ms. Header `Top searches` + 16 + a wrapping set of keyword pills, 8 px in both axes. |
| 4 | **Browse categories** | 32 | fade-slide-in delay 140 ms. Header `Browse categories` + 8 + the rows. |

**Top searches** is a **hardcoded list** — there is no trending-searches endpoint. The
exact 12 keywords, in order:

```
python · excel · java · power bi · digital marketing · sql ·
javascript · aws · ai · sap · react · c#
```

Pill styling: white fill, 1.4 px `outlineVariant` border, fully rounded (radius 100),
padding 16 × 8, `labelLarge` w700 in `#1C1D1F`. Tapping one pushes `/search` with
`query = <keyword>` and no category filter.

**Browse categories** rows: full-width tappable rows, vertical padding 16, the title in
`titleSmall` w600 on the left, a 24 px right chevron in grey on the right, and a bottom
hairline in `outlineVariant` at 50% opacity. States, driven by the shared dashboard
result:

| State | Rendering |
|---|---|
| dashboard `initial`/`loading` (categories result is null) | 8 shimmer rows: a bar of height 16 and width **200** on even indices, **160** on odd, each with 16 px vertical padding |
| `Success` with an empty list | the line **`No categories to browse yet.`** in `bodyMedium` grey with 16 px vertical padding |
| `Success` with rows | the rows |
| `ResultFailure` | the section error card + `Try again` → `retryCategories()` |

Tapping a category pushes `/search` with **both** `query = category.title` **and**
`categoryId = category.id`. That is intentional — the text keeps narrowing within the
category as the user types, and the category filter persists across keystrokes. The
practical effect is that the first result set is "courses in this category whose
title/description also matches the category name", which is narrower than the category
itself. A web build that wants the plain category listing should send the id only.

Explore has **no** state of its own: there is no empty state for the page, no error
state for the page, and nothing on it is session-gated.

---

### 13. Search screen

Pushed over the shell at `/search`. Optional arguments (passed in memory, not in the
URL, by the mobile app): `query` (string) and `categoryId` (int). A web build should put
both in the query string — `/search?q=python&categoryId=4` — so results are linkable.

**Chrome**: an app bar whose title *is* the input — a borderless text field,
**autofocused**, with the placeholder **`Search courses`** and a "search" keyboard action.
The back arrow is the platform default. Pull-to-refresh **re-runs the current query
rather than clearing it**, so results can be refreshed without retyping.

**Behaviour**

* On open, `loadInitial(query, categoryId)` stores the category filter, seeds the query
  with the trimmed argument (or `''`), emits `loading`, and immediately issues the
  request — **so the screen opens with content (the whole catalogue) instead of an empty
  prompt.**
* Every keystroke: cancel the pending timer, emit `loading` at once (the spinner replaces
  the results on each keystroke), then fire the search after a **400 ms** debounce.
* **Minimum query length: none.** An empty (or whitespace-only) query is not an error —
  it means "browse everything", and `search` is simply omitted from the request.
* The request is always `GET /courses?[search=…&][categoryId=…&]page=1&limit=50`. The
  category filter is **sticky** across keystrokes for the life of the screen.
* **Stale-response guard**: when a response arrives, if the current trimmed query no
  longer equals the query that request was issued for, the response is **dropped** rather
  than allowed to clobber a newer, still-loading search.
* `retry()` re-runs the current trimmed query and returns its future so the refresh
  indicator can hold its spinner until results land.
* The debounce timer is cancelled when the screen closes.

**States**

| State | Rendering |
|---|---|
| `idle` | the centred line `Search for courses by title or topic.` — **effectively unreachable**, because the screen always kicks off `loadInitial` on creation. Keep the string; expect never to see it. |
| `loading` | a centred circular spinner, replacing any previous results |
| `failure` | the full-screen error view for the failure (icon + title + message + `Try again` → `retry()`) |
| `success`, results empty, query blank | the centred line **`No courses available yet.`** |
| `success`, results empty, query non-blank | the centred line **`No courses found for "{query}".`** (the untrimmed-then-trimmed query, in straight double quotes) |
| `success`, results present | a vertical list of `CourseListTile` rows separated by 1 px dividers, each tapping through to `/courses/{id}` |

Every message state is centred inside an always-scrollable viewport with 24 px padding,
in `bodyMedium` grey, so pull-to-refresh keeps working in exactly the states where a user
reaches for it.

**No pagination.** `page` is always 1, `limit` is 50, and `hasMore` is discarded — the
51st match is unreachable. There is no sort control, no level/type/price/rating filter UI,
and no result count. All of those filters exist server-side (§2) and are unused.

**Failure field caveat**: the state's `copyWith` never clears a stored failure, so a
failure object lingers after a later success. It is harmless (only the `failure` status
renders it) but a web port should clear it on success.

---

### 14. Instructor profile

Route `/instructors/:id`, reached from "View profile" in a course-detail page's
Instructors section. An empty/missing path id renders the router's generic
`Not found` page (app bar `Not found`, body `Page not found`).

#### 14.1 The seed-plus-merge pattern — the important part

`GET /instructors/:id` returns `{ headline, bio, rating, reviewsCount, studentsCount,
coursesCount, courses[] }` and **no `id`, `name` or `image` at all** (verified live). The
photo and the name exist only on the *course* payload
(`course.instructors[].image` / `course.teacher.image`).

So the course page passes the partial instructor object it already has as a **seed**, and
the response is **merged onto the seed** rather than replacing it. Replacing the model
wholesale blanked the instructor's photo and name the instant the fetch landed — on a
screen reached from a card that had both.

The merge (`InstructorModel.mergedWith`) is deliberately **asymmetric**:

| Field group | Winner | Rule |
|---|---|---|
| identity — `id`, `name` | **the seed** | keep the seed's value when it is non-blank; take the response's only when the seed has nothing |
| identity — `avatarUrl` | **the seed** | same rule |
| `headline`, `bio` | **the response** | take the response's value when it says anything non-blank, else keep the seed's |
| `rating`, `reviewsCount`, `studentsCount`, `coursesCount` | **the response** | response wins whenever it is non-null |
| `courses` | **the response** | response wins when its list is non-empty |

#### 14.2 Load state machine

```
load(id, seed):
  base = seed ?? previously-remembered seed ?? whatever is already on screen
  remember base as the seed (so a later retry merges onto the same base)
  if base != null → emit success(base)        # paint immediately; this is a refresh
  else            → emit loading              # cold load, show the spinner
  if id is empty  → if base == null emit failure(no Failure object); stop
  fetch GET /instructors/:id
    success → emit success(base == null ? response : base.mergedWith(response))
    failure → base != null ? emit success(base)   # keep the partial profile, no error
                           : emit failure(failure)
```

Consequences to reproduce:

* **With a seed** the page paints instantly and fills in; a failed fetch is *silent* —
  the user keeps the partial profile and never sees an error for a request they did not
  ask for.
* **Without a seed** (a deep link, a fresh browser tab) the page shows a spinner, and
  identity falls back to `courses[0].teacher` from the response — which gives a **name
  but still no photo**, so the avatar is the initials block.
* `retry()` (also the pull-to-refresh handler) reloads the same id and merges onto the
  same remembered base.
* The `failure` state with **no** failure object renders the line
  **`Instructor not found.`**; with one, it renders the full-screen error view + `Try
  again`.

*Web note*: `extra`-style in-memory seeds do not survive a hard navigation. Pass the seed
through client-side routing state where possible, and always render correctly without
one.

#### 14.3 Layout and copy

App bar: title **`Instructor`**, centred, with a share icon whose only action today is
the snackbar **`Sharing coming soon`**. Body is a vertical list with 24 px vertical
padding and a 24 px trailing spacer.

```
[avatar 72]  16  name (serif displaySmall, w700)
                 4   headline (bodyMedium, grey)          ← hidden when blank
24
stats: wrapping row, 32 px between items, 16 px between rows
24   About me            (titleLarge w800, letter-spacing −0.4)
8    bio, clamped to 5 lines  + "Show more" / "Show less"
24   My courses (N)
8    CourseListTile per course
24
```

* **Avatar**: 72 × 72 circle. `avatarUrl` when non-empty, else the initials in
  `titleLarge` w800 white on a near-black `#1C1D1F` circle.
* **Name**: the serif display face (Lora) at `displaySmall`, weight 700.
* **Stats**, each rendered as a small grey label above a big bold value
  (`bodySmall` grey label, 2 px, `titleLarge` w800 value), in this order and only when
  the number exists:
  * **`Reviews`** — `reviewsCount`, compacted
  * **`Rating`** — `rating` to one decimal
  * **`Courses`** — `coursesCount`, as-is
  The stats row is omitted entirely when none of the three exists.
  **`Total students` is deliberately withheld.** The model still parses `studentsCount`;
  the row is commented out because early on the real figure is single digits and a stat
  that reads "4" sells the instructor worse than no stat at all. Restore it when the
  numbers are worth showing.
  Compaction: `≥ 1 000 000` → `1.2M` (no decimal when whole), `≥ 1000` → `77.2k` (no
  decimal when whole), else the raw integer.
* **About me**: shown only when `bio` is non-blank. Clamped to 5 lines with an ellipsis;
  a **`Show more`** / **`Show less`** toggle in pink `labelLarge` w700 appears only when
  the bio is **longer than 220 characters**; expanding animates the height over 200 ms.
  Body text is `bodyMedium` at line-height 1.5.
* **My courses (N)**: shown only when the course list is non-empty. `N` is
  `coursesCount` when the endpoint sent it, otherwise the list length. Each row is a
  `CourseListTile` (§8.5) linking to `/courses/{id}`. No hearts, no rail — a plain
  vertical list.

Nothing on this screen is session-gated.

---

### 15. Permissions, gating and guest behaviour

The catalog is **entirely public**. Guests browse Home, Explore, Search, course detail
and instructor profiles with no gate and no login wall. The app's route guard sends a
guest away only from the unauthenticated entry points (splash, onboarding) and otherwise
lets them go anywhere.

| Action / element | Needs a session? | What a guest sees / gets |
|---|---|---|
| Home dashboard, all five sections | No | everything, with `recommended` falling back to the server's newest/featured set |
| Explore, Search, category filters | No | everything |
| Course card tap → course detail | No | the detail page (enrolment/purchase gating is specified in the course-detail doc) |
| Instructor profile | No | everything |
| Welcome-header greeting | — | `Welcome back` + `What do you want to learn today?` + person glyph |
| Notification bell | Yes | **not rendered at all** |
| `Edit occupation and interests` | Yes (destination) | the route guard redirects a signed-out non-guest to `/login`; a guest is left on the preferences route — treat this as a gap and gate the link on the web |
| Wishlist heart on a card | Yes | the heart still renders; tapping shows the snackbar **`Log in to save courses`** and then routes to the login screen. Nothing is saved locally. |
| Any login-only *screen* (My Learning, Wishlist, Profile) | Yes | a full-screen gate: lock glyph, title **`Sign in to continue`**, a per-screen message, and a **`Log in`** button. Not part of this document. |

Auth-flow note for the web: the app enters login by **replacing** the stack rather than
pushing, because a pushed login page is stranded on top after the redirect moves the user
into the app. The web equivalent is a redirect with a `returnTo`, not a modal over the
catalog.

---

### 16. Design tokens used by this surface

Never hardcode these per component; they are a single source of truth in the app and
should be CSS custom properties on the web.

**Spacing scale** (px): `xs 4`, `sm 8`, `md 16`, `lg 24`, `xl 32`. Screen horizontal
padding is `16`, applied once by the page shell.

**Radii** — only two knobs in the whole app: `radius = 4` for interactive surfaces
(buttons, chips, cards, fields, badges) and `radiusImage = 0` for media (thumbnails,
banners) — square corners, Udemy-style. A few elements derive from them: the level badge
uses `radius + 2 = 6`; pills that should read as capsules use `100`.

**Colour** (light theme; the app forces light mode, so a web dark theme is new work):

| Token | Value | Used for |
|---|---|---|
| primary | `#E91E64` | brand pink: `See all`, selected chip, schedule pill tint, active dot, saved heart, links |
| onPrimary | `#FFFFFF` | text on pink |
| primaryContainer | `#FFD9E2` | banner fallback gradient end |
| surface / background | `#FFFFFF` | page and card surfaces |
| onSurface | `#1C1D1F` | primary text, avatar circles |
| onSurfaceVariant | `#6A6F73` | all secondary / meta text |
| outlineVariant | `#D1D7DC` | hairlines, chip borders, inactive dots |
| courseBorder | `#D1D7DC` | the search-entry border (1.4 px) |
| surfaceContainerLow | `#F5F5F5` | section-error card fill |
| surfaceContainerHigh | `#E9E9E9` | image placeholders, shimmer base |
| error | `#B3261E` | error icons |
| success | `#006C45` | the word `Free` |
| ratingStar | `#E59819` | star glyphs |
| ratingText | `#B4690E` | the bold numeric rating |
| bestsellerBackground / bestsellerText | `#ECEB98` / `#3D3C0A` | the Bestseller pill |

Udemy's purple links and selected states map to this pink throughout — **do not
reintroduce purple.**

**Type** — two families, applied globally: **Inter** for all UI and body text, **Lora**
(serif) *only* on the `display*` styles, i.e. the Home hero headline and the instructor
name. Sizes are in px at a 375 px reference width:

| Role | Family | Size | Weight | Extras |
|---|---|---|---|---|
| displaySmall (hero, instructor name) | Lora | 26 | 600 | ls −0.3, lh 1.15 |
| titleLarge (section headers, stat values) | Inter | 18 | 700 (headers override to 800, ls −0.4) | ls −0.3 |
| titleMedium (featured card title, banner title) | Inter | 15 | 700 | ls −0.2 |
| titleSmall (card title, price) | Inter | 14 | 600 (cards override to 700) | |
| bodyLarge (hero subtitle) | Inter | 15 | 400 | lh 1.4 |
| bodyMedium (messages, headline, placeholders) | Inter | 14 | 400 | lh 1.4 |
| bodySmall (byline, duration, struck price) | Inter | 13 | 400 | lh 1.35 |
| labelLarge (`See all`, chips, links) | Inter | 14 | 700 | |
| labelMedium (numeric rating) | Inter | 12 | 600 | |
| labelSmall (level badge, schedule pill, Bestseller) | Inter | 11 | 600 (overridden to 700) | ls 0.2 |

**Motion**: entrance reveals are a 400 ms fade + 12 px upward slide on ease-out-cubic,
staggered 0 / 70 / 140 ms down a cluster; state swaps are a 350 ms cross-fade + 3.5%
upward slide; chips animate 220 ms ease-in-out; shimmer sweeps every 1200 ms; carousels
advance every 4 s over 400 ms. **Every one of these honours the OS reduce-motion
setting** — when animations are disabled the child renders instantly. On the web that
means `@media (prefers-reduced-motion: reduce)` must disable all of it.

Entrance reveals are used only on content that mounts once (header, hero, search entry,
section blocks on Explore). **Do not** apply them to recycling list/rail items — they
would re-animate every time the item scrolls back into view.

---

### 17. Traps checklist — do not "fix" these

1. **Featured has no server-side filter.** `GET /courses?limit=20` then keep
   `isFeatured == true` client-side. Converting it to `?isFeatured=true` is unverified
   against this backend (§3.3).
2. **`hasDiscount` compares price strings.** `"999.00" != "999.0"` invents a discount.
   Compare numerically or send identical strings.
3. **Prices are decimal strings, counts are numbers, booleans are booleans.** The parser
   hard-casts; a type swap on one row fails the whole section with
   `Something went wrong. Please try again.` (§5, "type strictness").
4. **`startTime` / `endTime` are read twice** — as the daily class hour *and* as the
   cohort date span. Both readings convert to local time so the two rows cannot disagree
   about which day they mean.
5. **An unknown duration unit falls back to the date span**, it does not print. `"8
   sessions"` renders as a date-derived length, or nothing.
6. **A rail is as tall as its tallest card; never a fixed height.** 108 px of dead space
   is the measured cost of getting this wrong (§10).
7. **A collapsible section owns its own leading gap.** A sibling spacer outlives the
   section it was meant to separate; `/banners` and the ad inventory are both empty in
   practice, so this is the normal case, not the edge case (§10).
8. **A section with nothing in it hides its header too** — except Popular, which keeps
   its header because the category chips filter it.
9. **The category chips filter Popular only, client-side, with no refetch.** They do not
   touch Recommended or Featured, and a course with no `category` can never match.
10. **Ads never show a skeleton, a spinner or an error.** A missing course rail is the
    user's problem; a missing ad is only the advertiser's.
11. **Paid placement is always labelled** (`Sponsored`), and the ad page names the
    destination host before the outbound tap. See the advertisements doc.
12. **The instructor endpoint returns no identity.** Merge onto the seed; never replace
    the model (§14.1).
13. **`ensureLoaded()` never refetches after the first settle**, even when every section
    failed. Recovery is per-section retry or pull-to-refresh.
14. **Pagination metadata is discarded everywhere.** Search tops out at 50 results,
    Popular at 10, Featured at 20-then-filtered.
15. **Link URLs are repaired, not just validated**: a bare hostname is promoted to
    `https://`. Anything else without an `http`/`https` scheme should be dropped (that
    rule is enforced in the advertisement model; the banner path only normalises).
16. **A 200 with an unreadable body becomes an empty list, not an error** — so "empty
    section" and "malformed payload" look identical. Log the difference server-side.

---

### 18. Backend gaps

Fields and endpoints the backend does not currently provide, and exactly what each one
hides. Everything here is verified against the client code; where the live payload was
the evidence, that is stated.

#### 18.1 Missing on the list endpoints

| Missing | Effect | Ask |
|---|---|---|
| `startHour` / `endHour` (and their aliases) are **not in the documented list shape** for `/courses`, `/courses/recommended`, `/wishlist`, `/enrollments` | the schedule pill — shown on **every** card in the app — silently disappears on any surface fed by a list endpoint | send the pair on the list endpoints, not just detail. The same pair already drives `class_reminder` notifications |
| `durationValue` / `durationUnit` are **null on every live course** | the course-length meta text falls back to the `startTime`/`endTime` span, which is what actually renders today; a course with neither shows nothing | populate the explicit pair — it is what the instructor advertised, and it takes precedence |
| `avgRating` is **null across the live catalogue** (no course has ratings yet) | the entire rating row is absent from every card, which is why the live rails measure 208 / 290 instead of 252 / 334 | nothing to fix; just do not size layouts for the rating row |
| `createdAt` is sent but **never parsed or displayed** by the client | no "new" badge, no date sort | — |
| Pagination metadata (`page`, `limit`, `hasMore`) is sent and **discarded** | no pagination anywhere | the web build should use it (§19) |

#### 18.2 Missing endpoints

| Missing | Effect |
|---|---|
| **No trending/top-searches endpoint** | Explore's 12 "Top searches" keywords are hardcoded in the client (§12) |
| **No instructor list endpoint** (`GET /instructors` does not exist) | there is no instructor directory; instructors are reachable only from a course |
| **No `myReview` on the course preview, and no `GET /courses/:id/reviews/mine`** | out of scope here, but it is the reason the review flow has to scan the review list; see the reviews/course-detail doc |
| `GET /categories/:id` and `GET /banners/:id` exist but have **no caller** | no category landing page and no banner detail page exist in the app |

#### 18.3 `GET /instructors/:id` is identity-blind

Verified live: the response carries `headline`, `bio`, `rating`, `reviewsCount`,
`studentsCount`, `coursesCount`, `courses[]` and **no `id`, `name` or `image`**. This
forces the seed-plus-merge design in §14 and leaves a deep link with no photo at all
(identity then comes from `courses[0].teacher`, which has a name but no image on this
endpoint).

**Ask the backend to send `id`, `name` and `image` on `GET /instructors/:id`.** That
turns the seed back into a pure speed optimisation.

#### 18.4 Detail fields the browse surface also accepts but never receives

Every field in §5.5 is nullable and its section hides when absent. The ones the backend
still does not send at all — `subtitle` (under any of its six aliases), `ratingsCount`,
`studentsCount`, `updatedAt`, `language`, `captions`, `discountEndsAt`,
`whatYouWillLearn`, `requirements`, `lecturesCount`, `totalDurationMinutes`,
`articlesCount`, `resourcesCount`, `hasCertificate`, rich `instructors[]`,
`ratingDistribution` — are specified in the course-detail doc, which owns those sections.
They are listed here only so a web implementer reading the field table knows which
columns will be empty in practice.

#### 18.5 Unverified

* Whether `/courses`, `/courses/recommended`, `/categories` and `/banners` **require** a
  bearer token. The app calls all four without a session and would surface a
  `Session expired` section error if the backend enforced auth. The API reference says
  "all endpoints require authentication unless marked *Public*" and marks none of these
  public, while the app's own notes record that it calls them unauthenticated. `UNVERIFIED`
  — confirm before shipping a public web catalog, since a 401 here would break the
  anonymous landing page.
* Whether `?isFeatured=true` filters correctly. `UNVERIFIED`; never sent by the app.
* Whether `sortBy=newest` and `sortBy=trending` work. `UNVERIFIED`; only `popular` is
  ever sent.
* Whether `GET /courses/recommended` 401s for anonymous callers or returns the
  newest/featured fallback. `UNVERIFIED`.
* Whether `GET /banners` supports the documented `search` / `category` params. `UNVERIFIED`;
  never sent, and the inventory is empty anyway.

---

### 19. Notes for the web build

Everything above describes the app. These are the deltas the website needs — flagged as
recommendations, not as existing behaviour.

**The web sells; the iOS app cannot.** Apple's guideline 3.1.1 blocks the app's
QR/manual-payment mechanism, so the catalog on the web is the top of the *only*
functioning purchase funnel. Card and detail CTAs should therefore lead to a real
checkout rather than the app's blocked path. The purchase flow itself is specified in the
enrollment/payments doc; what this document owes it is that **every card is a link to a
buyable course page**, with the price and discount rendered exactly as §8 specifies.

**Make the catalog addressable.** The app keeps search arguments in memory; the web must
put them in the URL so results are shareable and indexable:

```
/courses?q=python&category=mobile-development&sort=popular&page=2
/courses/42/flutter-from-scratch      (id is authoritative; slug is decoration)
/instructors/usr_abc123
/categories/mobile-development        (new — the app has no category page)
```

The app routes courses by **numeric id**, and the `slug` field is parsed but unused;
keep the id in the path so a renamed course never 404s.

**Add real pagination.** The metadata is already there: request `page + 1` while
`hasMore` is true, and raise `limit` (max 100). Search currently stops at 50 results and
Popular at 10 — both are client limits, not server ones.

**Expose the filters that already exist.** `level`, `type`, `minPrice`/`maxPrice`,
`minRating`, `categoryId` and `sortBy` (`newest` | `popular` | `trending`) are all
documented server-side and all unused by the app. A web catalog with a filter sidebar
should send them rather than filtering client-side — and in particular the category
filter belongs in the query, not in the browser, unlike the app's chip behaviour (§9.3).

**Keep content during a refresh.** The app replaces the dashboard with its skeleton on
every reload; on the web, keep the stale sections and show a subtle refresh state. The
per-section `Result` model makes that straightforward.

**Reproduce both space rules literally** (§10) — they are the difference between the
design as measured and 100+ px of dead air per rail.

**Respect reduce-motion** for every animation listed in §16, and give both fonts (Inter,
Lora) real fallback stacks.

**Dark mode is new work.** The app forces light and its Udemy accent tokens (rating
orange, bestseller yellow, hairline grey) are hardcoded for a white surface. Any dark
palette must re-derive those four tokens, not just invert the neutrals.


---

## Part 3 — Course Detail, Curriculum, Reviews, Announcements, Resources

### Scope

This document specifies the **course conversion page** and every course sub-page
of Course Fisher, exactly as the Flutter app implements them, so a web build can
reproduce them 1:1 — and then go further, because the web build is the only
surface allowed to **sell** (Apple guideline 3.1.1 blocks the app's QR/manual
payment mechanism, so `inAppPurchasesAvailable` is hard-`false` on iOS/macOS and
every paid CTA there degrades to a refusal message).

Covered: `GET /courses/:id/preview` (the detail payload), `/related`,
`/modules`, `/modules/bundles`, `/curriculum`, `/sections`, `/sections/:id`,
`/sections/:sectionId/lessons(/:id)`, `/reviews` (+ `POST`/`PATCH`/`DELETE`),
`/announcements`, `/resources`, `/resources/:id`, and
`POST /courses/:c/modules/:m/respond`. Plus: the full top-to-bottom page layout
with each section's visibility condition, the access/CTA state machine, modules
and bundles (including every `ModuleType`), sections and lessons, the review
flow and its known duplicate-POST hole, and the announcements/resources screens.

Not covered here (siblings in `docs/web/`): checkout, eSewa/Khalti/manual-QR
payment and transactions; the course player ("learn") screen and per-module
content; home/search/wishlist; the advertisement inventory itself (only its
three slots on this page are specified below); auth and session handling.

API host: `https://api.coursefisher.com`. Dio `connectTimeout` and
`receiveTimeout` are both **3 minutes** (`lib/config/env/app_config.dart`).

---

### 1. Routes and entry points

App route paths (from `lib/config/router/app_routes.dart`). Reuse these verbatim
on the web so deep links and shared URLs stay compatible.

| Route name | Path | Screen | Reachable from UI today? |
|---|---|---|---|
| `course-detail` | `/courses/:id` | Course detail (conversion page) | Yes — every card on Home, search, wishlist, "Students also bought", instructor profile |
| `learn` | `/courses/:courseId/learn` | Course player. Accepts `?moduleId=` | Yes — the "Go to course" CTA, `extra` = course title |
| `course-reviews` | `/courses/:courseId/reviews` | Reviews list. Accepts `?rating=1..5` | Yes — "See all reviews" and each histogram bar on course detail |
| `course-sections` | `/courses/:courseId/sections` | "Course content" section list | **No live entry point** — deep link only |
| `section-detail` | `/courses/:courseId/sections/:sectionId` | Section + lesson list | Only from the sections screen (itself unreachable) |
| `lesson-detail` | `/sections/:sectionId/lessons/:lessonId` | Lesson detail | Only from the section screen |
| `course-announcements` | `/courses/:courseId/announcements` | Announcements | **No live entry point** — the "Explore" nav-card block on course detail is commented out (`course_detail_screen.dart` lines ~360–400) |
| `course-resources` | `/courses/:courseId/resources` | Resources | **No live entry point** — same commented-out block |
| `instructor` | `/instructors/:id` | Instructor profile, seeded with an `InstructorModel` via route `extra` | Yes — "View profile" on each instructor card |
| `transaction-for-course` | `/transactions/course/:courseId` | The order for this course | Yes — the receipt icon in the course-detail app bar, signed-in only |

Route param parsing: `:id` / `:courseId` / `:sectionId` / `:lessonId` are parsed
with `int.tryParse`; a non-numeric value renders a generic route-error screen
rather than calling the API. `?rating=` is parsed with `int.tryParse` and kept
**only when `1 <= rating <= 5`** — junk is silently ignored, because the filter
is a convenience and not the route.

**Web addition**: the app addresses courses by numeric `id`, and `slug` is
present on every course payload. A web build may serve `/courses/:slug` for SEO,
but must keep `/courses/:id` working (that is what every in-app deep link and
notification payload uses).

---

### 2. Endpoint inventory

Auth column: **optional** = a session personalises the response but is not
required (guests get a valid body); **required** = `401` without a session;
**enrolled** = `403` for a signed-in non-enrolled caller.

| Method | Path | Auth | Query params sent by the app | Feeds |
|---|---|---|---|---|
| `GET` | `/courses/:id/preview` | optional | — | The whole detail page: title, pricing, meta, curriculum, instructors, rating summary, `myEnrollmentStatus` |
| `GET` | `/courses/:id/related` | optional | — | "Students also bought" |
| `GET` | `/courses/:id/modules` | optional | — | Promo slot cards on this page; the day-by-day class feed for the player |
| `GET` | `/courses/:id/modules/bundles` | optional | — | `hasFreeOption` on the CTA; the installment options in the checkout sheet |
| `GET` | `/courses/:courseId/modules/:moduleId` | optional | — | Player only (join/recording links). Not called by course detail |
| `POST` | `/courses/:courseId/modules/:moduleId/respond` | required | — | Answering an `offer` slot card |
| `GET` | `/courses/:id/curriculum` | required | — | The player's "Course Content" tab. **Not** used by course detail |
| `GET` | `/courses/:courseId/sections` | optional | `search`, `page=1`, `limit=10` | Sections screen |
| `GET` | `/courses/:courseId/sections/:id` | optional | — | Section detail header |
| `GET` | `/sections/:sectionId/lessons` | required | `search`, `page=1`, `limit=10` | Section detail lesson list |
| `GET` | `/sections/:sectionId/lessons/:id` | required | — | Lesson detail |
| `GET` | `/courses/:courseId/reviews` | optional | `rating`, `page=1`, `limit=10` (`limit=100` for the "is this mine?" scan) | Reviews screen; the write-sheet lookup |
| `POST` | `/courses/:courseId/reviews` | enrolled | — | Create a review |
| `PATCH` | `/courses/:courseId/reviews/:id` | enrolled, own review | — | Edit a review |
| `DELETE` | `/courses/:courseId/reviews/:id` | enrolled, own review | — | Delete a review |
| `GET` | `/courses/:courseId/reviews/:id` | optional | — | **Documented, never called by the app** |
| `GET` | `/courses/:courseId/announcements` | UNVERIFIED (likely required) | — | Announcements screen |
| `GET` | `/courses/:courseId/resources` | enrolled | — | Resources screen |
| `GET` | `/resources/:id` | enrolled | — | **Documented (`ApiEndpoints.resource`), never called** |
| `GET` | `/courses/:id` | optional | — | **Declared (`ApiEndpoints.course`), never called.** `docs/payment_api_2.md` describes this as the full preview; the app uses `/courses/:id/preview` instead. Treat `/preview` as canonical — it is the path that has been exercised live |

#### Two envelope shapes, always tolerate both

Every list response is parsed through `parseJsonList`
(`lib/core/network/json_list_parser.dart`), which accepts **either**:

```json
[ { "id": 1 }, { "id": 2 } ]
```

**or** the paginated wrapper:

```json
{ "data": [ { "id": 1 } ], "page": 1, "limit": 10, "hasMore": true }
```

Anything else (including `{ "items": [...] }`) parses as an **empty list, not an
error**. Review writes are unwrapped separately and accept `{ "data": … }`,
`{ "review": … }`, or a bare object. `POST …/respond` accepts a bare row or
`{ "data": … }`.

#### Pagination conventions

`page` defaults to `1` (min `1`); `limit` defaults to `10`, max `100`
(`docs/student_api.md` §2). `hasMore` is `true` when another page exists.
**No screen in this document implements pagination UI** — see
[§16](#16-edge-cases-and-traps-the-web-build-must-obey).

#### Error bodies

```json
{ "statusCode": 404, "message": "Course not found", "error": "Not Found" }
```

| Status | Meaning | Mapped `Failure` | Title / message shown |
|---|---|---|---|
| `400` | Validation / bad input | `ServerFailure` | "Server error" / the body's `message` |
| `401` | Missing or invalid session | `UnauthorizedFailure` | "Session expired" / "Your session has expired. Please sign in again." |
| `403` | Authenticated but not allowed (not enrolled) | `UnauthorizedFailure` | same as above |
| `404` | Not found / unpublished | `NotFoundFailure` | "Not found" / "We couldn't find what you were looking for." |
| `409` | Conflict (duplicate review) | `ServerFailure` | "Server error" / the body's `message` |
| `429` | Rate limited | `ServerFailure` | as above |
| — | No connectivity | `NetworkFailure` | "No connection" / "No internet connection. Please check your network." |
| — | Timeout (>3 min) | `TimeoutFailure` | "Timed out" / "The request timed out. Please try again." |
| — | Parse/unknown | `UnknownFailure` | "Something went wrong" / "Something went wrong. Please try again." |

Retry button ("Try again") is shown whenever a retry callback is supplied, which
every screen in this document does. `Failure.isRetryable` is `true` for network,
timeout, unknown and `5xx`.

---

### 3. How the page loads (CourseDetailCubit)

`lib/feature/home/cubit/course_detail_cubit.dart`. One cubit, created fresh per
page (`registerFactory`), `load(courseId)` called on mount.

```
load(courseId):
  emit(status: loading)                       // full-page skeleton
  loggedIn := AuthCubit.state.isAuthenticated // captured once, at load time
  start 4 requests concurrently:
    A  GET /courses/:id/preview
    B  GET /courses/:id/related
    C  GET /courses/:id/modules
    D  GET /courses/:id/modules/bundles
  await A, B, C, D
  if A failed  -> emit(status: failure, failure: A.failure)   // whole page errors
  else         -> emit(status: success,
                       course: A.data,
                       isLoggedIn: loggedIn,
                       relatedCourses: B.data ?? [],
                       modules:        C.data ?? [],
                       bundles:        D.data ?? [])
```

Rules the web build must copy:

- **Only the preview call can fail the page.** B, C and D are folded in with
  `?? const []` — a failure there silently empties that section. No error card,
  no retry, no skeleton for those three.
- The four requests are **issued together** and awaited afterwards, so the page
  waits for the slowest, not the sum.
- `isLoggedIn` is a **snapshot** taken at load time. Signing in elsewhere while
  this page is open does not change it until the page reloads — and the CTA's
  guest branch reads it, so a reload is the only way to refresh it.
- **There is no separate enrolment lookup.** Purchase state comes entirely from
  the preview payload's `myEnrollmentStatus`, which works for guests too (they
  get `null` → `none`).

`retry()` re-runs `load()` with the stored `courseId`. It is wired to: the error
state's "Try again" button, the error state's pull-to-refresh, the page's
pull-to-refresh, every checkout transition that changes access, and the
write-review sheet's `onChanged`.

Pull-to-refresh on the success layout runs **two things in parallel**:
`CourseDetailCubit.retry()` **and**
`AdvertisementCubit.loadForScreen(AdScreen.courseDetail)` — a forced ad
re-check, because the ad cubit is otherwise throttled to a 10-minute freshness
window and a pull is the only way to beat it.

`respondToOffer(moduleId, {choiceId})`:

```
POST /courses/:courseId/modules/:moduleId/respond
  body: null            when choiceId == null
        {"choiceId": "<id>"}  otherwise
on success -> rewrite state.modules, setting hasResponded: true on that module
              (no refetch), return null
on failure -> return the Failure (state untouched)
```

This is **not** optimistic: the request completes first, then the local flip
happens. The card shows a spinner in the meantime.

---

### 4. Endpoint reference with examples

#### 4.1 `GET /courses/:id/preview`

The one call that decides whether the page renders at all. Optional auth.
`404` when the course does not exist or is not published.

Example response (every field the parser reads, with aliases noted in
[§5.1](#51-coursemodel)):

```jsonc
{
  "id": 42,
  "slug": "flutter-from-scratch",
  "title": "Flutter From Scratch",
  "subtitle": "Hands-on guide to shipping your first app",
  "description": "<p>Build cross-platform apps with <b>Flutter</b> and Dart.</p>",
  "isFree": false,
  "level": "beginner",                     // beginner | intermediate | advanced
  "type": "online",                        // online | offline | private
  "isFeatured": true,
  "price": "1500.00",                      // decimal STRING, or null
  "discountedPrice": "999.00",             // decimal STRING, or null
  "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
  "promotionalVideo": "https://res.cloudinary.com/.../promo.mp4",
  "createdAt": "2026-05-12T09:30:00.000Z",
  "updatedAt": "2026-08-02T11:00:00.000Z",
  "category": {
    "id": 4, "slug": "mobile-development",
    "title": "Mobile Development", "description": "iOS, Android and cross-platform courses."
  },
  "teacher": {
    "id": "usr_abc123", "name": "Ram Karki",
    "image": "https://res.cloudinary.com/.../ram.jpg",
    "bio": "Ships apps for a living.",
    "stats": { "coursesCount": 6, "studentsCount": 4200, "avgRating": 4.7 }
  },
  "instructors": [
    {
      "id": "usr_abc123", "name": "Ram Karki",
      "headline": "I build devs, not just apps.",
      "image": "https://res.cloudinary.com/.../ram.jpg",
      "bio": "12 years of mobile work…",
      "rating": 4.7, "reviewsCount": 1830, "studentsCount": 42000, "coursesCount": 6
    }
  ],
  "sectionsCount": 2,
  "lecturesCount": 24,
  "totalDurationMinutes": 1954,
  "articlesCount": 3,
  "resourcesCount": 11,
  "hasCertificate": true,
  "language": "English",
  "captions": ["English", "Nepali"],
  "avgRating": 4.6,
  "ratingsCount": 128,
  "reviewsCount": 128,
  "studentsCount": 5400,
  "enrolledCount": 5400,
  "ratingDistribution": { "5": 57, "4": 33, "3": 7, "2": 1, "1": 2 },
  "whatYouWillLearn": "<ul><li>Build a Flutter app end to end</li><li>Ship to both stores</li></ul>",
  "requirements": ["A computer", "No prior Dart needed"],
  "discountEndsAt": "2026-09-30T18:00:00.000Z",
  "startHour": "06:00",
  "endHour": "08:00",
  "startTime": "2026-10-01T00:15:00.000Z",
  "endTime":   "2026-11-26T00:15:00.000Z",
  "durationValue": 8,
  "durationUnit": "weeks",
  "myEnrollmentStatus": "active",          // active | payment_pending | pending_verification | (absent)
  "sections": [
    {
      "id": 3, "slug": "getting-started", "title": "Getting Started",
      "description": "Setup and first build", "order": 1, "isFree": true,
      "lessons": [
        { "id": 10, "title": "Welcome", "description": "…", "order": 1,
          "type": "video", "isFreePreview": true,
          "videoUrl": "https://youtu.be/xyz", "videoDuration": 725 }
      ]
    },
    {
      "id": 4, "slug": "advanced-widgets", "title": "Advanced Widgets",
      "order": 2, "isFree": false,
      "lessons": [
        { "id": 20, "title": "Custom Painters", "order": 1,
          "type": "video", "isFreePreview": false, "videoUrl": null, "videoDuration": 1080 }
      ]
    }
  ]
}
```

Everything except `id`, `slug`, `title`, `description`, `isFree`, `level`,
`type` and `isFeatured` is optional, and **every optional field's UI block hides
itself when the field is absent** — enumerated in
[§7](#7-the-course-detail-page-top-to-bottom).

Missing-field defaults applied by the parser (never an error):
`id → 0`, `slug → ""`, `title → ""`, `description → ""`, `isFree → false`,
`isFeatured → false`, `level → unknown`, `type → unknown`,
`myEnrollmentStatus → none`.

#### 4.2 `GET /courses/:id/related`

"Students also bought". Optional auth. Returns course objects in the same shape
as a `/courses` list item (bare array or `{data:[…]}`).

```json
[
  {
    "id": 51, "slug": "advanced-dart", "title": "Advanced Dart",
    "description": "Isolates, generics, and metaprogramming in Dart.",
    "isFree": true, "level": "advanced", "type": "online",
    "price": null, "discountedPrice": null, "isFeatured": false,
    "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
    "category": { "id": 4, "slug": "mobile-development", "title": "Mobile Development" },
    "teacher": { "id": "usr_abc123", "name": "Ram Karki" },
    "avgRating": null, "sectionsCount": 5,
    "startHour": "06:00", "endHour": "08:00",
    "startTime": "2026-10-01T00:15:00.000Z", "endTime": "2026-11-26T00:15:00.000Z"
  }
]
```

On failure or empty → the "Students also bought" section is **not rendered**.
Only the **first 4** items are drawn (`courses.take(4)`); the rest are fetched
and discarded.

#### 4.3 `GET /courses/:id/modules`

The flat, already-ordered curriculum feed: cohort classes (`type` absent or
`"regular"`) interleaved with admin-authored slot cards. Optional auth.

```jsonc
[
  {
    "id": 88, "courseId": 42, "bundleId": 7,
    "title": "Day 1 — Setup & first build",
    "description": "<p>Install the SDK, run the counter app.</p>",
    "order": 1,
    "type": "regular",
    "startTime": "2026-10-01T00:15:00.000Z",
    "endTime":   "2026-10-01T02:15:00.000Z",
    "liveStartedAt": null,
    "liveEndedAt": null,
    "joinClassUrl": "https://meet.google.com/abc-defg-hij",
    "recordedClassUrl": "",
    "isPublished": true,
    "status": "scheduled",                 // scheduled | live | completed
    "isAdminCreated": true,
    "isUnlocked": true,
    "hasResponded": null,
    "offerData": null
  },
  {
    "id": 91, "courseId": 42,
    "title": "Refer a friend, get 20% off",
    "description": "Tell us which plan suits you.",
    "order": 4,
    "type": "offer",                       // offer | payment | notification | ad
    "isPublished": true,
    "status": "completed",
    "isUnlocked": true,
    "hasResponded": false,
    "offerData": {
      "image": "https://res.cloudinary.com/.../promo.jpg",
      "videoUrl": "https://youtu.be/promo123",
      "layout": "choices",                 // cta | choices | info
      "ctaUrl": "",
      "choices": [
        { "id": "8f2c-1", "label": "Monthly", "description": "Rs. 500/mo", "couponId": 3 },
        { "id": "8f2c-2", "label": "One-off", "description": "Rs. 4,000 once", "couponId": null }
      ]
    }
  }
]
```

A **locked** slot module arrives with `offerData: null` — the server blanks the
card content rather than sending something the student has not earned. `title`
and `description` stay readable.

#### 4.4 `GET /courses/:id/modules/bundles`

Installment bundles, **caller-scoped**: each states both the catalogue facts and
what *this* student already owns.

```json
[
  {
    "id": 7, "courseId": 42, "title": "Weeks 1–4", "price": "600.00", "order": 0,
    "moduleIds": [88, 89, 90, 92],
    "access": "bundle",
    "isUnlocked": true,
    "ownedModuleIds": [88, 89, 90, 92],
    "pricePaid": "540.00",
    "purchasedAt": "2026-09-14T06:00:00.000Z",
    "createdAt": "2026-08-01T05:00:00.000Z",
    "updatedAt": "2026-08-01T05:00:00.000Z"
  },
  {
    "id": 8, "courseId": 42, "title": null, "price": "0", "order": 1,
    "moduleIds": [93, 94],
    "access": null, "isUnlocked": false, "ownedModuleIds": [],
    "pricePaid": null, "purchasedAt": null
  }
]
```

`access` is `"bundle"` when the student bought this installment itself, `"full"`
when a whole-course purchase covers it, `null` when they do not own it.
A missing `isUnlocked` means **not owned** — the safe default, because wrongly
marking a bundle owned strands the student with no way to buy it.

> **Path-ordering trap for the backend**: `/courses/:id/modules/bundles` sits
> under the same prefix as `/courses/:id/modules/:moduleId`. `bundles` must be
> matched as a literal segment *before* the `:moduleId` wildcard, or the bundles
> call resolves as "module with id `bundles`".

#### 4.5 `GET /courses/:courseId/modules/:moduleId`

Single module detail — the only place `joinClassUrl` / `recordedClassUrl` and the
schedule reliably arrive (the list payload is trimmed). Used by the player, not
by course detail, but the merge rule matters if the web build reuses the model:

- The detail response **does not send `isUnlocked`**, and the parser defaults a
  missing one to `true`. So when folding detail onto a list row, **keep the list
  row's `isUnlocked`** — taking the detail value silently unlocks every locked
  class the student opened.
- A detail payload that omits `type` parses as `regular`. Only a **slot** type
  from the detail response may override the list row's type; otherwise a slot
  card becomes a phantom class.
- Anything else the detail omits (`courseId`, `order`) falls back to the list row.
- `status: unknown` from detail does not override the list row's status.

#### 4.6 `POST /courses/:courseId/modules/:moduleId/respond`

Requires a session. Body is **omitted entirely** for a plain acknowledgement, or
`{"choiceId": "<the choice's own id>"}` for a `layout: "choices"` card. The
choice id is the client-generated uuid from `offerData.choices[].id` — **never
the array index**.

```json
{ "id": 1204, "moduleId": 91, "courseId": 42,
  "studentId": "usr_xyz789", "choiceId": "8f2c-2",
  "createdAt": "2026-09-28T04:02:11.000Z" }
```

One response per student per module; re-answering fails, which is why the card
freezes its options after the first answer.

#### 4.7 `GET /courses/:id/curriculum`

Sections → lessons for the **player's** "Course Content" tab. Same
`CourseSectionSummary` shape as the preview's `sections[]`, plus `isUnlocked` per
section (the preview omits it, which defaults it to `false`). Requires a session.
Course detail does **not** call this.

#### 4.8 `GET /courses/:courseId/sections`

```
GET /courses/42/sections?search=widgets&page=1&limit=10
```

`search` is omitted from the query string entirely when blank (not sent as an
empty value).

```json
{ "data": [
    { "id": 3, "slug": "getting-started", "title": "Getting Started",
      "description": "Setup and first build", "lessonsCount": 6 }
  ], "page": 1, "limit": 10, "hasMore": false }
```

`lessonsCount` is nullable → the subtitle line disappears.

#### 4.9 `GET /courses/:courseId/sections/:id`

Same object plus a nested `lessons` array of lesson **summaries**:

```json
{ "id": 3, "slug": "getting-started", "title": "Getting Started",
  "description": "Setup and first build", "lessonsCount": 6,
  "lessons": [
    { "id": 10, "slug": "welcome", "title": "Welcome", "isFreePreview": true },
    { "id": 11, "slug": "install", "title": "Installing the SDK", "isFreePreview": false }
  ] }
```

> Note this is a **different, thinner** lesson shape than the one nested in
> `/courses/:id/preview` — `{id, slug, title, isFreePreview}` only, with no
> `type`, `videoUrl` or `videoDuration`. Two lesson models exist in the app for
> exactly this reason (`LessonSummary` vs `CourseLessonSummary`).

#### 4.10 `GET /sections/:sectionId/lessons`

```
GET /sections/3/lessons?search=&page=1&limit=10     // `search` omitted when blank
```

Returns `LessonSummary` objects (as above). Requires a session; a non-enrolled
caller gets `403` (`docs/payment_api_2.md` §4).

#### 4.11 `GET /sections/:sectionId/lessons/:id`

Access-gated. `videoUrl` and `content` are populated **only** for a caller who
may access the lesson; `null` there means **locked, not missing**.

```json
{ "id": 10, "slug": "welcome", "title": "Welcome",
  "isFreePreview": true,
  "videoUrl": "https://youtu.be/xyz",
  "content": "<p>Read this first…</p>" }
```

A lesson is unlocked when its section is `isFree`, the lesson is
`isFreePreview`, the caller has full-course access, or they bought that section.

#### 4.12 `GET /courses/:courseId/reviews`

```
GET /courses/42/reviews?rating=4&page=1&limit=10
```

`rating` is omitted entirely when no star filter is active. The list is the
**published** reviews, newest first.

```json
{ "data": [
    { "id": 501, "rating": 5, "comment": "Excellent course!",
      "createdAt": "2026-06-20T10:00:00.000Z",
      "updatedAt": "2026-06-20T10:00:00.000Z",
      "student": { "id": "usr_xyz789", "name": "Asha Sharma" } }
  ], "page": 1, "limit": 10, "hasMore": true }
```

`student.id` may arrive as an **int or a string**; the parser stringifies it,
because the signed-in `AuthUser.id` is a string and the two get compared.
Accepted aliases: `student` or `user` for the nested object; `studentId` or
`userId` for a flat id; `studentName` for a flat name.

#### 4.13 `POST /courses/:courseId/reviews`

Enrolled students only (`403` otherwise). One review per course.

```json
{ "rating": 5, "comment": "Excellent course!" }
```

- `rating` required, integer 1–5.
- `comment` optional. **The app omits the key entirely when the box is empty**
  rather than sending `""`.
- Duplicate: `docs/student_api.md` says `409`, `docs/payment_api_2.md` says
  `400`. The client treats either as a plain server error and prints the body's
  `message` inline. **UNVERIFIED which the server actually returns** — handle both.

Response: the created review, bare or wrapped in `{data:…}` / `{review:…}`.

#### 4.14 `PATCH /courses/:courseId/reviews/:id`

```json
{ "rating": 2, "comment": "" }
```

- `comment` is **always sent** here, even when empty — on a PATCH an emptied box
  means "remove my comment", and omitting the key would leave the old text in
  place.

#### 4.15 `DELETE /courses/:courseId/reviews/:id`

No body, no response body read (`204` or `200` both fine).

#### 4.16 `GET /courses/:courseId/announcements`

No query parameters are sent — the app takes whatever the server returns as the
whole list.

```json
{ "data": [
    { "id": 12, "title": "Class shifted to 7 AM tomorrow",
      "body": "We'll start an hour later because of the holiday.",
      "createdAt": "2026-09-26T03:00:00.000Z" }
  ], "page": 1, "limit": 10, "hasMore": false }
```

`createdAt` is parsed but **never displayed**.

#### 4.17 `GET /courses/:courseId/resources`

Enrolled students only. No query parameters sent.

```json
[
  { "id": 33, "title": "Starter project (zip)",
    "fileUrl": "https://res.cloudinary.com/.../starter.zip", "isFree": false },
  { "id": 34, "title": "Cheat sheet", "url": "https://…/cheatsheet.pdf", "isFree": true }
]
```

`fileUrl` and `url` are interchangeable aliases. Per
`docs/payment_api_2.md`, the richer server shape also carries
`courseId`, `sectionId`, `scope` (`course|section|student`),
`type` (`text|image|video|pdf|link|assignment`), `description`, `metadata`,
`order` and a `files[]` array — **the app parses none of those**. A web build
should parse `type` (to pick an icon) and `files[]`.

403 body for a caller without access:

```json
{ "statusCode": 403,
  "message": "You must be enrolled in this course to access its resources",
  "error": "Forbidden" }
```

#### 4.18 `GET /resources/:id`

Documented (section-scope → section access; otherwise full-course access; else
`403`). **The app never calls it** — see [§13](#13-resources).

---

### 5. Model field tables

#### 5.1 `CourseModel`

The single model behind list items, related courses and the detail payload.
Aliases are tried **in the listed order**; the first match wins.

| Field | Type | Accepted JSON keys | Null behaviour in the UI |
|---|---|---|---|
| `id` | `int` | `id` | defaults `0` |
| `slug` | `String` | `slug` | defaults `""` |
| `title` | `String` | `title` | defaults `""` (renders an empty heading) |
| `description` | `String` | `description` | defaults `""` → Description block hidden |
| `isFree` | `bool` | `isFree` | defaults `false` |
| `level` | enum | `level` ∈ `beginner`\|`intermediate`\|`advanced` | anything else → `unknown` → level badge hidden |
| `type` | enum | `type` ∈ `online`\|`offline`\|`private` | anything else → `unknown` → the delivery-mode meta row is hidden (never prints "Unknown") |
| `isFeatured` | `bool` | `isFeatured` | `false` → no "Bestseller" badge |
| `price` | `String?` | `price` | decimal string; `null` for free |
| `discountedPrice` | `String?` | `discountedPrice` | `null` = no active discount |
| `thumbnail` | `String?` | `thumbnail` | placeholder: grey `surfaceContainerHigh` fill + `play_circle_outline` icon |
| `promotionalVideo` | `String?` | `promotionalVideo` | changes only the hero snackbar copy (see §7.1) |
| `category` | object? | `category` → `{id, slug, title, description}` | the pink uppercase eyebrow above the title is hidden |
| `teacher` | object? | `teacher` → `{id, name, image?, bio?, stats:{coursesCount, studentsCount, avgRating}}` | fallback source for "Created by" and the instructor card |
| `sectionsCount` | `int?` | `sectionsCount` | unused on this page (the curriculum counts `sections.length`) |
| `avgRating` | `double?` | `avgRating` | rating chip hidden; "Student feedback" may hide entirely |
| `sections` | list? | `sections` → `CourseSectionSummary[]` | curriculum block shows "The curriculum will appear here soon." |
| `subtitle` | `String?` | `subtitle`, `sub_title`, `shortDescription`, `short_description`, `headline`, `tagline` | subtitle line hidden |
| `ratingsCount` | `int?` | `ratingsCount`, `reviewsCount`, `totalRatings` | "(N ratings)" hidden |
| `studentsCount` | `int?` | `studentsCount`, `enrollmentsCount`, `totalStudents` | "N students" hidden |
| `updatedAt` | `DateTime?` | `updatedAt`, `lastUpdated` | "Last updated MM/YYYY" row hidden |
| `language` | `String?` | `language` | language row hidden (also hidden when blank after trim) |
| `captions` | `List<String>?` | `captions`, `subtitles` | captions row hidden |
| `discountEndsAt` | `DateTime?` | `discountEndsAt`, `saleEndsAt`, `discountExpiresAt` | the "… left at this price" half of the sale line is dropped; the "N% off" half still shows |
| `whatYouWillLearn` | `List<String>?` | `whatYouWillLearn`, `learningOutcomes`, `objectives` | whole block hidden |
| `requirements` | `List<String>?` | `requirements`, `prerequisites` | whole block hidden |
| `lecturesCount` | `int?` | `lecturesCount`, `lessonsCount`, `totalLectures` | **parsed but never rendered** on this page |
| `totalDurationMinutes` | `int?` | `totalDurationMinutes`, `durationMinutes` | "Xh Ym on-demand video" row hidden |
| `articlesCount` | `int?` | `articlesCount` | row hidden (also when `<= 0`) |
| `resourcesCount` | `int?` | `resourcesCount`, `supportFilesCount` | row hidden (also when `<= 0`) |
| `hasCertificate` | `bool?` | `hasCertificate`, `certificate` | row shown **only** when exactly `true` |
| `instructors` | list? | `instructors`, `teachers` | falls back to a single `{id, name}` built from `teacher` |
| `ratingDistribution` | `Map<int,double>?` | `ratingDistribution`, `ratingBreakdown` — `{"5": 57, …}`; keys parsed with `int.tryParse`, values accept number or numeric string | histogram bars hidden |
| `relatedCourses` | list? | `relatedCourses`, `alsoBought`, `studentsAlsoBought` | **parsed but unused** — the page uses the `/related` endpoint instead |
| `myEnrollmentStatus` | enum | `myEnrollmentStatus` ∈ `active` \| `payment_pending` \| `paymentPending` \| `pending_verification` \| `pendingVerification` | anything else, including `null`/absent → `none` |
| `enrolledCount` | `int?` | `enrolledCount` | parsed, not rendered on this page |
| `reviewsCount` | `int?` | `reviewsCount` | fallback for the "N ratings" label under the big average |
| `startHour` | `String?` (`HH:mm`) | `startHour`, `start_hour`, `startTime` | "Classes …" row hidden |
| `endHour` | `String?` (`HH:mm`) | `endHour`, `end_hour`, `endTime` | label degrades to the start time alone |
| `startDate` | `DateTime?` | `startTime`, `startDate`, `start_date` | date-range label degrades or hides |
| `endDate` | `DateTime?` | `endTime`, `endDate`, `end_date` | same |
| `durationValue` | `int?` | `durationValue`, `duration_value`, `duration`; accepts a number **or** a numeric string | falls back to the `startDate`→`endDate` span |
| `durationUnit` | `String?` | `durationUnit`, `duration_unit` | same |

Two parsing subtleties to copy exactly:

- **`subtitle` uses first-non-blank, not `??`.** A backend that sends
  `"subtitle": ""` next to a populated `shortDescription` would let the empty
  string win under `??`, because `""` is not null. Every alias is checked for
  actual content (trimmed, non-empty) instead.
- **`startHour`/`endHour` and `startDate`/`endDate` read the same keys.**
  `startTime` feeds *both* the hour (as a wall-clock time) and the date. So one
  ISO timestamp populates the timetable row and the calendar-span row, and both
  must be read in **local time** or they will disagree about which day it is for
  a student in Kathmandu.

#### 5.2 `CourseSectionSummary` (preview + curriculum)

| Field | Type | JSON key | Default / note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `slug` | `String` | `slug` | `""` — neither feed reliably sends it |
| `title` | `String` | `title` | `""` |
| `description` | `String?` | `description` | not rendered in the course-detail curriculum block |
| `order` | `int?` | `order` | parsed, not used for sorting — **API order is kept as-is** |
| `isFree` | `bool` | `isFree` | `false` → no "Free preview" tag on the section header |
| `isUnlocked` | `bool` | `isUnlocked` | `false`. Sent by `/curriculum`, **omitted by `/preview`** |
| `lessons` | `CourseLessonSummary[]` | `lessons` | `[]` → the section header shows no lesson count and expands to nothing |

#### 5.3 `CourseLessonSummary` (nested in preview/curriculum sections)

| Field | Type | JSON key | Default / note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `title` | `String` | `title` | `""` |
| `description` | `String?` | `description` | not rendered |
| `order` | `int?` | `order` | parsed, unused |
| `type` | `String?` | `type` | drives the row icon: `"article"` → article glyph, **anything else** (including `null`, `"video"`) → play glyph |
| `isFreePreview` | `bool` | `isFreePreview` | `false` |
| `videoUrl` | `String?` | `videoUrl` | **the authoritative unlock signal** — present = playable, absent = locked |
| `videoDuration` | `int?` (seconds) | `videoDuration` | duration label hidden when null or `<= 0` |

Derived: `isPlayable = videoUrl != null && videoUrl.trim().isNotEmpty`;
`isLocked = !isPlayable`; `isPlayablePreview = isFreePreview && isPlayable`;
`formattedDuration = "M:SS"` (e.g. `725 → "12:05"`).

> **Never infer access from `isFreePreview` or the sign-in state.** The server
> strips `videoUrl` from anything the caller may not watch, so the URL's
> presence *is* the permission.

#### 5.4 `SectionModel` / `LessonSummary` / `LessonModel` (the sub-page models)

`SectionModel` — `GET /courses/:courseId/sections(/:id)`:

| Field | Type | Key | Note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `slug` | `String` | `slug` | `""` |
| `title` | `String` | `title` | `""` |
| `description` | `String?` | `description` | rendered on section detail |
| `lessonsCount` | `int?` | `lessonsCount` | "N lessons" subtitle; hidden when null |
| `lessons` | `LessonSummary[]?` | `lessons` | detail endpoint only |

`LessonSummary` — `{id, slug, title, isFreePreview}` (all defaulted: `0`, `""`,
`""`, `false`).

`LessonModel` — `GET /sections/:sectionId/lessons/:id`:

| Field | Type | Key | Note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `slug` | `String` | `slug` | `""` |
| `title` | `String` | `title` | `""` |
| `isFreePreview` | `bool` | `isFreePreview` | `false` |
| `videoUrl` | `String?` | `videoUrl` | null = withheld |
| `content` | `String?` | `content` | null = withheld |

`isLocked = !isFreePreview && videoUrl == null && content == null`.

#### 5.5 `CourseModuleModel`

| Field | Type | Key | Default / note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `courseId` | `int?` | `courseId` | |
| `bundleId` | `int?` | `bundleId` | legacy grouping key; unused now the feed is flat |
| `title` | `String` | `title` | `""` |
| `description` | `String?` | `description` | **HTML-stripped before display** on slot cards |
| `order` | `int?` | `order` | parsed; API order is what is rendered |
| `type` | `ModuleType` | `type` | trimmed + lowercased; `null`/`""`/`"regular"` → `regular`; unknown string → `unknown` |
| `offerData` | object? | `offerData` | null for classes, unfilled cards, and **locked** cards |
| `joinClassUrl` | `String?` | `joinClassUrl` | an unpublished link arrives as `""` — read it through `liveClassUrl`, which nulls the empty string |
| `recordedClassUrl` | `String?` | `recordedClassUrl` | same empty-string caveat via `hasRecording` |
| `startTime` / `endTime` | `DateTime?` | same | the *planned* window |
| `liveStartedAt` / `liveEndedAt` | `DateTime?` | same | the *actual* window; a finished class can carry `liveEndedAt` with no `endTime` |
| `isPublished` | `bool` | `isPublished` | **defaults `true`** |
| `status` | `ModuleStatus` | `status` ∈ `scheduled`\|`live`\|`completed` | else `unknown` |
| `isAdminCreated` | `bool` | `isAdminCreated` | `false` |
| `isUnlocked` | `bool` | `isUnlocked` | **defaults `true`** — note the asymmetry with bundles, whose default is locked |
| `hasResponded` | `bool?` | `hasResponded` | only meaningful on `offer` |

Derived: `startsAt = liveStartedAt ?? startTime`; `endsAt = liveEndedAt ?? endTime`
(read the schedule **only** through these); `isSlot = type != regular`;
`isOffer`; `isPaymentSlot`; `hasSlotContent = offerData != null`;
`isLocked = !isUnlocked`; `hasLiveClass`; `hasRecording`;
`isToday = startsAt.isToday ?? isScheduled`;
`hasEnded = endsAt != null && endsAt.toLocal() < now`;
`isOpenToday = isToday && isUnlocked && !hasEnded`;
`isPlayable = isUnlocked && (hasRecording || (isLive && hasLiveClass))`.

#### 5.6 `ModuleOfferData` and `ModuleOfferChoice`

| Field | Type | Key | Note |
|---|---|---|---|
| `image` | `String?` | `image` | static artwork |
| `layout` | `OfferLayout` | `layout` ∈ `cta`\|`choices`\|`info` | trimmed + lowercased; anything else → `unknown`, **rendered as `info`** (copy with no controls is the one layout that cannot misfire) |
| `ctaUrl` | `String?` | `ctaUrl` | honoured **only** on `layout: "cta"` — the backend stores whatever it is sent, including fields the layout does not use |
| `choices` | `ModuleOfferChoice[]` | `choices` | honoured **only** on `layout: "choices"` |
| `videoUrl` | `String?` | `videoUrl` | YouTube or Google Drive |

`ctaLink` = trimmed `ctaUrl`, but `null` unless `layout == cta` and the string is
non-empty (an unset CTA arrives as `""` as often as `null`).
`pickableChoices` = `choices` only when `layout == choices`, else `[]`.

`ModuleOfferChoice`: `id` (client-generated uuid, stringified; **this** is what
goes back in the response body), `label`, `description?`, `couponId?` (reference
only — nothing server-side applies a discount from it; the student still types
the coupon code at checkout).

#### 5.7 `CourseBundleModel`

| Field | Type | Key | Default / note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `courseId` | `int` | `courseId` | `0` |
| `title` | `String?` | `title` | blank/null → display as `"Installment {order + 1}"` |
| `price` | `String` | `price` | `"0"`; `priceValue = double.tryParse(price) ?? 0.0` |
| `order` | `int` | `order` | `0` |
| `moduleIds` | `int[]` | `moduleIds` | elements accept int or numeric string (`int.tryParse(…) ?? 0`) |
| `access` | `String?` | `access` | `"bundle"` \| `"full"` \| null |
| `isUnlocked` | `bool` | `isUnlocked` | **defaults `false`** |
| `ownedModuleIds` | `int[]` | `ownedModuleIds` | `[]` |
| `pricePaid` | `String?` | `pricePaid` | stringified from whatever arrives |
| `purchasedAt` | `DateTime?` | `purchasedAt` | |
| `createdAt` / `updatedAt` | `DateTime?` | same | |

Derived: `isOwned = isUnlocked || purchasedAt != null`;
`isPartiallyOwned = !isOwned && ownedModuleIds.isNotEmpty && ownedModuleIds.length < moduleIds.length`
(still selectable — worth buying);
`covers(moduleId) = moduleIds.contains(moduleId)`.

#### 5.8 `InstructorModel` and `TeacherModel`

`InstructorModel` (`instructors[]` on the course, and `GET /instructors/:id`):

| Field | Type | Accepted keys |
|---|---|---|
| `id` | `String` | `id` (stringified) → falls back to `courses[0].teacher.id` → `""` |
| `name` | `String` | `name` → `courses[0].teacher.name` → `""` |
| `headline` | `String?` | `headline`, `title`, `tagline` |
| `avatarUrl` | `String?` | `image`, `avatarUrl`, `avatar`, then `courses[0].teacher.image` |
| `bio` | `String?` | `bio`, `about` |
| `rating` | `double?` | `rating`, `avgRating` |
| `reviewsCount` | `int?` | `reviewsCount`, `reviews` |
| `studentsCount` | `int?` | `studentsCount`, `students`, `totalStudents` |
| `coursesCount` | `int?` | `coursesCount`; else the integer value of `courses` when it arrives as a count; else `courses.length` |
| `courses` | `CourseModel[]?` | `courses`, `myCourses` — **may arrive as an int count instead of a list** |

Derived: `initials` = first letters of the first two whitespace-separated name
parts, uppercased (`"Hitesh Choudhary" → "HC"`), `"?"` when the name is blank.
`hasProfile` = any of headline / bio / rating / reviewsCount / studentsCount /
coursesCount / non-empty courses is present — this gates the "View profile"
button.

`TeacherModel` (embedded `teacher`): `id` (stringified), `name` (trimmed),
`image?`, `bio?`, and `coursesCount` / `studentsCount` / `avgRating` **flattened
out of a nested `stats` object**.

#### 5.9 `ReviewModel`

| Field | Type | Accepted keys | Note |
|---|---|---|---|
| `id` | `int` | `id` | `0` |
| `rating` | `int` | `rating` | `0` |
| `comment` | `String?` | `comment` | null → no comment paragraph |
| `studentId` | `String?` | `student.id`, `user.id`, `studentId`, `userId` — **stringified** | compared against `AuthUser.id` to find "my review" |
| `studentName` | `String?` | `student.name`, `user.name`, `studentName` | null → the name is omitted next to the stars |
| `createdAt` | `DateTime?` | `createdAt` | **parsed but never displayed** |

The nested object is matched as a bare `Map`, not `Map<String, dynamic>` — a
re-spread or cached map arrives as `Map<dynamic, dynamic>` and would otherwise
silently fall through to null.

#### 5.10 `AnnouncementModel` and `ResourceModel`

`AnnouncementModel`: `id` (`0`), `title` (`""`), `body` (`""`), `createdAt?`
(parsed, not shown).

`ResourceModel`: `id` (`0`), `title` (`""`), `fileUrl?` (`fileUrl` **or** `url`),
`isFree` (`false`).

---

### 6. Derived values and formatters

Copy these exactly — several are user-visible strings.

| Getter | Rule | Examples |
|---|---|---|
| `displayPrice` | `double.tryParse(discountedPrice ?? price ?? "")` | `"999.00" → 999.0`; both null → `null` |
| `originalPrice` | `double.tryParse(price ?? "")` | |
| `hasDiscount` | `discountedPrice != null && discountedPrice != price` | string comparison, so `"999.00"` vs `"999.0"` counts as a discount |
| `discountPercent` | `null` unless `hasDiscount` and both prices parse and `original > 0`; else `round((original - display) / original * 100)`, and `null` when that rounds to `<= 0` | `1500 → 999` ⇒ `34` |
| `hasActiveSale` | `discountEndsAt != null && discountEndsAt > now` | (parsed but the sale line uses its own check) |
| `typeLabel` | `online → "Online course"`, `offline → "In-person course"`, `private → "Private course"`, `unknown → null` | |
| `classTimeLabel` | `"{start} - {end}"` in 12-hour form; start alone when there is no end; end alone when there is no start; `null` when neither | `"06:00"/"08:00" → "6:00 AM - 8:00 AM"` |
| `dateRangeLabel` | both ends: `"d MMM - d MMM yyyy"`, dropping the repeated year when equal, else `"d MMM yyyy - d MMM yyyy"`. Start only: `"Starts d MMM yyyy"`. End only: `"Ends d MMM yyyy"`. Neither: `null`. **Uses local time.** | `"1 Oct - 26 Nov 2026"` |
| `durationLabel` | `durationValue` + normalised `durationUnit` when both usable, else the `startDate`→`endDate` span: `days <= 0 → null`; `< 14 → "N days"`; `< 60 → "N weeks"` (`round(days/7)`); `< 365 → "N months"` (`round(days/30)`); else `"N years"` (`round(days/365)`) | `8 + "weeks" → "8 weeks"`; a 56-day span → `"8 weeks"` |
| unit normalisation | trim, lowercase, strip one trailing `s`; keep only `hour`\|`day`\|`week`\|`month`\|`year`; anything else (`"sessions"`, a typo) → `null`, which **falls through to the date span** rather than printing junk | |
| pluralisation | `"{n} {unit}"` + `s` unless `n == 1` | `1 → "1 day"`, `2 → "2 days"` |
| `formattedDuration` | from `totalDurationMinutes`: `null` when null or `<= 0`; `< 60 → "{m}m"`; exact hours → `"{h}h"`; else `"{h}h {m}m"` | `1954 → "32h 34m"`, `45 → "45m"` |
| `descriptionText` | `description` with HTML stripped (see below) | |
| compact counts | `>= 1_000_000 → "{n/1e6}M"` (1 decimal, dropped when whole); `>= 1000 → "{n/1e3}k"` (same); else the raw integer | `8000 → "8k"`, `1_730_000 → "1.7M"`, `999 → "999"` |
| "Last updated" | `"Last updated {MM}/{yyyy}"`, month zero-padded to 2 digits | `"Last updated 08/2026"` |
| captions label | `<= 3` → join with `", "`; else first 3 joined + `", and {n-3} more"` | `"English, Nepali, Hindi, and 2 more"` |
| lesson duration | `"{minutes}:{seconds zero-padded to 2}"` from `videoDuration` seconds; `null` when null or `<= 0` | `725 → "12:05"` |
| name joining | 1 → `"A"`; 2 → `"A and B"`; 3+ → `"A, B and C"` (comma-joined head, ` and ` before the last) | |
| sale "time left" | from `discountEndsAt - now`: negative → `null`; `< 1h` → `"{minutes} minutes"`; `< 24h` → `"{hours} hours"`; else `"{days} days"` | |

#### Hour parsing (`_hourFromJson`)

Normalises any of these to 24-hour `HH:mm`, and returns `null` for anything
unreadable so the row hides rather than printing junk:

- a number or numeric string — a bare hour: `18`, `"18"` → `"18:00"`
- `"18:00"`, `"18:00:00"`, `"18:00:00.000"`
- `"6:00 PM"`, `"6 pm"`, `"6:00 p.m."` (case-insensitive; `PM` adds 12 below
  noon, `12 AM` becomes `00`)
- a full ISO timestamp (detected by containing `T`) — the **local** wall-clock
  hour and minute are read out of it
- out-of-range values (`hour > 23`, `minute > 59`) → `null`

#### HTML handling (`lib/core/utils/html_text.dart`)

The API returns rich text. The app has no HTML renderer, so it flattens:

- `stripHtml(html)`: if the string contains no `<`, only entities are decoded and
  the result trimmed. Otherwise closing `</p> </div> </li> </h1..6> </tr>` and
  `<br>`/`<br/>` become newlines, all remaining tags are removed, entities are
  decoded, each line is trimmed, and runs of 3+ newlines collapse to 2.
- Entities decoded: `&nbsp;` → space, `&amp;`, `&lt;`, `&gt;`, `&quot;`,
  `&#39;`, `&rsquo;` → `’`, `&mdash;` → `—`. **Nothing else** — any other entity
  survives as literal text.
- `htmlListItems(html)`: extracts `<li>…</li>` inner text (case-insensitive,
  dot-all), strips each, drops empties; `null` when there are none.
- Bullet-list fields (`whatYouWillLearn`, `requirements`) accept **either** a
  JSON array **or** an HTML string. For a string: `<li>` items first; otherwise
  split the stripped text on newlines, trim, drop empties. Empty result → `null`
  → section hidden.

**A web build should render the HTML properly instead** (sanitised), since it
has a renderer. Keep the same emptiness rules: a description that flattens to
blank must hide the "Description" heading, and a bullet field that yields zero
items must hide its whole block.

---

### 7. The course detail page, top to bottom

Scaffold: the page builds its **own** scaffold (not the shared wrapper) because
of the custom glass app bar and the pinned CTA. Body = `CustomScrollView` with
two slivers: the hero, then the "sheet". Both enter with the staggered reveal —
hero at `0 ms`, sheet at `70 ms`, each a 400 ms fade + 12 px slide-up on
`easeOutCubic`, skipped entirely under OS reduce-motion.

Status switch (350 ms cross-fade + 3.5 % slide, `easeOutCubic` in /
`easeInCubic` out):

| Status | Layout |
|---|---|
| `loading` | Plain scaffold with a back button; body = skeleton (below) |
| `failure` | Plain scaffold with a back button; body = `AppErrorView(failure, onRetry: retry)` **wrapped in pull-to-refresh** — a failed load is retryable by gesture as well as by button |
| `success` | The full page below, with pull-to-refresh and the pinned CTA |

**Skeleton** (mirrors the real layout so the swap does not jump): a 16:9
shimmer block with square corners; then 24 px padding containing shimmer bars of
`100×12`, `full×24`, `220×24`, `180×16`, `160×20`, a `130`-high rounded block
(radius 4), `180×20`, and a `220`-high block (radius 8), separated by the
standard 4/8/16/24 px gaps.

#### 7.1 Hero (always rendered)

- `AspectRatio 16/9` containing the course thumbnail (fallback: grey
  `surfaceContainerHigh` with a `play_circle_outline` glyph; a spinner while
  loading).
- A bottom-anchored gradient overlay: transparent → `#66000000`, stops
  `0.6 → 1.0`. Deliberately not a theme colour — it sits on an arbitrary photo.
- Centred: a 64 px white circular play button (white at 92 % alpha, drop shadow
  blur 16 / offset `0,6`) with a 36 px black play glyph, and 8 px below it a
  pill (`black @ 55 %`, radius 4, padding `10×4`) reading **"Preview this
  course"** in white bold `labelLarge`.
- **Tapping the play button plays nothing.** It shows a snackbar:
  `"Preview coming soon"` when `promotionalVideo != null`, otherwise
  `"No preview available"`. `promotionalVideo` is never opened anywhere in the
  app. **On web this should become a real player** — see §18.

#### 7.2 App bar (over the hero, transparent-surface background)

Left: a 40 px white circular "glass" button (shadow `black @ 15 %`, blur 8,
offset `0,2`, icon `#1C1D1F` at 22 px) with a back arrow → pop.

Actions, left to right:
1. Receipt icon → `/transactions/course/:courseId`. **Only when `isLoggedIn`.**
2. Share icon → snackbar `"Sharing coming soon"`. (Web: implement real sharing.)
3. Wishlist heart. Filled pink when saved, outline `onSurface` otherwise, with a
   220 ms scale pulse on tap. For a guest it shows the snackbar
   **"Log in to save courses"** and then routes to login; it never 401s.

#### 7.3 The sheet — 24 px padding on all four sides

In exact render order, with the visibility condition for each:

| # | Block | Renders when | Content / styling |
|---|---|---|---|
| 1 | Category eyebrow | `category != null` | `category.title.toUpperCase()`, `labelSmall`, brand pink, weight 800, letter-spacing 0.8. 4 px gap below |
| 2 | Title | always | `headlineSmall`, weight 800, line-height 1.2 |
| 3 | Subtitle | `subtitle != null && subtitle.trim().isNotEmpty` | 8 px gap, `bodyLarge`, line-height 1.4, trimmed |
| 4 | "Bestseller" badge | `isFeatured == true` | 16 px gap; pill `#ECEB98` bg, `#3D3C0A` text, radius 4, padding `8×3`, `labelSmall` weight 700 |
| 5 | Rating line | **any** of `avgRating`, `ratingsCount`, `studentsCount` is non-null | 16 px gap. A wrapping row (8 px spacing, 4 px run-spacing): the rating chip (average to 1 dp in `#B4690E` bold, then five 14 px stars in `#E59819` with a half-star for the fraction) when `avgRating != null`; `"({compact} ratings)"` — singular `"rating"` at exactly 1 — when `ratingsCount != null`; `"{compact} students"` when `studentsCount != null`. Meta text is `bodySmall` / `onSurfaceVariant` |
| 6 | "Created by" | the name list is non-empty | 8 px gap. `"Created by "` in `bodySmall`/`onSurfaceVariant`, then the joined names in **brand pink, weight 700** (not a link — tapping does nothing). Names = `instructors[].name`; the `teacher.name` fallback applies **only when `instructors` is null**, not when it is an empty array. Blank names are filtered out |
| 7 | Meta list | at least one row exists | 16 px gap, 6 px between rows. Each row: a 16 px `onSurfaceVariant` icon, 8 px, then `bodySmall`/`onSurfaceVariant` text. Rows in this order: ① `typeLabel` (icon: video-camera / location-pin / padlock by type) — hidden for `unknown`; ② `"Classes {classTimeLabel}"` (clock icon); ③ `dateRangeLabel` and `durationLabel` joined with `" · "` — **one row, because "when" and "how long" are one thought and either half can be missing** (calendar icon); ④ `"Last updated MM/YYYY"` (info icon); ⑤ `language` trimmed (globe icon); ⑥ the captions label (closed-caption icon) |
| 8 | Sale line | `discountPercent != null` | 16 px gap. Error-coloured timer icon (18 px) + bold `bodyMedium` in error colour: `"{pct}% off"`, plus `" · {timeLeft} left at this price"` when `discountEndsAt` is in the future |
| 9 | **Ad slot — `top`** | the ad cubit has ads for `screen=course-detail`, this course, placement `top` | Renders **nothing** (no skeleton, no error) when empty/loading/failed. `maxAds` = 2 normally, **1** when the course has promo slot cards of its own. Deliberately **below** the title/price/rating/meta — an ad above them would sit between the student and the decision |
| 10 | "What you'll learn" | `whatYouWillLearn` non-null and non-empty | 24 px gap. `SectionHeader` (`titleLarge`, weight 800, letter-spacing −0.4) + 8 px + a panel: `surfaceContainerLow` fill, `#D1D7DC` border, radius 4, 16 px padding, 8 px between items, each a top-aligned 18 px check glyph + 8 px + `bodyMedium` at line-height 1.35 |
| 11 | Promo slot cards | for **each** module in `promoModules` | 24 px gap before each; see [§9](#9-modules-and-bundles) for the card. **No `onPay` is passed** — buying happens at the pinned CTA, and a second way in would be two buttons for one purchase |
| 12 | **Ad slot — `inline`** | as above, placement `inline` | Sits with the course's own promo cards, above the curriculum. Unplaced ads land here too: `AdPlacement.unknown` ranks with `inline`, so a token nobody anticipated still draws somewhere sensible |
| 13 | Curriculum | **always** (24 px gap before) | See §7.4 |
| 14 | "This course includes" | at least one row qualifies | 24 px gap. Heading + 8 px, then 8 px-separated rows (18 px `onSurfaceVariant` icon, 16 px gap, `bodyMedium`): `"{formattedDuration} on-demand video"` when duration is known; `"{n} article(s)"` when `articlesCount > 0`; `"{n} downloadable resource(s)"` when `resourcesCount > 0`; `"Certificate of completion"` when `hasCertificate == true` |
| 15 | "Requirements" | `requirements` non-null and non-empty | 24 px gap. Heading + 8 px, then 6 px-separated bullet rows: a 5 px `onSurfaceVariant` dot (offset 7 px from the top) + 16 px + `bodyMedium`/`onSurfaceVariant` at line-height 1.4 |
| 16 | "Description" | `descriptionText.trim().isNotEmpty` | 24 px gap. Heading + 8 px + expandable text (4 lines with an ellipsis when collapsed; a **"Read more" / "Show less"** pink bold toggle appears only when the text is longer than **180 characters**; 200 ms `AnimatedSize`). Body is `bodyMedium`/`onSurfaceVariant` at line-height 1.55. *Guarded like every other block: an empty description used to leave a bare "Description" heading with nothing under it* |
| 17 | "Students also bought" | `relatedCourses` non-empty | 24 px gap. Heading + 8 px, then up to **4** course list rows (120×76 thumbnail with a level badge, title max 2 lines, byline, class-time pill, rating chip, price + Bestseller badge). Tap → `/courses/{id}` |
| 18 | Instructor(s) | at least one instructor after the fallback | 24 px gap. Heading is **"Instructor"** for one and **"Instructors"** for more. See §7.5 |
| 19 | "Student feedback" | `avgRating != null` **or** a non-empty `ratingDistribution` **or** `hasPurchased` | 24 px gap. See §7.6 |
| 20 | **Ad slot — `bottom`** | as above, placement `bottom` | Closes the page. **Every documented placement needs a slot**: the selector matches placement exactly, so a `bottom` ad with no slot to land in is fetched, kept, and drawn nowhere |
| 21 | Trailing gap | always | 24 px |

Nothing else. The "Explore" block that used to link to Ratings & reviews,
Announcements and Resources (with a locked variant for non-buyers) is **commented
out** in the current code — which is why those two screens have no live entry
point today.

#### 7.4 Curriculum block ("Course curriculum")

Source: `course.sections` from the preview payload. **Not** `/curriculum`, not
`/courses/:id/sections`.

- Heading `"Course curriculum"`.
- When `sections` is non-empty: 4 px gap then a `bodySmall`/`onSurfaceVariant`
  count line `"{N} section(s) · {M} lesson(s)"`, where `M` is the sum of
  `sections[].lessons.length`. Correct singulars at 1.
- 8 px gap.
- When `sections` **is empty**: the literal text
  **"The curriculum will appear here soon."** (`bodyMedium`/`onSurfaceVariant`).
  The heading still shows — this is the one block that does not hide itself.
- Otherwise a bordered container (`surfaceContainerLowest` fill,
  `outlineVariant @ 60 %` border, radius 4, clipped) holding one tile per
  section, separated by 1 px dividers of the same colour.

Section tile (header row, padding `16` horizontal / `14` vertical):

- A chevron that rotates 180° over 200 ms when open.
- 8 px, then the section title (`titleSmall`, weight 700, line-height 1.25), and
  under it — **only when the section has lessons** — `"{n} lesson(s)"` in
  `labelSmall`/`onSurfaceVariant`.
- When `section.isFree`: a tag reading **"Free preview"** — deliberately not just
  "Free", because the course price also says "Free" and one word must not mean
  two things on the same screen. Tag styling: brand pink at 10 % alpha, radius 4,
  padding `8×2`, `labelSmall` pink weight 700.
- Tapping the header toggles that section.
- **The first section is expanded on arrival** (`_expanded` seeded with
  `sections.first.id`), so the block reads as content rather than a wall of
  closed rows. Expansion state is local and per-page; it is not persisted.

Lesson row (inside an expanded section; left padding **40 px** = 16 + 24, 8 px
vertical, 16 px right):

- Icon 16 px: when playable, `article_outlined` for `type == "article"` else a
  play glyph, in brand pink; when locked, a padlock in `onSurfaceVariant`.
- 8 px, then the title (`bodyMedium`, max 2 lines, ellipsis, line-height 1.3;
  `onSurfaceVariant` when locked).
- A **"Preview"** tag (same pink tag styling) when `isFreePreview && isPlayable`.
- The `M:SS` duration in `labelSmall`/`onSurfaceVariant` when known.
- **Tap**: a playable row opens the full-screen video player — YouTube links play
  in-app via the IFrame player, Google Drive links in a WebView of the `/preview`
  URL, anything else is handed to the OS browser (with the snackbar
  `"Couldn't open this video"` if that fails). A locked row is **inert** — no
  tap, no upsell dialog: there is nothing behind it to show until the course is
  bought.

#### 7.5 Instructor card(s)

Instructor list resolution:
1. `course.instructors` when present.
2. If that is empty **and** `course.teacher != null` **and** `teacher.name` is
   non-empty → a single `InstructorModel(id: teacher.id, name: teacher.name)`
   (no photo, no bio, no stats — so `hasProfile` is false and no "View profile"
   button appears).
3. Still empty → the whole section hides.

Card: full width, `surfaceContainerLow` fill, `#D1D7DC` border, **radius 8**
(`radius + 4`), 16 px padding.

- Row: 56 px circular avatar — the photo when `avatarUrl` is non-empty, else a
  solid `onSurface` circle with the initials in `titleSmall`/`surface`/weight 800
  — then 16 px, then the name (`titleSmall`, weight 800) and, 2 px under it, the
  trimmed `headline` in `bodySmall`/`onSurfaceVariant` when non-blank.
- Stats row (8 px gap above; only when at least one stat exists): a wrapping row
  (16 px spacing, 4 px run-spacing) of 14 px icon + 4 px + `bodySmall`/
  `onSurfaceVariant` label, in this order: `"{rating to 1dp} rating"` (star),
  `"{compact} reviews"`, `"{compact} students"`, `"{n} courses"` (raw integer,
  **not** compacted).
- Bio (8 px gap above) when non-blank, as the same expandable text as the
  description (4 lines, 180-character threshold for the toggle).
- **"View profile"** outlined button (16 px gap above) **only when
  `hasProfile`** — i.e. only when there is more than a bare id + name. It routes
  to `/instructors/{id}` and passes the `InstructorModel` as route `extra` so the
  profile paints instantly; `"0"` is substituted when the id is empty.

#### 7.6 "Student feedback"

Inputs: `avgRating`, `ratingDistribution`, and
`ratingsCount ?? reviewsCount` for the count label.

`hasFeedback = avgRating != null || (ratingDistribution != null && non-empty)`.
**Hidden entirely when `!hasFeedback && !hasPurchased`** — an unrated course
still shows the section to an enrolled student, because it is the only place they
can leave the first rating.

Order inside the block:

1. Heading `"Student feedback"`, 8 px gap.
2. When `avgRating != null`: a row of the average in `displaySmall` (serif),
   `#B4690E`, weight 700, line-height 1 — then 16 px — then a column with five
   18 px stars (half-star for the fraction) and, 2 px below,
   `"{compact} rating(s)"` when the count is known, else the literal
   **"course rating"**, in `bodySmall`/`onSurfaceVariant`.
3. When the distribution is non-empty: 16 px gap, then **five rows in fixed
   order 5, 4, 3, 2, 1**, using `dist[star] ?? 0` so a missing star renders as an
   empty 0 % row rather than disappearing. Each row (5 px vertical padding):
   a rounded (radius 3) 8 px-tall progress bar filling `clamp(percent/100, 0, 1)`
   over a `surfaceContainerHigh` track, in **orange `#E59819`** (not grey — the
   bar and the stars beside it are one fact, and a lone dark slab among empty
   tracks reads as an error state); 16 px; five 12 px stars for that star level;
   8 px; and the percentage right-aligned in a **46 px-wide** box
   (`"{round(percent)}%"`, one line, no wrap — 46 px is wide enough for "100%"
   at any text scale). The percentage is bold when `percent > 0`.
   A row with `percent > 0` is a **button** → `/courses/{id}/reviews?rating={star}`,
   with the accessible label `"{star} star reviews, {round(percent)} percent"`
   and its children's semantics excluded. A 0 % row is inert.
4. When `!hasFeedback` (so: enrolled, unrated): the literal text
   **"No ratings yet — be the first to rate this course."**
5. When `hasFeedback`: a left-aligned quiet text button **"See all reviews"** +
   a chevron → `/courses/{id}/reviews`. Deliberately `onSurface`-coloured and
   only weight 600 — **not** brand pink and not bold, because next to the
   outlined Rate button and the pinned pink CTA a third pink control just reads
   as a twin.
6. When `hasPurchased`: 8 px gap, then the full-width outlined
   **"Rate this course"** button (star outline icon, 20 px) which opens the
   write-review sheet. Its `onChanged` is `CourseDetailCubit.retry` — captured
   up front, because the callback fires after the sheet closes when the widget's
   context may be gone.

> The Rate button appears **only** for `hasPurchased`. The write endpoints answer
> `403` to everyone else, so showing it to a non-buyer would be an error waiting
> to happen.

#### 7.7 Pinned bottom CTA

A container pinned to the bottom of the scaffold, lifted clear of the keyboard by
the current `viewInsets.bottom` (anything placed in the scaffold's bottom slot
otherwise hides under an open keyboard). Chrome: `surface` fill, a 1 px top
border in `outlineVariant @ 60 %`, a `shadow @ 6 %` blur-16 shadow offset
`0,−4`, safe-area inset at the bottom, padding `24 / 16 / 24 / 16`.

Left column (`labelSmall`/`onSurfaceVariant` caption over a `titleMedium`
weight-800 value) and, filling the rest, the primary filled button (radius 4,
16 px vertical padding). The button shows a 22 px, 2.5 px-stroke spinner and is
disabled whenever either checkout cubit is busy.

Full matrix in [§8](#8-access-state-haspurchased-and-the-cta).

---

### 8. Access state, `hasPurchased`, and the CTA

#### 8.1 Where access comes from

`myEnrollmentStatus` on the **preview payload** is the sole source of truth.
There is no second call, and the field works for guests (it comes back absent,
which parses to `none`).

| Wire value | Enum | Meaning |
|---|---|---|
| `"active"` | `active` | Purchased / enrolled. Content and the extras unlock |
| `"payment_pending"` or `"paymentPending"` | `paymentPending` | An order exists but the gateway has not confirmed it |
| `"pending_verification"` or `"pendingVerification"` | `pendingVerification` | A manual/QR payment proof was submitted and is awaiting **admin** review |
| absent, `null`, or anything unrecognised | `none` | Not bought — also what every guest gets |

Cubit-level predicates:

```
hasPurchased          = myEnrollmentStatus == active
isPaymentPending      = !hasPurchased && myEnrollmentStatus == paymentPending
isPendingVerification = !hasPurchased && myEnrollmentStatus == pendingVerification
contentUnlocked       = isLoggedIn                 // signing in is enough for sections/lessons
isLoggedIn            = snapshot of the auth state taken when load() ran
hasFreeOption         = course.isFree || bundles.any(b => b.priceValue == 0)
```

Note `contentUnlocked` is **not** used by anything on the course-detail page
today; lesson playability comes from the server stripping `videoUrl`.

#### 8.2 What changes on the page when the student owns the course

Only two things:

1. The **"Student feedback"** block becomes unconditional (it shows even with no
   ratings at all) and gains the full-width **"Rate this course"** button.
2. The **pinned CTA** flips to "Go to course" with the caption "Status" and the
   value "Enrolled".

Everything else — curriculum lock icons, the promo slot cards' lock notes, the
resources screen's gate — is decided by the *server's* per-item flags
(`videoUrl` presence, `isUnlocked`, `403`s), **not** by `hasPurchased`. Copy that
split: a client that unlocks content off `hasPurchased` will show lessons it
cannot actually play.

#### 8.3 CTA matrix

| Condition (checked in this order) | Caption | Value | Button label | Tap behaviour |
|---|---|---|---|---|
| `hasPurchased` | "Status" | **"Enrolled"** in success green `#006C45`, weight 800 | **"Go to course"** | Push `/courses/{id}/learn`, passing the course title as `extra` |
| `isPendingVerification` | "Status" | **"Under review"** in `#E59819` | **"Payment under review"** | Snackbar: `"Your payment is still under review. We'll notify you once it's verified."` — **no request**. There is no gateway to poll; only an admin resolves it |
| `isPaymentPending` | "Status" | **"Payment pending"** in `#E59819` | **"Check payment status"** | `CourseDetailCubit.retry()` + snackbar `"Checking your payment status…"`. Deliberately a re-fetch, not a second checkout — a fresh intent would `409` on the still-pending order |
| not signed in | "Price" / "Total" | the price | "Enroll for free" / "Enroll now" | Snackbar **"Log in to enroll in this course"**, then route to login (via `go`, replacing the stack, because the auth flow is redirect-driven) |
| `course.isFree` | "Price" | **"Free"** in success green | **"Enroll for free"** | Start checkout directly (`CheckoutCubit.startCheckout(courseId, productName: title)`) — a free course has no payment method to pick |
| paid, and purchases unavailable on this platform | "Total" | the price | "Enroll now" | Snackbar **"This course isn't available for enrolment in the app right now."** and nothing else |
| paid, purchases available | "Total" (or "Price" when a free bundle exists) | see below | "Enroll now" / "Enroll for free" | Open the payment-method sheet with `courseId`, `courseTitle`, `displayPrice`, `originalPrice`, `hasDiscount`, `discountPercent`, `bundles` |

Price rendering in the left column when no status applies:

- `hasFreeOption || displayPrice == null` → the literal **"Free"** in success
  green. So a course whose prices fail to parse advertises itself as free — and a
  Rs. 250 course whose **first installment is Rs. 0** also reads "Free", with the
  paid options one tap away in the sheet. The caption switches from "Total" to
  "Price" in that case.
- Otherwise `"Rs. {displayPrice rounded to 0 dp}"` in `titleMedium` weight 800,
  and — when `hasDiscount` and `originalPrice != null` — 6 px to its right a
  struck-through `"Rs. {originalPrice}"` in `labelSmall`/`onSurfaceVariant`,
  nudged 2 px up from the baseline.

**The platform-availability check sits *after* the free-course branch.** A free
enrollment therefore still works on iOS; only a priced course is refused. The
intended state is that every course and bundle is priced Rs. 0 so the refusal is
never reached — the predicate exists because pricing is backend data, one edit
away from resurrecting the QR flow in front of an App Review reviewer.

#### 8.4 Checkout transitions the page reacts to

Two short-lived cubits are provided per page (gateway checkout and manual/QR
checkout). The CTA listens to both; either being busy shows the spinner.

Gateway checkout:

| Status | Page reaction |
|---|---|
| `enrolled` | `retry()` + success celebration: title `"You're enrolled! 🎉"`, message `"You now have full access to this course."`, CTA → the player |
| `unlocked` | `retry()` + celebration: `"Payment successful 🎉"` / `"Your course is unlocked and ready to go."` |
| `paymentPending` | Snackbar with the cubit's message (fallback `"Payment is still processing."`) and a trailing **"Check again"** action → `confirmPayment()` |
| `paymentFailed` | Snackbar with the message (fallback `"Payment failed."`) and a trailing **"Retry"** action → `retryPayment()` |
| `failure` | Error snackbar with `failure.displayMessage` (fallback `"Something went wrong"`) |
| `awaitingGateway`, `idle`, `processing`, `verifying` | Nothing — transient; the CTA's spinner covers them. The native gateway sheet is opened by the cubit itself |

Manual/QR checkout:

| Status | Page reaction |
|---|---|
| `awaitingProof` | Open the QR/upload sheet — **but return immediately when purchases are unavailable on this platform**, so a manual order resumed from a previous session cannot re-open the QR sheet at launch with no tap involved |
| `submitted` | `retry()` + snackbar `"Payment proof submitted! An admin will review it shortly."`. **The sheet must not be re-opened here** — it stays open across `awaitingProof → submitted`, and opening again would stack a second sheet |
| `enrolled` | `retry()` + the same `"You're enrolled! 🎉"` celebration |
| `failure` | Error snackbar with `failure.displayMessage` |
| `idle`, `processing`, `submittingProof` | Nothing |

After `submitted`, the refreshed course comes back `payment_pending` (the same
value eSewa produces), which is what surfaces admin approval — no separate poll.

#### 8.5 Guest experience, summarised

| Surface | Guest sees |
|---|---|
| Course detail page | The **whole page** — it is optional-auth. No gate, no login wall |
| `myEnrollmentStatus` | absent → `none` → the CTA offers to enroll |
| Enroll tap | Snackbar `"Log in to enroll in this course"` → login |
| Wishlist heart | Snackbar `"Log in to save courses"` → login |
| Receipt icon in the app bar | **Not rendered** |
| Rate this course | **Not rendered** (needs `hasPurchased`) |
| Reviews list | Readable — optional auth |
| Lesson rows | Locked unless the server sent a `videoUrl` (free previews / free sections) |
| Announcements / resources / lessons endpoints | `401` without a session → mapped to "Session expired" / "Your session has expired. Please sign in again." with a Try-again button. **There is no login-required empty state on these screens** — the raw error is what a guest gets |

---

### 9. Modules and bundles

#### 9.1 `ModuleType` — every value

`type` is trimmed and lowercased before matching. `null` and `""` both mean
`regular`: a row with no type is a day of content.

| Wire value | Enum | Is it a class? | Tab chip label | Card badge | Accepts a response? | Icon | Tint |
|---|---|---|---|---|---|---|---|
| `"regular"`, absent, `""` | `regular` | **Yes** — a cohort class | `""` (numbered `D1`, `D2`, …) | `""` | No | play-circle | brand pink |
| `"offer"` | `offer` | No (slot card) | `"Offer"` | `"OFFER"` | **Yes** — the only type that does | local-offer tag | brand pink |
| `"payment"` | `payment` | No | `"Payment"` | `"PAYMENT"` | No | payments | brand pink |
| `"notification"` | `notification` | No | `"Notice"` | `"NOTICE"` | No | campaign/megaphone | `onSurfaceVariant` (neutral — an announcement is information, not a pitch) |
| `"ad"` | `ad` | No | `"Ad"` | `"AD"` | No | storefront | brand pink |
| anything else | `unknown` | No | `"Info"` | `"INFO"` | No | info-outline | `onSurfaceVariant` |

> **`ModuleType.ad` is a slot card inside the course's own module feed — it is
> NOT third-party advertising.** It is authored by the same admin who authors the
> classes, arrives in the same `/courses/:id/modules` response, and renders as a
> course-page card. The separate `/advertisements` inventory (paid placement,
> labelled "Sponsored", with its own detail page) is a different feature
> entirely; see the advertisements sibling doc. Do not merge the two.

> An unrecognised type is treated as a **card, not a class**, deliberately.
> Guessing "class" would mint a bogus day tab and fire five content requests at a
> module that has none.

#### 9.2 What course detail does with the feed

```
dayModules   = modules.where(m => !m.isSlot)                              // NOT rendered here
promoModules = modules.where(m => m.isSlot && m.type != notification)     // rendered here
```

- **Day modules are not shown on the course-detail page at all.** They belong to
  the player.
- **`notification` slot cards are deliberately excluded from the course page.**
  They are day-to-day messages for people already in the class ("our teacher will
  be absent today") — on a public product page they are at best noise and at
  worst a warning to someone deciding whether to buy. They also arrive with
  `isUnlocked: false`, which stamped "Unlocks with your enrollment" on the card
  even for a student who *is* enrolled. They keep their own chip in the player's
  day strip, which is where they belong.
- Tab numbering (player only, documented here because the model owns it): slot
  cards keep whatever position the backend gave them and are **skipped** by the
  numbering, so the day count stays continuous —
  `[offer, a, b] → "Offer", "D1", "D2"`; `[a, offer, b] → "D1", "Offer", "D2"`.
- **Ordering is the API's.** Nothing re-sorts; `order` is parsed but unused for
  display.

#### 9.3 Slot card anatomy

Container: bottom margin 16 px, fill `tint @ 6 %`, border `tint @ 25 %`,
**radius 8** (`radius + 4`), clipped.

1. **Media** (only when `offerData != null` and it has a video or an image).
   Priority: `videoUrl` wins over `image`. A video becomes a tappable 16:9
   thumbnail that opens the in-app player (YouTube IFrame / Drive WebView);
   an image is a plain 16:9 cover-fit image. Both keep 16:9 so card heights stay
   consistent.
2. **Body** (16 px padding):
   - Type tag: the 13 px icon + 5 px + the all-caps badge label in `labelSmall`,
     tint-coloured, weight 800, letter-spacing 0.8.
   - 4 px, then `title` in `titleSmall` weight 800 at line-height 1.3.
   - When `description` is non-blank: 4 px, then the **HTML-stripped**
     description in `bodySmall`/`onSurfaceVariant` at line-height 1.4.
   - Then the action area (16 px gap above whatever it renders).

Action area decision tree, in exact order:

```
if offerData == null:
    if module.isLocked  -> a padlock row: 18 px lock glyph + 8 px +
                           "Unlocks with your enrollment"
                           (labelMedium / onSurfaceVariant / weight 600)
    else                -> nothing at all
elif module.type == payment:
    if onPay given      -> filled button "Unlock"     // player only
    elif ctaLink        -> filled button "Continue"   // opens the link
    else                -> nothing
    // A paywall card is only worth its space if it can take money. That beats
    // the layout: an admin who marks a module `payment` has said what it is for,
    // whatever they picked in the layout dropdown.
elif pickableChoices非empty AND type accepts a response:   // i.e. offer + layout:choices
    -> the choice list
elif ctaLink != null:
    -> filled button, labelled "Learn more" for an `ad`, otherwise "Open"
elif type accepts a response:                              // offer, no link, no choices
    if already responded -> the "Response recorded" row
    else                 -> filled button "I'm interested"
else:
    -> nothing        // an announcement is finished as it is
```

On the **course-detail page `onPay` is always null**, so a `payment` card there
can only ever offer "Continue" (when the admin put a link on it) or nothing.

Choice list: one tap answers — there is no separate submit to hunt for. Each row
is a bordered (radius 4) tile: a 20 px radio/check glyph, 10 px, then the label
(`bodyMedium` weight 700) and, 2 px under it, the trimmed `description` in
`labelSmall`/`onSurfaceVariant`. The picked row turns success-green (fill at
10 %, 1.5 px green border, filled check glyph). 8 px between rows. **Once
answered the whole list freezes** (`disabled` on every row) and a
"Response recorded" row is appended — the API takes one response per student and
re-tapping would just fail.

`responded` = a choice was picked in this session **or** `hasResponded == true`
from the payload. The payload only says *whether* the student answered, never
with what, so the locally remembered pick is the only way the card can show the
choice back to them immediately after they make it — and it is lost on reload.

Response feedback: on success the snackbar reads
**"You're in — we'll be in touch about this."**; on failure it is an error
snackbar carrying the failure's `message`. The button shows a spinner while the
request is in flight.

Link opening: the CTA hands the URL to the OS/browser. On failure the snackbar
reads **"Couldn't open this link"**.

#### 9.4 How bundles are priced and grouped

A bundle is a **group of module ids sold together at a set price** — the
installment plan for a cohort course. Grouping is entirely `moduleIds`; a module
belongs to a bundle when that bundle's `moduleIds` contains its id.

Course detail uses bundles for exactly two things:

1. **`hasFreeOption`** — `course.isFree || bundles.any(b => b.priceValue == 0)`.
   A priced course with a Rs. 0 first installment advertises "Free" / "Enroll for
   free" on the bar, because there *is* a way in at no cost.
2. **Passing the list to the payment-method sheet**, which renders the
   purchasable options.

Display rules for a bundle option:

- Title: `title` when non-blank, else **`"Installment {order + 1}"`**.
- Price: `priceValue`; `pricePaidValue` may differ from `price` after a coupon or
  a price change, so show what was actually paid on an owned bundle.
- Owned (`isUnlocked || purchasedAt != null`) → show as owned, do not offer to
  sell it again.
- Partially owned (`ownedModuleIds` non-empty but shorter than `moduleIds`, and
  not owned outright — a whole-course purchase overlapping a part-bought bundle
  can produce this) → **stays selectable**; it is still worth buying.
- A missing `isUnlocked` means **not owned**: wrongly marking a bundle owned
  would strand the student with no way to buy it.

Ordering: by `order` as the server sends it; nothing client-side re-sorts.

---

### 10. Sections and lessons sub-pages

These three screens are a **second, older path** into the curriculum. They are
routed and functional but have **no live entry point** from the course page — the
course-detail curriculum block renders `course.sections` inline instead. Keep
them on the web (deep links exist) but treat the inline curriculum as primary.

#### 10.1 Sections screen — `/courses/:courseId/sections`

App bar title **"Course content"**. Standard screen wrapper with 16 px
horizontal screen padding and pull-to-refresh (which re-fetches **with the active
search term**, so a refresh never silently drops the user's filter).

- A search field at the top (16 px vertical padding) with a magnifier prefix and
  the hint **"Search sections"**.
- Typing: `SectionsCubit.onQueryChanged` emits `loading` immediately, then
  debounces **400 ms** before fetching. A response whose query no longer matches
  the current one is **dropped** (stale-response guard).
- States: centred spinner (`loading`) → error view with Try again (`failure`) →
  list or the empty text **"No sections found."** (`success`).
- Rows: a `ListTile` with zero content padding, a 16 px-radius
  `surfaceContainerHigh` circle avatar containing the **1-based index** (not the
  section `order`), the title, `"{lessonsCount} lessons"` as the subtitle when
  `lessonsCount != null`, and a chevron. 1 px dividers between rows.
- Tap → `/courses/{courseId}/sections/{sectionId}`.
- **No pagination** — `page=1, limit=10` only. Section 11 onward is unreachable.

#### 10.2 Section detail — `/courses/:courseId/sections/:sectionId`

Two requests, issued together: `GET /courses/:courseId/sections/:id` for the
header and `GET /sections/:sectionId/lessons` for the list.

**Both must succeed.** Unlike course detail, a failure in *either* renders the
full-screen error view — the section result is checked first, then the lessons
result, and the first failure wins. There is no partial render.

Layout (bare app bar, pull-to-refresh, bottom padding 32):

- Title in `headlineSmall` weight 700.
- `description` when non-null: 8 px gap, `bodyMedium`/`onSurfaceVariant`. **Not
  HTML-stripped** — markup would show through.
- 24 px gap.
- Empty lessons → **"No lessons in this section yet."**
- Otherwise one `ListTile` per lesson: leading icon is `play_circle_outline` in
  brand pink when `isFreePreview`, otherwise `lock_outline` in
  `onSurfaceVariant`; the title; the subtitle **"Free preview"** only for
  previews; a chevron. Tap → `/sections/{sectionId}/lessons/{lessonId}`.
- **Note the gate here is `isFreePreview`, not a `videoUrl`** — this thinner
  lesson shape has no URL to check, so an enrolled student's paid lessons still
  draw a padlock. They are still tappable, and the lesson-detail call is what
  actually resolves access.
- **No pagination** — first 10 lessons only.

#### 10.3 Lesson detail — `/sections/:sectionId/lessons/:lessonId`

Bare app bar, pull-to-refresh, bottom padding 32.

- Title in `headlineSmall` weight 700, then a 24 px gap.
- **When `isLocked`** (`!isFreePreview && videoUrl == null && content == null`):
  a bordered notice card (`surfaceContainerLow`, `outlineVariant` border,
  radius 4, 16 px padding) with a centred 32 px padlock, 8 px, and the centred
  text **"Enroll in this course to unlock this lesson."**
- Otherwise:
  - when `videoUrl != null`: a 16:9 `surfaceContainerHigh` box (radius 4) with a
    56 px `play_circle_fill` glyph. **Tapping it shows the snackbar
    "Video playback coming soon" — it does not play anything.** (The app *does*
    have a working player, used by the curriculum block and the module cards; this
    screen simply was never wired to it.)
  - when `content != null`: 24 px gap, then the content as **plain `bodyMedium`
    text** — HTML markup is rendered literally.

Two edge cases to handle better on the web:

- An **unlocked** lesson (enrolled) that carries neither `videoUrl` nor `content`
  renders an **empty page** — not the locked notice, because `isFreePreview` may
  be false while both content fields are legitimately empty… actually
  `isLocked` is true in that case, so it shows the enrol notice **to a student who
  is already enrolled**. Prefer deriving locked-ness from the server's `403`
  rather than from field emptiness.
- A **free-preview** lesson with neither field renders a title and nothing else.

---

### 11. Reviews

#### 11.1 Reviews list screen — `/courses/:courseId/reviews[?rating=N]`

App bar title **"Reviews"**. Standard wrapper, pull-to-refresh that **preserves
the active star filter** (`retry()` re-fetches under `state.selectedRating`, so
pulling on a "4★ only" view does not reset it to All).

Filter chips: a 40 px-tall horizontal scroller of `ChoiceChip`s — **"All"**, then
**"5★", "4★", "3★", "2★", "1★"** in that order, 8 px apart. Selecting one calls
`filterByRating(value)`, which **re-fetches from the server** (`?rating=N`); the
filtering is not client-side. 16 px gap below the chips.

Body states:

| State | Render |
|---|---|
| `loading` | Centred spinner. The previously loaded reviews stay in state but are not shown |
| `failure` | `AppErrorView` with Try again. Previously loaded reviews stay in state but are not shown |
| `success`, empty | The literal text **"No reviews yet."**, centred and scrollable so pull-to-refresh still answers a drag |
| `success`, non-empty | `ListView.separated` with 1 px dividers, one `ReviewTile` per review |

Opening with `?rating=4` loads already filtered (the course-detail histogram
deep-links "show me the 4-star reviews" straight into this screen).

**No pagination.** `limit` is 10 and nothing requests page 2 — so a course with
200 reviews shows 10. Fix this on the web (see §16).

#### 11.2 Review tile

8 px vertical padding. Row one: five 16 px stars (`star_rounded` up to `rating`,
`star_border_rounded` after) in `#E59819`, then — when `studentName != null` —
8 px and the name in `labelLarge` weight 700. Row two, when `comment != null`:
4 px gap and the comment in `bodyMedium`/`onSurfaceVariant`.

**No date, no avatar, no "helpful" control, no per-review edit affordance**, even
though `createdAt` is parsed. A web build should show the date — it is already in
the payload.

#### 11.3 The star input

A centred row of five tappable stars, default **40 px**, 4 px padding each,
`InkResponse` radius `size * 0.6`. Filled stars use `#E59819`; unfilled use
`onSurfaceVariant @ 55 %`. Each star is a semantic button labelled
`"{n} star"` / `"{n} stars"` with `selected` set when `n <= rating`. Disabled
(no tap) while a request is in flight. `rating == 0` means nothing picked.

#### 11.4 Write-review sheet

Opened from `RateCourseButton`. Chrome: a modal bottom sheet with a Material drag
handle, `surface` background, 24 px top corner radius, and the title
**"Rate this course"**.

Contents, top to bottom:

1. The course title when supplied — centred, `bodyMedium`/`onSurfaceVariant`,
   max 2 lines with an ellipsis. 16 px gap.
2. The 40 px star input.
3. 8 px, then the centred rating label in `titleSmall` weight 700 —
   `onSurfaceVariant` at 0, `#B4690E` otherwise:

   | Rating | Label |
   |---|---|
   | 0 | `Tap a star to rate` |
   | 1 | `Awful — not what I expected` |
   | 2 | `Poor — needs work` |
   | 3 | `Average — could be better` |
   | 4 | `Good — worth taking` |
   | 5 | `Amazing — loved it` |

4. 24 px, then the comment field: multiline, **5 lines**, hint
   **"Tell other students what this course was like (optional)"**, hard-limited
   to **1000 characters** by an input formatter (typing stops; there is no
   counter and no error). Disabled while busy.
5. The last failure's `displayMessage` inline in the error colour
   (`bodySmall`), 8 px above the button, when present. **The form stays
   editable** — a failed submit does not clear what was typed.
6. 16 px, then the primary button: **"Submit review"** for a new review,
   **"Update review"** when editing. Disabled unless `rating > 0` **and** the
   status is `ready`. Shows its own loading state while submitting.
7. When editing: 4 px, then a **"Delete review"** text button in the error
   colour, disabled while busy.

Delete confirmation dialog: title **"Delete review?"**, body
**"Your rating and comment will be removed from this course."**, actions
**"Cancel"** and **"Delete"** (the latter in the error colour). Nothing happens
until Delete is confirmed.

On `saved` or `deleted` the sheet pops with that result. The **caller** — not the
sheet — then shows the confirmation and refreshes, so the wording cannot drift
between entry points:

- deleted → `"Your review was deleted."`
- saved → `"Thanks for rating this course!"`
- then `onChanged()` runs (on course detail: `CourseDetailCubit.retry()`, because
  the average, the histogram and the review list all move).

Dismissing the sheet without changing anything resolves to `null` — no snackbar,
no refresh.

#### 11.5 Write-review state machine

```
loading   -> the "do I already have a review?" lookup is in flight
             UI: a 180 px-tall box with a centred spinner. Nothing else renders
ready     -> the form is editable
submitting-> a create / edit / delete request is in flight (button shows loading,
             stars and the comment box are disabled)
saved     -> created or edited; the sheet pops with `saved`
deleted   -> deleted; the sheet pops with `deleted`
```

`load(courseId)`:

```
emit(loading)
GET /courses/:courseId/reviews?page=1&limit=100
  success -> mine := first review whose studentId == AuthUser.id
             emit(ready, existing: mine,
                  rating: mine?.rating ?? 0, comment: mine?.comment ?? "")
  failure -> emit(ready)            // blank but usable form, NOT an error state
```

`submit()`:

```
guard: courseId != null && rating > 0 && status == ready
emit(submitting, clearFailure)
existing == null ? POST  /courses/:c/reviews        {rating, comment?}
                 : PATCH /courses/:c/reviews/:id    {rating, comment}
  success -> emit(saved, existing: response, rating: response.rating)
  failure -> emit(ready, failure)   // back to `ready`, not a failure state, so
                                    // a retry doesn't cost the student their comment
```

`deleteReview()`:

```
guard: courseId != null && existing != null && !isBusy
emit(submitting, clearFailure)
DELETE /courses/:c/reviews/:id
  success -> emit(deleted, existing: null)
  failure -> emit(ready, failure)
```

The comment box is seeded from the loaded review **in the state listener, not in
build** — doing it in build would overwrite the student's later keystrokes. It is
only seeded when the box is still empty.

#### 11.6 One review per course, enrolled only, and the hole

Rules: the write endpoints require an enrolment (`403` otherwise) and permit one
review per course; a duplicate comes back as `400` or `409` (the two docs
disagree — handle both).

**There is no way to ask the backend "did I already review this?"** There is no
`GET …/reviews/mine`, and the course preview carries no `myReview`. As a stopgap
the sheet fetches `GET /courses/:id/reviews?page=1&limit=100` and matches
`review.student.id` (stringified) against the signed-in `AuthUser.id`.

Why 100: it pages the review list far enough to cover a realistically sized
course — the student's own review is somewhere in it or nowhere at all.

The hole this cannot close:

- The list is the **published** reviews. A review the admin has **not published**
  is invisible to the scan.
- So the student is offered a **blank form**, fills it in, and the `POST` comes
  back as a duplicate. The error is surfaced inline (the body's `message`), the
  form stays editable, and there is nothing useful they can do — the sheet cannot
  offer "edit your existing review" because it does not know the review's id.
- Same failure mode past review #100 on a course with more than 100 published
  reviews.
- A failed lookup lands on a blank form too (deliberately — blocking the whole
  sheet on it would be worse), with the same duplicate risk.

**Ask the backend for `myReview` on `GET /courses/:id/preview`.** One nullable
field removes the extra request and closes the hole; `load()` then reads it and
the scan can go.

#### 11.7 Rate-course entry points

| Entry point | Condition | Variant |
|---|---|---|
| Course detail, inside "Student feedback" | `state.hasPurchased` | Full-width outlined button **"Rate this course"** with a 20 px star-outline icon. `onChanged` = reload the course page |
| My Learning enrollment card | `enrollment.isCompleted && courseId != null`, right-aligned on its own line under the access badge | Dense text button: a 14 px star-outline glyph, 2 px, then **"Rate"** in `labelSmall` weight 700. Hand-rolled spacing rather than an icon-button, because the default 8 px icon gap costs the "Full access" badge beside it characters it cannot spare. `onChanged` = the caller's review-changed handler |

Both funnel through the same `open()` helper, so the confirmation copy and the
refresh cannot drift.

---

### 12. Announcements

Screen `/courses/:courseId/announcements` — routed, **no live entry point**
(the course-detail nav card is commented out).

- App bar title **"Announcements"**. Standard wrapper, pull-to-refresh
  (`retry()` re-fetches with the course id the cubit already holds).
- `AnnouncementsCubit`: `loading → success | failure`; `retry()` re-runs `load`.
  A single request, no pagination, no filters.
- States: centred spinner → error view with Try again → the empty text
  **"No announcements yet."** (scrollable, so the pull still answers a drag on an
  empty board — the state a student most wants to retry) → a
  `ListView.separated` with **16 px** gaps.
- Tile: a full-width card — `surfaceContainerLow` fill, `outlineVariant` border,
  radius 4, 16 px padding — with the `title` in `titleSmall` weight 700, a 4 px
  gap, and the `body` in `bodyMedium`.
- **The body is rendered as plain text** — no HTML stripping, unlike the course
  description. If the backend sends markup, it will show through. A web build
  should sanitise-and-render it.
- `createdAt` is parsed but **not displayed**. Show it on the web; an
  announcement without a date is hard to act on.
- No read/unread state, no tap target, no deep link into a single announcement.

Distinct from `/modules/:moduleId/announcements` (per-class announcements in the
player) and from `ModuleType.notification` slot cards. Three separate
announcement channels exist; do not conflate them.

---

### 13. Resources

Screen `/courses/:courseId/resources` — routed, **no live entry point**.

- App bar title **"Resources"**. Standard wrapper, pull-to-refresh.
- `ResourcesCubit`: `loading → success | failure`; one request, no pagination.
- States: centred spinner → error view with Try again → the empty text
  **"No resources yet."** → a `ListView.separated` with **1 px dividers**.
- Tile: a zero-padding `ListTile`.
  - `locked = !isFree && fileUrl == null`.
  - Locked: `lock_outline` in `onSurfaceVariant`, the title, the subtitle
    **"Purchase the course to unlock"**, and **no tap handler**.
  - Unlocked: `file_download_outlined` in brand pink, the title, no subtitle,
    and a tap that shows the snackbar **"Download coming soon"** —
    **nothing is downloaded or opened.** `fileUrl` is parsed and never used.
- File types: the app parses no `type` field at all, so every row gets the same
  generic icon. The server does send `type ∈ text | image | video | pdf | link |
  assignment` plus `scope ∈ course | section | student` and a `files[]` array
  (`docs/payment_api_2.md`); a web build should read them and pick an icon,
  render a real download/open link for `fileUrl`/`url`, and open `link`-type
  resources in a new tab.
- `GET /resources/:id` exists (section-scope → section access; otherwise
  full-course access; else `403`) and is **never called** — the list carries
  everything the tile shows.
- Access: enrolled-only. A signed-in non-enrolled caller gets `403`
  (`"You must be enrolled in this course to access its resources"`), which maps
  to the "Session expired" error view — **misleading copy for a permissions
  problem**. A guest gets `401`, same view. Neither gets a login/enrol gate.
  Fix both on the web.

> Per `docs/payment_api_2.md`, a resource's own `isFree` flag **no longer grants
> access** server-side — reads are gated purely by section / full-course access,
> with an exception for resources under an `isFree` **section**. The client's
> `locked` heuristic (`!isFree && fileUrl == null`) therefore only approximates
> the server's answer; trust the `403`.

---

### 14. Promo and ad slots on this page

Two different things share this page, and they must not be merged:

1. **The course's own promo slot cards** — `promoModules` from
   `/courses/:id/modules`, rendered between "What you'll learn" and the inline ad
   slot. Authored by the course's admin. See [§9](#9-modules-and-bundles).
2. **Paid third-party placement** — three `AdvertisementStrip` slots from the
   separate `/advertisements` inventory.

Ad slot rules relevant to this page (the inventory itself is specified in the
advertisements sibling doc):

| Slot | Position | `maxAds` |
|---|---|---|
| `top` | Below the title / subtitle / bestseller badge / rating / created-by / meta / sale line — **and above "What you'll learn"** | 2, or **1** when `promoModules` is non-empty |
| `inline` | After the course's own promo cards, above the curriculum. **Unplaced ads (`placement: unknown`) land here** | same |
| `bottom` | After "Student feedback", before the trailing 24 px gap | same |

- The allowance halves as soon as the course is promoting something itself: the
  page already renders the course's own slot cards, and letting each of three ad
  slots show a carousel on top of those turns a product page into a billboard.
- A strip renders **nothing** — no skeleton, no error card, no retry — when it is
  empty, loading or failed. It is the one section in the app with no loading or
  error state: a missing course rail is the user's problem, a missing ad is only
  the advertiser's.
- Its top padding (24 px) applies **only when there are ads to draw**, so an
  empty slot leaves no gap behind it.
- A course page asks the server for `?screen=course-detail` **in addition to**
  reading the shared unfiltered inventory, and both halves are throttled (10 min)
  — the three slots on one page share one pair of requests, and the next course
  page costs none. Pull-to-refresh forces both.
- `courseId` on a course page **filters**: a `courseId: null` ad shows on every
  course, a pinned one only on its own. On every other screen `courseId` is only
  the ad's *destination*.
- Paid placement is always labelled "Sponsored".

---

### 15. State machines, consolidated

#### Course detail

```
                 ┌──────────────────────────────────────────┐
  mount ───► loading ──(preview OK)──► success ◄─┐         │
                 │                        │       │ retry() │
                 └──(preview fails)──► failure ───┘         │
                                          │                 │
             pull-to-refresh / Try again ─┘                 │
                                                             │
  success is also re-entered by: checkout enrolled/unlocked, │
  manual submitted/enrolled, write-review saved/deleted ─────┘
```

- `related` / `modules` / `bundles` failures never leave `success`; they just
  empty their section.
- `respondToOffer` mutates `state.modules` in place (no status change).
- Refresh from the success layout also forces an ad re-check.

#### Reviews

```
loading ──► success (with or without items)
   │  ▲          │
   │  └──────────┤ filterByRating(n) / retry()  → back to loading
   └──► failure ─┘
```

`selectedRating` survives every transition. `reviews` is carried through
`loading` and `failure` in state but is not rendered in those states.

#### Sections / section detail / lesson detail / announcements / resources

All identical three-state machines: `loading → success | failure`, with
`retry()` re-running the original load using ids the cubit stored. `success`
splits into an empty variant with its own copy. Sections additionally carries a
debounced `query`.

#### Write review

See [§11.5](#115-write-review-state-machine).

---

### 16. Edge cases and traps the web build must obey

Verified against the code. Each one is a deliberate decision that a reimplementer
will otherwise "fix" back into a bug.

1. **Only the preview call is fatal.** `related`, `modules` and `bundles`
   failures collapse to empty lists. Do not show three error cards on a page
   whose main content loaded fine.

2. **Access comes from `myEnrollmentStatus`, never from a second lookup.** It
   distinguishes a gateway-pending payment from one awaiting manual review — two
   states that need different CTAs and different copy, and neither of which may
   re-open checkout.

3. **`isPendingVerification` must not trigger any request.** There is no gateway
   to poll; only an admin resolves it. Re-fetching teaches the student nothing.

4. **`isPaymentPending` re-fetches instead of re-checking out.** A fresh intent
   would `409` against the still-pending order.

5. **A lesson is playable iff the server sent a `videoUrl`.** Never infer it from
   `isFreePreview`, from `hasPurchased`, or from the sign-in state. The server
   strips the URL from anything the caller may not watch.

6. **`isUnlocked` defaults to `true` on modules but `false` on bundles**, and both
   defaults are correct: a missing module flag should not lock content the server
   didn't say was locked, while a missing bundle flag must keep the bundle
   purchasable (wrongly marking it owned strands the student).

7. **Never take `isUnlocked` from a module *detail* response.** It isn't sent
   there, and the parser's `true` default would unlock every locked class the
   student opened.

8. **A module detail payload that omits `type` parses as `regular`.** Only a real
   slot type from detail may override a list row's type, or a slot card becomes a
   phantom class.

9. **An unknown `ModuleType` is a card, not a class.** Guessing "class" mints a
   bogus day tab and fires content requests at a module that has none.

10. **`notification` slot cards are excluded from the public course page.** They
    are in-class chatter, they arrive `isUnlocked: false`, and that stamped
    "Unlocks with your enrollment" on the card even for enrolled students.

11. **`ModuleType.ad` is not advertising.** It is a course-authored slot card in
    the course's own feed. The `/advertisements` inventory is separate.

12. **`ctaUrl` and `choices` are only honoured on their own layout.** The backend
    stores whatever it is sent, including fields the layout doesn't use, so
    reading `ctaUrl` on a `choices` card surfaces a stray link. An unset CTA
    arrives as `""` as often as `null`.

13. **An unrecognised `layout` renders as `info`** — copy with no controls is the
    one layout that cannot misfire.

14. **A `payment` slot card's type beats its layout.** An admin who marked a
    module `payment` has said what it is for, whatever they picked in the layout
    dropdown.

15. **`joinClassUrl` / `recordedClassUrl` arrive as `""` when unpublished.** Read
    them through the null-if-empty accessors; never hand `""` to a browser.

16. **Read a module's schedule through `startsAt`/`endsAt`** (`liveStartedAt ??
    startTime`, `liveEndedAt ?? endTime`) — a finished class can carry
    `liveEndedAt` with no `endTime`.

17. **A `payment` card with no `onPay` and no link renders nothing** — not an
    empty panel. On course detail `onPay` is always null, because buying happens
    at the pinned CTA and a second entry point would be two buttons for one
    purchase.

18. **A choices card freezes after one answer**, and the picked choice is
    remembered only locally — the payload says *whether*, never *what*.

19. **The platform purchase check comes after the free-course branch.** A free
    enrollment must still work where selling is blocked.

20. **`hasFreeOption` includes a Rs. 0 bundle.** A priced course with a free first
    installment advertises "Free" / "Enroll for free", with paid options one tap
    away.

21. **A course whose prices fail to parse advertises "Free".** `displayPrice ==
    null` falls into the same branch as a genuinely free course. Validate prices
    server-side rather than relying on the client here.

22. **`subtitle` and friends use first-non-blank, not `??`.** `"subtitle": ""`
    beside a populated `shortDescription` must not win.

23. **The "Created by" teacher fallback only applies when `instructors` is
    `null`** — an empty `instructors: []` array hides the line even though
    `teacher` is present. Arguably a bug; match it or fix it deliberately.

24. **The curriculum block never hides.** With no sections it shows the heading
    plus "The curriculum will appear here soon." Every *other* optional block on
    the page hides completely, heading included.

25. **Put a self-hiding section's gap inside it.** `AdvertisementStrip`'s 24 px
    top padding applies only when it draws. A sibling gap written next to a
    collapsible section outlives the section and leaves dead space.

26. **The rating histogram renders its numbers as percentages** (`"{round(v)}%"`,
    bar = `v/100`), but `docs/payment_api_2.md` documents `ratingBreakdown` as
    raw **counts** (`{"1":2,…,"5":73}` summing to `reviewsCount: 128`), while
    `CLAUDE.md` documents percentages summing to 100. **One of the two is wrong
    and the page would print "73%" for 73 reviews.** On the web, normalise:
    divide each value by the sum of all five and multiply by 100 when the sum
    exceeds 100 — or settle the contract with the backend first. Marked
    **UNVERIFIED**.

27. **The histogram always draws all five rows**, using `0` for missing stars, in
    fixed 5→1 order. A 0 % row is inert (nothing to tap through to) — the missing
    ink says so.

28. **"See all reviews" is deliberately not brand pink and not bold.** Beside the
    outlined Rate button and the pinned pink CTA, a third pink control reads as a
    twin.

29. **The Rate button needs `hasPurchased`**, and the "Student feedback" section
    shows for an unrated course **only** to a buyer — it is the only place the
    first rating can be left.

30. **The percentage column is 46 px wide.** At 34 px it wrapped the percent sign
    onto a second line at large text scales and pushed the row out of its slot.

31. **On `POST`, omit `comment` when empty; on `PATCH`, always send it.** An
    emptied box on a PATCH means "remove my comment".

32. **Stringify `review.student.id` before comparing it to the user id** — the
    backend sends an int, the session id is a string.

33. **Match the nested `student`/`user` object as a loose map.** A cached or
      re-spread body arrives as `Map<dynamic, dynamic>` and would silently parse
      as no student at all.

34. **A failed "is this mine?" lookup lands on a usable blank form**, not an
    error — and accepts the duplicate-POST risk that comes with it.

35. **A failed review submit returns the form to `ready`, keeping the typed
    text.** Never reset to a failure state that discards the comment.

36. **The confirmation snackbar and the refresh fire from the caller, after the
    sheet pops** — firing them inside the sheet races the pop and gets swallowed.

37. **Pull-to-refresh must preserve filters**: the reviews screen keeps its star
    filter, the sections screen keeps its search term.

38. **Debounce section search at 400 ms and drop stale responses** by comparing
    the in-flight query against the current one.

39. **`?rating=` outside 1–5 is ignored, not an error.** The filter is a
    convenience, not the route.

40. **`parseJsonList` treats an unexpected envelope as an empty list, not an
    error.** A backend that renames `data` produces a silently empty page. Prefer
    a strict parse plus an explicit error on the web.

41. **Every list endpoint here is capped at the first page.** Reviews (10),
    sections (10) and lessons (10) have no pagination UI; announcements and
    resources send no paging params at all and take whatever the server's default
    page returns. **Implement real pagination on the web** — this is the most
    user-visible gap in the whole area.

42. **Several affordances are placeholders**, and shipping them as-is on the web
    would be a regression: the hero play button (`"Preview coming soon"` /
    `"No preview available"`), share (`"Sharing coming soon"`), resource download
    (`"Download coming soon"`), and lesson-detail video playback
    (`"Video playback coming soon"`). `promotionalVideo` and `ResourceModel.fileUrl`
    are both parsed and both unused.

43. **Announcements and Resources have no live entry point** — the "Explore" nav
    cards on course detail are commented out. A web build should link them
    (gated: reviews/announcements/resources were originally intended to unlock on
    purchase, with a locked placeholder otherwise).

44. **A `403` for "not enrolled" maps to "Session expired / Your session has
    expired. Please sign in again."** That is wrong copy for a permissions
    problem. Split `401` from `403` on the web and write a real gate: for a guest,
    a sign-in prompt; for a signed-in non-buyer, an enrol prompt.

45. **`isLoggedIn` is a snapshot from load time.** Signing in elsewhere while the
    page is open leaves the CTA on its guest branch until a reload. On the web,
    subscribe to session changes instead.

---

### 17. Backend gaps

Ordered by how much they cost the page.

#### 17.1 Blocking or user-visible

| Gap | Effect today | Ask |
|---|---|---|
| **No `myReview` on `GET /courses/:id/preview`** | The write sheet must scan `reviews?limit=100` and match on `student.id`. An unpublished review is invisible → blank form → duplicate `POST` the student cannot resolve. Also breaks past 100 reviews | Add a nullable `myReview` object (or at least `myReviewId`) to the preview response. `load()` reads it and the whole scan disappears |
| **`ratingDistribution` / `ratingBreakdown`: counts or percentages?** Docs disagree | The page prints the raw value with a `%` sign and fills the bar at `value/100`. If the server sends counts, "73 reviews" renders as "73%" | Settle it. Percentages summing to 100 are what the UI wants; otherwise send `ratingsCount` alongside so the client can normalise |
| **`sections[]` on the preview may carry only `id`/`slug`/`title`** (`docs/student_api.md` §5 example; `CLAUDE.md` §7) | No `lessons`, so the curriculum block shows "0 lessons" per section and expands to nothing — the page's biggest content area is empty | Embed `lessons[]` on every section of the preview, each with `{id, title, type, videoDuration, isFreePreview, order}` (plus `videoUrl` for anything the caller may watch) |
| **`docs/payment_api_2.md` states the preview deliberately withholds `videoUrl` for *every* lesson, including free previews** | Then *every* curriculum row is locked and inert, including the ones marked "Preview" — a preview the student cannot preview | Send `videoUrl` for lessons the caller is entitled to (free previews and lessons in `isFree` sections), exactly as the model already expects |
| **No pagination anywhere in this area's UI** | Reviews, sections and lessons stop at 10 | Client work, but confirm `hasMore` is returned on all five list endpoints (`/advertisements` notably omits `total`) |
| **`GET /instructors/:id` returns no `id`, `name` or `image`** (verified live) | The profile screen has to merge onto a seed passed from the course page; a deep link shows a name (from `courses[0].teacher`) and no photo | Send `id`, `name` and `image`. Then the seed is purely a speed optimisation |
| **`startHour` / `endHour` are missing from the documented list shape** (`/courses`, `/courses/recommended`, `/wishlist`, `/enrollments`) | The class-time pill on cards depends on them; they are needed on list endpoints too, not only detail | Document and send them on every course-bearing list |

#### 17.2 Fields the page is built for that may not be sent

Every one of these hides its section when absent, so nothing breaks — but the
page is thin without them. Accepted aliases in
[§5.1](#51-coursemodel).

`subtitle`, `ratingsCount`, `studentsCount`, `updatedAt`, `language`,
`captions`, `discountEndsAt`, `whatYouWillLearn`, `requirements`,
`lecturesCount` (parsed, never rendered), `totalDurationMinutes`,
`articlesCount`, `resourcesCount`, `hasCertificate`, `instructors[]` (rich),
`ratingDistribution`, `durationValue` / `durationUnit` (null on every course
today, so the date span is what actually renders).

#### 17.3 Contradictions between the docs and the code

| Item | `docs/student_api.md` | `docs/payment_api_2.md` | The app |
|---|---|---|---|
| Course detail path | `GET /courses/:id` | `GET /courses/:id` ("the whole preview in one response") | **`GET /courses/:id/preview`** — treat this as canonical |
| Standalone review list | `GET /courses/:courseId/reviews` exists | "There are **no** standalone `:id/sections`, `:id/reviews` or `:id/resources` routes" | Calls all three. `CLAUDE.md` confirms reviews and resources work live |
| Duplicate review | `409` | `400` | Handles either as a generic server error |
| Reviews on the detail payload | not mentioned | embedded as `reviews[]` | **Not parsed** — `CourseModel` has no `reviews` field. If the preview really does embed them, the reviews screen's first request is redundant |

#### 17.4 Endpoints declared but never called

`GET /courses/:id` (plain), `GET /courses/:courseId/reviews/:id`,
`GET /resources/:id`, and the alias builders `courseSection`, `sectionLesson`.
`GET /courses/:id/curriculum` is called only by the player, never by course
detail.

---

### 18. Web-specific additions

The web build is the commercial surface. Beyond parity:

1. **Selling.** The app cannot offer a paid enrolment on iOS/macOS at all
   (`inAppPurchasesAvailable == false`, CTA degrades to
   `"This course isn't available for enrolment in the app right now."`). The web
   has no such constraint: implement the full eSewa / Khalti / manual-QR flow and
   the bundle picker unconditionally. Note that the app deliberately **does not**
   tell the user "buy it on our website" — guideline 3.1.3(a) bars that steer —
   so that copy must not leak back into any app-facing string.
2. **Real media.** Wire the hero to `promotionalVideo`, the lesson-detail screen
   to the same player the curriculum block uses, and resource rows to
   `fileUrl`/`url` (download for files, new tab for `link` type).
3. **Render HTML properly** (sanitised) for `description`, `whatYouWillLearn`,
   `requirements`, announcement bodies, lesson `content` and section
   descriptions — keeping the "flattens to blank ⇒ hide the block" rule.
4. **SEO and sharing.** `slug` is on every payload: serve `/courses/:slug` with a
   canonical link, emit `Course`/`AggregateRating`/`Offer` structured data from
   `avgRating`, `ratingsCount`, `price`/`discountedPrice`, `discountEndsAt`, and
   render real Open Graph tags. Server-render the preview payload — it is
   optional-auth, so the guest view is fully cacheable.
5. **Pagination and sorting on reviews**, plus the review date (already in the
   payload) and a visible character counter on the 1000-character comment box.
6. **Proper gates.** Split `401` from `403`: a guest sees a sign-in prompt, a
   signed-in non-buyer sees an enrol prompt. Restore the "Explore" links to
   Reviews / Announcements / Resources with a locked state for non-buyers, which
   is what the commented-out block on course detail was for.
7. **Live session state** instead of the load-time `isLoggedIn` snapshot.
8. **Responsive layout.** The app's single 375 px-wide column becomes, on a wide
   viewport, a two-column layout with the price/CTA card sticky in the right rail
   — the pinned bottom bar is a phone affordance. Keep the section order and every
   visibility condition from [§7](#7-the-course-detail-page-top-to-bottom) intact.

#### Design tokens used by this page

| Token | Value |
|---|---|
| Brand primary (pink) | `#E91E64` |
| Rating stars | `#E59819` |
| Rating text / big average | `#B4690E` |
| Bestseller badge | bg `#ECEB98`, text `#3D3C0A` |
| Card hairline border | `#D1D7DC` |
| Success (Enrolled / Free) | `#006C45` |
| Glass-button icon | `#1C1D1F` |
| Hero gradient | transparent → `#66000000`, stops `0.6 → 1.0` |
| Spacing scale | `4 / 8 / 16 / 24 / 32` |
| Radius — interactive surfaces | `4` (cards, buttons, chips, tags, fields) |
| Radius — instructor & slot cards | `8` (`radius + 4`) |
| Radius — media | `0` (square thumbnails, Udemy-style) |
| Radius — bottom sheets | `24` top corners |
| Fonts | Inter for all UI/body; Lora (serif) only on `display*` — which on this page means the big rating average |
| Entrance reveal | 400 ms fade + 12 px slide-up, `easeOutCubic`; hero at 0 ms, sheet at 70 ms; skipped under reduce-motion |
| State cross-fade | 350 ms, 3.5 % slide, `easeOutCubic` in / `easeInCubic` out |
| Section expand/collapse | 200 ms, chevron rotates 180° |
| Reference viewport | 375 × 812 @1× |


---

## Part 4 — Enrolment, Payments, Transactions, Refunds — and Web Checkout

### Scope

This document specifies everything about money in Course Fisher: how a student
gets access to a course (free or paid), every payment method the mobile app
implements end to end, the order (`transaction`) record and its whole lifecycle,
invoices and payment-proof images, the refund request flow and its exact policy
rules, and the precise money-formatting rules. It is written for an implementer
building the **website**, which — unlike the iOS app — is allowed to sell. Every
endpoint path, query parameter, JSON key (including accepted aliases), enum wire
spelling, validation rule, timeout, poll count, and user-visible string below is
transcribed from the Flutter app's source and from `docs/payment_api.md` /
`docs/payment_api_2.md` / `docs/student_api.md`. Where the repo does not answer
something it is marked **UNVERIFIED** and repeated in the backend-questions
section. File paths appear only in parentheses, as provenance; you never need to
open them.

Base URL: `https://api.coursefisher.com` (dev `http://localhost:3000`). All
amounts are Nepali rupees, rendered `Rs.`.

### 1. The three-record model — enrolments, transactions, payments

Money is modelled as **three separate records**, because a course can be free
(no purchase at all), a purchase can fail (no access), and one order can be paid
across several attempts (`docs/payment_api.md`):

```
enrollments      "this student has access to this course"     ← the thing you care about
   ▲
transactions     "an order was placed for X, for amount Y"     ← provider-agnostic, one per purchase
   ▲
payments         "attempt #N to pay that order via <provider>" ← one row per try
```

Consequences the web build must respect:

- **`POST /enrollments/intent` creates the order *and* the first payment
  attempt** in one call. It is always the first call.
- **`POST /payments/:provider/initiate` creates another payment attempt for the
  *same* order.** It does not create an order, so it is useless as a first call
  — it exists only for retries and for resuming an abandoned order.
- **`GET /payments/:provider/status/:providerRef` is the authoritative,
  idempotent verification.** The backend re-checks with the gateway
  server-to-server. Access is never granted by trusting a browser redirect.
- **A free course or a free tier produces an `enrollment` with no
  `transaction` and no `payment` at all.**

There is no "cart". One intent call buys one thing: a whole course, a set of
sections, or one installment bundle.

---

### 2. Endpoint inventory

"App" = the Flutter client actually calls it today. "Doc only" = it appears in
`docs/student_api.md` but nothing in the app calls it. Provenance for the app
column: `lib/core/network/api_endpoints.dart` plus the wallet services.

#### Checkout

| Method | Path | App | Notes |
|---|---|:---:|---|
| `POST` | `/enrollments/intent` | ✅ | Always first. Free short-circuit or paid order + first attempt. |
| `POST` | `/payments/:provider/initiate` | ✅ | **Retry / resume only.** Body `{ "transactionId": <int> }`. |
| `GET` | `/payments/:provider/status/:providerRef` | ✅ | Authoritative, idempotent. Poll this. |
| `GET` | `/payments/:provider/success` | ❌ never | The **gateway's** browser-redirect return URL. Anonymous by design. |
| `GET` | `/payments/:provider/failure` | ❌ never | Same. |
| `GET` | `/settings/payment-qr` | ✅ | The one platform-wide manual-payment QR image. Auth only, no special permission. |
| `POST` | `/transactions/:id/payment-proof` | ✅ | `multipart/form-data`: `file` + `phoneNumber`. |

#### Orders

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/transactions` | ✅ | Query `status`, `courseId`. **The app calls `/transactions`; `docs/student_api.md` documents `/transactions/my`.** See §21. |
| `GET` | `/transactions/:id` | ✅ | 404 if not the caller's. |
| `GET` | `/transactions/:id/invoice` | Doc only | `application/pdf` download. Never called by the app. |
| `POST` | `/transactions/:id/receipt` | Doc only | `multipart/form-data`, single `file`. Rate limited **5 requests / minute**. Never called — the app uses `payment-proof` instead. |
| `GET` | `/transactions/:id/receipt` | Doc only | Returns `{ "url": "…", "expiresAt": 1751520000 }` (unix seconds). Never called. |

#### Refunds

| Method | Path | App | Notes |
|---|---|:---:|---|
| `POST` | `/refunds` | ✅ | `{ transactionId, reason }`, `reason` ≥ 3 chars. |
| `GET` | `/refunds` | ✅ | Query `status`, `page`, `limit` (app sends `limit: 100`). **Not in `docs/student_api.md`.** |
| `GET` | `/refunds/:id` | Wired, no caller | `RefundService.fetchRefund` exists; no UI reaches it. **Not in `docs/student_api.md`.** |

#### Enrolments

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/enrollments/history` | ✅ | "My Learning". Paginated; app sends `page` (1) and `limit` (20). |
| `GET` | `/enrollments/course/:courseId` | ❌ | Documented as returning the enrolment or `null` (not 404). The app instead reads `myEnrollmentStatus` off `GET /courses/:id/preview`. |
| `GET` | `/enrollments/:id` | Wired, no caller | Path constant exists; nothing calls it. |
| `PATCH` | `/enrollments/:id` | ❌ | `{ "status": "cancelled" }` self-service cancel. Never called. |

#### Supporting reads checkout depends on

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/courses/:id/preview` | ✅ | Course detail payload; carries `myEnrollmentStatus` — the app's **sole** source of truth for "have I bought this". |
| `GET` | `/courses/:id/modules/bundles` | ✅ | Installment bundles, caller-scoped ownership. |
| `GET` | `/courses/:id/modules` | ✅ | Cohort modules, each with `isUnlocked`; includes `type: "payment"` paywall slot cards. |

#### Provider tokens

`:provider` is a URL segment, and the three values that appear in the repo are:

| Token | What it is | Where it is used |
|---|---|---|
| `esewa_sdk` | eSewa **Mobile SDK** product. Default in `PaymentService` on every method. | Mobile only. Its own transaction namespace. |
| `esewa` | eSewa **ePay v2 hosted web form**. Documented in `docs/payment_api.md` as "default; only value today" for web. | Web. |
| `manual` | Manual / bank-QR. Passed as `provider: 'manual'` to `intent`; there is no `/payments/manual/*` leg. | Both. |

**Never mix `esewa` and `esewa_sdk` refs.** They are different eSewa products
with separate transaction namespaces; a ref minted by one verified against the
other fails a real payment (`lib/feature/wallet/services/payment_service.dart`).

---

### 3. Auth, conventions, and error shapes

**Auth.** Better Auth, mounted at `/api/auth/*`. Every endpoint in this document
requires `Authorization: Bearer <session-token>` **except** the two gateway
callbacks (`/payments/:provider/success` and `/failure`), which are anonymous
because the gateway's redirect carries no login. `GET /courses/:id/preview` is
optional-auth: a token personalises it (that is where `myEnrollmentStatus` comes
from), and without one the field comes back null.

**Pagination envelope.** List endpoints take `page` (default `1`, min `1`) and
`limit` (default `10`, **max `100`**) and return:

```json
{ "data": [ /* items */ ], "page": 1, "limit": 10, "hasMore": true }
```

The app's list parser accepts either that envelope or a bare JSON array, and
yields `[]` for anything else (`lib/core/network/json_list_parser.dart`) — so a
response shaped unexpectedly renders as "empty", never as an error. Build the
web client the same way.

**Single-object envelopes.** Detail responses are parsed tolerantly too: the
order parser accepts a flat row or `{ "data": {…} }`; the proof-upload parser
accepts a flat row or `{ "transaction": {…} }`; the refund parser accepts a flat
row, `{ "data": {…} }`, or `{ "refund": {…} }`; the `initiate` parser accepts
`{ "payment": {…} }` or a flat body. Mirror this leniency — it is load-bearing,
because the backend is inconsistent about wrapping.

**Error body.**

```json
{ "statusCode": 404, "message": "Course not found", "error": "Not Found" }
```

The app extracts the user-facing message from `message`, else `error`, else
`detail`, and falls back to `Request failed (<status>).`
(`lib/core/network/failure_mapper.dart`). Status mapping used throughout:

| Status | Domain failure | Default user message when the body has none |
|---|---|---|
| `400` / other 4xx / 5xx | server failure, `statusCode` preserved | `Request failed (<code>).` |
| `401` | unauthorized | `Your session has expired. Please sign in again.` |
| `403` **with** a `code` field | server failure (code preserved, so callers can branch) | body's `message` |
| `403` **without** `code` | unauthorized | `Your session has expired. Please sign in again.` |
| `404` | not found | `We couldn't find what you were looking for.` |
| `422` | validation, `errors` map keyed by field | `Please correct the highlighted fields.` |
| connect/send/receive timeout | timeout | `The request timed out. Please try again.` |
| connection error | network | `No internet connection. Please check your network.` |

`409` therefore arrives as a **server failure with `statusCode: 409`**, which is
exactly what the checkout 409-recovery branch tests for (§10).

Validation errors are normalised from `{ "errors": { "reason": ["…"] } }` **or**
`{ "errors": { "reason": "…" } }` into `Map<field, List<String>>`, and the form
shows `errors[field].first` under the field.

**Timeouts.** Connect and receive timeouts are both **3 minutes**
(`lib/config/env/app_config.dart`). Request bodies are validated strictly
server-side: unknown fields are rejected.

**Request bodies are strict**: `docs/student_api.md` states unknown fields are
rejected, so do not send extra keys speculatively.

---

### 4. `POST /enrollments/intent` — the single entry point to checkout

This is the only way a student gains access to anything, free or paid.

#### Request

```jsonc
POST /enrollments/intent
Content-Type: application/json
Authorization: Bearer <token>

{
  "courseId": 42,          // required, int
  "mode": "full",          // "full" (default) | "free" — OMITTED when sectionIds or bundleIds is sent
  "sectionIds": [3, 4],    // optional — section-only (partial) purchase
  "bundleIds": [7],        // optional — installment-bundle purchase
  "couponCode": "WELCOME10", // optional — paid purchases only
  "provider": "esewa_sdk",  // required by the app; "esewa" on web, "manual" for QR
  "image": "https://…",     // documented, optional — payment-proof image URL. App never sends it.
  "remarks": "Paid via eSewa" // documented, optional. App never sends it.
}
```

The app's body builder is mutually exclusive by construction
(`lib/feature/wallet/services/payment_service_impl.dart`):

```
if sectionIds is non-empty   → send "sectionIds",  omit "mode"
else if bundleIds non-empty  → send "bundleIds",   omit "mode"
else                         → send "mode" (default "full")
plus "couponCode" only when non-empty, plus "provider" always
```

Note what the app never actually sends in practice: **no call site passes
`sectionIds`, and no call site passes `mode: "free"`.** The parameters exist on
the service and are wired through, but every live path is either `mode: "full"`
(the default) or `bundleIds: [<one id>]`.

#### Response — the free short-circuit

A wholly-free course (`isFree: true` on the course), or a paid course joined
with `mode: "free"`, returns immediately with **no `payment` object**:

```jsonc
// wholly-free course
{
  "enrollment": {
    "id": 512,
    "accessType": "full",
    "status": "active",
    "courseId": 42,
    "progress": { "totalModules": 11, "completedModules": 0, "progressPercent": 0,
                  "unlockedModules": 11, "hasLockedModules": false },
    "pricePaid": "0.00",
    "enrolledAt": "2026-09-01T04:10:00.000Z",
    "completedAt": null
  },
  "status": "completed",
  "isFree": true
}
```

```jsonc
// free tier on a paid course (mode: "free")
{ "enrollment": { "accessType": "free", "status": "active", "…": "…" },
  "status": "active", "isFree": true }
```

`status` is `"completed"` for a wholly-free course and `"active"` for a
free-tier join.

#### Response — the paid path

```jsonc
{
  "transaction": {
    "id": 3300,
    "status": "pending",
    "courseId": 42,
    "course": { "id": 42, "title": "Flutter From Scratch" },
    "amount": "1125.00",
    "originalAmount": "1500.00",
    "discountAmount": "375.00",
    "createdAt": "2026-09-07T09:14:22.000Z"
  },
  "payment": {                       // ABSENT on the free path, and absent for provider "manual"
    "kind": "sdk",
    "provider": "esewa_sdk",
    "config": {
      "environment": "test",
      "clientId": "JB0BBQ4aD0Uq…",
      "secretId": "BhwIWQQADhIY…",
      "productId": "ESEWA_SDK-3300-9f3ac1b2",
      "productName": "Flutter From Scratch",
      "productPrice": "1125"
    }
  },
  "status": "pending",
  "isFree": false
}
```

#### Field table — `EnrollmentIntentResult`

Provenance: `lib/feature/wallet/models/enrollment_intent_result.dart`.

| Field | Type | Nullable | Default when absent | Meaning / what the UI does |
|---|---|:---:|---|---|
| `status` | string | yes | `""` | `"completed"` (free course) / `"active"` (free tier) / `"pending"` (paid). Informational — branching is on `payment`/`isFree`, not this. |
| `isFree` | bool | yes | `false` | True on both free paths. **This is the branch the manual flow uses**, because manual responses never carry `payment`. |
| `enrollment` | object | yes | `null` | Present on the free path. Parsed only when it is a JSON object. |
| `transaction` | object | yes | `null` | The order. Present on the paid path (all providers). |
| `payment` | object | yes | `null` | Gateway config. **Present for eSewa, absent for `manual`.** |

Two derived branch rules, and they are **not** the same test:

- `requiresPayment == (payment != null)` — the eSewa branch. Used by
  `CheckoutCubit`: no `payment` → already enrolled, done.
- `isFree` — the manual branch. Used by `ManualCheckoutCubit`, because a paid
  manual order legitimately has no `payment` object, so `requiresPayment` would
  wrongly read as "free" for it.

#### Errors

| Code | Meaning |
|---|---|
| `409` | A pending transaction already exists for this course, **or** the caller already has full access, **or** a matching free-tier row exists. The body carries **no `transactionId`** — see §10. |
| `404` | Course not found or unpublished. |
| `400` | `couponCode` or `sectionIds` sent with `mode: "free"` or on a wholly-free course. |

#### What the app does with each outcome

`CheckoutCubit.startCheckout(courseId, {productName, couponCode, bundleIds})`
(`lib/feature/wallet/cubit/checkout_cubit.dart`):

1. Guard: returns immediately if `state.isBusy`.
2. Emit `processing`.
3. Call intent with `provider` defaulted to `esewa_sdk`. Note it **does not
   forward `productName`** to the request — the parameter is accepted and
   unused; the product name comes back from the server inside `payment.config`.
4. On success: `requiresPayment == false` → emit `enrolled`; otherwise stash
   `transaction.id` and open the gateway.
5. On failure: 409 → try the recovery path (§10); anything else → emit
   `failure` carrying the `Failure`.

`ManualCheckoutCubit.startCheckout(courseId, {couponCode, bundleIds})`
(`lib/feature/wallet/cubit/manual_checkout_cubit.dart`):

1. Guard on `isBusy`; emit `processing`.
2. Call intent with `provider: 'manual'`.
3. `isFree` → emit `enrolled`.
4. `transaction == null` (and not free) → emit `failure` with the literal
   message **"Could not start manual checkout. Please try again."**
5. Otherwise → load the order's current state + the QR, then emit
   `awaitingProof`.

---

### 5. Access tiers, and what `mode` actually buys

Access is granted **only** while the enrolment's status is `active` or
`completed`. `cancelled` and `refunded` grant nothing
(`docs/payment_api_2.md`, `docs/student_api.md` §6).

| Tier | How you get it | Lesson content | Resources / assignments | Backing record |
|---|---|---|---|---|
| **Anonymous** (no token) | — | preview only, via `GET /courses/:id` | none — `401` (those routes require auth) | none |
| **Signed in, not enrolled** | log in | preview + any `isFree` section | free sections' resources only; everything else `403` | none |
| **Free tier** | `mode: "free"` on a paid course | free sections + `isFreePreview` lessons | free sections' resources | `enrollments` row, `accessType: "free"` |
| **Partial** | `sectionIds: [...]` | the purchased sections' lessons | those sections' resources | `sectionEnrollments` rows + a `partial` membership row |
| **Full** | `mode: "full"`, or a wholly-free course | the whole course | all course + section resources | `enrollments` row, `accessType: "full"` |

Two server-side checks drive gating:

- **`hasFullCourseAccess`** — a whole-course enrolment with
  `accessType: "full"`. **Free tier does not satisfy this.**
- **`hasSectionAccess`** — the section is `isFree`, **or** the caller has
  full-course access, **or** they bought that section.

#### `mode: "free"` is not a shortcut to full access

This is the single most important thing to carry over to the web build. A **paid**
course joined with `mode: "free"` grants **free-tier** access only: free
sections and preview lessons, and nothing else. Course-level quizzes,
non-free resources, completion, and certificates all require **full** access.
So a locked section reached from a free-tier enrolment leads straight back to a
purchase — the free join does not remove the paywall, it just moves where the
student meets it. Only a **wholly free (Rs. 0)** course grants full access
without a payment.

A free-tier member **can** upgrade: sending a full or partial purchase for the
same course is allowed and, on approval, **upgrades the same enrolment row** to
`accessType: "full"`.

#### The app's own read of "have I bought this"

The app never calls `GET /enrollments/course/:courseId`. It reads
`myEnrollmentStatus` off the course preview payload
(`lib/feature/home/models/course_model.dart`):

| Wire value(s) | Enum | App behaviour |
|---|---|---|
| `"active"` | `active` | Purchased. Content unlocks; CTA becomes "Go to course". |
| `"payment_pending"`, `"paymentPending"` | `paymentPending` | An order exists but is unconfirmed. **Do not unlock.** CTA "Check payment status". |
| `"pending_verification"`, `"pendingVerification"` | `pendingVerification` | A manual proof is with an admin. **Do not unlock.** CTA "Payment under review". |
| anything else, including `null` | `none` | Not bought. Guests always land here. |

Both camelCase and snake_case spellings are accepted; anything unrecognised
degrades to `none` rather than throwing. Derived flags:
`hasPurchased = active`; `isPaymentPending = !hasPurchased && paymentPending`;
`isPendingVerification = !hasPurchased && pendingVerification`.

---

### 6. Payment method A — eSewa

eSewa exists in two forms, and they are separate products.

> **eSewa is currently switched OFF in the app's UI.** The gateway row is
> commented out of the checkout sheet's method list, and manual/QR is the only
> offered method (`lib/feature/wallet/presentation/widgets/payment_method_sheet.dart`).
> Everything behind it — `CheckoutCubit`, `EsewaService`, the SDK dependency,
> the `_PaymentMethod.esewa` branch — is untouched and reachable by
> uncommenting one row. The state machine below is live code and fully tested
> (`test/checkout_cubit_test.dart`); it is just not currently reachable by tap.

#### 6a. eSewa Mobile SDK (`provider: "esewa_sdk"`) — what mobile does

Flow (`lib/feature/wallet/cubit/checkout_cubit.dart`):

```
startCheckout
  → POST /enrollments/intent { courseId, mode|bundleIds, couponCode?, provider: "esewa_sdk" }
  → no `payment`            → status = enrolled                    [free path, done]
  → `payment` present       → stash transaction.id, open native sheet
                            → status = awaitingGateway
  SDK fires onSuccess | onFailure | onCancel  — ALL THREE call confirmPayment()
  → confirmPayment: poll GET /payments/esewa_sdk/status/:providerRef
       accessGranted: true            → status = unlocked
       payment.status == "failed"     → status = paymentFailed  → offer Retry
       still pending after 4 attempts → status = paymentPending → offer "Check again"
  retryPayment
  → POST /payments/esewa_sdk/initiate { transactionId }   [NEVER re-intent]
  → new providerRef, open sheet again → awaitingGateway
```

##### `payment` object — `EsewaSdkPayment`

Provenance: `lib/feature/wallet/models/esewa_sdk_payment.dart`. The SDK fields
live under `config`; a **flattened** body (fields at the top level) is tolerated.

| Field | Path | Type | Default when absent | Notes |
|---|---|---|---|---|
| `provider` | top level | string | `"esewa_sdk"` | The `:provider` segment for status and retry. |
| `environment` | `config` | string | `"test"` | `"test"` or `"live"` — **selects the SDK environment, server-driven, not derived from the build flavour.** Compared case-insensitively against `"live"`; anything else means test. |
| `clientId` | `config` | string | `""` | |
| `secretId` | `config` | string | `""` | |
| `productId` | `config` | string | `""` | **This attempt's `providerRef`** — the value the status poll looks the payment up by. Changes on every retry. |
| `productName` | `config` | string | `""` | Label shown on the eSewa sheet. |
| `productPrice` | `config` | string **or** number, kept as an exact string | `""` | The final payable amount (list price minus coupon), computed **server-side**. |

**The backend owns every value here.** Credentials, environment, the final
`productPrice` and the `productId` all come from the server. Feed them to the
gateway **verbatim** — rounding, reformatting or recomputing the price makes the
server's amount verification fail on a real payment
(`lib/feature/wallet/services/esewa_service.dart`).

##### Status poll — `GET /payments/:provider/status/:providerRef`

```jsonc
GET /payments/esewa_sdk/status/ESEWA_SDK-3300-9f3ac1b2

{
  "providerRef": "ESEWA_SDK-3300-9f3ac1b2",
  "payment": { "status": "completed", "providerTxnId": "000AWEO" },
  "transaction": { "id": 3300, "status": "completed" },
  "accessGranted": true
}
```

| Field | Path | Type | Nullable | Default | Meaning |
|---|---|---|:---:|---|---|
| `providerRef` | top | string | yes | `""` | Echo of the ref polled. |
| `paymentStatus` | `payment.status` | string | yes | `"pending"` | Live gateway result: `completed` / `pending` / `failed`. |
| `accessGranted` | top | bool | yes | `false` | **The only field that unlocks the course.** |
| `providerTxnId` | `payment.providerTxnId` | string | yes | `null` | eSewa's own reference. Logged; not shown to the student. |
| `transactionId` | `transaction.id` | int | yes | `null` | |
| `transactionStatus` | `transaction.status` | string | yes | `null` | Parsed but never read by any UI. |

Derived predicates: `isPending = !accessGranted && paymentStatus == "pending"`;
`isFailed = paymentStatus == "failed"`.

Error: `404` on an unknown `providerRef`.

##### Polling behaviour, exactly

`CheckoutCubit.confirmPayment()`:

- **4 attempts, 3 seconds apart** (`_pollAttempts = 4`,
  `_pollInterval = Duration(seconds: 3)`); the delay is skipped after the last
  attempt, so worst case is 4 requests spanning ~9 s of waiting.
- Re-entrancy guard: returns immediately if `_providerRef` is null **or** the
  state is already `verifying`. It deliberately does **not** bail on the
  broader `isBusy`, because it is called *from* `awaitingGateway` — an earlier
  version did, and the eSewa success callback never reached the verify API, so
  the course never unlocked. That regression is pinned by
  `test/checkout_cubit_test.dart` ("success → confirmPayment verifies from
  awaitingGateway and unlocks").
- `accessGranted: true` → emit `unlocked`, stop.
- `isFailed` → emit `paymentFailed`, stop.
- Still pending → sleep and poll again. **Pending is never treated as a
  failure.**
- If the *poll request itself* keeps failing and the last attempt errors → emit
  `paymentPending` with `message` set to that failure's display message. The
  poll is idempotent, so inviting the student to check again is safe.
- All 4 attempts returned pending → emit `paymentPending` with the literal
  message **"Payment is still processing. Check again in a moment."**

##### Retry

`retryPayment()` requires a stashed `transactionId` and a non-busy state, emits
`processing`, and calls `POST /payments/esewa_sdk/initiate { transactionId }`.
**Never re-call `intent`** — the order is still `pending`, so intent would 409.
`initiate` returns a fresh `payment` object with a **new `productId`/
`providerRef`** and fresh signature.

`initiate` errors: `409` transaction is not `pending`; `403` transaction not
owned by the caller; `404` transaction not found; `400` unknown provider.

##### Mobile-specific wrinkle (not applicable to web, but explains the code)

The vendored `esewa_flutter_sdk` plugin is **unregistered for iOS** in this repo
(its `EsewaSDK.framework` needs a newer Xcode than the build machine has). The
service therefore fails fast on iOS with `onFailure("eSewa SDK is unavailable on
iOS in this build")` rather than letting an un-awaited `MissingPluginException`
land as an unhandled async error — which would have parked `CheckoutCubit` in
`awaitingGateway` forever with no callback ever firing.

There is also a debug-only bypass, `debugOpenEsewaBypassIntent()`, which opens
the native sheet with the test credentials baked into `AppConfig`
(`esewaClientId: "JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R"`,
`esewaSecretId: "BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ=="`, `productPrice: "10"`,
`productId: "debug-<millis>"`). It bypasses the order entirely, so the status
poll will not find a matching payment; it only proves the sheet launches. Its
call site is commented out. **Do not port this to the web.**

#### 6b. eSewa ePay v2 hosted web form (`provider: "esewa"`) — what the web does

`docs/payment_api.md` documents the web shape. `intent` (and `initiate`) return
a **ready-to-submit form**, not an SDK config:

```jsonc
"payment": {
  "provider": "esewa",
  "method": "POST",
  "url": "https://rc-epay.esewa.com.np/api/epay/main/v2/form",
  "fields": {
    "amount": "1125",
    "total_amount": "1125",
    "transaction_uuid": "ESEWA-3300-9f3ac1b2",
    "product_code": "EPAYTEST",
    "success_url": "https://api.coursefisher.com/payments/esewa/success",
    "failure_url": "https://api.coursefisher.com/payments/esewa/failure",
    "signed_field_names": "total_amount,transaction_uuid,product_code",
    "signature": "…"
  }
}
```

Rules:

- **Do not build this form yourself.** Render `<form method="{method}"
  action="{url}">` with one hidden input per `fields` entry and submit it. The
  signature covers exactly the fields named in `signed_field_names`; changing
  any value invalidates it.
- **`payment.fields.transaction_uuid` is your `providerRef`** for the status
  poll. Save it. Also save `transaction.id` for retries.
- The `url` above is the **rc- (sandbox)** host, matching `product_code:
  "EPAYTEST"`. The production host/product code come from the server in the same
  fields — never hardcode either.

The return leg:

1. eSewa redirects the browser to `success_url` / `failure_url`.
2. **The backend** verifies server-to-server against eSewa's Status Check API,
   grants access, and then `302`s onward to the app deep link
   `course_fisher://payment?status=success&txn=3300` (or `status=failure`).
3. Your web return route reads the query parameters — and treats them **only as
   a signal to proceed**, never as proof of access.
4. Confirm with `GET /payments/esewa/status/:transaction_uuid`.

`GET /payments/:provider/success` and `/failure` are the **gateway's** URLs.
Your client must never call them.

#### Common mistakes (from `docs/payment_api.md`, all still true)

- Calling `initiate` first. It only retries an existing order.
- Calling `success`/`failure` from the client.
- Unlocking on the redirect alone. The redirect can be spoofed or incomplete;
  the status check cannot.
- Re-calling `intent` to retry → `409`.
- Sending `couponCode`/`sectionIds` with `mode: "free"` or on a free course → `400`.

---

### 7. Payment method B — manual / bank-QR

The second checkout path, and **the only one currently live in the app**. The
student pays a platform QR code out of band, uploads a screenshot plus the phone
number they paid from, and an admin approves it. There is no gateway round trip,
no webhook, and **no authoritative status poll** — an admin decision is the only
thing that settles it.

#### Flow

```
startCheckout
  → POST /enrollments/intent { courseId, mode|bundleIds, couponCode?, provider: "manual" }
  → isFree: true                    → status = enrolled                  [done]
  → no transaction (and not free)   → status = failure
                                      "Could not start manual checkout. Please try again."
  → transaction present             → _loadQrAndAwaitProof(transaction)
       GET /transactions/:id                (re-read: proof may already be in)
         isAwaitingReview            → status = awaitingProof, no QR fetched
                                       (the sheet shows "under review")
         otherwise:
       GET /settings/payment-qr
         success                     → status = awaitingProof (+ transaction + qr)
         failure                     → status = failure (+ transaction, + Failure)

submitProof(file, phoneNumber)
  → status = submittingProof
  → POST /transactions/:id/payment-proof   (multipart)
       success                       → status = submitted (+ updated transaction)
       failure                       → status = awaitingProof (+ Failure + message)
                                       — QR and order kept so the student can retry

409 on intent                        → same pending-order recovery as eSewa (§10),
                                       resuming the manual flow on the found order
```

#### `GET /settings/payment-qr`

Auth only; no special permission.

```json
{ "paymentQrImageUrl": "https://res.cloudinary.com/…/platform-qr.png" }
```

| Field | Type | Default when absent |
|---|---|---|
| `paymentQrImageUrl` | string | `""` |

There is exactly **one platform-wide QR**, not one per course or per amount.
While it is loading, the sheet renders a square placeholder with a spinner
(aspect ratio 1:1); the image itself is drawn `contain` on a **white**
background with a hairline border, because a QR on a tinted surface can fail to
scan.

#### `POST /transactions/:id/payment-proof`

`multipart/form-data`, exactly two parts
(`lib/feature/wallet/services/manual_payment_service_impl.dart`):

| Part | Type | Value |
|---|---|---|
| `phoneNumber` | text | The phone number the student paid from, trimmed. Free text; the client only checks it is non-empty. |
| `file` | file | The payment screenshot. Filename is the picked file's last path segment; content type is sniffed from the file extension. |

Response: the updated transaction, either flat or wrapped as
`{ "transaction": {…} }`. **The transaction stays `pending`** — submitted is not
approved. What changes is that `paymentProofUrl` becomes non-null, which is what
flips the derived `isAwaitingReview` flag.

Self-scoped to the caller's own transaction, and only while it is still
`pending`.

Client-side image constraints (`image_picker`): `maxWidth: 1600`,
`imageQuality: 85`. The picker offers **"Take photo"** (camera) and
**"Choose from gallery"**. The empty upload target reads
**"Camera or gallery · Image, max 10MB"** — note that 10 MB is **copy only**;
nothing in the client enforces it. **UNVERIFIED:** the server's actual accepted
MIME types and size limit.

#### Manual checkout states — `ManualCheckoutStatus`

| State | Meaning | UI |
|---|---|---|
| `idle` | Nothing started. | — |
| `processing` | `intent` (or a 409 recovery lookup + QR fetch) in flight. | CTA spinner. Counts as busy. |
| `enrolled` | Free path completed. Defensive — manual is only offered for paid selections. | Refresh the course, show the success celebration. |
| `awaitingProof` | `transaction` is set and either `qr` is set (show the form) or the order already has proof (show "under review"). | Open the QR + upload sheet. |
| `submittingProof` | Upload in flight. | Button spinner, fields disabled. Counts as busy. |
| `submitted` | Proof accepted; order still `pending`. | Refresh the course (CTA picks up `payment_pending`), snackbar. |
| `failure` | An API call failed. | Error snackbar. |

`isBusy = processing || submittingProof`.

`copyWith` is deliberately **not** sticky for `failure` and `message`: both are
replaced (dropped to null) on every call, so a stale error never survives the
next transition. `reset()` returns the whole state to `idle` — it exists so the
flow starts clean when re-opened, though nothing currently calls it.

#### The resumed-order subtlety

When a 409 recovery (or a re-open) lands on an order whose proof is **already**
submitted, the cubit emits `awaitingProof` — **not** `submitted` — and skips the
QR fetch. This is deliberate: `submitted` is reserved for a fresh submission in
*this* session, and the outer listener has a single "open the sheet" branch
keyed on `awaitingProof`. Emitting `submitted` there would either skip opening
the sheet or stack a second one. The sheet itself then decides which view to
render:

```
underReview = (status == submitted) || (transaction.isAwaitingReview ?? false)
```

#### Exact manual-sheet copy

| Element | String |
|---|---|
| Title | `Pay via QR` |
| Blurb | `Scan the code below to pay, then upload your payment proof. An admin will review it shortly.` |
| Phone label | `Phone number used to pay` |
| Phone hint | `98XXXXXXXX` (numeric keyboard) |
| Screenshot label | `Payment screenshot` |
| Empty picker caption | `Camera or gallery · Image, max 10MB` |
| Picked-image overlay action | `Change photo` |
| Submit button | `Submit proof` |
| Error: no file | `Add a payment screenshot` (error snackbar) |
| Error: no phone | `Enter the phone number used to pay` (error snackbar) |
| Under-review title | `Payment under review` |
| Under-review body | `We've received your payment proof. An admin will review it shortly — check back on this course to see when it unlocks.` |
| Under-review button | `Got it` |
| Post-submit snackbar (on the course/learn screen) | `Payment proof submitted! An admin will review it shortly.` |

#### How the student learns the outcome

There is **no poll and no push for manual approval** in the client. Approval
flips the course's own `myEnrollmentStatus` (`pending_verification` →
`active`), which the course-detail CTA reads on its next fetch. The student sees
it by re-opening or pull-to-refreshing the course. Tapping the CTA while
`pendingVerification` shows the snackbar **"Your payment is still under review.
We'll notify you once it's verified."** and does *not* re-fetch — there is
nothing new to learn from a gateway that does not exist.

Rejection sets the transaction to `failed` and puts the reason in
`adminRemarks`. That is **not terminal**: a fresh `intent` call starts a new
attempt.

---

### 8. Payment method C — Khalti

**Khalti is not implemented anywhere in this repository.** The project notebook
(`CLAUDE.md`) names "Nepali payments (eSewa / khalti)", but a full-text search
across `lib/`, `test/`, `docs/`, `pubspec.yaml` and the store metadata finds the
word **only** in that one notebook line. There is:

- no Khalti provider token (`:provider` has only `esewa_sdk`, `esewa`, `manual`),
- no Khalti SDK dependency,
- no Khalti service, model, cubit, or UI,
- no mention in any of the three API docs.

**UNVERIFIED — treat as a backend question (§21):** whether the backend has a
`khalti` provider at all, and if so its `payment` object shape (SDK config vs.
hosted form vs. e-wallet redirect), its `providerRef` semantics, and whether
`GET /payments/khalti/status/:providerRef` exists. Do not build a Khalti path
speculatively; the `:provider` URL segment means adding one later costs nothing
structurally.

---

### 9. Installment bundles, and the checkout sheet

#### What a bundle is

An **installment bundle** is a group of the course's cohort modules sold
together at its own price — Course Fisher's way of letting a student pay a
cohort course off in stages rather than in one go. Bundles come from
`GET /courses/:id/modules/bundles`, and the response is **caller-scoped**: each
bundle states what *this* student already owns.

```jsonc
// GET /courses/42/modules/bundles
[
  {
    "id": 7,
    "courseId": 42,
    "title": "First month",
    "price": "0",
    "order": 0,
    "moduleIds": [101, 102, 103],
    "access": "bundle",
    "isUnlocked": true,
    "ownedModuleIds": [101, 102, 103],
    "pricePaid": "0",
    "purchasedAt": "2026-08-20T06:00:00.000Z",
    "createdAt": "2026-07-01T00:00:00.000Z",
    "updatedAt": "2026-07-01T00:00:00.000Z"
  },
  {
    "id": 8, "courseId": 42, "title": null, "price": "1500.00", "order": 1,
    "moduleIds": [104, 105], "access": null, "isUnlocked": false,
    "ownedModuleIds": [], "pricePaid": null, "purchasedAt": null
  }
]
```

| Field | Type | Default when absent | Notes |
|---|---|---|---|
| `id` | int | `0` | |
| `courseId` | int | `0` | |
| `title` | string | `null` | When null/blank the UI shows **`Installment {order + 1}`**. |
| `price` | string (decimal) | `"0"` | Parsed to a double; unparseable → `0.0`. |
| `order` | int | `0` | Display order, and how "the next payable installment" is chosen. |
| `moduleIds` | int[] | `[]` | Which classes this bundle unlocks. Non-int members coerce via `int.tryParse`, falling back to `0`. |
| `access` | string | `null` | `"bundle"` when bought as an installment, `"full"` when a whole-course purchase covers it. Null when not owned. |
| `isUnlocked` | bool | **`false`** | Absent means *not* owned — the safe default, since wrongly marking one owned would strand the student with no way to buy it. |
| `ownedModuleIds` | int[] | `[]` | Which of `moduleIds` the student actually holds. |
| `pricePaid` | string | `null` | May differ from `price` after a coupon or a price change. |
| `purchasedAt` | ISO 8601 | `null` | |
| `createdAt`, `updatedAt` | ISO 8601 | `null` | |

Derived: `isOwned = isUnlocked || purchasedAt != null` (the date is the fallback
for a payload that records a purchase without restating access);
`isPartiallyOwned = !isOwned && ownedModuleIds is non-empty && shorter than
moduleIds` — still worth buying, so it stays selectable;
`covers(moduleId) = moduleIds.contains(moduleId)`.

#### How a bundle purchase differs from a course purchase

Only in the intent body: `bundleIds: [<id>]` instead of `mode`. Everything
downstream — the order, the gateway or QR leg, the status poll, the refund
eligibility — is identical. The app always sends **exactly one** bundle id
(`bundleIds: [_selectedBundle!.id]`), even though the parameter is a list.
**UNVERIFIED:** whether the backend accepts several ids in one call.

#### Why a free course can still surface a purchase path

This is the trap that matters. **Bundles are priced independently of the
course.** A course with `isFree: true`, or one whose `displayPrice` is 0, can
carry a Rs. 1500 installment — and the player opens the checkout sheet for
bundles without consulting the course price at all
(`lib/feature/learn/presentation/screens/learn_screen.dart`). So:

- The course-detail CTA advertises **"Enroll for free"** when
  `course.isFree || any bundle.priceValue == 0`, and the price column reads
  **"Free"** — but the sheet behind it still lists the paid installments one tap
  below.
- Conversely a paid course whose first installment is Rs. 0 also advertises
  "Free", and the sheet **opens on that free bundle**, so the sheet delivers
  exactly what the button promised.
- A locked class inside an otherwise-free course reaches the same paid sheet via
  "Unlock for Rs. X".

For the web build: never derive "this course cannot be bought" from the course
price. Check the bundles too.

#### The checkout sheet — `PaymentMethodSheet`

Opened by the course-detail "Enroll now" CTA (with `allowFullCourse: true`) and
by the player's unlock paths (with `allowFullCourse: false`, because a student
already part-way in cannot re-buy the whole course; the player also passes
`displayPrice: 0`, which is only ever read by the Full-course card it is not
showing).

Inputs: `courseId`, `courseTitle`, `displayPrice`, `originalPrice?`,
`hasDiscount`, `discountPercent?`, `bundles` (default `[]`),
`allowFullCourse` (default `true`).

**Opening selection** (`initState`): the first **not-owned** bundle priced 0, if
any; else, when `allowFullCourse` is false, the first not-owned bundle of any
price; else the Full-course option. Opening on the free bundle is what makes the
"Enroll for free" CTA honest.

**Layout.** Two decisions, drawn as deliberately *different* patterns so they
never read as one long list of look-alike radios: plans are standalone cards
(what you buy), methods are one grouped hairline-divided list (how you pay). A
running total sits in a pinned footer above the CTA, so the amount is always in
view however far the plan list scrolls. Sheet max height is 90% of the viewport
minus the keyboard inset, floored at 280.

**Step 1 — plans** (rendered only when `bundles` is non-empty):

| Element | Copy |
|---|---|
| Heading | `Choose your plan` (`allowFullCourse`) / `Choose an installment` |
| Caption | `Unlock everything at once, or pay by installment.` / `Pick the installment that covers the classes you need.` |
| Full-course card title / subtitle | `Full course` / `All N installment(s) included` |
| Full-course badge | `Save Rs. X` — only when **no** bundle is owned and the bundles' prices sum to more than `displayPrice`. Suppressed once anything is owned, because comparing the full price against money already spent is not an honest saving. |
| Bundle card subtitle | `N module(s)` |
| Bundle badge | `Owned` / `Free trial` (price 0) / none |

An **owned** bundle stays on the list — that is how the student sees where their
access reaches — but stops behaving like an option: no tap, no radio, a tick, a
struck-through price and muted copy.

**Step 2 — payment** (heading `How you'll pay`, numbered `2` only when there
were plans to pick):

| Row | Title | Subtitle | State |
|---|---|---|---|
| eSewa | `Pay with eSewa` | `Instant — verified automatically` | **commented out** |
| Manual | `Manual transaction (pay via QR)` | `Scan, upload proof — an admin reviews it shortly` | live, and the default selection |

Plus a coupon field: label `Coupon code (optional)`, hint `e.g. WELCOME10`.

**Free selection** replaces the whole payment step (both the method list and the
coupon field would be dead controls) with a success-tinted notice:
`No payment needed` / `You'll be enrolled instantly` — or
`You'll be enrolled in {bundleTitle} instantly`.

**Everything owned** (only reachable from the player, where Full course is not
offered): `You already own every installment` /
`If a class is still locked, pull to refresh the course — access can take a
moment to land.` The CTA goes flat rather than starting a checkout for nothing.

**Footer:** `Total` on the left; struck original price then the bold total on the
right; a `{discountPercent}% off applied` pill underneath when a discount is
showing; CTA **`Start a free trial`** when the selection is free, else
**`Continue`**. Discount decorations apply to the Full-course selection only —
a bundle carries no discount fields.

**On Continue** (`_continue`): the sheet **pops first**, then dispatches. A
coupon typed before switching to a free option is dropped, not smuggled through
(`couponCode = null` when the field is empty *or* the selection is free).
`bundleIds` is `[selectedBundle.id]` for a bundle selection, `null` for Full
course. Then `CheckoutCubit.startCheckout` or
`ManualCheckoutCubit.startCheckout` per the selected method.

One motion detail worth copying: switching from a free plan to a paid one
**scrolls the freshly revealed payment step into view** after the 240 ms expand
animation (or immediately under reduce-motion), because a checkout that silently
grows a required step below the fold is how people end up distrusting the
Continue button.

#### The `payment` module slot — a paywall inside the player

The cohort module feed (`GET /courses/:id/modules`) can contain a
`type: "payment"` card. It carries **no price of its own** — it says *that* the
way on costs money; the bundle ladder says *what*
(`lib/feature/learn/presentation/widgets/payment_slot_section.dart`).

The target is `nextPayableBundle`: the **lowest `order`** among bundles the
student does not own. Null once everything is paid for.

| Condition | Rendering |
|---|---|
| A payable bundle exists | The module's own pitch (video beats image), then a price panel — `{bundle.displayTitle}` / `Unlocks N class(es)` (or `Unlocks the next classes` when `moduleIds` is empty) / `Free` or `Rs. X` — then one button: **`Unlock for free`** (price 0) or **`Pay Rs. X`**, then the footnote **`Pay by QR. Your classes unlock as soon as the payment clears.`** (the eSewa-era wording `Pay with eSewa or by QR. …` is retained in a comment). |
| Nothing left to buy, some class still locked | `Payment received` / `Access can take a moment to land — pull to refresh if a class is still shut.` |
| Nothing left to buy, nothing locked | `You're all paid up` / `Every class in this course is yours.` |

The button is disabled while either checkout cubit is busy.

A locked class's hero card offers the same purchase when
`module.isLocked && canUnlock(module.id)` — i.e. a bundle covers it **and** the
student does not already own that bundle. An owned bundle over a still-locked
module means the backend has not caught up, and selling it twice is the one
thing not to do; the hero then shows `Locked for now` /
`This class unlocks when your enrollment is active.` instead. With a payable
bundle it shows `Locked for now` /
`{bundle.displayTitle} covers this class (N class(es)).` plus
**`Unlock for free`** / **`Unlock for Rs. X`**.

---

### 10. Idempotency, 409 recovery, and resuming an interrupted checkout

This is the single most easily-missed piece of the flow, and without it a
student who dropped off mid-payment is stuck re-tapping "Enroll" and getting
`409` forever.

#### The problem

`POST /enrollments/intent` `409`s when a pending transaction already exists for
the course — and **the 409 body carries no `transactionId`**. Nor does
`GET /enrollments/course/:courseId` help: a *pending* payment has not created an
enrolment yet, so it still reads back `null`. Meanwhile the client may well have
lost `transaction.id`: the app was killed mid-payment, the student came back a
day later, or they are on a different device. In the mobile app this is
structural — both checkout cubits are registered as **factories** and provided
per-screen, so `_transactionId` and `_providerRef` die with the screen.

#### The recovery

Both cubits implement the same three-step recovery
(`CheckoutCubit._handleIntentFailure` / `ManualCheckoutCubit._handleIntentFailure`):

```
intent fails
  → is it a server failure with statusCode == 409?
      no  → emit failure, done
      yes → GET /transactions?status=pending           (the app's path; docs say /transactions/my)
            find the FIRST row where courseId == <the course> AND status == "pending"
              found     → resume on it
                            eSewa : POST /payments/esewa_sdk/initiate { transactionId }
                            manual: GET /transactions/:id  then  GET /settings/payment-qr
              not found → emit the original 409 failure (its message comes from the API)
```

Matching is a **linear scan for the first match**, not a ranked pick — for a
pending order any match is as good as another.

**Not every 409 is recoverable this way.** `intent` also 409s when the caller
*already* has full access or a free-tier row. When the pending-transactions
lookup finds no match for the course, treat the 409 as "already enrolled":
surface the server's message and re-check the course's enrolment state
(`docs/payment_api.md` §7). The app does exactly this — it emits `failure` with
the API's own message, and the course screen's next fetch of
`myEnrollmentStatus` corrects the CTA.

Both behaviours are pinned by `test/checkout_cubit_test.dart`:

- *"intent 409 → recovers the pending order and resumes checkout"*: asserts
  exactly **1** intent call, **1** pending lookup, **1** `initiate` call, and
  that the state ends at `awaitingGateway` — i.e. it resumes via `initiate`, and
  specifically **not** by calling `intent` a second time.
- *"intent 409 with no matching pending order → surfaces the failure"*: 1 intent
  call, 1 pending lookup, state `failure`.

#### Resuming a manual order whose proof is already in

`_loadQrAndAwaitProof` always re-reads `GET /transactions/:id` first, because the
row it was handed (from the intent response or the pending list) may be stale.
If the fresh copy has `isAwaitingReview` (pending **and** `paymentProofUrl` set)
it emits `awaitingProof` **without** fetching the QR, and the sheet shows "under
review" rather than re-asking for a screenshot the student already sent.

#### Idempotency guarantees to rely on

| Call | Idempotent? | Notes |
|---|:---:|---|
| `GET /payments/:provider/status/:providerRef` | **Yes** | Safe to call repeatedly, and safe to call after the gateway redirect already granted access — a harmless no-op. Call it on WebView-close, on return-URL load, and after a short timeout. |
| `POST /payments/:provider/initiate` | No — creates a new attempt | Each call mints a new `providerRef`. Only valid while the order is `pending` (else `409`). |
| `POST /enrollments/intent` | No — `409`s on a second attempt | |
| `POST /transactions/:id/payment-proof` | Unspecified | Only valid while the order is `pending`. **UNVERIFIED:** whether a second upload replaces the first or errors. (`POST /transactions/:id/receipt`, the documented sibling, is rate-limited to 5/min, which hints replacement is allowed there.) |
| `POST /refunds` | No — one request per order | A duplicate is refused server-side; see §13. |

---

### 11. Transactions — list, detail, and the by-course addressing variant

#### The model — `PaymentTransactionModel`

Provenance: `lib/feature/wallet/models/payment_transaction_model.dart`. Every
key below lists **all** accepted aliases; the parser tries them in the order
shown.

| Field | Accepted JSON keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int (accepts a numeric string) | `0` | |
| `status` | `status` | string | `"pending"` | See the status table below. |
| `courseId` | `courseId` / `course_id` / `course.id` | int (accepts a string) | `null` | |
| `courseTitle` | `courseTitle` / `course_title` / `course.title` | string | `null` | Embedded so list and detail can name the order without a second fetch. |
| `amount` | `amount` | string (any JSON value, stringified) | `null` | Decimal string, e.g. `"1125.00"`. **The amount actually paid.** |
| `originalAmount` | `originalAmount` / `original_amount` | string | `null` | Pre-discount price. |
| `discountAmount` | `discountAmount` / `discount_amount` | string | `null` | |
| `createdAt` | `createdAt` / `created_at` | ISO 8601 | `null` | **Treated as the payment date** for refund-window arithmetic. |
| `reviewedAt` | `reviewedAt` / `reviewed_at` | ISO 8601 | `null` | When staff last reviewed (approved/rejected a manual proof), or when an automatic payment settled. |
| `paymentProofUrl` | `paymentProofUrl` / `payment_proof_url` | string | `null` | Manual checkout only. **Signed and time-limited — re-fetch the transaction rather than caching the URL.** |
| `contactPhone` | `contactPhone` / `contact_phone` / `phoneNumber` / `phone_number` | string | `null` | The number the student said they paid from. Parsed but **not rendered** by any current screen. |
| `billImage` | `billImage` / `bill_image` | string | `null` | The student's screenshot — same artefact as `paymentProofUrl`, exposed separately for symmetry with `invoiceImage`. Signed/time-limited. |
| `invoiceImage` | `invoiceImage` / `invoice_image` | string | `null` | The invoice staff attach once a payment is approved. Signed/time-limited. |
| `remarks` | `remarks` | string | `null` | A general note on the order. |
| `adminRemarks` | `adminRemarks` / `admin_remarks` / `cancellationReason` / `cancellation_reason` | string | `null` | Manual checkout: the admin's reason when `status` is `failed` (rejected). |

`remarks` and `adminRemarks` are **separate API fields** and are rendered under
separate labels, so neither reads as the other's explanation.

#### Status values, labels, icons and colour semantics

The wire value is a bare string; the app derives the presentation. Both the list
tile and the detail hero use the same mapping, and the same colour language as
the notification list — green for money that went through, red for
failed/rejected, amber for a wait.

| Wire `status` | Extra condition | Label | Colour | Icon |
|---|---|---|---|---|
| `completed` | — | `Completed` | success green (`#006C45` light / `#79FFBC` dark) | price-check |
| `failed` | — | `Failed` | theme `error` red | money-off |
| `pending` | `paymentProofUrl != null` | `Awaiting review` | amber `#B4690E` | hourglass |
| `pending` | no proof | `Pending` | amber `#B4690E` | hourglass |
| `refunded` | — | `Refunded` | success green | assignment-return |
| anything else | — | **the raw `status` string, verbatim** | muted `onSurfaceVariant` | receipt |

An unknown status **renders rather than crashing**, and is shown verbatim rather
than mapped to a guess. Note the ordering difference between the two surfaces:
the list tile checks `isAwaitingReview` **before** `isRefunded`, the detail hero
checks `isPending` before `isRefunded` — both reach the same answer because the
predicates are disjoint, but keep them disjoint if you add a status.

Derived predicates: `isPending = status == "pending"`;
`isCompleted = "completed"`; `isFailed = "failed"`;
`isRefunded = "refunded"` (terminal, and the only status the app never sets
itself); `isAwaitingReview = isPending && paymentProofUrl != null`.

#### `GET /transactions` — the list

```
GET /transactions                 # the whole wallet, newest first after client sorting
GET /transactions?status=pending  # the recovery lookup
GET /transactions?courseId=42     # one course's orders
```

`status` ∈ `pending | completed | failed | refunded` (`docs/student_api.md`).
Null query values are **omitted from the URL**, not sent as empty.

Response: the standard `{ data, page, limit, hasMore }` envelope, or a bare
array.

```jsonc
{
  "data": [
    { "id": 70, "status": "completed", "courseId": 19,
      "course": { "id": 19, "title": "The Complete Full-Stack Web Development Bootcamp" },
      "amount": "0", "originalAmount": "1125.00", "discountAmount": "1125.00",
      "createdAt": "2026-08-16T05:23:00.000Z", "reviewedAt": "2026-08-16T05:23:00.000Z" }
  ],
  "page": 1, "limit": 10, "hasMore": false
}
```

> **Known limitation to fix on the web:** the app sends **no `page`/`limit`** on
> `/transactions`, so "My Transactions" only ever shows the server default of
> **10 rows** and there is no paging UI. The same applies to
> `?courseId=` lookups. Build the website with real pagination.

#### `GET /transactions/:id` — the detail

404s if the order is not the caller's. Response is the transaction row, flat or
wrapped as `{ "data": {…} }` (the manual service additionally accepts
`{ "transaction": {…} }`).

#### The by-course addressing variant

There is no `/transactions/course/:id` endpoint. "The order for this course" is
`GET /transactions?courseId=<id>` — server-filtered, rather than pulling every
transaction down and sifting client-side — followed by a **client-side pick**
when a course has several orders (a failed attempt followed by the one that went
through). The ranking (`PaymentServiceImpl._pickForCourse`) is:

1. **Status rank descending**: `completed` (2) beats `failed` (1) beats anything
   else, including `pending` (0). A settled order beats an in-flight one,
   because "your payment went through" is about money that moved.
2. Then **`createdAt` descending** when both rows have one.
3. Then **`id` descending**.

An empty result is a `notFound` failure with the message
**"No transaction found for this course."**

#### Screen: My Transactions (`/transactions`)

Reached from Profile → Activity → **"My Transactions"** (subtitle "Orders and
payment status"). Route name `transactions-list`, path `/transactions`.

State machine (`TransactionsListCubit`):

```
initial ──load()──> loading ──> success   (transactions, sorted newest-first client-side)
                            └─> failure   (Failure)
refresh() == load()   — pull-to-refresh and the error-state Retry both call it
```

Client sort `_byNewest`: `createdAt` descending when both present, else `id`
descending.

| State | Rendering |
|---|---|
| Guest (not authenticated) | Login gate: receipt icon, title **"Track your payments"**, message **"Log in to see every order and its payment status."**, action button **"Log in"** (which *replaces* the navigation stack so the post-login redirect lands cleanly). |
| `initial` / `loading` | Centred spinner. |
| `failure` | Full-screen error view with the failure's display message + **Retry**. |
| `success`, empty | Empty state: receipt icon, **"No transactions yet"**, **"Orders you place will show up here, along with their payment status."** |
| `success`, non-empty | Divided list of rows. |

Row anatomy: a 44×44 circular tinted icon badge; title = `courseTitle` trimmed,
or **`Order #<id>`** when there is no course title; subtitle = the parts
`#<id>` (only when a course title took the title slot), the local
`createdAt` formatted **`MMM dd, yyyy, hh:mm a`**, and the status label, joined
with **` · `**; trailing = `rupees(amount)` in bold, or a chevron when `amount`
is null. Tapping pushes `/transactions/<id>`, which **re-fetches the single
order fresh** rather than reusing the row.

#### Screen: Payment detail (`/transactions/:id`, `/transactions/course/:courseId`)

App bar title **"Payment"**. Read-only in both senses: it is not a checkout
surface (retrying a failed payment goes back through the course's own enroll
flow and its 409 recovery), and it does not route on to the course either —
except in the error state, where opening the course is all that is left.

Two routes, one screen:

| Route | Path | Params |
|---|---|---|
| `transaction-detail` | `/transactions/:id` | `:id` required; `?courseId=` optional **cross-check** |
| `transaction-for-course` | `/transactions/course/:courseId` | `:courseId` required |

`transactions-list` is `/transactions` with zero extra segments, so it can never
collide with either.

##### Resolution algorithm — `TransactionDetailCubit.load({transactionId, courseId})`

At least one of the two is required. `transactionId` is treated as a
**candidate, not a certainty**, because a `transaction_completed` notification
names the *course*; only its `relatedId` *might* be the order. Pinned by
`test/transaction_detail_cubit_test.dart`.

```
emit loading (remembering transactionId + courseId)

if transactionId != null:
    GET /transactions/:id
    accept it iff  courseId == null
                || transaction.courseId == null      (can't contradict the hint → passes)
                || transaction.courseId == courseId
    accepted → success; done
    rejected/404 → remember the failure and fall through

if courseId == null:
    → failure, message = the remembered failure, else "Payment not found."

GET /transactions?courseId=<courseId>   (server-filtered, then ranked as above)
    a NotFoundFailure here is swallowed in favour of the friendlier copy below;
    any other failure is kept and surfaced verbatim
    no match → failure, message = the kept failure, else
               "No payment found for this course. It may have been removed."
    match    → success
```

On success the state carries the **resolved** id and
`courseId = transaction.courseId ?? courseId`.

`refresh()` repeats **how the screen was addressed**, not what it resolved to:
it re-calls `load` with the *originally requested* `transactionId` (null when
addressed by course) and the current `courseId`. So a course-addressed screen
re-runs the course lookup and is entitled to reach a new conclusion, rather than
silently switching to a by-id fetch the caller never asked for.

##### The refund lookup that follows

After the order is on screen, `_loadRefund` runs and **never fails the screen**:

- If the order is neither `completed` nor `refunded` there is nothing to look
  up: set `refundChecked = true` and stop. (`refunded` is included precisely
  because an order already paid back is when the request behind it is worth
  reading.)
- Otherwise `GET /refunds` (`limit: 100`) and pick the **newest** request whose
  `transactionId` matches — `createdAt` descending, else `id` descending.
- A lookup that errors leaves `refund` null and logs; the request card then
  shows, and the server refuses a duplicate with a message of its own.
- Either way `refundChecked` becomes true.

`refundChecked` exists so the refund block stays hidden until the lookup
finishes — otherwise the card renders "request one" and flips to "under review"
a beat later.

`applyRefund(refund)` folds a just-filed request in without a round trip (and
no-ops unless the state is `success`).

##### Body layout, top to bottom

1. **Status hero** — a tinted panel (7% fill, 20% border, radius `radius + 8`):
   56×56 circular icon, the status label **upper-cased** with letter-spacing
   0.6, and — when `amount` is non-null — `rupees(amount)` as the headline
   figure. The whole panel is tinted to the status colour, so the outcome is
   legible before a word is read.
2. **Course card** — only when `courseTitle` is non-blank. Label `Course` over
   the title (max 2 lines). Context only; not a link.
3. **Section `Payment details`** → a hairline-ruled ledger card, rows in receipt
   order:

| Row label | Value | Shown when |
|---|---|---|
| `Order` | `#<id>` | always |
| `Placed` | local `createdAt`, `MMM dd, yyyy, hh:mm a` | `createdAt != null` |
| `Reviewed` | local `reviewedAt`, same format | `reviewedAt != null` |
| `Price` | `rupees(originalAmount)` | `originalAmount != null` |
| `Discount` | `- ` + `rupees(discountAmount)` | `discountAmount` parses to > 0 |
| `Paid amount` | `rupees(amount)` — **bold** | `amount != null` |

4. **Section `Bills & proof`** — only when there is a proof **or** an invoice.
   Sub-labels `Your Payment Bill / Proof` (source:
   `paymentProofUrl ?? billImage`) and `Official Invoice` (`invoiceImage`), each
   rendered by the image preview described in §12, with a hairline divider
   between them when both exist.
5. **Section `Notes`** — only when `remarks` or `adminRemarks` is non-empty.
   Labels `Remarks` and `Admin remarks`.
6. **Section `Refund`** — only once `refundChecked`. See §13.

Bottom padding is `spacingXl * 3` (96) so the last card's actions clear the
floating customer-care button the app docks bottom-right.

##### Error state

Plain error view + Retry when no `courseId` is known. When one is,
the error view is joined by a full-width outlined **"View course"** button that
`pushReplacement`es to the course — without it, a payment notification that
outlives its order dead-ends on a Retry that will keep failing.

---

### 12. Invoices, receipts, bills and proof images

Four distinct things, easily conflated:

| Thing | Where it comes from | Who creates it |
|---|---|---|
| **Payment proof / bill** | `transaction.paymentProofUrl` (alias `billImage`) | The **student**, via `POST /transactions/:id/payment-proof`. Manual checkout only. |
| **Official invoice** | `transaction.invoiceImage` | **Staff**, attached once a payment is approved. |
| **Invoice PDF** | `GET /transactions/:id/invoice` → `application/pdf` | Server-generated. **Documented but never called by the app.** |
| **Receipt** | `POST /transactions/:id/receipt` (upload, 5 req/min) and `GET /transactions/:id/receipt` → `{ url, expiresAt }` | Documented, never called. The app uses `payment-proof` for the student's upload instead. |

**All image URLs on a transaction are signed and time-limited.** Re-fetch the
transaction on each view rather than caching the URL — a cached URL will 403
later.

The shared preview widget (`BillImagePreview`) renders each image at full width,
**180 px tall, `BoxFit.contain` on a neutral mat**, with a shimmer placeholder
while loading and a `Could not load image` panel on error. `contain` rather than
`cover` is deliberate: a bill is a document, and `cover` crops away exactly the
amounts and dates the student opened it to check. Two actions sit underneath:

- **`View`** — full-screen dialog with a pinch-zoomable viewer (also fired by
  tapping the image), so the amount and reference number on a screenshot are
  readable.
- **`Download`** — hands the signed URL to the OS / browser as an external
  launch. On failure it shows `Could not launch URL to download bill image`.

On the web, "Download" is a plain link to the signed URL; note the artefact may
be an image (proof/invoice image) or a PDF (`/invoice`), so honour the
content type rather than assuming an image.

---

### 13. Refunds

**The client can only ever *request*.** Approving, rejecting, and actually
moving the money are staff actions taken outside the app. There is deliberately
no approve/reject/cancel endpoint for students
(`lib/feature/wallet/services/refund_service.dart`).

#### `POST /refunds`

```jsonc
POST /refunds
{ "transactionId": 128, "reason": "Enrolled by mistake" }
```

`reason` is **trimmed** before sending, and must be **≥ 3 characters** (the
API's own `minLength: 3`). Valid only against one of the caller's own
**`completed`** transactions.

Response: the created refund, flat or wrapped as `{ "data": {…} }` or
`{ "refund": {…} }`. If the echo omits the order, the client **backfills
`transactionId`** from the request — twice over, once in the service parser and
once in the cubit — because the screen needs to know which order the request
belongs to.

#### `GET /refunds` and `GET /refunds/:id`

`GET /refunds?limit=100` (optionally `&status=pending|approved|rejected`, plus
`page`). `limit` is capped at 100 server-side; refund requests are rare enough
that one page is the whole history. Neither of these two endpoints appears in
`docs/student_api.md` — see §21.

There is **no server-side filter by transaction**, so "the request for this
order" is the list plus a client-side newest-match pick. That is safe either
way, since an order id belongs to exactly one student.

#### The model — `RefundModel`

```jsonc
{
  "id": 12,
  "status": "approved",
  "transaction": { "id": 88 },
  "reason": "Enrolled by mistake",
  "amount": "1125.00",
  "adminRemarks": "Refunded to the paying account.",
  "createdAt": "2026-09-05T11:02:00.000Z",
  "reviewedAt": "2026-09-06T08:30:00.000Z"
}
```

| Field | Accepted JSON keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int (accepts string) | `0` | |
| `status` | `status` | string → enum | `unknown` | See the mapping below. |
| `transactionId` | `transactionId` / `transaction_id` / `transaction.id` | int | `null` | Nullable because some responses embed the order as an object, and a `POST` echo may omit it entirely. |
| `reason` | `reason` / `requestReason` | string | `null` | What the student typed. |
| `amount` | `amount` / `refundAmount` / `refund_amount` | string | `null` | Decimal string. |
| `adminRemarks` | `adminRemarks` / `admin_remarks` / `remarks` / `decisionReason` / `rejectionReason` | string | `null` | The reviewer's note. Present only after a decision, and only when staff wrote one. |
| `createdAt` | `createdAt` / `created_at` | ISO 8601 | `null` | |
| `reviewedAt` | `reviewedAt` / `reviewed_at` / `decidedAt` | ISO 8601 | `null` | |

##### Status parsing — deliberately generous

Matched after `trim().toLowerCase()`:

| Enum | Accepted wire values | Chip label |
|---|---|---|
| `pending` | `pending`, `requested`, `open` | **`Under review`** |
| `approved` | `approved`, `accepted`, `refunded`, `completed` | **`Approved`** |
| `rejected` | `rejected`, `declined`, `denied` | **`Rejected`** |
| `unknown` | anything else | **`Requested`** |

`isDecided = approved || rejected`.

**`isOpen = !isRejected`** — i.e. `pending`, `approved` **and `unknown`** all
count as open and block filing another request for the same order. A **rejected**
request does *not* block one: the student may appeal with a fuller explanation.
Treating `unknown` as open is the safer default — it avoids inviting a duplicate
the server will refuse. Pinned by `test/refund_policy_test.dart` ("a status this
build has never seen still renders").

#### The refund policy

Provenance: `lib/feature/wallet/models/refund_policy.dart`, pinned exactly by
`test/refund_policy_test.dart`.

```
windowDays       = 7      // days from the payment date in which a refund may be requested
minReasonLength  = 3      // the API's own floor
maxReasonLength  = 500    // client-side guard against a wall of text no reviewer will read
```

The student-facing rule checklist, in this order:

1. `The payment for this order is completed`
2. `It's been 7 days or less since you paid`
3. `You haven't already requested a refund for this order`

Plus the note that is not a rule but is the thing students most need told, since
nothing is automatic:

> `Refunds aren't automatic. Our team reviews every request and will contact you
> on your registered phone or email. If it's approved, the amount goes back to
> the account you paid from.`

##### `RefundPolicy.evaluate({transaction, existing, now})` — exact order of checks

```
1. transaction.status != "completed"                     → blocked: notPaid
2. amount parses AND amount <= 0                         → blocked: nothingPaid
3. existing != null AND existing.isOpen                  → blocked: alreadyRequested
4. transaction.createdAt == null                         → ELIGIBLE, daysLeft = null
                                                            (no way to age it here; let the server rule)
5. elapsed = (now - createdAt).inDays
   elapsed >= 7                                          → blocked: windowClosed
   else                                                  → ELIGIBLE, daysLeft = 7 - elapsed
```

Notes that matter:

- Check 2 uses `amount <= 0` **only when the amount parses**. An unparseable or
  absent amount does not block.
- `elapsed` is **whole days** (`Duration.inDays`, truncating). Day 0–6 are
  eligible; day 7 exactly is closed. Pinned: paid 2 days ago → `daysLeft == 5`;
  paid 6 days ago → `daysLeft == 1` and `isClosingSoon`; paid exactly 7 days ago
  → `windowClosed`.
- `isClosingSoon = isEligible && daysLeft != null && daysLeft <= 1`.
- `now` is injectable purely so the arithmetic is testable without a clock.

##### Blocker messages, verbatim

| Blocker | Message |
|---|---|
| `notPaid` | `Only completed payments can be refunded. This order hasn't been paid.` |
| `nothingPaid` | `There's nothing to refund — this enrolment was free.` |
| `windowClosed` | `The 7-day refund window for this payment has closed. Contact support if you think this is a mistake.` |
| `alreadyRequested` | `You've already requested a refund for this order.` |
| eligible | `null` |

##### `RefundPolicy.validateReason(reason)`

Trims, then:

| Condition | Returned message |
|---|---|
| `length < 3` | `Tell us why in at least 3 characters.` |
| `length > 500` | `Please keep this under 500 characters.` |
| otherwise | `null` |

The server has the final say — a request that slips past this check is refused
there rather than here. What the client-side copy buys is an honest screen: the
student sees the rules and whether they are met *before* typing a reason.

#### The refund block on the payment screen — `RefundSection`

One card that is either an offer **or** a status, never both.

**Visibility:** hidden entirely when there is no filed request **and** the order
is not `completed` — there is no refund conversation to have about money that
never moved. (Consequence worth knowing: a `refunded` order with no discoverable
request record shows nothing here.)

**Offer card** (`_RefundRequestCard`, shown when no request is filed). Note it
evaluates the policy **without** `existing`, which is consistent because it only
renders when nothing is filed.

| Element | Eligible | Not eligible |
|---|---|---|
| Heading | `Changed your mind about this course?` | `Refunds for this order` |
| Body | the review note (above) | same |
| Checklist | the 3 rules, **ticked** in success green | the same 3 rules, quiet unticked dots in muted grey — an ineligible order is not shown false reassurance |
| Aside | when `isClosingSoon`: amber, `Today is the last day to request a refund on this payment.` (`daysLeft == 0`) or `Only 1 day left to request a refund on this payment.` | muted lock-clock icon + the blocker message |
| Action | outlined **`Request a refund`** | none |

Shown rather than hidden when ineligible, because "why can't I ask for my money
back" becomes a support ticket if it goes unanswered.

**Status card** (`_RefundStatusCard`, shown when a request exists):

| Status | Tint | Icon | Blurb |
|---|---|---|---|
| `approved` | success green | price-check | `Your refund was approved. Our team will contact you and return the amount to the account you paid from.` |
| `rejected` | error red | money-off | `This request wasn't approved. Contact support if you'd like it looked at again.` |
| `pending` / `unknown` | amber | hourglass | `Your request is with our team. They'll review it and contact you on your registered phone or email.` |

Header: the status label (`Under review` / `Approved` / `Rejected` /
`Requested`) in the tint, and `Requested {MMM d, yyyy}` under it when
`createdAt` exists. Then, when non-blank: `Your reason` → `refund.reason`, and
`Response from our team` → `refund.adminRemarks` (only ever written by staff —
the student's own words are above it).

#### The request sheet — `RefundRequestSheet`

Opened from the offer card; **resolves to the created `RefundModel`**, or `null`
when dismissed, so the payment screen can fold it straight in without a
re-fetch. Max height 90% of the viewport.

Form, in order:

1. Title **`Request a refund`** + close button (disabled while submitting).
2. Order line: `{courseTitle} · Order #{id} · {rupees(amount)}`, joined with
   ` · `, omitting parts that are absent.
3. **`Before you request`** + the same 3-rule checklist, ticked — restated here
   so nobody types a reason without having read them.
4. **`Why are you requesting a refund?`** + a 4-line text field, hint
   `Tell us what happened — the more detail, the faster this is reviewed.`,
   **hard-capped at 500 characters by an input formatter** (so the max-length
   error is unreachable by typing; it exists for a programmatic caller).
5. The review note in a brand-tinted info panel.
6. **`Submit request`** (shows a spinner while submitting).

State machine (`RefundRequestCubit`) — single-shot, registered as a factory, so
a second request needs a second sheet:

```
idle ──submit()──> [client-side validateReason]
                     invalid → failure, with a VALIDATION failure whose
                               errors = { "reason": [<message>] } and message = <message>
                     valid   → submitting ──> POST /refunds
                                                success → success (+ refund, transactionId backfilled)
                                                failure → failure (+ Failure)
clearFailure()  — called on every keystroke; resets to idle, but only from `failure`
```

Error routing is split on purpose:

- A failure that carries a `reason` field error (`state.reasonError`) renders
  **inline under the field**, in the error colour.
- Any other failure (network, 4xx/5xx) gets an **error snackbar** with the
  failure's display message. The listener fires only when
  `status == failure && reasonError == null`, so a too-short reason never
  produces both.

On success the sheet swaps to the closing view — **filed, not refunded**:

> Title **`Refund requested`**
> Body `Your request is with our team. They'll review it and contact you on your
> registered phone or email — you'll also get a notification here the moment
> there's a decision.`
> Button **`Done`** (pops with the refund)

The whole flow is pinned by `test/premium_smoke_test.dart` ("a fresh paid order
offers a refund, and filing one turns the card into its status", and "an order
past the refund window says why, with no way to request one").

#### What the student sees for approved / rejected

Approval and rejection are staff actions, and the client finds out one of two
ways: a **`refund_approved`** / **`refund_rejected`** notification (whose target
is the order, so tapping it opens the payment screen), or by re-reading the
request. The status card then shows the approved/rejected blurb plus
`Response from our team`. **The money itself moves out of band** — approval does
not credit anything automatically; the copy is careful to say the team will
contact the student and return the amount to the account they paid from.

When staff have actually paid a refund out, the **transaction** status becomes
`refunded` (terminal, and the only order status the app never sets itself).

---

### 14. Money formatting

One function, used by every screen that shows an API amount
(`lib/feature/wallet/models/money_format.dart`):

```dart
String rupees(String? amount) {
  final value = double.tryParse(amount ?? '');
  if (value == null) return 'Rs. ${amount ?? '—'}';
  if (value == 0)    return 'Free';
  return 'Rs. ${value.toStringAsFixed(0)}';
}
```

| Input | Output | Why |
|---|---|---|
| `"1125.00"` | `Rs. 1125` | Whole rupees. |
| `"1125.60"` | `Rs. 1126` | `toStringAsFixed(0)` **rounds**, it does not truncate. |
| `"0"` / `"0.00"` | `Free` | A Rs. 0 order is a free enrolment, not a payment of nothing. |
| `null` | `Rs. —` | |
| `"abc"` | `Rs. abc` | An unparseable amount is **passed through rather than swallowed**, so a surprise from the server is visible instead of silent. |

Rules for the web build:

- **No thousands separators anywhere.** `Rs. 1125`, never `Rs. 1,125`. Confirmed
  across the ledger card, the status hero, the transactions list, the checkout
  footer, the plan cards and the paywall.
- **No decimals, ever** — amounts are rendered with zero fraction digits.
- **`Rs.` with the period, then a single space**, then the number. Never `NPR`,
  never `रू`, never a currency symbol.
- A negative-looking discount row is written as a **literal prefix**:
  `'- ' + rupees(discountAmount)` → `- Rs. 1125`. The minus is not part of the
  number.
- **`Free` replaces the whole string**, including the `Rs.` — so a zero total in
  the checkout footer reads `Free`, in the success colour.
- Prices that come from the *course* or a *bundle* (doubles, not API strings)
  are formatted directly as `'Rs. ${value.toStringAsFixed(0)}'` — same shape,
  and a Rs. 0 bundle in the paywall's price panel prints the bare word `Free`.

Dates, for completeness, use two formats:
`MMM dd, yyyy, hh:mm a` (e.g. `Aug 16, 2026, 05:23 AM`) for order timestamps,
and `yMMMd` (e.g. `Sep 5, 2026`) for "Requested …" on a refund. Both are
rendered from the **local** time zone (`.toLocal()`), from UTC ISO strings.

---

### 15. Enrolments — history, detail, status changes

#### `GET /enrollments/history`

The "My Learning" list. The app sends `page` (default 1) and `limit` (default
20).

```jsonc
{
  "data": [
    {
      "id": 512,
      "accessType": "full",
      "status": "active",
      "courseId": 42,
      "course": { "id": 42, "title": "Flutter From Scratch", "slug": "flutter-from-scratch",
                  "thumbnail": "https://…", "teacher": { "id": "usr_abc", "name": "Ram Karki" } },
      "progress": { "totalModules": 11, "completedModules": 3, "progressPercent": 27.27,
                    "unlockedModules": 11, "hasLockedModules": false },
      "pricePaid": "1125.00",
      "enrolledAt": "2026-08-20T06:00:00.000Z",
      "completedAt": null
    }
  ],
  "page": 1, "limit": 20, "hasMore": false
}
```

| Field | Accepted keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int | `0` | |
| `accessType` | `accessType` | `free` / `partial` / `full` / else `unknown` | `unknown` | |
| `status` | `status` | `active` / `completed` / `cancelled` / `refunded` / else `unknown` | `unknown` | Access only while `active` or `completed`. |
| `course` | `course` | object | `null` | A **trimmed** summary (id/title/slug/thumbnail/teacher), not a full course. Matched as a bare map, so a re-spread `Map<dynamic,dynamic>` still parses. |
| `courseId` | `courseId`, else `course.id` | int | `null` | Present even when `course` is not, so the player stays reachable. |
| `progress` | `progress` | object **or** bare number | `null` | An object parses as below; a bare number is read as a 0–1 fraction when ≤ 1, else a 0–100 percentage, clamped to 0–100, with module counts left unknown. |
| `pricePaid` | `pricePaid` | string | `null` | |
| `enrolledAt` | `enrolledAt`, else `createdAt` | ISO 8601 | `null` | `createdAt` is the older key. |
| `completedAt` | `completedAt` | ISO 8601 | `null` | |

`progress` object fields: `totalModules` (0), `completedModules` (0),
`progressPercent` (0, on a **0–100** scale), `unlockedModules` (0),
`hasLockedModules` (false — true when part of the curriculum is still gated,
i.e. a `partial` enrolment). Derived `fraction = (progressPercent / 100)` clamped
to 0–1.

Derived: `isCompleted = status == completed || progressFraction >= 1.0`;
`isActive = status == active && !isCompleted`.

#### `GET /enrollments/:id`

Documented, and a path constant exists, but **nothing in the app calls it**. It
returns a single enrolment in the same shape — with the caveat that `progress`
there may still arrive as a bare number rather than an object, which is exactly
why the parser accepts both.

#### `PATCH /enrollments/:id`

Documented, **never called**. `status` ∈
`active | completed | cancelled | refunded`. Students may only **cancel their own
`active` enrolment**; only a **full-access** enrolment can be marked
`completed`, and completion is normally driven by lesson progress rather than
set here.

#### `GET /enrollments/course/:courseId`

Documented as "returns the existing enrolment or `null` (not `404`)", intended
for deciding "Enroll" vs "Go to course". **The app does not use it** — it reads
`myEnrollmentStatus` from the course preview instead, which also distinguishes
`payment_pending` and `pending_verification`, states a raw enrolment row cannot
express. The web build should prefer the same source for the same reason.

Also documented: completion and certificates are earned by **full-access**
students only. Free and section-only members track progress on their own lessons
but do not complete the course or receive a certificate until they buy full
access.

---

### 16. The purchase gate — `inAppPurchasesAvailable`

A single predicate guards every path that could take money
(`lib/core/utils/purchases.dart`):

```dart
bool get inAppPurchasesAvailable =>
    defaultTargetPlatform != TargetPlatform.iOS &&
    defaultTargetPlatform != TargetPlatform.macOS;

const String kPurchasesUnavailableMessage =
    "This course isn't available for enrolment in the app right now.";
```

So: **false on iOS and macOS, true everywhere else** (Android, and — per
`test/purchases_gate_test.dart` — any other platform, so that adding one never
accidentally disables purchasing everywhere).

It reads Flutter's `defaultTargetPlatform` rather than `dart:io`'s `Platform`
for two reasons: it does not throw on web, and tests can drive it with a
platform override, so the iOS behaviour is actually exercised on a Mac rather
than assumed.

#### Why — the store rules, precisely

App Review **guideline 3.1.1** requires in-app purchase for anything that
unlocks content in the app, and names this app's exact mechanism:

> "Apps may not use their own mechanisms to unlock content or functionality,
> such as license keys, augmented reality markers, **QR codes**,
> cryptocurrencies and cryptocurrency wallets, etc."

The person-to-person exception, **3.1.3(d)**, does not rescue it: it covers
real-time services **between two individuals**, and states that "one-to-few and
one-to-many real-time services must use in-app purchase". Course Fisher's live
classes are **cohorts** — one instructor, many students.

macOS is included because a Mac App Store build is reviewed under the same
guideline.

#### The intended state, and why the gate still exists

The intended state is that **every course and every bundle is priced Rs. 0**, so
the free path runs and no purchase UI is reached on any platform. That path
needed no changes: `course.isFree` returns before the gate, `intent` answers
`isFree: true`, and the student is enrolled. The gate exists because **pricing is
backend data** — one edit away from putting a QR flow back in front of a
reviewer. Data discipline holds until someone changes a price; the predicate
holds always.

#### Every gated call site

Four, all confirmed in code (`store/play/BLOCKERS.md` lists the same four):

| File | What it opens | Gate behaviour |
|---|---|---|
| `course_detail_screen.dart` | `PaymentMethodSheet` from the "Enroll now" CTA | Shows `kPurchasesUnavailableMessage` as a plain snackbar and returns. **Reached only after the free-course early return**, so on iOS it fires only for a course that should have been priced Rs. 0 and wasn't. |
| `course_detail_screen.dart` | `ManualPaymentSheet` on a **resumed** manual order (`awaitingProof`) | Silently returns — **no message**. Belt and braces: a manual order resumed from a previous session would otherwise re-open the QR sheet at launch with no tap involved. |
| `learn_screen.dart` | `ManualPaymentSheet` on a resumed manual order | Same silent return, same reason. |
| `learn_screen.dart` | `PaymentMethodSheet` for installment bundles (`_openUnlockSheet`, reached from both the hero unlock button and the `payment` slot card) | Shows the message and returns. **This is the one that matters most**: the player opens the checkout sheet for bundles independently of the course price, so a free course with a priced installment still surfaces a purchase path on Android. |

The ordering inside the course-detail CTA is load-bearing
(`_BottomCta._onPressed`), and the gate sits fifth:

```
1. hasPurchased            → open the player
2. isPendingVerification   → snackbar "Your payment is still under review.
                              We'll notify you once it's verified."   (no re-fetch:
                              there is no gateway to poll, so refetching tells us nothing)
3. isPaymentPending        → CourseDetailCubit.retry() + snackbar
                              "Checking your payment status…"          (never a second
                              checkout — a fresh intent would 409 on the pending order)
4. !isLoggedIn             → promptLogin("Log in to enroll in this course")
5. course.isFree           → CheckoutCubit.startCheckout(courseId)     — the free path,
                              which runs on every platform, gate or not
6. !inAppPurchasesAvailable → snackbar kPurchasesUnavailableMessage; STOP
7. otherwise               → PaymentMethodSheet.show(...)
```

#### The message's exact wording is itself a compliance constraint

`kPurchasesUnavailableMessage` deliberately **does not say "buy it on our
website"**. Guideline **3.1.3(a)** bars steering users to an external purchase
without the External Link Account Entitlement, and that steer is itself a
rejection. `test/purchases_gate_test.dart` asserts the string contains none of
`website`, `browser`, `online`, `coursefisher.com`, `http`, `dashboard` — and
separately that it still says *something*. If you touch this copy, keep both
properties.

#### Left deliberately undone

The eSewa SDK is still a `pubspec.yaml` dependency and still registered in DI,
so it ships in the binary although nothing can reach it. Removing it means
deleting the service, changing `CheckoutCubit`'s constructor — the same cubit the
**free** path runs through — and updating its tests.

---

### 17. Permissions and gating matrix

| Surface / action | Session? | Enrolment / purchase? | Guest sees | Exact gate copy |
|---|:---:|---|---|---|
| Course detail (`/courses/:id/preview`) | optional | no | Everything except `myEnrollmentStatus` (comes back null → `none`) and the app-bar receipt button (hidden when not logged in). | — |
| "Enroll now" / "Enroll for free" CTA | **yes** | no | The button, enabled. Tapping it prompts login. | `Log in to enroll in this course` (snackbar with a "Log in" action that replaces the stack) |
| Checkout sheet | yes | no | never reached | — |
| Manual QR sheet | yes | an order must exist | never reached | — |
| `POST /enrollments/intent` | yes | — | `401` | — |
| `POST /payments/:provider/initiate` | yes | must own the order (`403` otherwise) and it must be `pending` (`409`) | `401` | — |
| `GET /payments/:provider/status/:providerRef` | yes | — | `401` | — |
| `GET /payments/:provider/success` · `/failure` | **no** — anonymous by design | — | n/a, gateway-only | — |
| `GET /settings/payment-qr` | yes | none beyond being signed in | `401` | — |
| `POST /transactions/:id/payment-proof` | yes | own order, still `pending` | `401` | — |
| My Transactions screen | **yes** | no | Login gate | title `Track your payments`, body `Log in to see every order and its payment status.`, action `Log in` |
| Payment detail screen | yes | own order (404 otherwise) | `401` / the screen's error state | `Payment not found.` / `No payment found for this course. It may have been removed.` |
| `POST /refunds` | yes | the transaction must be the caller's and **`completed`** | `401` | client pre-check messages in §13 |
| Course content (lessons, resources, quizzes) | yes | per the tier table in §5 | `401` without a token; `403` when signed in but not entitled | `You must be enrolled in this course to access its resources` |
| `POST /resources/:id/submissions` (assignments) | yes | **any** enrolment tier — free tier counts | `403` | `You must be enrolled in this course` |
| Writing a review | yes | enrolled | `403` | — |

---

### 18. Notifications that land on a payment

Four notification types concern money, and all four resolve to the payment
screen (`lib/feature/notification/presentation/notification_deep_link.dart`).
They are grouped in the preferences UI under **`transactionUpdates`**, labelled
`Payments & refunds` / `Checkout, payment confirmations and refund decisions`.

| Type (wire) | Target | Where it opens |
|---|---|---|
| `transaction_initiated` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `refund_approved` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `refund_rejected` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `transaction_completed` | **`{ type: "course", id: <course id>, courseId: <course id> }`** | see below |

`transaction_completed` is the awkward one: its contract target is the *course*,
not the order the student is being told about, and **the order id is not in the
payload**. `relatedId` is documented as "meaning depends on type, display only",
and has been observed carrying the *course* id (`relatedId: 72` alongside
`target(course, id: 72, courseId: 72)`). So:

- `relatedId` absent, or equal to the course id → indistinguishable from the
  course, so route to `/transactions/course/<courseId>` and let the screen find
  the order.
- `relatedId` present and **different** → it can only be the order id, so use it
  as `/transactions/<relatedId>?courseId=<courseId>`, passing the course along as
  the cross-check that catches it being something else entirely.

Either way the destination exists before the tap, so navigation stays
synchronous and the screen owns loading and error. If no order can be found the
screen offers the course — it can degrade, but not dead-end.

There is **no notification for a manual payment being approved** as such: the
student learns it from `myEnrollmentStatus` flipping to `active` on the next
course fetch (or from `transaction_completed`, if the backend emits one for
manual approvals — **UNVERIFIED**).

---

### 19. Payments on the website — design guidance

> **This section is design guidance for the web build, not a transcription of
> existing behaviour.** Everything above is what the repo does. Everything here
> is what the website *should* do, derived from that plus
> `docs/payment_api.md`'s web notes. Items the repo cannot answer are marked
> UNVERIFIED and repeated in §21.

#### Why the website exists

The iOS app cannot sell: its mechanism (QR codes) is named outright by guideline
3.1.1, and the cohort-class exception does not apply (§16). The website is under
no such rule. **Selling is the website's reason to exist**, so checkout is not a
secondary surface there — it is the primary one.

#### Which methods work in a browser

| Method | Browser-viable? | How |
|---|---|---|
| **eSewa ePay v2** (`provider: "esewa"`) | ✅ Yes — this is its native form factor | `intent` returns `{ method, url, fields }`; render a hidden `<form>` and submit it. Return via `success_url`/`failure_url` → backend verify → redirect to your return route → confirm with the status poll. |
| **eSewa Mobile SDK** (`provider: "esewa_sdk"`) | ❌ No | A native SDK. **Never request `esewa_sdk` from the web**, and never poll a web ref against `esewa_sdk` or vice versa — separate transaction namespaces. |
| **Manual / bank-QR** (`provider: "manual"`) | ✅ Yes, unchanged | `intent` → render the QR from `GET /settings/payment-qr` → collect a phone number + a file → `POST /transactions/:id/payment-proof` as multipart. Same admin-review wait. |
| **Khalti** | ❓ | Not implemented anywhere; see §8. UNVERIFIED. |

Recommended default on the web: **eSewa ePay v2**, with manual/QR as a clearly
labelled fallback ("Scan, upload proof — an admin reviews it shortly"). Note the
app currently has eSewa commented out and manual as the *only* method; that is a
mobile-side decision, not a backend constraint, and the web should not inherit
it.

#### The redirect-return flow a browser needs

```
browser                        your web app                backend                     eSewa
  │  click Continue                  │                         │                         │
  │─────────────────────────────────▶│ POST /enrollments/intent│                         │
  │                                  │────────────────────────▶│ creates txn(pending)    │
  │                                  │◀────────────────────────│ + payment(initiated),   │
  │                                  │ {transaction, payment}  │   signs the form        │
  │  persist providerRef + txn id    │                         │                         │
  │  auto-submit hidden <form> ──────┼─────────────────────────┼────────────────────────▶│
  │                                  │                         │        hosted checkout  │
  │                                  │                         │◀── GET success_url ─────│
  │                                  │                         │ verifies S2S, grants,   │
  │                                  │                         │ 302 → return URL        │
  │◀─────────── 302 ─────────────────┼─────────────────────────│                         │
  │  /checkout/return?status=…&txn=… │                         │                         │
  │                                  │ GET /payments/esewa/status/:providerRef           │
  │                                  │────────────────────────▶│ re-verifies S2S         │
  │                                  │◀── {accessGranted:true} │                         │
  │  unlock + re-fetch the course    │                         │                         │
```

Concrete requirements:

1. **Two return routes**, e.g. `/checkout/return` and `/checkout/failed`. They
   read the query string only as a **signal to proceed**, never as proof.
   `docs/payment_api.md` says the backend `302`s to the *app* deep link
   `course_fisher://payment?status=success&txn=3300`. **UNVERIFIED:** whether the
   backend can be configured to redirect to a web URL instead, or whether the web
   client must supply its own return URL. Resolve this before building — it is
   the single highest-risk unknown in the web checkout.
2. **Verification is the server's job, on the server's terms.** The only thing
   that unlocks a course is `accessGranted: true` from
   `GET /payments/:provider/status/:providerRef`. Do not write access to your own
   session/state from the redirect params. Both `success` and `status`
   independently re-check with eSewa before unlocking — that is the whole reason
   the flow is not one endpoint.
3. **Poll on arrival, and keep polling briefly.** Mirror the app's numbers as a
   starting point: 4 attempts, 3 s apart, pending is never a failure, and after
   the budget expires park the page on a "still processing — check again" state
   with a manual re-poll button rather than declaring failure. A poll request
   that itself keeps erroring should also land on "check again", because the poll
   is idempotent.
4. **Persist `providerRef` and `transaction.id` somewhere that survives the
   redirect.** A tab that navigates away to eSewa and comes back has lost
   in-memory state. Server-side session is best; `sessionStorage` keyed by
   course id is the minimum. Do not rely on the query string carrying either.
5. **Close the loop on the course.** After `accessGranted`, re-fetch
   `GET /courses/:id/preview` (or `/enrollments/course/:courseId`) so the UI
   flips from "Enroll" to "Go to course" from the server's answer, not from a
   local assumption.

#### How to resume an interrupted checkout on the web

Implement §10 verbatim. The web has *more* ways to be interrupted than mobile —
a closed tab, a different device, a browser that ate the redirect — so this is
not optional:

```
On any POST /enrollments/intent that returns 409:
  GET /transactions?status=pending            (or /transactions/my?status=pending — see §21)
  find the first row with courseId == <course> && status == "pending"
    found → POST /payments/esewa/initiate { transactionId }  → re-render the form
             (for manual: GET /transactions/:id, and if paymentProofUrl is set,
              show "under review" instead of the upload form)
    none  → treat the 409 as "already enrolled": surface the server's message and
            re-check the course's enrolment state
```

Additionally, on loading a course page, it is worth proactively checking for a
pending order for that course so the CTA can read "Resume payment" rather than
"Enroll now" and then 409. The mobile app does not do this (it discovers the
pending order only via the 409), but the web can afford the extra request and it
removes a confusing dead-end.

#### Receipts on the web

- Show the **ledger** exactly as §11 specifies — order number, placed, reviewed,
  price, discount, paid amount — because that is the itemisation students
  already recognise from the app.
- Offer the **invoice PDF** via `GET /transactions/:id/invoice`
  (`application/pdf`). The app never calls it; the web is the natural home for
  a printable receipt. Serve it as a download/new-tab link, not an inline
  `<img>`.
- **Signed URLs expire.** `paymentProofUrl`, `billImage`, `invoiceImage` and the
  `GET …/receipt` URL (`{ url, expiresAt }`, unix seconds) are all
  time-limited. Re-fetch the transaction (or the receipt endpoint) on each view;
  never bake a signed URL into a cached page, an email, or a shared link.
- Email receipts are **UNVERIFIED** — nothing in the repo shows the backend
  sending one.

#### Web-specific things to get right that mobile side-steps

- **Do not send `provider: "esewa_sdk"`.** It is the mobile product.
- **Re-check the price server-side.** The web can show a stale price after a
  backend change; the `payment.config.productPrice` / `fields.total_amount` the
  server mints is the only amount that will verify.
- **Coupon handling matches the app's rule:** send `couponCode` only when it is
  non-empty *and* the selection is not free; sending one with `mode: "free"` or
  on a wholly-free course is a `400`.
- **Bundles.** Offer them exactly as §9 describes, including the
  "a free course can still have a paid installment" trap, and including showing
  an owned installment as owned rather than for sale.
- **Multi-tab / double-submit.** `intent` is not idempotent. Disable the CTA on
  the first click and treat a 409 as the resume path, not an error.
- **Manual proof upload** needs a real file input with client-side type and size
  validation. The app's copy claims "Image, max 10MB" but enforces nothing;
  the server's real limits are UNVERIFIED (§21), so validate conservatively and
  surface the server's `400` message when it refuses.

---

### 20. Compliance note

The website may sell course access freely — Apple's guidelines bind apps
distributed through the App Store, not a merchant's own website. The **iOS app**
must not link to, advertise, or otherwise steer users toward that web checkout
without Apple's External Purchase Link entitlement: guideline 3.1.3(a) treats
the steer itself as the violation, which is why the app's own
`kPurchasesUnavailableMessage` says only "This course isn't available for
enrolment in the app right now." and its test asserts the string mentions no
website, browser, URL, or dashboard. Keep the two surfaces independent: the
website sells, the iOS app stays silent about it, and any future change to that
arrangement starts with obtaining the entitlement rather than with editing the
copy. (Google Play is unaffected by 3.1.1 but has its own Payments policy
requiring Play Billing for in-app digital purchases; that decision is still open
in `store/play/BLOCKERS.md`, and eSewa is already switched off in the app's UI,
leaving manual/QR as the only live method on Android.)

---

### 21. Backend gaps and open questions

#### Path and contract discrepancies between the app and `docs/student_api.md`

| # | Issue | Detail |
|---|---|---|
| 1 | **`/transactions` vs `/transactions/my`** | The app calls `GET /transactions` with `status` and `courseId` query params. `docs/student_api.md` documents `GET /transactions/my`. The app's own endpoint file asserts `/transactions` "takes `status` and `courseId` as query parameters", implying it was verified live, but the doc was never updated. **Confirm which path the server serves, and document the other as an alias or remove it.** |
| 2 | **`?courseId=` on the transactions list is undocumented** | The app relies on it for by-course order lookup (the course-detail receipt button and every `transaction_completed` notification). `docs/student_api.md` lists only `status`. **Confirm it exists and is an exact match on the course.** |
| 3 | **`POST /transactions/:id/payment-proof` is undocumented** | The app's manual checkout depends on it entirely. The docs describe `POST /transactions/:id/receipt` instead (single `file` field, 5 req/min). These look like two different endpoints for overlapping jobs. **Which is canonical? Does `payment-proof` also take `phoneNumber`? Is it rate limited?** |
| 4 | **`GET /settings/payment-qr` is undocumented** | The only source of the manual-payment QR. **Confirm the path, the response key `paymentQrImageUrl`, and whether there will ever be more than one QR (per course? per amount?).** |
| 5 | **`GET /refunds` and `GET /refunds/:id` are undocumented** | `docs/student_api.md` lists only `POST /refunds`. The app reads the list (with `limit: 100`) to discover whether a request already exists. **Confirm both, their query params, and the response envelope.** |
| 6 | **`/payments/:provider/*` is absent from `docs/student_api.md`'s index** | `initiate`, `status`, `success`, `failure` appear only in `docs/payment_api.md`. Fold them into the student reference. |

#### Missing fields and endpoints

| # | Ask | Why it matters |
|---|---|---|
| 7 | **A `myRefund` (or `refund`) field on the transaction** | Today the payment screen spends a whole extra request (`GET /refunds?limit=100`) on every completed order just to learn whether a refund was already filed, then filters client-side. One nullable field on the transaction removes the request and the filtering. |
| 8 | **A `transactionId` filter on `GET /refunds`** | Failing #7, `GET /refunds?transactionId=` would at least replace the fetch-all-and-scan. |
| 9 | **`transactionId` always echoed on `POST /refunds`** | The response may omit it, which is why the client backfills it in two places. |
| 10 | **A way to learn a manual payment's outcome without polling a course** | Manual approval has no status endpoint and (apparently) no dedicated notification. The student discovers it by re-opening the course. A `transaction_completed` on manual approval, or a light `GET /transactions/:id` push, would close this. |
| 11 | **Real pagination used on `/transactions`** | Client-side gap, not a backend one, but note it: the app sends no `page`/`limit`, so it shows at most the server default of 10 orders. The web must page properly. |
| 12 | **Khalti** | Named in the project notebook, implemented nowhere. Does a `khalti` provider exist? What is its `payment` object shape, its `providerRef`, and does `GET /payments/khalti/status/:ref` exist? |

#### UNVERIFIED — things the repo simply does not answer

| # | Unknown | Impact |
|---|---|---|
| 13 | **Whether `POST /enrollments/intent` accepts more than one id in `bundleIds`** | The app always sends exactly one. A web "buy two installments at once" flow depends on the answer. |
| 14 | **What the backend's redirect target is for a *web* eSewa return** | `docs/payment_api.md` shows the backend `302`ing to the mobile deep link `course_fisher://payment?status=…&txn=…`. Can it be pointed at a web URL? Is the return URL configurable per request, per client, or fixed? **Highest-risk unknown for the web build.** |
| 15 | **The manual proof upload's real limits** | The app's copy says "Image, max 10MB" but nothing enforces it. Accepted MIME types, max size, and whether a PDF is allowed are all unknown. |
| 16 | **Whether a second `payment-proof` upload replaces the first or errors** | Determines whether the web can offer "replace my screenshot" before review. |
| 17 | **Whether `transactionStatus` (from the status poll) ever disagrees with `accessGranted`** | The app parses it and never reads it. If it can disagree, the web may want to surface it. |
| 18 | **What `payment.kind` can be besides `"sdk"`** | Seen only as `"sdk"` in the mobile config and implied `"form"`-shaped for web, but the web response's `payment` object in `docs/payment_api.md` carries no `kind` at all. |
| 19 | **Whether the backend emails a receipt or invoice** | Nothing in the repo indicates it does. |
| 20 | **Whether `GET /transactions/:id/invoice` exists for a `manual` order, or only for gateway payments** | The app never calls it, so this has never been exercised. |
| 21 | **The `contactPhone` field's intended use** | Parsed from four aliases on the transaction and rendered by nothing. Should the payment screen show "paid from 98…"? |
| 22 | **Coupon validation feedback** | There is no "validate this coupon" endpoint and no UI for a rejected coupon: an invalid code simply surfaces whatever `intent` returns. A `POST /coupons/validate` (or a `discountAmount` echo before payment) would let the web show the discount before committing. |


---

## Part 5 — The Classroom: Learn Screen, Modules, Quizzes, Assignments, Attendance

### Scope

This document specifies **the classroom** — the screen an enrolled student
lands on to actually study a course, and everything hanging off it: the daily
module feed, the class hero with its join/recording actions, the per-module
Notes / Resources / Assignments / Announcements tabs, assignment submission,
progress reporting, in-classroom paywalls (locked days and `payment` slot
cards), and media playback. It also specifies, explicitly and separately, the
parts of the "learning" API surface that the mobile app **does not implement at
all** — quizzes, live-class sessions, attendance, the `/questions` Q&A tree and
lesson-level progress — because a web build that reproduces the app 1:1 must
know which of those are product decisions rather than omissions, and because
the web build is expected to go further (it must also *sell*, which the iOS app
cannot).

Everything below is derived from the Flutter source. Where the repo does not
answer a question it is marked **UNVERIFIED**. Paths are cited in parentheses
as provenance only — you do not need them, every behaviour is restated here.

Sibling documents in `docs/web/`: `02-api-and-conventions.md` (envelope,
errors, auth headers), `04-course-detail.md` (the pre-enrolment page and its
`myEnrollmentStatus` gate), `05-checkout-payments.md` (eSewa / manual-QR
checkout in full), `07-chat-and-forum.md` (the two FAB destinations from this
screen), `08-notifications.md` (the deep links that open this screen).

### 1. Implementation matrix — what exists, what does not

The mobile classroom is built entirely around **modules** ("days" of a live
cohort). Several endpoints that the backend documentation groups under
"Learning" have **no caller anywhere in the app**; they exist only as unused
path constants (verified: `grep` for each symbol across `lib/` and `test/`
returns only the constant's own declaration in
`lib/core/network/api_endpoints.dart`).

| Area | Status in the app | Notes |
|---|---|---|
| Module feed + day strip | ✅ shipped | `GET /courses/:id/modules` |
| Single module detail | ✅ shipped | `GET /courses/:courseId/modules/:moduleId` |
| Offer response | ✅ shipped | `POST .../respond` |
| Installment bundles / unlock | ✅ shipped | `GET /courses/:id/modules/bundles` |
| Module notes | ✅ shipped | `GET /modules/:id/notes` |
| Module resources | ✅ shipped | `GET /modules/:id/resources` |
| Module assignments | ✅ shipped | `GET /modules/:id/assignments` |
| Module announcements | ✅ shipped | `GET /modules/:id/announcements` |
| Per-module progress | ⚠️ fetched, never displayed | `GET /modules/:id/progress/me` — parsed into `ModuleContentState.progress`, and `isCompleted` is exposed as a getter, but **no widget reads either**. See §20. |
| Course progress | ✅ shipped | `GET /courses/:id/progress` — drives the app-bar strip |
| Assignment submissions (list + create) | ✅ shipped | JSON body, **not multipart**; no file picker |
| Curriculum (sections → lessons) | ⚠️ fetched, mode disabled | `GET /courses/:id/curriculum` is called on every load and stored, but the Live Classes ↔ Course Content toggle is hard-disabled. See §21. |
| **Quizzes** | ❌ **not implemented** | No service, cubit, model, screen or call. §25 |
| **Live-class sessions** (`/courses/:id/sessions`, `/sessions/:id`) | ❌ **not implemented** | §26 |
| **Attendance** (`/courses/:id/attendance/me`) | ❌ **not implemented** | §26 |
| **Q&A** (`/courses/:id/questions`, `/questions/:id`, `/answers/:id`) | ❌ **not implemented** | The shipped discussion surface is the **forum** (`/courses/:id/forum/threads`), a different API. §27 |
| **Lesson progress** (`PUT /lessons/:lessonId/progress`) | ❌ **not implemented** | Nothing ever reports watch progress. §28 |
| Certificates | ❌ not implemented | Out of scope for this doc |

> The backend doc `docs/student_api.md` carries an "Implementation status"
> table that is **stale** (it claims course detail, enrollments and the player
> are "not started"). Ignore it; the matrix above is from the code.

> `docs/student_api.md` also **does not mention `/modules` at all** — the
> entire module system, which is the whole classroom, is undocumented there.
> The authoritative module contract in this repo is `lib/temp.md` §3 and §5
> (a backend hand-off note), cross-checked against the parsers. Both are
> reproduced below.

---

### 2. Route, entry points and access control

#### Route

| | |
|---|---|
| Path | `/courses/:courseId/learn` |
| Route name | `learn` |
| Path parameter | `courseId` — parsed with `int.tryParse`; a non-integer renders a "Not found" screen (`AppBar` title `Not found`, body `Page not found`) |
| Query parameter | `moduleId` — optional integer, "open on this class" |
| Router `extra` | the course title as a bare `String`, so the app bar reads correctly before any data lands. On the web, carry this in router state or accept it being absent — the title falls back to the loaded state and then to the literal `Course`. |

(`lib/config/router/app_router.dart`, `lib/config/router/app_routes.dart`)

Web equivalent: `/courses/12/learn?moduleId=88`. The title hint is a nicety,
not a requirement.

#### Entry points

1. **Course detail → "Go to course"** — only rendered when
   `myEnrollmentStatus == "active"` (`state.hasPurchased`). Pushes
   `/courses/{id}/learn` with the course title.
2. **Course detail → post-checkout success dialog CTA** — the same push, fired
   from the `enrolled` / `unlocked` celebration.
3. **My Learning → "Continue learning" resume card** — pushes
   `/courses/{enrollment.course.id}/learn` with `enrollment.course.title`.
   (Tapping the body of a My Learning card goes to **course detail**, not the
   classroom; only the resume card goes straight in.)
4. **Notification deep links** (`lib/feature/notification/presentation/notification_deep_link.dart`):
   - target type `module` → `/courses/{courseId}/learn?moduleId={id}` (needs
     `courseId`; without it the link is dropped)
   - target type `assignment` → `/courses/{courseId}/learn` (no `moduleId` —
     the notification carries an assignment id, which this screen cannot
     select by)
   - target type `lesson` → `/courses/{courseId}/learn` (a lesson target
     carries no section id, so the classroom is as close as the app can get)

#### Access control — exactly what each visitor sees

There is **no client-side enrolment guard on this route**. The router's
redirect (`AppRouter.resolveRedirect`) only cares about session state:

| Visitor | Reaches `/courses/:id/learn`? | What they see |
|---|---|---|
| Signed-in student, enrolled (`active`) | yes | the classroom |
| Signed-in student, **not** enrolled | yes — no redirect | whatever the server returns. `GET /courses/:id/modules` is enrolled-only, so this is a `403` → both modules and curriculum come back empty → the screen shows the **full-screen failure state** (`Session expired` / the server's message, with a `Try again` button), because `AppErrorView` maps a bare `403` to `UnauthorizedFailure`. |
| Guest (chose "Skip" at login) | yes — guests are explicitly let through every route except splash/onboarding | same as above: the failure state |
| Signed-out, non-guest | **no** — redirected to `/login` | — |

Consequences for the web build:

- **Gate the route yourself** if you want a nicer story than a raw 403 panel.
  The app does not, and that is an accepted rough edge rather than a design.
- Content access is **server-resolved, never inferred**. Per-module access is
  the boolean `isUnlocked` on each module row; per-lesson access is the
  presence of `videoUrl`. Never derive either from prices, sign-in state or
  `isFreePreview`.

#### The two peer destinations

A floating pill docks two actions bottom-right, 56×56 each with a 1px ×
24px divider between them, lifted `16px` clear of the bottom edge:

| Icon | Tooltip | Destination |
|---|---|---|
| `forum_outlined` | `Discussions` | `/courses/{courseId}/forum` (route name `course-forum`), course title as `extra` |
| `chat_bubble_outline_rounded` | `Course chat` | `/courses/{courseId}/chat` (route name `course-chat`), course title as `extra` |

Both are peers of the classroom, not children — see
`07-chat-and-forum.md`. They are one `Material` rather than two FABs (two FABs
on one route collide on hero tags).

---

### 3. Endpoint inventory

Base URL `https://api.coursefisher.com`. Every endpoint below requires the
session bearer token (`Authorization: Bearer <token>`); none is public.
`Content-Type: application/json`. Client timeouts: **connect 3 min, receive
3 min** (`AppConfig`), which is generous by design — Nepali mobile networks.

#### Implemented and called by the classroom

| # | Method | Path | Called by | Query / body | Cadence |
|---|---|---|---|---|---|
| 1 | `GET` | `/courses/:courseId/modules` | `LearnCubit.load` | none | once per load / retry |
| 2 | `GET` | `/courses/:courseId/modules/:moduleId` | `LearnCubit._fetchModuleDetail` | none | **every** selection of an unlocked module (including re-selection) |
| 3 | `POST` | `/courses/:courseId/modules/:moduleId/respond` | `LearnCubit.respondToOffer` | `{"choiceId": "<uuid>"}` or **no body at all** | on tap |
| 4 | `GET` | `/courses/:courseId/modules/bundles` | `LearnCubit.load` | none | once per load / retry |
| 5 | `GET` | `/courses/:courseId/curriculum` | `LearnCubit.load` | none | once per load / retry |
| 6 | `GET` | `/courses/:courseId/progress` | `LearnCubit.load` | none | once per load / retry |
| 7 | `GET` | `/modules/:moduleId/notes` | `ModuleContentCubit.fetch` | none | per unlocked non-slot module, deduped |
| 8 | `GET` | `/modules/:moduleId/resources` | `ModuleContentCubit.fetch` | none | ” |
| 9 | `GET` | `/modules/:moduleId/assignments` | `ModuleContentCubit.fetch` | none | ” |
| 10 | `GET` | `/modules/:moduleId/announcements` | `ModuleContentCubit.fetch` | none | ” |
| 11 | `GET` | `/modules/:moduleId/progress/me` | `ModuleContentCubit.fetch` | none | ” (result unused, see §20) |
| 12 | `GET` | `/courses/:courseId/module-assignments/submissions/mine` | `LearnCubit.load` | none | once per load / retry |
| 13 | `POST` | `/module-assignments/:assignmentId/submissions` | `LearnCubit.submitAssignment` | `{"files": [], "metadata": {"notes": "…"}}` | on submit |

#### Declared in the app but never called

`GET /courses/:courseId/quizzes`, `GET /quizzes/:id`,
`POST /quizzes/:id/attempts`, `GET /courses/:courseId/questions`,
`GET /questions/:id`, `POST /questions/:id/answers`, `PATCH|DELETE /answers/:id`,
`GET /courses/:courseId/sessions`, `GET /sessions/:id`,
`GET /courses/:courseId/attendance/me`,
`PUT /lessons/:lessonId/progress`, `GET /certificates`,
`GET /certificates/verify/:uid`.

See §§25–28 for their documented contracts.

#### Response envelope

Every list parser in the classroom is tolerant of **both** shapes:

```jsonc
[ { … }, { … } ]                      // bare array
{ "data": [ { … } ], "page": 1, … }   // paginated wrapper — only `data` is read
```

(`parseJsonList`, `lib/core/network/json_list_parser.dart`) Anything that is
neither yields an **empty list**, not an error.

Every *object* parser (module detail, course progress, a created submission,
an offer response) casts the body directly to a map. Two exceptions:

- `POST .../respond` tolerates `{ "data": { … } }` and unwraps it.
- `GET /courses/:id/progress` and `GET /modules/:id/progress/me` do **not** —
  an envelope there throws, and the throw becomes a failure (see below).

#### Error handling

Every call goes through one wrapper that catches *everything* — Dio errors and
parser exceptions alike — and returns a `Result` (`Success` | `ResultFailure`).
A failure carries a normalised `Failure` with a display message, a title and an
icon:

| Condition | Failure | Title | Default message |
|---|---|---|---|
| offline / socket error | network | `No connection` | `No internet connection. Please check your network.` |
| connect/send/receive timeout | timeout | `Timed out` | `The request timed out. Please try again.` |
| `401`, or `403` **without** a `code` field | unauthorized | `Session expired` | `Your session has expired. Please sign in again.` |
| `403` **with** a `code` | server (403) | `Server error` | the server's `message` |
| `404` | notFound | `Not found` | `We couldn't find what you were looking for.` |
| `422` | validation | `Check your input` | `Please correct the highlighted fields.` |
| other 4xx/5xx | server | `Server error` | the server's `message`, else `Request failed (<status>).` |
| parser threw | unknown | `Something went wrong` | the exception's `toString()` |

A server message is extracted from the body when present. **Nothing in the
classroom retries automatically** and nothing backs off — a retry is always a
user action.

---

### 4. Load order and the request fan-out

On mount the classroom creates **four** independent state containers:

1. `LearnCubit` — created and `load(courseId, courseTitle, initialModuleId)`
   called immediately.
2. `ModuleContentCubit` — created idle; driven by the selection.
3. `CheckoutCubit` — eSewa checkout (currently unreachable, see §13).
4. `ManualCheckoutCubit` — manual/QR checkout.

#### `LearnCubit.load` — five requests, fully concurrent

```
emit(status: loading, courseId, courseTitle)      // skeleton appears

  ── all five kicked off together, then awaited in order ──
  GET /courses/:id/modules
  GET /courses/:id/curriculum
  GET /courses/:id/progress
  GET /courses/:id/module-assignments/submissions/mine
  GET /courses/:id/modules/bundles

if (modules.isEmpty && curriculumSections.isEmpty)
      → emit(status: failure, failure: modulesFailure ?? curriculumFailure)
else  → emit(status: success, …, mode: liveClasses,
             selectedModuleId: <auto-picked>, selectedSectionId, selectedLessonId)
        then GET /courses/:id/modules/:selectedModuleId   (if the pick is unlocked)
```

Rules the web build must copy:

- **Every side load is non-fatal.** A failed `/progress` just hides the
  progress strip. Failed `bundles` just means a locked class shows a plain
  lock note with no price. Failed `submissions/mine` means every assignment
  reads `Not submitted`. Only the combination *no modules **and** no
  curriculum sections* is a screen-level failure.
- The failure surfaced in that case is the **modules** failure when the
  modules call failed; otherwise the curriculum failure.
  (If modules succeeded-but-empty *and* curriculum succeeded-but-empty — a
  published course with nothing in it — the code casts the curriculum result
  to `ResultFailure?`. Because `Success` is not a `ResultFailure`, that cast
  throws a `TypeError` inside the cubit. **Do not reproduce this**: emit a
  proper empty state instead. In practice the app avoids it because a
  class-less *enrolled* course still returns curriculum sections, or because
  the 403 path makes modules a genuine failure.)
- Awaiting the five futures sequentially after creating them all is
  deliberate — they run in parallel; only the `await`s are ordered.

#### The selection → content cascade

A `BlocListener` on `LearnCubit` fires whenever `status` becomes `success`
**or** `selectedModuleId` changes, and decides what the sub-tabs get:

| Selected module | Action | Requests |
|---|---|---|
| `null` (course has no classes) | `ModuleContentCubit.clear()` | none |
| locked (`isUnlocked == false`) | `showEmpty(id, locked: true)` | **none** — the single-module endpoint `403`s on a locked module, so there is nothing to fetch |
| a slot card (`type != "regular"`) | `showEmpty(id, locked: isLocked)` | **none** — a slot card renders its own body, not the four tabs |
| an unlocked class | `ModuleContentCubit.load(id)` | the five per-module GETs (7–11) |

Note `load` is called **without** a `courseId`, so
`ModuleContentState.submissionsByAssignmentId` stays empty on this screen.
Assignment submit state is read from the **course-wide** map on `LearnCubit`
(endpoint 12), fetched once per load. Practical effect: a submission created
on another device does not appear until the whole screen reloads.

#### Skeleton

While `status == loading`, `LearnSkeleton` renders (top to bottom):

- a 16:9 shimmer block, square corners, full width
- a `46px` shimmer pill, radius `12` (= `radius*2 + 4`), inset `16px` L/R,
  `8px` top, `4px` bottom (this mirrors the now-disabled mode toggle)
- a column inset `24px` L/R, `16px` top, `8px` bottom: shimmer bars
  `220×20`, gap `8`, `120×14`, gap `16`, `300×13`, gap `6`, `260×13`
- a row inset `24px` L/R: shimmer bars `56×16`, gap `24`, `76×16`, gap `24`,
  `96×16` (the sub-tab bar)
- gap `16`, then a list inset `24/0/24/32` of three `84px`-tall shimmer cards
  separated by `8px`

The swap loading → success → failure runs through one cross-fader: **350 ms**,
`easeOutCubic` in / `easeInCubic` out, with the incoming child sliding up from
`+3.5%` of its height. Each state is keyed (`'loading'` / `'success'` /
`'failure'`) so the switch actually animates.

#### Refresh

There is **no pull-to-refresh on the success state** — deliberately. The
success body is a scrolling player above a tab view, and a screen-wide vertical
drag would fight both the player and the tabs' own scrollables. Refresh is
available only:

- on the **failure** state (a `RefreshIndicator` wrapping the error panel, and
  the `Try again` button), both calling `LearnCubit.retry()`
- implicitly, after a payment lands (see §13) — the checkout listeners call
  `retry()`
- per-module, via the `Retry` button when *all four* content lists failed

`retry()` re-runs `load(courseId, courseTitle: state.courseTitle)` — note it
does **not** carry the deep-linked `initialModuleId` through, so a retry
re-runs the auto-pick.

---

### 5. `LearnCubit` state machine

#### Status

```
LearnStatus = loading | success | failure
```

There is no `idle` — the cubit is constructed at `loading` and `load()` is
called synchronously on creation.

#### State shape

| Field | Type | Meaning / default |
|---|---|---|
| `status` | enum | `loading` |
| `failure` | `Failure?` | set only on the screen-level failure |
| `courseId` | `int?` | carried **on the state**, not just the cubit, because the checkout sheet opened from a locked class needs to know what it is buying into |
| `courseTitle` | `String` | `''` |
| `modules` | `List<CourseModuleModel>` | the whole feed in display order — classes **and** slot cards |
| `bundles` | `List<CourseBundleModel>` | installment ladder |
| `sections` | `List<CourseSectionSummary>` | curriculum (sections → lessons) |
| `progress` | `CourseProgressModel?` | course-wide completion |
| `submissionsByAssignmentId` | `Map<int, AssignmentSubmissionModel>` | keyed by `assignmentId` |
| `mode` | `liveClasses \| courseContent` | **always `liveClasses`** — see §21 |
| `selectedModuleId` | `int?` | |
| `selectedSectionId` | `int?` | |
| `selectedLessonId` | `int?` | |

#### Derived getters (reimplement these exactly)

| Getter | Definition |
|---|---|
| `dayModules` | `modules.where(type == "regular")` — used for counts, never for tabs |
| `noticeModules` | `modules.where(type == "notification")` — pinned **above** the class card |
| `dayStripModules` | `modules.where(type != "notification")` — what the tab strip shows |
| `isSlotSelected` | selected module's `type != "regular"` |
| `selectedDayLabel` | the label the tab bar would give the selected module (`"D3"`, `"Offer"`, …), computed over the **whole** `modules` list so hero and tab always agree |
| `hasModules` / `hasCurriculum` | list non-empty |
| `showModeToggle` | **hard-coded `false`** |
| `selectedModule` / `selectedSection` / `selectedLesson` | linear lookup by id |
| `selectedVideoUrl` | live-classes mode: `module.hasRecording ? module.recordedClassUrl : null`. Course-content mode: `selectedLesson.videoUrl` (the server strips it when locked) |
| `bundleFor(moduleId)` | the first bundle whose `moduleIds` contains it, else `null` |
| `canUnlock(moduleId)` | `bundleFor(id) != null && !bundle.isOwned` |
| `nextPayableBundle` | the **lowest `order`** bundle the student does not own; `null` once everything is paid for |
| `hasLockedClasses` | any **non-slot** module with `isUnlocked == false` |
| `submissionFor(assignmentId)` | map lookup |

#### Commands

| Command | Effect |
|---|---|
| `load(courseId, {courseTitle, initialModuleId})` | §4 |
| `selectModule(moduleId)` | sets `selectedModuleId`, forces `mode = liveClasses`, then fires the detail fetch (skipped if locked) |
| `selectLesson(sectionId, lessonId)` | sets both ids and `mode = courseContent` (unreachable today) |
| `setMode(mode)` | sets `mode` (unreachable today) |
| `submitAssignment(assignmentId, notes) → Future<bool>` | `POST` endpoint 13; on success folds the returned submission into `submissionsByAssignmentId`. Returns `true`/`false` — **no optimistic update, no rollback**: the map changes only after the server confirms. |
| `respondToOffer(moduleId, {choiceId}) → Future<Failure?>` | `POST` endpoint 3; on success sets `hasResponded = true` on that module locally. Returns `null` on success, the `Failure` otherwise. Again **not optimistic** — the card flips only after the POST returns. |
| `retry()` | re-runs `load` with the stored `courseId` and current `courseTitle`; drops `initialModuleId` |

#### Two `copyWith` quirks to be aware of (and to fix, not copy)

`LearnState.copyWith` uses `x ?? this.x` for **every** field, including the
nullable ones. Therefore:

- `failure` can never be **cleared** by a `copyWith` — once set it persists.
  In practice this is harmless because the failure path always emits a fresh
  `LearnState(...)` rather than a `copyWith`.
- `selectedModuleId` can never be set back to `null`. Same mitigation.

A web implementation with explicit "clear" semantics is strictly better; just
make sure the *observable* behaviour matches (failure and selection are only
ever reset by a full reload).

#### `safeEmit`

Every emit after an `await` goes through a guard that drops the emit if the
container has been disposed. Reimplement as an "is this component still
mounted / is this request still the current one" check; without it, navigating
away mid-load throws.

---

### 6. The modules feed — `GET /courses/:courseId/modules`

The single most important endpoint in the classroom. **Enrolled students only**
(`403` otherwise). Returns every *published* module the caller may see, already
in display order.

#### Request

```http
GET /courses/12/modules
Authorization: Bearer <token>
```

No query parameters are sent. (The backend note describes no filters here
either.)

#### Response — realistic example

A feed mixing classes and slot cards, exactly as the app receives it. Note how
**trimmed** the list rows are: no links, no schedule.

```jsonc
[
  {
    "id": 27,
    "title": "You will get first 2 live classes for free",
    "description": null,
    "type": "offer",
    "offerData": null,              // trimmed on the list; arrives on detail
    "status": "completed",
    "isAdminCreated": true,
    "isUnlocked": true,
    "hasResponded": false           // present only when type === "offer"
  },
  {
    "id": 16,
    "courseId": 12,
    "bundleId": 3,
    "title": "JavaScript Fundamentals & the DOM",
    "description": "Variables, functions, control flow.",
    "order": 2,
    "type": "regular",
    "status": "scheduled",
    "isUnlocked": true
  },
  {
    "id": 17,
    "courseId": 12,
    "bundleId": 4,
    "title": "React.js: Components, Hooks & State",
    "order": 7,
    "type": "regular",
    "status": "scheduled",
    "isUnlocked": false             // not paid for
  },
  {
    "id": 28,
    "order": 9,
    "title": "Unlock the advanced track",
    "description": "Continue past this point for Rs. 5,500.",
    "type": "payment",
    "offerData": {
      "layout": "cta",
      "ctaUrl": "https://linkingdreams.com/courses/19/checkout"
    },
    "status": "draft",
    "isUnlocked": true
  }
]
```

The live payload for a running cohort looks different again — every day dated
and already `completed`:

```jsonc
[
  { "id": 1, "courseId": 1, "title": "Day 1", "type": "regular",
    "status": "completed", "liveStartedAt": "2026-06-22T03:15:00.000Z",
    "isUnlocked": true },
  { "id": 2, "courseId": 1, "title": "Day 2", "type": "regular",
    "status": "completed", "liveStartedAt": "2026-06-29T15:21:34.294Z",
    "isUnlocked": true }
]
```

#### Field table

| JSON key | Type | Nullable | Default when absent | UI behaviour |
|---|---|---|---|---|
| `id` | int | no | `0` | identity, tab key, deep-link target |
| `courseId` | int | yes | `null` | informational |
| `bundleId` | int | yes | `null` | **legacy** — a grouping key from the older bundled response. Parsed and merged but **never read** by any widget. Ignore it. |
| `title` | string | no | `''` | hero title (max 2 lines, ellipsis), sheet row title, slot-card title |
| `description` | string | yes | `null` | hero brief: HTML-stripped, max **2** lines, ellipsis; hidden when empty/blank |
| `order` | int | yes | `null` | see the sort rule below |
| `type` | string | yes | `"regular"` | `regular` / `offer` / `payment` / `notification` / `ad`; anything else → `unknown` |
| `offerData` | object | yes | `null` | slot-card body. **Blanked by the server on a locked slot module** — the card then falls back to title + description behind a lock note |
| `joinClassUrl` | string | yes | `null` | *list rows do not carry it*; see §7 |
| `recordedClassUrl` | string | yes | `null` | ” |
| `startTime` | ISO-8601 | yes | `null` | planned start |
| `endTime` | ISO-8601 | yes | `null` | planned end |
| `liveStartedAt` | ISO-8601 | yes | `null` | actual start, stamped when status → `live` |
| `liveEndedAt` | ISO-8601 | yes | `null` | actual end |
| `isPublished` | bool | yes | **`true`** | parsed, never read by any widget |
| `status` | string | yes | `unknown` | `scheduled` / `live` / `completed`; **`draft` and `cancelled` both fall through to `unknown`** — see the gap in §32 |
| `isAdminCreated` | bool | yes | `false` | parsed, never read |
| `isUnlocked` | bool | yes | **`true`** | the authoritative access answer. The default matters: see the trap in §7. |
| `hasResponded` | bool | yes | `null` | only sent for `type: "offer"`; drives the "Response recorded" state |
| `cancellationReason` | string | yes | — | **documented by the backend but NOT parsed by the app.** See §32. |

All timestamps are parsed with a permissive ISO parser; an unparseable or
empty string yields `null` (never an error).

#### Sorting

```
if (any module has a non-null `order`) sort ascending by (order ?? 0)
else keep API order untouched
```

The conditional is load-bearing: the current `/modules` response **stops
sending `order`**, and sorting an all-zero key is not stable in Dart, so an
unconditional sort visibly shuffles the feed between rebuilds. Copy the
condition.

#### `type` — the five slot kinds

| Wire value | Enum | Is a "slot" (not a class) | Accepts a response | Tab label | Card tag |
|---|---|---|---|---|---|
| absent, `""`, `"regular"` | `regular` | no | no | `D1`, `D2`, … | — |
| `"offer"` | `offer` | yes | **yes** | `Offer` | `OFFER` |
| `"payment"` | `payment` | yes | no | `Payment` | `PAYMENT` |
| `"notification"` | `notification` | yes | no | `Notice` | `NOTICE` |
| `"ad"` | `ad` | yes | no | `Ad` | `AD` |
| anything else | `unknown` | **yes** | no | `Info` | `INFO` |

Parsing is `value?.trim().toLowerCase()`. An unrecognised type is treated as a
**card, not a class** — guessing "class" would mint a phantom day tab and fire
five per-module requests at a module that has none.

#### Tab labels

```
day = 0
for each module in dayStripModules:
    if module.isSlot -> label = type.tabLabel     // "Offer" / "Payment" / "Notice" / "Ad" / "Info"
    else             -> label = "D" + (++day)
```

Slot cards keep whatever position the backend gave them and are **skipped by
the numbering**, so day numbers stay continuous:
`[offer, a, b]` → `Offer, D1, D2`; `[a, offer, b]` → `D1, Offer, D2`.

Notices are excluded from the strip (they are pinned above the class card
instead) and this does **not** renumber anything, because the numbering counts
only non-slot modules.

#### Status / lock derivations

| Derived | Rule |
|---|---|
| `isSlot` | `type != regular` |
| `isLocked` | `!isUnlocked` |
| `hasRecording` | `recordedClassUrl` non-null and non-blank after trim |
| `liveClassUrl` | `joinClassUrl` trimmed; **`null` when blank** — an unpublished link arrives as `""`, which must never be handed to a browser |
| `hasLiveClass` | `liveClassUrl != null` |
| `startsAt` | `liveStartedAt ?? startTime` — read the schedule only through this |
| `endsAt` | `liveEndedAt ?? endTime` |
| `isScheduled` | `status == "scheduled"` |
| `isLive` | `status == "live"` |
| `isCompleted` | `status == "completed"` |
| `isToday` | `startsAt` falls on today's **local** date; when `startsAt` is null, falls back to `isScheduled` |
| `hasEnded` | `endsAt != null && endsAt.toLocal() < now` |
| `isOpenToday` | `isToday && isUnlocked && !hasEnded` |
| `isPlayable` | `isUnlocked && (hasRecording \|\| (isLive && hasLiveClass))` |

**Why `isToday` prefers the date over the status:** the backend flips a class to
`completed` the moment it ends, so by lunchtime today's class no longer reads
as `scheduled` — but it is still today's class and the student still wants to
find it. The `status` fallback exists only for a feed that sends no times at
all. Reproduce both halves.

**Why `isOpenToday` is separate from `isToday`:** the UI answers two different
questions. *Which day is this?* (`isToday` — always stated, quietly, even when
locked or over). *Is this the thing to act on right now?*  (`isOpenToday` — the
only case that gets the taller chip, the filled badge and the heartbeat). A
blinking padlock invites a tap that goes nowhere; a class that already ran this
morning has nothing left to hurry to.

---

### 7. Module detail — `GET /courses/:courseId/modules/:moduleId` and the merge rules

#### Why it exists

The list payload is **trimmed**: no `joinClassUrl`, no `recordedClassUrl`, no
schedule, and for slot cards often no `offerData` and no `description`. Every
one of those lives only on the single-module endpoint. So the classroom fetches
detail for whatever module is selected.

#### When it fires

- immediately after `load` succeeds, for the auto-picked module
- on **every** `selectModule` — including re-selecting a day already visited

> **Re-fetching on every pick is deliberate, not a bug.** A class going live,
> its meet link being published, a recording landing — all of it happens while
> this screen is open, so re-selecting a day *is* how a student asks for its
> current state. (Pinned by a test that asserts the call log reads `[16, 16]`
> after selecting D1, D2, D1.)

- It runs for **slot cards too**, not just classes: the list payload can be
  trimmed to a title, and the artwork, pitch and choices a card renders live on
  the detail response.
- It is **skipped entirely for a locked module of any kind.** There is nothing
  to fetch: the endpoint answers `403` rather than degrading, and the list
  already blanked the card's `offerData` on the way out. The hero (or the
  card's own lock note) says so from `title` / `description`, which stay
  readable while locked.

#### Request / response

```http
GET /courses/12/modules/16
Authorization: Bearer <token>
```

```jsonc
{
  "id": 16,
  "title": "JavaScript Fundamentals & the DOM",
  "type": "regular",
  "status": "scheduled",
  "joinClassUrl": "https://meet.google.com/abc-defg-hij",
  "recordedClassUrl": "",              // empty string, NOT null, when unset
  "startTime": "2026-09-28T13:15:00.000Z",
  "endTime": "2026-09-28T14:15:00.000Z",
  "liveStartedAt": null,
  "liveEndedAt": null,
  "cancellationReason": null
  // NOTE: no `isUnlocked`, no `courseId`, no `order`
}
```

A slot card's detail:

```jsonc
{
  "id": 27,
  "title": "You will get first 2 live classes for free",
  "type": "offer",
  "description": "Sit in on the first two sessions, on us.",
  "offerData": {
    "layout": "choices",
    "choices": [
      { "id": "2b31a91a-859c-4d48-b1da-200bd06df8f0", "label": "Count me in" },
      { "id": "bc7c802c-1416-4967-a6c3-e3726eeadda3", "label": "Maybe later" }
    ]
  },
  "liveEndedAt": "2026-07-27T17:03:35.728Z",
  "status": "completed",
  "hasResponded": false
}
```

Errors: `403` if the student is not enrolled / has not purchased the module;
`404` if unpublished.

#### The merge — never replace the row

The detail response is **folded into** the list row it came from, not swapped
for it. Field by field:

| Field | Rule |
|---|---|
| `id` | keep the list's |
| `title` | detail's if non-empty, else list's |
| `courseId`, `bundleId`, `description`, `order` | `detail ?? list` |
| `type` | **detail's only if it is a slot type**, else keep the list's |
| `offerData` | `detail ?? list` |
| `joinClassUrl`, `recordedClassUrl` | `detail ?? list` |
| `startTime`, `endTime`, `liveStartedAt`, `liveEndedAt` | `detail ?? list` |
| `isPublished`, `isAdminCreated` | detail's, unconditionally |
| `status` | detail's, unless detail's parsed to `unknown` — then keep the list's |
| **`isUnlocked`** | **always the list's. Never the detail's.** |
| `hasResponded` | `detail ?? list` |

Two carve-outs, each guarding against a real bug:

1. **Access.** The detail response does not send `isUnlocked`, and the parser
   defaults a missing `isUnlocked` to **`true`**. Taking access from the detail
   payload would therefore quietly unlock every locked class the student
   opened. (The default itself is right for the *list* endpoint — a feed that
   omits the field means "everything is yours" — but it makes the merge
   dangerous.)
2. **Type.** A detail payload that omits `type` parses as `regular`. Taking
   that would turn a slot card into a phantom class with a day number. So only
   a *real slot type* from the detail response overrides the list row.

On failure the merge simply does not happen: the row keeps whatever the list
gave it, no error is shown, and the next pick of that day tries again.

#### `offerData` — one shape, five dresses

The same JSON object is used by `offer`, `payment`, `notification` and `ad`.
Every field is optional.

| Key | Type | Meaning |
|---|---|---|
| `image` | string | static artwork URL (Cloudinary etc.) |
| `layout` | `"cta" \| "choices" \| "info"` | which body to draw; missing/unrecognised → `unknown`, rendered as `info` (copy with no controls is the one layout that cannot misfire) |
| `ctaUrl` | string | where a call-to-action goes — **honoured only when `layout == "cta"`** |
| `choices[]` | array | options for a poll — **honoured only when `layout == "choices"`** |
| `choices[].id` | string | client-generated uuid, stable across admin edits; **this is what goes back in the response body, not the index** |
| `choices[].label` | string | the option's text |
| `choices[].description` | string? | small grey subline |
| `choices[].couponId` | int? | **reference only.** Nothing server-side applies a discount from it; the student still types the coupon code at checkout. Kept so a card can name the code an option corresponds to. |
| `videoUrl` | string | YouTube or Google Drive video — when present the card hero becomes a tappable video thumbnail instead of a static image. **Not in the backend's documented `IOfferData`; the app reads it anyway.** |

The *layout gate is mandatory*: the backend stores whatever it is sent,
including fields the layout does not use. Reading `ctaUrl` on a `choices` card
would surface a stray link; reading `choices` on a `cta` card would render a
poll nobody can answer. Derived accessors:

- `ctaLink` → `null` unless `layout == "cta"`; then the trimmed `ctaUrl`, and
  `null` again if that is empty (**an unset CTA arrives as `""` as often as
  `null`**)
- `pickableChoices` → `choices` only when `layout == "choices"`, else `[]`
- `hasVideo` / `hasImage` → non-null and non-blank after trim

The backend requires **at least 2** non-empty `choices` for
`layout: "choices"` and asks clients to enforce it before submit — that is a
staff-side rule; the student app only reads.

---

### 8. Which day opens — the auto-selection algorithm

Run in this exact order. Every step operates on the **module list after
sorting**.

```
1. deep link:   the module whose id == initialModuleId, if it exists in this
                course AND is not a slot card.            → open it
2. day-to-open: see below                                  → open it
3. fallback:    first non-slot module that is unlocked AND has a recording
                else first non-slot module that is unlocked
                else the first non-slot module
                else null
```

#### Step 2, "the day to open"

Consider only modules that are **not slot cards and are unlocked**:

```
a. the one with status == "live"                    (first in list order)
b. the one that isToday                             (first in list order)
c. among those with a non-null `startsAt`:
     the earliest `startsAt` strictly in the future   ("next class due")
d. among those with a non-null `startsAt`:
     the latest `startsAt`                            ("the cohort is over —
                                                        open on its last class")
e. null  → fall through to step 3
```

Why each branch exists (all four are pinned by tests):

- A student coming back on day 8 wants day 8, not day 1.
- Locked days are **skipped** — landing straight on a paywall is not where a
  student's day starts, so they land on something they can actually watch.
- A class that ran this morning is already `completed`, so "today" must be read
  off the date (`isToday`), not the status.
- A wrapped cohort has nothing today and nothing ahead; its last class is where
  the student left off.

Slot cards are **never** auto-opened. They read as unlocked, so without the
exclusion the screen could land on an advertisement.

The deep link wins over the auto-pick, but only if it names a real, non-slot
module in *this* course — a stale or cross-course link falls back rather than
opening on nothing.

#### Course Content selection (vestigial)

Alongside the module pick, `load` also computes the first `(sectionId,
lessonId)` pair: the first section that has lessons, and its first lesson;
falling back to `(sections.first.id, null)`. Stored but unreachable (§21).

---

### 9. The day strip

Rendered **only when `dayStripModules.length > 1`** — a single-day cohort gets
no strip at all. It is a horizontally scrollable tab bar, left-aligned,
`8px` top padding, `10px` bottom, with a `0.5px` bottom hairline in
`outlineVariant`. Horizontal padding `12px` (= `16 − 4`), per-tab label padding
`4px` each side.

Selection lives on the cubit, not on the tab controller: tapping a chip calls
`selectModule(id)` and the controller follows the state. This keeps the strip
in step with the picker sheet and the auto-pick.

#### Chip geometry

| | |
|---|---|
| Normal chip height | **36px** |
| Today's *open* class | **42px** (`isOpenToday` only) |
| Day chip corner radius | `height / 2` (a pill) |
| Slot chip corner radius | `4px` (`radius`) — square, so a card never reads as a day |
| Day chip min width | `= height` (so a bare "D1" is never narrower than it is tall) |
| Horizontal padding | `8px`, or `12px` on a promoted chip (a taller pill on the same padding reads as stretched, not promoted) |
| Colour/size transition | **200 ms**, `easeOut` — matched to the tab indicator's own travel so the strip moves as one thing |

Only `isOpenToday` is promoted in height. A locked class on its own day stays
normal size: it cannot be opened, so growing it only makes the dead end louder.

#### Status colour and glyph

Evaluated in this order, first match wins:

| Condition | Tint | Glyph |
|---|---|---|
| is a slot card | the type's own tint: **neutral** (`onSurfaceVariant`) for `notification` and `unknown`, **brand pink** for `offer` / `payment` / `ad` | `local_offer` / `payments` / `campaign` / `storefront` / `info_outline` respectively |
| `status == "live"` | error red | `sensors` |
| locked | `onSurfaceVariant` | `lock` |
| `status == "completed"` | success green | `check_circle` |
| `isToday` | brand pink | `today` |
| otherwise | `onSurfaceVariant` | *none* |

Glyph size `14px`, or `16px` on a promoted chip; `5px` gap to the label.

#### Fill, edge and label

- **Selected** chip: solid `primary` fill, `onPrimary` label and glyph,
  transparent border, and a soft brand shadow (`alpha 0.26`, blur 8,
  spread −2, offset `0,3`).
- **Unselected**: a *wash* of its own status colour at `alpha 0.20`, a border
  of the same colour at `alpha 0.42`, and a **high-contrast `onSurface`
  label** — not the status hue. Five words in five colours is what made the
  strip unreadable.
- Today's chip (any state, non-slot) takes a **brand ring** instead:
  `primary` at `alpha 0.55`, width `1.4` — so it stays findable in a strip of
  green ticks once the class is marked completed.

The single dial: raise `0.20` / `0.42` together and every state deepens by the
same amount, so no one status starts shouting over the others. Selection is the
**only** solid fill on the row; status is always a wash plus a small glyph.
Filling every chip with its status colour turns the strip into a row of signal
lights and leaves selection with nothing louder to say.

#### The heartbeat

`isOpenToday && !isSlot` wraps the chip's **glyph** (never the chip body — that
would strobe the whole header) in a soft pulse: opacity `1.0 → 0.2`,
`620 ms` per half-cycle, `easeInOut`, reversing forever. It **stops entirely
under the OS "reduce motion" setting** (the widget reads the accessibility flag
on every build, so it also reacts to the flag flipping while on screen).

Everything else holds perfectly still — including a locked class on its own
day.

#### No shared indicator

There is no tab-bar underline or pill indicator. A single indicator can draw
only one shape, and slot chips are square while day chips are pills, so **each
chip paints its own selected fill**. The label colour animates with the fill
over the same 200 ms (a glyph that flipped to white instantly over a
still-pinking chip is the flicker this avoids).

#### Notices are not in the strip

`type: "notification"` modules are filtered out of the strip and rendered
instead as full cards **pinned above the class hero**, inside the scrolling
header, ahead of everything else. Rationale: "the teacher is absent today" is
worthless if the student has to find it between D4 and D5. They scroll away
with the header rather than pinning, so they never cost the notes list a row.

---

### 10. The class hero card

#### Page composition (live-classes mode, a class selected)

```
AppBar  ── back arrow · course title (1 line, ellipsis) · [progress strip]
Day strip (pinned, only when > 1 strip module)
┌─ one coordinated scroll ─────────────────────────────────────────────────┐
│  header (scrolls away):                                                  │
│    [inline 16:9 player]        ← only when selectedVideoUrl != null       │
│    notice cards (one per `type: "notification"` module)                   │
│    the class hero card                                                   │
│  ────────────────────────────────────────────────────────────────────────  │
│  sub-tab bar  Notes · Resources · Assignments · Announcements   (PINNED)  │
│  the selected tab's list                                                  │
└──────────────────────────────────────────────────────────────────────────┘
                                             [Discussions | Course chat] FAB
```

The header and the tab lists share **one** scroll: dragging a notes list
carries the hero up with it, and only the sub-tab bar pins. This is a
nested-scroll arrangement — a plain column left the header fixed and gave a
long list a letterbox to scroll inside. Every scrollable inside the tab body
must reserve the strip the pinned bar covers, or its first row starts
underneath it. The hero enters with a fade+slide (`FadeSlideIn`, 400 ms,
12px travel) delayed **140 ms**; its inner cluster is delayed **70 ms**.

> In practice `selectedVideoUrl` is non-null only for a class with a recording,
> and the inline player is described by the code as effectively disabled — the
> hero is what carries "Join live class" / "Watch recording". Keep the inline
> player optional.

#### Hero card chrome

- padding `16px` all round
- background: a diagonal gradient of `primary` at `alpha 0.08` → `alpha 0.02`
  (top-left → bottom-right)
- border `1px` `primary` at `alpha 0.16`, corner radius **12px** (`radius + 8`)
- swapped through the 350 ms cross-fader keyed on the module id, so changing
  day animates
- outer padding `16px` L/R, `16px` top, `4px` bottom

#### Row 1 — day badge + status badge (a wrapping row, 8px gap, 4px run gap)

**Day badge**: solid `primary` pill, `10px`/`3px` padding, radius `8px`
(`radius*2`), label upper-cased (`D3`, `OFFER`, …), `onPrimary`, weight 800,
letter-spacing 0.5.

**Status badge** — label and colour, first match wins:

| Condition | Label | Colour |
|---|---|---|
| `status == "live"` | `Live now` | error red |
| `status == "completed"` | `Completed` | success green |
| `isToday` | `Today` | brand pink |
| otherwise | `Scheduled` | `onSurfaceVariant` |

Fill: when `isOpenToday` the badge is **solid** in that colour with `onPrimary`
text; otherwise the colour at `alpha 0.12` with coloured text. Padding
`8px`/`2px`, radius `4px`.

The `today_rounded` glyph (11px, 3px gap) is shown **only when the label is
literally `Today`** — a calendar icon next to "Completed" reads as a second,
contradicting status.

When `isOpenToday`, the whole badge pulses (same 620 ms soft pulse). Every
other status, locked included, is static. A locked class on its own day still
says "Today" — the student wants to know — but quietly, in a wash, holding
still, with the lock panel below carrying the real news.

If `startsAt != null`, the badge is followed by `8px` and the date in
`yMMMd` format (e.g. `Sep 28, 2026`) in `onSurfaceVariant`.

#### Row 2 — title

`module.title`, max **2 lines**, ellipsis, weight 800, line-height 1.25.

#### Row 3 — the class time panel

Rendered **only when `startsAt` or `endsAt` is non-null**; otherwise nothing at
all (no empty panel). `10px` top gap, then a panel: `surface` background,
`10px`/`8px` padding, radius `8px` (`radius + 4`), border `1px` `primary` at
`alpha 0.22`.

Inside, left to right:

1. a circular `primary`-at-`alpha 0.12` dot with a 16px `schedule_rounded`
   glyph in `primary`, padded `5px`
2. `8px` gap
3. a two-line column:
   - **the clock**, loud (weight 800, line-height 1.15, 1 line, ellipsis):
     - both ends known → `7:00 PM – 8:00 PM` (an en-dash with spaces)
     - start only → `7:00 PM`
     - end only → `8:00 PM`
   - **the day**, quiet (weight 600, `onSurfaceVariant`, 1 line):
     - the anchor is `startsAt ?? endsAt`
     - `Today` when the anchor is today's local date **or** `module.isToday`
     - otherwise `MMMEd` (e.g. `Mon, Sep 28`)
     - when there is no start at all, the whole line becomes
       `Ended · <day>` — a class that only reported when it finished reads as
       an end rather than a window
4. the **countdown pill**, docked right, collapsing to zero width on any day
   but the class's own (§11)

All times are formatted in the **viewer's local timezone** (`jm` = 12-hour with
AM/PM, matching Nepal usage).

#### Row 4 — the brief

`module.description`, HTML-stripped, max **2 lines**, ellipsis,
`onSurfaceVariant`, line-height 1.45, `8px` above. Hidden when blank.

#### Row 5 — the one action

Exactly **one** primary action, chosen in this order. Each sits `16px` below
the copy.

**a. Locked** (`isUnlocked == false`):

- If there is **no purchasable bundle** covering this class (either the course
  sends no bundles, or the one covering it is already owned and access has not
  propagated) → a **note panel**, no button:
  - icon `lock_outline`, title `Locked for now`,
    caption `This class unlocks when your enrollment is active.`
- Otherwise → the same note panel with a different caption, **plus** a filled
  button:
  - caption `{bundle.displayTitle} covers this class ({n} class{es}).`
    — `n` = `bundle.moduleIds.length`; the plural suffix is `es` when `n > 1`
    (so `n == 0` prints `0 class`)
  - button `Unlock for free` when the bundle's price is exactly 0, else
    `Unlock for Rs. {price}` with the price printed **with no decimals**
    (`5500`, not `5,500.00`)
  - icon `lock_open_rounded`, 18px
  - tap → the unlock sheet (§14)

**b. There is a live link** (`hasLiveClass`): a filled button
`Join live class` when `status == "live"`, else **`Join class`**, icon
`videocam_rounded` 18px. Tap opens `liveClassUrl` **externally** (new
tab/window on the web; the native app hands it to the OS). On failure:
snackbar `Couldn't open the live class` in error style.

> The live link **wins over a recording whenever the backend still carries
> it**, because `GET /courses/:id/modules/:id` keeps `joinClassUrl` after a
> class ends, and an empty `recordedClassUrl` is sent as `""` rather than
> `null`. A finished class with a meet link therefore offers `Join class`, not
> a "recording is coming" placeholder. Pinned by a test.

**c. There is a recording** (`hasRecording`):

- if the URL is a **YouTube** link → button `Watch recording`, icon
  `play_arrow_rounded` 20px, opens the **in-app** full-screen player (§23)
- anything else (Google Drive, Vimeo, a raw file) → button `Open recording`,
  icon `open_in_new_rounded` 18px, handed to the browser / owning app. On
  failure: snackbar `Couldn't open this recording`.

**d. Nothing to offer**: a note panel, icon `link_off_rounded`, title
`Join class link not available yet`, caption
`No link or recording has been posted for this class.` when
`status == "completed"`, else
`It shows up here the moment your instructor publishes it.`

#### The note panel's shape

Deliberately the same footprint as the button it replaces — `16px` padding,
`surface` at `alpha 0.75`, radius `8px`, `1px` `outlineVariant` border, a
34×34 circular grey glyph holder (`onSurfaceVariant` at `alpha 0.08`, 18px
glyph), `16px` gap, then title (weight 700) over a 2px gap and caption
(`onSurfaceVariant`, line-height 1.35). Without it the card collapses into a
stray grey sentence when a link is missing.

#### The app-bar progress strip

Rendered as the app bar's `bottom` **only when
`progress != null && progress.totalModules > 0`**. Fixed height **50px**,
padding `16 / 0 / 16 / 10`.

- a caption row: `Your progress` (`labelSmall`, `onSurfaceVariant`, weight 700,
  letter-spacing 0.3) on the left; `{completedModules} of {totalModules}
  classes` right-aligned in **brand pink**, weight 800, **1 line with
  ellipsis**
  - The right label must be `Expanded` + ellipsis, **not** pushed by a spacer:
    `11 of 11 classes · 100%` needs 382pt of the 343pt a 375pt-wide phone
    gives this row, and a spacer pushes the count off the edge. The percent
    lives in the bar below, so the count keeps the words.
- `6px` gap
- a `6px`-tall gradient bar, corner radius `8px`: track
  `surfaceContainerHighest`, fill a left-to-right gradient `primary` →
  `primary` at `alpha 0.6`, width `= fraction × available`

---

### 11. The class countdown

A live pill that appears **only for a deadline that falls on today's local
date**. On any other day a ticking number says nothing a date does not.

#### Timing logic, exactly

```
deadline():
    now = local now
    start = startsAt (local)      end = endsAt (local)
    if start != null and start > now  ->  (at: start, live: false)
    if end   != null and end   > now  ->  (at: end,   live: true)
    else                              ->  null          // nothing to count to

view():
    d = deadline()
    if d == null                      ->  render nothing
    if d.at is NOT the same calendar day as now  ->  render nothing
    label = (d.live ? "Ends in " : "Starts in ") + remaining(d.at − now)
```

`remaining(left)`:

| Condition | Format | Example |
|---|---|---|
| `hours > 0` | `{h}h {m}m` | `2h 14m` |
| `hours == 0 && minutes > 0` | `{m}m {ss}s` (seconds zero-padded to 2) | `12m 30s` |
| otherwise | `{s}s` | `45s` |

Coarse while the wait is long, precise when it is nearly up — which also means
the label changes **once a minute**, not once a second, for anything more than
an hour out.

#### Ticker discipline (copy this)

- A **1-second** interval, owned by the countdown leaf alone — a ticker any
  higher up would rebuild the player, the day tabs and every tab body once a
  second.
- A tick re-renders **only when the rendered label (or the live flag) actually
  changed**.
- The timer runs whenever `deadline() != null` — including for a class that is
  not today, so the pill can appear on its own when the date rolls over on a
  screen left open overnight. It is cancelled when there is no deadline left,
  and on unmount.
- The timer state is re-synced when `startsAt` / `endsAt` change.

#### Appearance

`8px` left margin, `8px`/`3px` padding, radius `8px`, background = tint at
`alpha 0.10`. Tint: **error red** while the class is running (`live: true`),
**brand pink** before it starts. Glyph 13px — `sensors_rounded` when live,
`timer_outlined` before — then `5px` and the label (`labelSmall`, weight 800,
tinted).

Sized to its content and nothing more, so a caller can drop it into a row and
get an empty slot back on the days it has nothing to say.

#### It does **not** use `startHour` / `endHour`

The course object carries `startHour` / `endHour` — the cohort's *recurring
daily window* — and those are used on **course cards** elsewhere in the app
(the schedule pill on a rail card). **The classroom never reads them.** Every
time shown inside the classroom comes from the module's own
`liveStartedAt ?? startTime` and `liveEndedAt ?? endTime`. Reproduce that
split: the recurring window is marketing copy on a card; the per-day timestamps
are the truth inside the course.

(For completeness — `startHour`/`endHour` are parsed permissively from
`startHour` / `start_hour` / `startTime` and accept `"06:00"`, `"06:00:00"`,
`"6:00 AM"`, a bare hour `6`, or a full ISO timestamp. They also drive the
backend's `class_reminder` push, which fires ~1 hour before the window opens
and again at start time.)

---

### 12. Slot cards and `POST .../respond`

When the selected tab is a slot card (`type != "regular"`), the whole body
below the day strip is replaced by a single scrollable card, padded `16px`,
entering with a fade+slide. The four sub-tabs are **not** rendered, and **no
per-module content is fetched**.

A `payment` card gets its own layout (§13). The other three share one card.

#### Slot card anatomy

Container: background = the type's tint at `alpha 0.06`, `1px` border of the
same tint at `alpha 0.25`, radius `8px`, clipped, `16px` bottom margin.

1. **Hero media** — only when `offerData` exists and has one:
   - `videoUrl` present → a tappable 16:9 video thumbnail (§23)
   - else `image` present → a 16:9 `cover` image
   - video **wins** over artwork
2. **Body**, `16px` padding:
   - type tag row: the type's 13px glyph, `5px`, the all-caps label
     (`OFFER` / `PAYMENT` / `NOTICE` / `AD` / `INFO`) in the tint, weight 800,
     letter-spacing 0.8
   - `4px`, title (weight 800, line-height 1.3)
   - `4px`, description HTML-stripped, `onSurfaceVariant`, line-height 1.4
     (hidden when blank) — **no line clamp here**, unlike the class hero
   - `16px`, then the body (below)

#### Slot body, decided in this order

```
1. offerData == null:
     if locked  -> a lock note: 18px lock glyph + "Unlocks with your enrollment"
     else       -> nothing at all
2. type == "payment":  see §13
3. layout == "choices" AND type accepts a response (i.e. type == "offer"):
     -> the choice list
4. ctaLink != null (i.e. layout == "cta" with a non-empty url):
     -> one filled button, label "Learn more" for type `ad`, else "Open"
        tap  -> open ctaUrl externally; on failure snackbar
                "Couldn't open this link"
5. type == "offer" (no link, nothing to pick):
     already responded -> the "Response recorded" row
     otherwise         -> one filled button "I'm interested"
                          tap -> POST .../respond with NO body
6. otherwise: nothing. An announcement is finished as it is.
```

Step 5's asymmetry is the point: **an offer still needs a way to say yes; an
announcement does not.** An offer nobody can answer is a dead card.

#### The choice list (a poll)

- one row per choice, `8px` apart
- each row: `surface` background (or success-green at `alpha 0.10` once
  picked), radius `4px`, `1px` border (`outlineVariant`, or success green at
  width `1.5` when picked), padding `16px`/`10px`
- leading glyph 20px: `radio_button_off_rounded` normally,
  `check_circle_rounded` in success green once picked
- `10px`, then the label (weight 700) over a 2px gap and the optional
  `description` (`labelSmall`, `onSurfaceVariant`)
- **one tap is the whole interaction** — there is no separate submit to hunt
  for
- once answered, **every** row becomes non-tappable and a `Response recorded`
  row (success glyph 18px + green weight-700 text) appears `8px` below the
  list. The API takes one response per student, and re-tapping would just fail.
- while the POST is in flight every row is disabled too

`_responded` is true when either the student picked something in this session
**or** the module arrived with `hasResponded: true`.

#### `POST /courses/:courseId/modules/:moduleId/respond`

```http
POST /courses/12/modules/27/respond
Authorization: Bearer <token>
Content-Type: application/json

{ "choiceId": "2b31a91a-859c-4d48-b1da-200bd06df8f0" }
```

For a plain acknowledgement (`I'm interested`) **no body is sent at all** —
not `{}`, not `{"choiceId": null}`. The `choiceId` is the choice's own
client-generated uuid, **never its index**.

Response — the saved row, bare or wrapped in `{ "data": … }` (both accepted):

```jsonc
{
  "id": 14,
  "moduleId": 27,
  "courseId": 12,
  "studentId": "usr_abc123",
  "choiceId": "2b31a91a-859c-4d48-b1da-200bd06df8f0",
  "createdAt": "2026-08-10T12:00:00.000Z"
}
```

| Field | Type | Nullable | Notes |
|---|---|---|---|
| `id` | int | no (`0` default) | |
| `moduleId` | int | yes | |
| `courseId` | int | yes | |
| `studentId` | string | yes | coerced with `toString()` |
| `choiceId` | string | yes | `null` for a plain acknowledgement |
| `createdAt` | ISO-8601 | yes | |

Nothing in the UI reads the response body — only success/failure matters.

**Idempotent**: submitting again for the same module *updates* the student's
previous choice rather than erroring or duplicating (one response per student
per module).

Errors:

| Status | When |
|---|---|
| `400` | the module is not `type: "offer"`, or the offer is not published yet |
| `403` | the student is not enrolled in the course |
| `404` | the module does not exist |

#### On success / failure

- success → the module's `hasResponded` flips to `true` **locally** (no
  refetch), the picked row stays highlighted, and a snackbar says
  `You're in — we'll be in touch about this.`
- failure → the picked highlight is **not** applied, and the failure's own
  `message` is shown as an error snackbar

Only `offer` accepts a response. `payment`, `notification` and `ad` are
one-way; the app never calls `respond` for them and passes no responder
callback at all, so the code path cannot fire.

---

### 13. The payment slot and in-classroom checkout

A `type: "payment"` module is a paywall, and it is drawn as a **checkout
step**, not as another promo card with a link on it. It is the one slot type
asking for money, and the classroom already owns the checkout flow.

#### The problem it solves

A payment card **carries no price of its own**. It says *that* the way on costs
money; the course's installment ladder says *what*. So the section leads with
the module's own pitch, then states the exact thing being bought — which
installment, how many classes, how much — and ends in one button.

#### Layout, top to bottom

1. **Hero media** — same rules as a slot card (`videoUrl` wins over `image`,
   both 16:9, clipped to radius `8px`), `16px` gap after. A paywall that came
   with a pitch video plays it.
2. Type tag row: `payments_rounded` glyph 13px in `primary`, `5px`,
   `PAYMENT` in `primary`, weight 800, letter-spacing 0.8
3. `4px`, the module `title` (weight 800, line-height 1.25)
4. `4px`, the HTML-stripped `description` in `onSurfaceVariant`,
   line-height 1.45 (hidden when blank)
5. `16px`, then **either** the price panel **or** the paid-up panel

#### Price panel — when `nextPayableBundle != null`

A panel: `primary` at `alpha 0.06`, radius `8px`, `1px` `primary` at
`alpha 0.25`, `16px` padding. Left column:

- `bundle.displayTitle` (weight 700) — the bundle's `title`, falling back to
  `Installment {order + 1}` when it has none
- 2px gap, then `Unlocks {n} class` / `Unlocks {n} classes`
  (`n = bundle.moduleIds.length`; plural when `n > 1`), or
  `Unlocks the next classes` when `n == 0`

Right, in `primary`, weight 800, `titleMedium`: `Free` when the price is 0,
else `Rs. {price}` with **no decimals**.

Then `16px` and the CTA:

- label `Unlock for free` when the price is 0, else `Pay Rs. {price}`
- icon `lock_open_rounded` 18px
- shows a spinner and is **disabled** while either checkout cubit reports
  `isBusy` — so a second checkout can never be started on top of one in flight
- `8px` below, centred, `labelSmall`, `onSurfaceVariant`:
  **`Pay by QR. Your classes unlock as soon as the payment clears.`**
  (The eSewa wording — `Pay with eSewa or by QR. …` — is commented out and
  must be restored in lockstep with re-enabling the gateway row.)

The CTA is **absent entirely** (`onPay == null`) when there is nothing to
sell — rather than sitting there flat.

#### Paid-up panel — when `nextPayableBundle == null`

Success-green at `alpha 0.08`, radius `8px`, `1px` green at `alpha 0.35`,
`16px` padding, a 22px `verified_rounded` glyph, `16px` gap, then:

| `hasLockedClasses` | Title | Caption |
|---|---|---|
| `true` | `Payment received` | `Access can take a moment to land — pull to refresh if a class is still shut.` |
| `false` | `You're all paid up` | `Every class in this course is yours.` |

Telling these apart matters: only one of them is worth waiting on. Note
`hasLockedClasses` counts **non-slot** modules only — a locked *ad* card must
not make the panel claim access is still landing.

#### Which bundle is being sold

`nextPayableBundle` = **the lowest `order` among the bundles the student does
not own**, not merely the next one the API happened to list. Pinned by a test
that serves them out of order with the paid-for rung in the middle.

#### The gate — read this before implementing the web CTA

Both the payment slot's `Pay …` button and the locked-class `Unlock …` button
funnel into one function, and that function begins with:

```
if (!inAppPurchasesAvailable) { snackbar(kPurchasesUnavailableMessage); return; }
```

`inAppPurchasesAvailable` is **false on iOS and macOS**, and that is a store
rule, not a preference: App Review guideline 3.1.1 forbids an app's own
mechanism for unlocking content and **names QR codes specifically**, which is
exactly what the manual checkout uses. The message shown instead is:

> `This course isn't available for enrolment in the app right now.`

That copy deliberately does **not** say "buy it on our website" — guideline
3.1.3(a) bars steering users to an external purchase without the External Link
Account Entitlement, and the steer is itself a rejection.

**This is the single biggest divergence for the web build.** The web has no
such restriction and is the intended place to sell. So on the web:

- drop the platform gate entirely
- keep every other guard (busy state, nothing-to-sell → no CTA, owned bundles
  not re-sellable)
- the copy above has no web equivalent and should be deleted, not translated

The same guard also wraps the manual-checkout listener: a **resumed** manual
order must not re-open the QR sheet on a build that cannot sell (see below).

#### Opening the sheet

```
PaymentMethodSheet.show(
  courseId:      state.courseId ?? 0,
  courseTitle:   state.courseTitle,
  displayPrice:  0,                // only ever read by the "Full course" plan
  bundles:       state.bundles,
  allowFullCourse: false,          // ← the classroom-specific difference
)
```

`allowFullCourse: false` is the whole point: the student is already enrolled in
part of this course, so what is on the menu is the **installments** — the ones
they own shown as owned, the rest for sale. Re-buying the whole course is not a
thing they can do from inside it. The header reads **`Choose an installment`**
(rather than the course-detail wording), the `Full course` card is absent, an
owned installment is listed with an `Owned` badge and is **not tappable**, and
the sheet opens pre-selected on the first thing actually for sale.

`displayPrice: 0` is safe only because the full-course plan is off the menu —
keep the two in step.

On continue the sheet pops itself and starts a checkout with
`bundleIds: [selectedBundle.id]` (a one-element array) plus an optional
`couponCode` (suppressed when the selection is free). The method is
**manual/QR** — the eSewa row is commented out of the sheet, so
`_PaymentMethod.esewa` is currently unreachable, though the whole eSewa code
path is intact behind it. Full contract in `05-checkout-payments.md`.

#### Reacting to checkout — the classroom's listeners

The classroom does **not navigate** on a completed payment. The student is
already inside the course; what changed is which classes are theirs. So every
terminal state reloads the player in place.

**eSewa (`CheckoutCubit`):**

| Status | Action |
|---|---|
| `enrolled`, `unlocked` | `LearnCubit.retry()` **and** a confetti success dialog: title `Payment successful 🎉`, message `Your classes are unlocked and ready to go.`, CTA label `Back to class` |
| `paymentPending` | snackbar with the cubit's `message` (fallback `Payment is still processing.`) and a trailing action **`Check again`** → `confirmPayment()` |
| `paymentFailed` | snackbar with `message` (fallback `Payment failed.`) and a trailing action **`Retry`** → `retryPayment()` |
| `failure` | error snackbar with the failure's display message (fallback `Something went wrong`) |
| `idle`, `processing`, `verifying`, `awaitingGateway` | nothing — the cubit opens the native sheet itself on `awaitingGateway`; the rest are transient |

**Manual / QR (`ManualCheckoutCubit`):**

| Status | Action |
|---|---|
| `awaitingProof` | **if the platform can sell**, open the QR + upload sheet. This single branch covers both a fresh order and a **resumed** one. |
| `submitted` | `LearnCubit.retry()` and snackbar `Payment proof submitted! An admin will review it shortly.` |
| `enrolled` | `LearnCubit.retry()` + the same confetti dialog as above |
| `failure` | error snackbar (fallback `Something went wrong`) |
| `idle`, `processing`, `submittingProof` | nothing |

#### The resumed manual order

This is the subtle part the mission calls out. When `POST /enrollments/intent`
comes back **`409`** ("you already have a pending order for this course"), the
manual cubit recovers rather than failing:

1. fetch the caller's pending transactions and find the first one whose
   `courseId` matches and whose `status == "pending"` (the `409` body does not
   carry the id)
2. re-read that transaction
3. **if it already has a payment proof attached** → emit `awaitingProof` with
   that transaction and **no QR** — the sheet reads the transaction's proof URL
   and shows "under review" instead of the upload form. The status stays
   `awaitingProof` (not `submitted`, which is reserved for a fresh submission
   in *this* session) precisely so the classroom's single "open the sheet"
   branch covers both cases without risking a duplicate sheet.
4. otherwise → fetch the platform QR and emit `awaitingProof` with both

Because a resumed order re-enters through `awaitingProof`, the classroom's
listener would re-open the sheet — which is why the platform gate is repeated
*inside the listener*, not only at the button.

Proof upload itself is `multipart/form-data` to
`POST /transactions/:id/payment-proof` with a file and a phone number; a
failure returns the cubit to `awaitingProof` with the error message so the
student can retry **without losing the QR**. After a successful submission the
transaction is still `pending` — proof submitted ≠ approved — and the course's
own `myEnrollmentStatus` (`payment_pending` → `active`) is what eventually
flips access. There is no status to poll; only an admin resolves it.

---

### 14. Locked classes and the unlock path — bundles

#### `GET /courses/:courseId/modules/bundles`

The course's **installment ladder**: purchasable groups of modules. The
response is **caller-scoped** — alongside the catalogue half (title, price,
which modules it covers) each bundle states what *this* student already has.
That is what lets the sheet show an already-bought installment as owned instead
of offering to sell it again.

Not documented in `docs/student_api.md`. Verified shape:

```jsonc
[
  {
    "id": 3,
    "courseId": 12,
    "title": "Foundations",
    "price": "4500.00",
    "order": 0,
    "moduleIds": [16],
    "access": "bundle",
    "isUnlocked": true,
    "ownedModuleIds": [16],
    "pricePaid": "4500.00",
    "purchasedAt": "2026-06-02T10:31:00.000Z",
    "createdAt": "2026-05-01T08:00:00.000Z",
    "updatedAt": "2026-05-01T08:00:00.000Z"
  },
  {
    "id": 4,
    "courseId": 12,
    "title": "Deep Dive",
    "price": "5500.00",
    "order": 1,
    "moduleIds": [17],
    "isUnlocked": false,
    "ownedModuleIds": []
  }
]
```

| Field | Type | Nullable | Default | Notes |
|---|---|---|---|---|
| `id` | int | no | `0` | |
| `courseId` | int | no | `0` | |
| `title` | string | **yes** | `null` | when blank, `displayTitle` becomes `Installment {order + 1}` |
| `price` | **string** | no | `"0"` | a decimal string; parsed with a permissive float parse, `0.0` on failure. Rendered with **no decimals**. |
| `order` | int | no | `0` | the ladder position; **this is what "next installment" sorts on** |
| `moduleIds` | int[] | no | `[]` | each element coerced: an int, else `int.tryParse("$e")`, else `0` |
| `access` | string | yes | `null` | `"bundle"` when they bought this installment itself, `"full"` when a whole-course purchase covers it; `null` when unowned |
| `isUnlocked` | bool | yes | **`false`** | owned. The safe default is *not* owned — wrongly marking one owned would strand the student with no way to buy it |
| `ownedModuleIds` | int[] | no | `[]` | which of `moduleIds` they hold. Usually all or none; a whole-course purchase overlapping a part-bought bundle can leave it partial |
| `pricePaid` | string | yes | `null` | may differ from `price` after a coupon or a price change |
| `purchasedAt` | ISO-8601 | yes | `null` | |
| `createdAt`, `updatedAt` | ISO-8601 | yes | `null` | |

Derived:

| Getter | Rule |
|---|---|
| `priceValue` | `double.tryParse(price) ?? 0.0` |
| `displayTitle` | `title` when non-blank, else `Installment {order + 1}` |
| `isOwned` | `isUnlocked \|\| purchasedAt != null` — the server's flag first, the purchase record as a fallback for a payload that records a purchase without restating access |
| `isPartiallyOwned` | `!isOwned && ownedModuleIds.isNotEmpty && ownedModuleIds.length < moduleIds.length` — still worth buying, so it stays selectable |
| `covers(moduleId)` | `moduleIds.contains(moduleId)` |

#### How the classroom uses them

```
bundleFor(moduleId)  = first bundle whose moduleIds contains it, else null
canUnlock(moduleId)  = bundleFor(id) != null && !bundle.isOwned
```

The hero passes a bundle to the lock panel **only when
`module.isLocked && canUnlock(module.id)`**.

> `canUnlock` deliberately excludes an **owned** bundle sitting over a
> still-locked module. That combination means the backend has not caught up —
> and selling the same installment twice is the one thing not to do. The hero
> falls back to the plain `Locked for now` / "unlocks when your enrollment is
> active" note instead.

A failed bundles fetch is non-fatal: the locked class shows its lock notice
with no price beside it.

---

### 15. Per-module content — `ModuleContentCubit`

One container holding **one module's** Notes / Resources / Assignments /
Announcements (+ its progress). It is a **single slot describing one module**,
which constrains how it may be used (see the note at the end).

#### Status

```
ModuleContentStatus = idle | loading | success | failure
```

`failure` means *everything the module hangs off of* failed to load — i.e. the
requests themselves failed. It does **not** mean the module is empty. An empty
module is a `success` with empty lists.

#### State

| Field | Type | Default |
|---|---|---|
| `status` | enum | `idle` |
| `moduleId` | `int?` | `null` |
| `locked` | bool | `false` — "this module was never fetched because it is locked to the student", so the empty lists mean *not yours yet*, not *the class has nothing* |
| `notes` | list | `[]` |
| `resources` | list | `[]` |
| `assignments` | list | `[]` |
| `announcements` | list | `[]` |
| `progress` | `ModuleProgressModel?` | `null` |
| `submissionsByAssignmentId` | map | `{}` — only populated when `load` was given a `courseId`, which **the classroom never does** |

#### Commands

**`load(moduleId, {courseId, force = false})`**

```
// dedupe
if (!force && state.moduleId == moduleId
            && state.status == success
            && !state.locked)            -> return, no network

emit(loading, moduleId)
content = await fetch(moduleId, courseId)
if (state.moduleId != moduleId) return    // a newer selection won the race
emit(content)
```

Two guards worth copying verbatim:

- The dedupe means re-selecting the same unlocked day does **not** refetch its
  content (while the day's *detail* call does refetch — different endpoint,
  different reason).
- `!state.locked` is the exception in the dedupe: a slot left by `showEmpty`
  holds no fetched content, so a module that has **since unlocked** must still
  go to the network.
- The race guard drops a slow response whose module is no longer selected;
  without it, flicking between days can leave the wrong content on screen.

**`showEmpty(moduleId, {locked = false})`** — hands a module an empty slot
without touching the network. Used for a locked class (`locked: true`) and for
a slot card (`locked: isLocked`). Without it the previous module's notes would
sit under the new selection.

**`clear()`** — an empty slot with **no module at all**, for a course whose
feed is empty. A `null` `moduleId` on a `success` is what tells the UI to say
*no classes* rather than *no notes for this class*. Without it the cubit sits
on `idle` forever and the sub-tabs shimmer for a load that never starts. (This
was a real bug; a test now pins it.)

**`fetch(moduleId, {courseId})`** — fires all five (or six) requests
concurrently and **returns** the resulting state without touching the cubit:

```
GET /modules/:id/notes
GET /modules/:id/resources
GET /modules/:id/assignments
GET /modules/:id/announcements
GET /modules/:id/progress/me
GET /courses/:courseId/module-assignments/submissions/mine   // only if courseId given

allFailed = notes.failed && resources.failed
            && assignments.failed && announcements.failed
status    = allFailed ? failure : success
```

Each list is optional on its own — a day simply may not have notes. Only when
**every one of the four lists** failed is this a genuine failure worth
offering a retry for. Note `progress` and `submissions` are **excluded** from
the `allFailed` test: their failure never blocks the tabs.

**`submitAssignment(assignmentId, notes)`** → returns the saved submission or
`null`; on success folds it into this cubit's `submissionsByAssignmentId`.
Callers holding their own cache need the return value to update their copy too.
The classroom does **not** use this method — it submits through `LearnCubit`.

> **Why `fetch` is public.** A caller that keeps more than one module on screen
> at once must use `fetch` and cache the results itself: the cubit's state is
> one slot, so two overlapping `load` calls cancel each other and the loser is
> left on its skeleton forever. (The course-detail "day panel" that motivated
> this is present in the repo as an **orphaned, uncompiled file** —
> `course_detail_screen.dart.part`, referenced by nothing — so the classroom is
> currently the only live consumer. Treat that file as dead code; its
> `onSubmit` wiring does not even type-check against the submit sheet.)

#### The sub-tab bar

Four fixed tabs, **centre-aligned**, horizontally scrollable, `16px` label
padding each side, `0.5px` `outlineVariant` bottom hairline, `surface`
background (it pins over a scrolling list, so it must be opaque). Selected
label `primary` weight 700; unselected `onSurfaceVariant` weight 600. The
indicator is a **label-width underline**, `2.5px` thick in `primary`, radius
`4px`, inset `2px` from the bottom — not the app's global full-tab pill, which
clips on the last item when the bar scrolls. Pinned height = `kTextTabBarHeight`
(48px), fixed (min == max) so it pins rather than collapsing.

Tab order is always `Notes · Resources · Assignments · Announcements`.

#### Tab body states

| `status` | Body |
|---|---|
| `idle` or `loading` | the tab skeleton: three `76px` shimmer cards, `8px` apart, inset `24 / 16 / 24 / 32` |
| `failure` | a centred panel: `cloud_off_rounded` 32px in `onSurfaceVariant`, `8px`, `Couldn't load this class's materials.` centred in `onSurfaceVariant`, `8px`, an **outlined** `Retry` button → `load(moduleId, force: true)` |
| `success` | the four lists |

Note `failure` replaces **all four tabs at once**, not one — it means the
module's whole content fan-out failed.

#### Empty text — three different messages

Each tab's empty state resolves in this order:

```
if (content.locked)            -> "This class unlocks when your enrollment is active."
else if (moduleId != null)     -> the tab's own note (below)
else                           -> "This course has no classes yet."
```

| Tab | Its own note |
|---|---|
| Notes | `No notes for this class yet.` |
| Resources | `No resources for this class yet.` |
| Assignments | `No assignments for this class yet.` |
| Announcements | `No announcements for this class yet.` |

Rendered centred, `24px` padding, `bodyMedium` in `onSurfaceVariant`. **An
empty tab still scrolls**, so the header can be dragged away from a tab with
nothing in it.

Non-empty list padding: `24 / 16 / 24 / 32`.

---

### 16. Notes

#### `GET /modules/:moduleId/notes`

```jsonc
[
  {
    "id": 8,
    "moduleId": 16,
    "title": "Debugging with the console",
    "content": "<p>Use <code>console.table</code> for arrays of objects.</p>",
    "files": [
      {
        "id": "f_91",
        "url": "https://res.cloudinary.com/.../lecture-3-notes.pdf",
        "name": "lecture-3-notes.pdf",
        "cloudinaryPublicId": "module-notes/lecture-3-notes"
      }
    ],
    "createdAt": "2026-07-23T15:57:49.449Z"
  }
]
```

| Field | Type | Nullable | Default | UI |
|---|---|---|---|---|
| `id` | int | no | `0` | key |
| `moduleId` | int | yes | `null` | unused by the UI |
| `title` | string | no | `''` | tile title, weight 700 |
| `content` | string | no | `''` | **HTML** — stripped to plain text (§24) and rendered in full, no line clamp, line-height 1.45. Hidden when blank after trim. |
| `files[]` | array | no | `[]` | one attachment row each; the block is hidden when empty |
| `createdAt` | ISO-8601 | yes | `null` | **parsed and never displayed** |

#### Tile

`surfaceContainerLow` background, radius `8px`, `1px` `outlineVariant` at
`alpha 0.6`, `16px` padding, `8px` bottom margin, full width.

Row 1: `sticky_note_2_outlined` 18px in `primary`, `8px`, then the title.
Then `8px` and the stripped content. Then `4px` and the file rows.

#### The attachment row (shared by notes and assignments)

A tappable row, `4px` vertical padding: `attach_file_rounded` 16px in
`primary`, `4px`, the file's display name (1 line, ellipsis, `primary`,
weight 600), then `open_in_new_rounded` 14px in `primary` on the right.

Tap → open the file URL **externally** (new tab on the web). On failure:
snackbar `Couldn't open this file` in error style.

#### `FileRef`

Used by notes, resources, assignments and submissions alike.

| Field | Type | Nullable | Notes |
|---|---|---|---|
| `id` | string | yes | coerced with `toString()` — accepts a number |
| `url` | string | no (`''`) | |
| `name` | string | yes | |
| `cloudinaryPublicId` | string | yes | Cloudinary-backed on the server; **echoed back when submitting** so the backend can reconcile the upload |

`displayName` = `name` trimmed when non-blank; else the URL's **last path
segment**; else the literal `Attachment`.

Serialised back (in a submission) as
`{ "url": …, "name": …?, "cloudinaryPublicId": …? }` — `id` is **not** sent,
and the two optional keys are omitted entirely when null.

---

### 17. Resources

#### `GET /modules/:moduleId/resources`

```jsonc
[
  { "id": 7, "type": "link", "title": "MDN: JavaScript Guide",
    "description": null,
    "url": "https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide",
    "files": [], "order": 1 },
  { "id": 9, "type": "pdf", "title": "Week 3 slides", "url": null,
    "files": [ { "url": "https://res.cloudinary.com/.../w3.pdf",
                 "name": "w3.pdf" } ], "order": 2 }
]
```

| Field | Type | Nullable | Default | UI |
|---|---|---|---|---|
| `id` | int | no | `0` | key |
| `title` | string | no | `''` | tile title, max **2** lines, ellipsis, weight 700 |
| `type` | string | no | **`"link"`** | picks the glyph; also printed **upper-cased** as the subtitle with letter-spacing 0.4 |
| `description` | string | yes | `null` | **parsed and never displayed** |
| `url` | string | yes | `null` | the inline link |
| `files[]` | array | no | `[]` | the file payload |
| `order` | int | yes | `null` | **parsed and never used** — the list renders in API order |

**The payload is either an inline `url` or a `files` entry.** `primaryUrl` =
the trimmed `url` when non-blank, else `files.first.url`, else `null`.

Glyph by `type` (exact match, case-sensitive):

| `type` | Icon |
|---|---|
| `pdf` | `picture_as_pdf_outlined` |
| `link` | `link_rounded` |
| `image` | `image_outlined` |
| `video` | `play_circle_outline_rounded` |
| `text` | `description_outlined` |
| anything else | `insert_drive_file_outlined` |

#### Tile

`surfaceContainerLow`, radius `8px`, `1px` `outlineVariant` at `alpha 0.6`,
`8px` bottom margin, **the whole tile is the tap target** (ink ripple clipped
to the radius), `16px` padding.

`40×40` rounded (`4px`) tile in `primary` at `alpha 0.12` holding the 20px
glyph in `primary`; `16px`; the title over a 2px gap and the upper-cased type
in `onSurfaceVariant`; `8px`; `open_in_new_rounded` 18px in `primary`.

Tap:

- `primaryUrl == null` → snackbar `This resource is unavailable` (normal
  style, not error)
- otherwise open it **externally**; on failure snackbar
  `Couldn't open this resource` in error style

**Everything opens externally, including a `video` resource.** There is no
in-app viewer on this path.

---

### 18. Announcements

#### `GET /modules/:moduleId/announcements`

```jsonc
[
  { "id": 3,
    "title": "Recording + starter repo posted",
    "content": "<p>Clone it first, then follow along.</p>",
    "url": "https://github.com/course/starter",
    "publishedAt": "2026-07-23T15:57:49.449Z" }
]
```

| Field | Type | Nullable | Default | UI |
|---|---|---|---|---|
| `id` | int | no | `0` | key |
| `title` | string | no | `''` | tile title, weight 700 |
| `content` | string | no | `''` | **HTML** — stripped, full text, line-height 1.45; hidden when blank |
| `url` | string | yes | `null` | adds an `Open link` affordance |
| `publishedAt` | ISO-8601 | yes | — | **falls back to `createdAt`** when absent; rendered `yMMMd` (e.g. `Jul 23, 2026`) in `onSurfaceVariant`; the whole date line is hidden when neither key parses |

#### Tile

`surfaceContainerLow`, radius `8px`, `1px` `outlineVariant` at `alpha 0.6`,
`16px` padding, `8px` bottom margin.

Title → 2px → date → `8px` → stripped content → `4px` → the link row:
`link_rounded` 16px in `primary`, `4px`, `Open link` in `primary` weight 700.
Tap opens externally; on failure snackbar `Couldn't open the link` in error
style.

There is no per-announcement read state and no ordering field.

---

### 19. Assignments and submissions

#### `GET /modules/:moduleId/assignments`

```jsonc
[
  {
    "id": 4,
    "moduleId": 16,
    "title": "Build an Interactive To-Do List",
    "description": "Vanilla JS only — no frameworks.",
    "dueAt": "2026-06-25T15:57:48.942Z",
    "maxScore": 100,
    "files": [
      { "url": "https://res.cloudinary.com/.../brief.pdf", "name": "brief.pdf" }
    ],
    "order": 1
  }
]
```

| Field | Type | Nullable | Default | UI when absent |
|---|---|---|---|---|
| `id` | int | no | `0` | key, and the POST path segment |
| `moduleId` | int | yes | `null` | unused |
| `title` | string | no | `''` | tile title, weight 700 |
| `description` | string | yes | `null` | **HTML** — stripped, full text, line-height 1.45. Block hidden when null or blank. |
| `dueAt` | ISO-8601 | yes | `null` | the `Due …` meta chip is **hidden entirely** |
| `maxScore` | number | yes | `null` | the `Max …` chip is hidden, **and** the status chip degrades from `{score}/{max}` to the word `Graded` |
| `files[]` | array | no | `[]` | the instructor's brief/attachments; block hidden when empty |
| `order` | int | yes | `null` | **parsed and never used** |

The same object is nested as `assignment` inside a submission on the
`submissions/mine` list.

#### `GET /courses/:courseId/module-assignments/submissions/mine`

The student's own submissions **across the whole course**, each embedding its
assignment. Fetched **once per screen load** and keyed by `assignmentId`.

```jsonc
[
  {
    "id": 2,
    "assignmentId": 4,
    "status": "graded",
    "score": "82",
    "gradedAt": "2026-06-27T09:12:00.000Z",
    "submittedAt": "2026-06-24T18:40:11.000Z",
    "files": [],
    "metadata": {
      "notes": "https://github.com/me/todo-app",
      "feedback": "Solid DOM work. Watch the event-listener leak on delete."
    },
    "assignment": { "id": 4, "title": "Build an Interactive To-Do List",
                    "maxScore": 100, "dueAt": "2026-06-25T15:57:48.942Z" }
  }
]
```

| Field | Type | Nullable | Default | Notes |
|---|---|---|---|---|
| `id` | int | no | `0` | |
| `assignmentId` | int | no | `0` | the map key |
| `status` | string | no | **`"submitted"`** | `submitted` \| `graded` |
| `score` | any | yes | `null` | **coerced with `toString()`** — the backend may send a number or a string; treat it as a display string. Rendered as `—` when null but the submission is graded. |
| `gradedAt` | ISO-8601 | yes | `null` | **parsed and never displayed** |
| `submittedAt` | ISO-8601 | yes | `null` | **parsed and never displayed** |
| `files[]` | array | no | `[]` | the student's uploads — **never rendered anywhere** |
| `metadata` | object | no | `{}` | free-form; two keys are read |
| `metadata.notes` | string | yes | — | the student's own text; pre-fills the resubmit form |
| `metadata.feedback` | string | yes | — | the grader's comment; shown only when graded and non-blank |
| `assignment` | object | yes | `null` | present on this list; **unused by the classroom**, which already has the assignment from the module fetch |

`isGraded` = `status == "graded"` (exact string match).

#### Assignment tile

`surfaceContainerLow`, radius `8px`, `1px` `outlineVariant` at `alpha 0.6`,
`16px` padding, `8px` bottom margin, full width.

1. **Header row**: the title (`Expanded`, weight 700), `8px`, the **status
   chip**:

   | Submission | Chip label | Colour |
   |---|---|---|
   | none | `Not submitted` | `onSurfaceVariant` |
   | graded, `maxScore` known | `{score}/{maxScore}` (e.g. `82/100`; `—/100` when `score` is null) | success green |
   | graded, `maxScore` null | `Graded` | success green |
   | submitted, not graded | `Submitted` | brand pink |

   Chip: colour at `alpha 0.12`, radius `4px`, `10px`/`4px` padding, label
   `labelSmall` weight 700 in that colour.

2. `4px`, then a **wrapping meta row** (`16px` spacing, `2px` run gap), each
   item a 14px `onSurfaceVariant` glyph + `4px` + `labelSmall`:
   - `event_outlined` + `Due {yMMMd}` — only when `dueAt` is set
   - `grade_outlined` + `Max {maxScore}` — only when `maxScore` is set

   > **There is no late state.** `dueAt` is *printed* and nothing else: the
   > tile never compares it to now, never restyles, never warns, and never
   > blocks submission after it. A past due date looks exactly like a future
   > one. If the web build wants a late badge, that is new behaviour — state
   > it as such.

3. `8px`, the stripped `description` (when non-blank)
4. `4px`, the instructor's attachment rows (when any)
5. **the graded panel** — only when a submission exists **and** it is graded.
   `8px` above. Success green at `alpha 0.10`, radius `4px`, `1px` green at
   `alpha 0.4`, `10px` padding:
   - `verified_rounded` 16px green, `4px`, `Score: {…}` in green weight 800,
     where `{…}` is `{score} / {maxScore}` with spaces when `maxScore` is
     known (`82 / 100`), else `{score}`, else the literal `Graded`
   - when `metadata.feedback` is non-blank: `4px` then the trimmed feedback in
     `bodySmall` (default colour)
6. `16px`, then a **full-width** button:
   - no submission → **filled**, label `Submit`
   - a submission exists → **outlined**, label `Resubmit`
   - always enabled, whatever the status — **a graded submission can still be
     resubmitted**

#### The submit sheet

A modal bottom sheet, `isScrollControlled`, `surface` background, top corners
rounded **24px**, with the framework's own drag handle (do not draw a second
one). Padding `24 / 16 / 24 /` `24 + (keyboard inset + safe-area bottom)` —
the keyboard inset **alone** leaves the button under the home indicator, so
both must be added.

Contents:

1. the assignment `title` (`titleMedium`, weight 700)
2. `8px`
3. a multi-line text field, **4 lines**, label `Your submission`, placeholder
   `Link to your work, e.g. a repo or doc URL`, pre-filled with the existing
   submission's `metadata.notes` (or `''`), disabled while submitting
4. `16px`
5. a full-width filled `Submit` button that shows a spinner while in flight

Validation and outcomes:

| Case | Behaviour |
|---|---|
| trimmed text is empty | error snackbar `Add a note or link before submitting`, **no request** |
| POST succeeds | the sheet pops, then snackbar `Assignment submitted!` |
| POST fails | the sheet **stays open**, spinner clears, error snackbar `Could not submit. Please try again.` (the typed text is preserved) |

**There is no file upload.** The sheet is a single text box by design — a repo
link, a doc URL. The `files` array is part of the request contract and is
always sent empty from here.

#### `POST /module-assignments/:assignmentId/submissions`

```http
POST /module-assignments/4/submissions
Authorization: Bearer <token>
Content-Type: application/json

{
  "files": [],
  "metadata": { "notes": "https://github.com/me/todo-app" }
}
```

**JSON, not multipart.** (The only multipart endpoint anywhere near this flow
is the payment-proof upload, a different feature.) When files are supported,
each entry is `{ "url", "name"?, "cloudinaryPublicId"? }` — i.e. the client
uploads to Cloudinary out of band and echoes the public id back so the backend
can reconcile it. **No file-type whitelist and no size limit exist anywhere in
the app** — there is no upload UI to constrain. UNVERIFIED on the server side.

`notes` defaults to `''` at the service layer, but the sheet refuses to send an
empty one.

Response: the created/updated submission, in the shape above (parsed directly
as an object — **no `{data:…}` envelope is tolerated here**).

Semantics (from the model's own contract): **re-submitting overwrites** the
student's previous submission and **resets `status` to `submitted`**. Once
graded, `status` is `graded`, `score` may be set, and `metadata.feedback` may
appear. There is one submission per student per assignment.

On success the classroom folds the returned submission into
`LearnState.submissionsByAssignmentId` under the **response's own**
`assignmentId` — so the tile flips to `Submitted` / `Resubmit` immediately. No
refetch. **Not optimistic**: nothing changes until the server answers, and a
failure leaves the map untouched (no rollback needed).

#### Resubmission rules, restated

- always allowed, at any status, before or after the due date
- the form pre-fills with the previous `notes`, so the student edits rather
  than retypes
- a resubmission clears the graded panel implicitly, because the returned
  submission comes back `submitted` (no score, no feedback)

---

### 20. Progress

#### `GET /courses/:courseId/progress` — the only progress actually shown

```jsonc
{ "courseId": 12, "totalModules": 10, "completedModules": 3, "progressPercent": 30 }
```

| Field | Type | Nullable | Default | Notes |
|---|---|---|---|---|
| `courseId` | int | yes | `null` | unused |
| `totalModules` | int | no | `0` | |
| `completedModules` | int | no | `0` | |
| `progressPercent` | number | no | `0` | **0–100**, may be fractional |

Derived: `fraction = (progressPercent / 100).clamp(0, 1)`.

**The percentage is the server's — the app never computes it.** It does *not*
derive `completedModules / totalModules`; the two numbers are displayed
verbatim and the bar is driven by `progressPercent` independently. They can
therefore disagree, and the app shows both as sent.

Displayed in exactly two places:

1. the app-bar strip (§10), rendered **only when
   `progress != null && totalModules > 0`**
2. the picker sheet header: `{completedModules}/{totalModules} complete`, shown
   only in live-classes mode and only when `progress != null`

Parsed as a bare object — a `{ "data": … }` envelope would throw and the strip
would simply not render (non-fatal).

#### `GET /modules/:moduleId/progress/me` — fetched, never shown

```jsonc
{ "moduleId": 16, "isCompleted": false, "watchedSeconds": 0,
  "completedAt": null }
```

| Field | Type | Nullable | Default |
|---|---|---|---|
| `moduleId` | int | no | `0` |
| `isCompleted` | bool | no | `false` |
| `watchedSeconds` | int | no | `0` |
| `completedAt` | ISO-8601 | yes | `null` |

Fetched on every per-module fan-out and stored on `ModuleContentState.progress`
(with an `isCompleted` convenience getter). **No widget reads either.** The
"completed" green tick a student sees on a day chip comes from the *module's*
`status == "completed"` — i.e. the class itself finished — **not** from this
student's own completion.

For the web build: either drop the call (it costs a request per day opened and
buys nothing) or use it, which would be an improvement — but be explicit that
it is new behaviour.

#### There is no progress *reporting* at all

Nothing in the app ever writes progress. `PUT /lessons/:lessonId/progress` is
never called (§28), and there is no module-level write endpoint documented or
used. So:

- **Nothing is triggered by watching a recording.** Opening the YouTube player
  reports nothing; closing it reports nothing; there is no watch-time
  heartbeat, no completion threshold, no "mark complete" button anywhere in the
  classroom.
- `completedModules` moves only because of something the backend does
  (presumably attendance or staff marking) — **UNVERIFIED** which.
- There is no optimistic progress UI and therefore nothing to roll back.

---

### 21. Course Content mode — the curriculum

A second content universe exists in the code and is **switched off**.

```
LearnMode = liveClasses | courseContent
LearnState.showModeToggle => false     // hard-coded
LearnState.mode            => always liveClasses (set explicitly in load())
```

`load()` sets `mode: LearnMode.liveClasses` unconditionally; the
commented-out original was
`modules.isNotEmpty ? liveClasses : courseContent`. Restoring the feature
means restoring both that expression and
`showModeToggle => hasModules && hasCurriculum`.

Consequences the web build should mirror (or knowingly diverge from):

- `GET /courses/:id/curriculum` **is still called on every load** and its
  result stored. A course whose modules 403 but whose curriculum returns
  sections will therefore *not* hit the screen-level failure — it will render
  a live-classes view with no days.
- The mode toggle (a 46px sliding pill, two halves `Live Classes` /
  `Course Content`, 260 ms `easeOutCubic` travel, `surfaceContainerHigh`
  track, `primary` thumb with a soft brand shadow) never renders.
- `selectLesson` / `setMode` are unreachable.
- The Course-Content body is a centred placeholder: a 40px glyph
  (`lock_outline_rounded` when the selected lesson is locked, else
  `play_circle_outline`), `8px`, then
  `This lesson unlocks when you enroll.` / `Browse the curriculum to pick your
  next lesson.`, and — only when unlocked — `16px` and an outlined
  `Browse curriculum` button (icon `menu_book_rounded` 18px) that opens the
  picker sheet.

#### `GET /courses/:courseId/curriculum`

Sections with their lessons embedded, so the tree renders in one call.

```jsonc
[
  {
    "id": 47,
    "slug": "frontend-foundations",
    "title": "Frontend Foundations",
    "description": null,
    "order": 1,
    "isFree": false,
    "isUnlocked": true,
    "lessons": [
      { "id": 89, "title": "HTML & CSS Crash Course", "description": null,
        "order": 1, "type": "video", "isFreePreview": false,
        "videoUrl": "https://www.youtube.com/watch?v=abc123",
        "videoDuration": 725 }
    ]
  }
]
```

**Section** fields:

| Field | Type | Nullable | Default | Notes |
|---|---|---|---|---|
| `id` | int | no | `0` | |
| `slug` | string | no | `''` | neither the curriculum nor the preview payload always sends it |
| `title` | string | no | `''` | section header in the picker |
| `description` | string | yes | `null` | unused here |
| `order` | int | yes | `null` | unused — API order is kept |
| `isFree` | bool | no | `false` | whole section free to preview |
| `isUnlocked` | bool | no | `false` | sent by the curriculum feed; the course *preview* endpoint omits it |
| `lessons[]` | array | no | `[]` | |

**Lesson** fields:

| Field | Type | Nullable | Default | Notes |
|---|---|---|---|---|
| `id` | int | no | `0` | |
| `title` | string | no | `''` | |
| `description` | string | yes | `null` | shown in the item header when a lesson is selected |
| `order` | int | yes | `null` | unused |
| `type` | string | yes | `null` | `video` \| `article` \| … — drives a row icon elsewhere |
| `isFreePreview` | bool | no | `false` | |
| `videoUrl` | string | yes | `null` | **the server strips it for lessons the caller may not access** |
| `videoDuration` | int (seconds) | yes | `null` | `formattedDuration` → `12:05`; `null` when ≤ 0 |

Derived, and this is the rule that matters:

```
isPlayable        = videoUrl != null && videoUrl.trim().isNotEmpty
isLocked          = !isPlayable
isPlayablePreview = isFreePreview && isPlayable
```

**The presence of a URL *is* the unlock signal.** Never infer access from
`isFreePreview` or the sign-in state — the server is authoritative and strips
the URL. A test pins exactly this ("lesson lock state follows videoUrl, not
isFreePreview").

---

### 22. The "Course content" picker sheet

A draggable bottom sheet listing the current mode's items. Reachable today only
from the (unreachable) Course-Content placeholder's `Browse curriculum`
button — **there is deliberately no "Course content" button in the app bar**,
because the day strip already is the picker and a second one would duplicate
it. Document it anyway: the web build may well want it back as a sidebar.

Geometry: `surface`, top corners **24px**, initial height **70%** of the
screen, min **40%**, max **92%**, the framework's drag handle.

Header (`24 / 16 / 24 / 8`): `Course content` (`titleMedium`, weight 800) on
the left; when in live-classes mode **and** progress is loaded,
`{completedModules}/{totalModules} complete` on the right in
`onSurfaceVariant`.

#### Live-classes list

One row per module — **including slot cards**, unlike the day strip, and
including notices. List padding `0 / 4 / 0 / 32 + safe-area bottom` (so the
last class is not half under the gesture bar).

Each row (`8px` L/R margin, `3px` vertical, `16px`/`10px` inner padding,
radius `8px`; when selected: `primary` at `alpha 0.08` fill and a `1.5px`
`primary` border):

- **leading status dot**, 26×26 circle with a `1.5px` ring:

  | Condition (first match) | Glyph | Fill | Ring | Glyph colour |
  |---|---|---|---|---|
  | selected | `play_arrow_rounded` | `primary` | `primary` | `onPrimary` |
  | locked | `lock_outline_rounded` | transparent | `outlineVariant` | `onSurfaceVariant` |
  | `status == completed` | `check_rounded` | green `alpha .14` | green `alpha .5` | green |
  | `status == live` | `sensors_rounded` | red `alpha .14` | red `alpha .5` | red |
  | `isOpenToday` | `today_rounded` | pink `alpha .14` | pink `alpha .5` | pink |
  | otherwise | *none* | transparent | `outlineVariant` | — |

- `16px`, then the **title** (max 2 lines, ellipsis, weight 600 — 700 when
  selected; `onSurfaceVariant` instead of `onSurface` when locked)
- a **subtitle**, 2px below, `labelSmall` `onSurfaceVariant`:
  - no start time → `Today` when `isToday`, else nothing
  - has a start time → `Today · 7:00 PM` when the module `isToday` or the
    start falls today, else `Sep 28, 2026 7:00 PM` (`yMMMd` + `jm`)
  - **this line reads `startTime`, not `startsAt`** — i.e. the *planned*
    start, where the hero reads `liveStartedAt ?? startTime`. For a class that
    ran off-schedule the two disagree. Flagged as a gap in §32; a web build
    should use `startsAt` in both.
- a **trailing status badge** (`8px` gap), `8px`/`3px`, radius `4px`:

  | Condition (first match) | Label | Colour |
  |---|---|---|
  | locked | `Locked` | `onSurfaceVariant` |
  | `status == live` | `Live now` | error red |
  | `status == completed` | `Completed` | success green |
  | `isOpenToday` | `Today` | brand pink |
  | `status == scheduled` | `Scheduled` | `onSurfaceVariant` |
  | otherwise | *no badge* | — |

  Fill is **solid** with `onPrimary` text when `isOpenToday`, else the colour
  at `alpha 0.12`. `isOpenToday` rows also pulse, same 620 ms heartbeat, so
  today's row is findable while scrolling a long cohort.

Tap → `selectModule(id)` then close the sheet. **A locked row is still
tappable** — selecting it is how the student reaches its paywall.

#### Curriculum list

Section headers (`24 / 16 / 24 / 4`, `labelLarge` weight 800 in
`onSurfaceVariant`) each followed by their lessons as the same row widget:
leading icon `lock_outline_rounded` (`onSurfaceVariant`) or
`play_circle_outline_rounded` (`primary`) at 20px, title, subtitle
`Free preview` when `isPlayablePreview`, no trailing badge. Tap →
`selectLesson(sectionId, lessonId)` then close.

#### The item header (Course-Content mode only)

Above the body, inset `24 / 16 / 24 / 8`, keyed to the selection so it
cross-fades:

- title: the lesson's, falling back to `Select a lesson` (in live-classes mode
  it would be the module's, falling back to `Select a class`)
- `4px`, then `Free preview` in `primary` weight 700 when the lesson is a
  playable preview
- `8px`, then the stripped `description`, max **3** lines, ellipsis,
  `onSurfaceVariant`, line-height 1.4

---

### 23. Media playback

Three and only three kinds of URL, dispatched by **inspecting the URL**, never
by a type field.

#### URL classification

**YouTube** — `youtubeVideoId(url)` returns non-null. The parser:

```
uri = parse(url.trim());  if (uri == null || uri.host.isEmpty) -> not YouTube
host = uri.host.toLowerCase()
if (!host.contains("youtube.") && !host.contains("youtu.be")) -> not YouTube
if (host.contains("youtu.be"))  -> first path segment (or null)
if (query "v" is non-empty)     -> that
scan path segments for one of {embed, shorts, live, v}; if found and a segment
    follows it                  -> that segment
else                            -> null
```

Handles `watch?v=`, `youtu.be/`, `/embed/`, `/shorts/`, `/live/`, and any
subdomain or country TLD containing `youtube.` (so `m.youtube.com`,
`www.youtube.com`, `youtube.co.uk` all work). Pinned by a test.

**Google Drive** — `googleDriveFileId(url)`:

```
host must contain "drive.google.com" or "docs.google.com"
find the path segment "d"; the segment after it is the file id
    (covers /file/d/<id>/view and /file/d/<id>)
else query "id" when non-empty      (covers /open?id=<id> and /uc?id=<id>)
else null
```

Its embeddable form is **`https://drive.google.com/file/d/<id>/preview`** — the
same URL Google uses in its own embedded player, which works without sign-in
for publicly-shared files.

**Everything else** — Vimeo, a raw `.mp4`, a Zoom recording, anything the
instructor pasted.

#### The dispatcher

`openVideoPlayer(url, title)`:

```
if (not YouTube and not Drive):
      open externally;  on failure -> error snackbar "Couldn't open this video"
      return
push the full-screen player route with { url, title }
```

Route: name `video-player`, path `/video`, **the URL travels in router `extra`,
never in the path** — so it cannot be deep-linked into unexpectedly. It is one
of only two routes reachable in **every** auth state (the other is the in-app
browser at `/webview`), because free-preview lectures must play for guests too.

#### The full-screen player

Black scaffold, body extends behind the app bar, light status-bar icons. App
bar: `black` at `alpha 0.35`, white foreground, a `close_rounded` leading
button (tooltip `Close`), the title (1 line, ellipsis, weight 700, white), and
one action `open_in_new_rounded` with tooltip `Open in YouTube` or
`Open in Google Drive` depending on which branch is live.

- **YouTube** → the **IFrame Player API** (not a raw `<iframe src=".../embed/">`
  and not a direct video element), 16:9, `autoPlay: true`, with
  `showControls`, `showFullscreenButton`, **`strictRelatedVideos: true`**
  (recommendations stay tied to this channel rather than the open web) and
  `enableCaption: false`.
- **Drive** → a WebView loading the `/preview` URL, unrestricted JavaScript,
  black background, `SafeArea(top: false)`, with a **3px** linear progress bar
  in the app bar's `bottom` while loading (indeterminate until the first
  progress event).
- **Neither resolved** (should be unreachable — the dispatcher filters) → a
  centred panel: `videocam_off_rounded` 48px white70, `16px`,
  `This video couldn't be played here` (white, `titleSmall`, centred), `24px`,
  a filled `Open externally` button with an `open_in_new_rounded` icon.

#### Why the raw embed is not used

Two separate reasons, both worth stating because a web implementer will
otherwise "simplify" them away:

1. **YouTube** is played through the **IFrame Player API**, not a bare embed
   URL, because the app needs programmatic control — swapping the video in
   place when the selection changes (`loadVideoById`) without tearing the
   player down, plus the related-videos and caption parameters above. On the
   web the equivalent is the YouTube IFrame Player API (`YT.Player`), not a
   hand-written `<iframe>`.
2. **Nothing but YouTube plays inside the app.** Drive and friends gate
   playback behind sign-in and **their embeds break silently in a WebView**, so
   the external app is the reliable path. Drive gets the one exception —
   `/preview` in a WebView — because that URL is Google's own embedded player
   and works unauthenticated for public files. Anything else is handed out.

#### The inline 16:9 player (header slot)

`LearnPlayer` — a 16:9 black box at the top of the scrolling header, present
only when `selectedVideoUrl != null`.

- YouTube → the IFrame player, `autoPlay: false`, same params as above. **The
  controller is kept alive across tab switches** and re-created only when the
  video **id** actually changes; when the id changes on an existing controller
  it swaps in place (`loadVideoById`) rather than rebuilding. Navigating to a
  non-YouTube URL releases the controller.
- any other non-empty URL → the **external video panel**: the whole 16:9 tile
  is the tap target (white10 splash), with a 52px circle (white at
  `alpha 0.10`, `2px` white-28 ring) holding a 30px white play glyph, `8px`,
  then a 1-line label — **`Watch on Google Drive`** for a Drive link, else
  **`Watch this recording`** — then 2px and a small row:
  `open_in_new_rounded` 12px + `Opens outside the app`, both white at
  `alpha 0.55`.
  It reads as a video poster rather than a form on purpose: a filled button
  here would out-shout the class title and the tabs below it. This is a
  fallback, not the screen's main action.
- null / empty → the caller's placeholder (the classroom passes an empty box).

Tap on the panel → open externally; on failure error snackbar
`Couldn't open this recording`.

#### Video thumbnails (slot cards and the payment slot)

A tappable 16:9 tile that opens the full-screen player:

- **YouTube** → background `https://img.youtube.com/vi/<id>/hqdefault.jpg`
  (480×360 — `maxresdefault` 404s on old videos), `cover`; on image error a
  plain black box. Overlaid with a vertical scrim (black `alpha 0.10` →
  `alpha 0.55`) and the iconic play button: a **68×48** `#FF0000` rounded rect
  (radius 12) with a 34px white triangle and a drop shadow.
- **Drive** → a diagonal `#1565C0` → black gradient, the same scrim, and a
  64×64 circular white-15 button with a `2px` white54 ring, a 36px white
  glyph, then `8px` and a caption row: a 14px `#4285F4` folder glyph, `4px`,
  and `Google Drive` in white-90, 12px, weight 600.

#### Downloads

**There is no download anywhere in the classroom.** Every file — note
attachment, resource, assignment brief — is *opened externally*, i.e. handed to
the OS/browser, which then decides whether to preview or download it. No
progress UI, no offline cache, no "saved for offline" state.

A web build gets this for free with `target="_blank" rel="noopener"` (or a
`download` attribute, which is a deliberate change of behaviour).

#### The in-app browser

Not part of the classroom, but the fallback used by adjacent flows and worth
specifying because the classroom's `openExternalUrl` is the alternative:
`/webview`, args `{ url, title? }` via `extra`. It normalises a scheme-less URL
to `https://`, runs unrestricted JS, uses the **platform's native user agent**
(a spoofed UA trips a 403 on the target site), and arms a **30-second stall
watchdog**. It fails the page only for main-frame errors and for an HTTP ≥ 400
**whose URL equals the document currently being navigated to** — Android fires
`onHttpError` for *every* sub-resource, and a background API call returning 403
must not blank the page. Failure panel: `wifi_off_rounded` 56px,
`Couldn't load the page`,
`Check your connection and try again, or open it in your browser.`, the
captured technical detail in small print (max 3 lines), then `Try again` and
`Open in browser`.

#### `openExternalUrl` semantics (reimplement exactly)

```
value = url?.trim() ?? '';           if empty -> false
normalized = value.contains('://') ? value : 'https://' + value
uri = tryParse(normalized);          if null  -> false
launch(uri, externalApplication);    on throw -> log + false
```

So a bare hostname (`google.com`) is promoted to `https://`, and every caller
checks the boolean and shows its own error snackbar. There is **no allow-list
and no scheme filter** on this path.

---

### 24. HTML rendering

Several fields arrive as HTML: module `description`, note `content`,
announcement `content`, assignment `description`. **The app has no HTML
renderer.** Every one of them is passed through a strip-to-plain-text helper
and rendered as a plain string.

```
stripHtml(html):
    if (!html.contains('<'))  return unescape(html).trim()
    withBreaks = html.replace(/<\/(p|div|li|h[1-6]|tr)\s*>|<br\s*\/?>/gi, '\n')
    text       = unescape(withBreaks.replace(/<[^>]*>/g, ''))
    return text.split('\n').map(trim).join('\n')
               .replace(/\n{3,}/g, '\n\n').trim()
```

Entities decoded (and only these): `&nbsp;` → space, `&amp;`, `&lt;`, `&gt;`,
`&quot;`, `&#39;`, `&rsquo;` → `’`, `&mdash;` → `—`. **Entities are decoded
even when there are no tags** — the early return still unescapes.

Block-level closers and `<br>` become newlines; every other tag is removed
outright (so `<strong>`, `<code>`, `<a href>` lose their markup *and* their
link). Runs of 3+ newlines collapse to exactly two.

A companion helper pulls `<li>` items out into a clean string list
(returning `null` when there are none, so callers can fall back) — used on the
course-detail page, **not** in the classroom.

Line clamps in the classroom, for reference:

| Surface | Clamp |
|---|---|
| class hero description | 2 lines, ellipsis |
| item header description (Course Content) | 3 lines, ellipsis |
| slot-card description | none |
| payment-slot description | none |
| note / announcement content | none |
| assignment description | none |

**For the web build this is the clearest upgrade available**: render the HTML
properly (sanitised — the strings are admin-authored, not student-authored, but
sanitise anyway). If you do, say so, because the mobile clamps above were
chosen for *stripped* text and a rich renderer changes the height maths.

---

### 25. Quizzes — not implemented

**The mobile app has no quiz feature at all.** No service, no cubit, no model,
no screen, no route, no navigation entry, no call. `courseQuizzes`, `quiz` and
`quizAttempts` exist in the endpoint-constants file and are referenced by
nothing (verified by grep across `lib/` and `test/`). The only other
appearances of the word are:

- marketing copy on the sign-up screen — `Join Course Fisher to enroll in
  courses, take quizzes and earn certificates.`
- a decorative "quiz bubble" in the auth hero illustration
- the notification type `quiz_passed`, which **deliberately does not deep-link
  to a quiz**: its `relatedId` is a quiz id and there is no quiz screen, so the
  deep-link resolver routes it to the **course** instead. A test pins this
  precisely because naively using `relatedId` would have opened "course 555"
  when 555 was a quiz id.

So: **question types, answer payload shapes, scoring display, attempt limits
and timers have no client implementation to describe.** Nothing about them can
be derived from this repo.

What the backend documentation states (`docs/student_api.md` §7) — treat as the
contract to build against, and everything not listed as **UNVERIFIED**:

| Method | Path | Description |
|---|---|---|
| `GET` | `/courses/:courseId/quizzes` | quizzes for a course |
| `GET` | `/quizzes/:id` | quiz detail (questions & options) |
| `POST` | `/quizzes/:id/attempts` | submit an attempt |
| `GET` | `/quizzes/:id/attempts` | my attempts for a quiz |

```jsonc
// POST /quizzes/:id/attempts
{
  "answers": [
    { "questionId": 10, "optionId": 41 },
    { "questionId": 11, "optionId": 45 }
  ]
}
```

- Returns "the graded result (score, pass/fail against the quiz's passing
  score)". **The exact response shape is UNVERIFIED** — no field names are
  documented and no parser exists.
- Passing may fire a `quiz_passed` notification and counts toward certificate
  eligibility.
- Quiz create/update/delete live on the same paths but are
  instructor/admin-only.
- **Access tier:** "Course-level **quizzes** and non-free resources require
  **full** access — a free-tier or section-only purchase unlocks section
  lessons but not course-wide extras." So a `mode: "free"` enrollment or a
  `sectionIds` partial purchase must **not** see quizzes.

**UNVERIFIED, all of it:** the question-type vocabulary (the one documented
answer shape is single-`optionId`, which implies single-choice only — no
multi-select, no free text, no ordering); whether a question can carry media;
the list/detail response shapes; attempt limits; per-quiz or per-question
**timers** (nothing anywhere mentions one); the passing score's field name;
whether attempts are graded synchronously; whether a quiz belongs to a
section, a lesson or the course; and how a quiz would relate to **modules**,
which is the axis the whole classroom is organised around.

That last one is the real design question for the web build: the mobile
classroom has no per-lesson surface at all, so a course-level quiz list has
nowhere obvious to live in this layout. Decide deliberately (a fifth sub-tab? a
slot-card type? a separate route off the FAB?) rather than inheriting a
structure from a screen that never had one.

---

### 26. Live classes, sessions and attendance — not implemented

#### What the app actually does about live classes

Everything — the join link, the schedule, the countdown, the recording — comes
from the **module** payload described in §§6–11. There is **no** session
object, no roster, no attendance record, and no check-in anywhere in the app.

#### The three unused endpoints

`courseSessions`, `classSession` and `courseAttendanceMe` are declared and
called by nothing (verified by grep). `docs/student_api.md` §7 documents them
as "Attendance (offline / private courses)":

| Method | Path | Description |
|---|---|---|
| `GET` | `/courses/:courseId/sessions` | list class sessions (paginated) |
| `GET` | `/sessions/:id` | session detail |
| `GET` | `/courses/:courseId/attendance/me` | my attendance summary for a course |

> "Creating sessions and marking the roster are instructor/admin actions; the
> student app is read-only here plus its own attendance view."

**UNVERIFIED:** every field of a session and of an attendance summary. No
model, no example, no parser exists in this repo, and the doc gives no JSON.
Pagination is stated as `page`/`limit` (the doc's global convention) but the
response envelope for these two specifically is unconfirmed.

Access is described as resolved "consistently across all student read
endpoints … progress, Q&A, **attendance**", with access granted while the
enrollment status is `active` **or** `completed`, and **not** while `cancelled`
or `refunded`.

#### Relationship to modules — an open design question

A `sessions` row and a `regular` module both look like "one occurrence of a
class", and the app uses only the latter. Whether they are the same rows under
two names, whether attendance is keyed by session id or module id, and whether
`progress.completedModules` is in fact driven by attendance — all
**UNVERIFIED**. Resolve this with the backend before building an attendance
view on the web, or you will build a second, disagreeing notion of "a class".

---

### 27. Q&A `/questions` — not implemented

`docs/student_api.md` §7 documents a full question/answer tree. **The app
implements none of it** — `courseQuestions`, `question`, `questionAnswers` and
`answer` are called by nothing.

The shipped discussion surface is the **course forum**, a *different* API:
`/courses/:courseId/forum/threads`, `/forum/threads/:id`,
`/forum/threads/:id/posts`, `/forum/posts/:id`, plus vote and report
endpoints — reached from the classroom's `Discussions` FAB. That is specified
in `07-chat-and-forum.md`. The classroom's only other peer is the course chat
room (`/courses/:courseId/chat/messages`).

For completeness, the documented-but-unused Q&A contract:

| Method | Path | Description |
|---|---|---|
| `GET` | `/courses/:courseId/questions` | list questions on a course |
| `POST` | `/courses/:courseId/questions` | ask a question |
| `GET` | `/questions/:id` | question detail with answers |
| `PATCH` | `/questions/:id` | edit your question |
| `DELETE` | `/questions/:id` | delete your question |
| `POST` | `/questions/:id/answers` | answer a question |
| `PATCH` | `/answers/:id` | edit your answer |
| `DELETE` | `/answers/:id` | delete your answer |

```jsonc
// POST /courses/:courseId/questions
{
  "title": "How do I run migrations?",   // <= 255 chars
  "body": "I'm stuck on step 3...",      // required
  "lessonId": 88                          // optional — pin to a lesson
}
```

```jsonc
// POST /questions/:id/answers
{ "body": "Run npm run db:migrate" }
```

Students may only edit/delete **their own** questions and answers. Notification
types `qa_question` and `qa_answer` exist and are grouped under the
`qaUpdates` preference. List/detail **response shapes are UNVERIFIED** — no
JSON is documented and no parser exists.

**Recommendation for the web build:** do not implement both. The forum is the
live, shipped, notification-wired surface with threads, votes, accepted
answers, reporting and a `lessonId`/`sectionId` filter. Pick it and leave
`/questions` alone unless the backend team confirms which one is being
retired.

---

### 28. Lesson progress — not implemented

`docs/student_api.md` documents:

```
PUT /lessons/:lessonId/progress
{ "watchedSeconds": 320,  // optional, >= 0
  "isCompleted": true }   // optional
```

The app declares the path (`lessonProgress`) and **never calls it**. There is
no watch-time tracking, no completion toggle, no debounce, no flush-on-close,
nothing. Note the method is **`PUT`** in the docs (the appendix agrees), while
the app's constant carries no method at all — so a web build should use `PUT`
and treat any expectation of `POST`/`PATCH` as **UNVERIFIED**.

Consequences for a web build that *does* want to report progress:

- There is no **module**-level write endpoint documented anywhere, and the
  classroom is organised by module, not lesson — so reporting lesson progress
  from the classroom has nothing to attach to until the curriculum mode is
  revived (§21).
- `GET /modules/:id/progress/me` is read-only and carries `watchedSeconds`,
  which strongly implies a module-level write exists or is intended.
  **UNVERIFIED** — ask the backend for `PUT /modules/:id/progress`.
- Do not invent a client-side completion rule (e.g. "90 % watched = done") and
  then show it as progress: the course-progress percentage is the server's
  number, and a second, disagreeing one on the same screen is worse than none.

---

### 29. Layout, spacing and motion tokens

The classroom hardcodes nothing; everything derives from four numbers.

| Token | Value |
|---|---|
| `spacingXs` | 4 |
| `spacingSm` | 8 |
| `spacingMd` | 16 |
| `spacingLg` | 24 |
| `spacingXl` | 32 |
| `radius` (interactive surfaces) | **4** |
| `radiusImage` (media) | **0** — square, deliberately |

Derived radii actually used here: `radius + 4` = **8** (cards, panels, rows,
sheets' inner surfaces), `radius + 8` = **12** (the hero card),
`radius * 2` = **8** (pills, badges, the day badge, the countdown),
`radius * 2 + 4` = **12** (the mode toggle), and `height / 2` (day chips).
Bottom sheets' top corners are **24**, a sheet-specific literal.

Brand primary is **`#E91E64`** (pink). Success green and error red come from
the colour scheme; the notification/unknown slot tint is
`onSurfaceVariant`. The theme is currently forced to **light**.

> The classroom is one of the few screens that does **not** use the app's
> standard scaffold wrapper — it builds a raw scaffold, so it gets **no
> automatic screen padding and no pull-to-refresh**. Every inset quoted above
> is therefore absolute, not additive.

#### Motion

| Motion | Duration / curve |
|---|---|
| state cross-fade (loading ↔ success ↔ failure, hero swap, item header swap, tab body swap) | **350 ms**, `easeOutCubic` in / `easeInCubic` out, incoming child slides up from `+3.5%` |
| entrance reveal (`FadeSlideIn`) | **400 ms**, 12px upward travel; classroom delays: mode toggle 0, item header 70 ms, tab body / hero 140 ms, hero cluster 70 ms |
| day-chip colour & size | **200 ms**, `easeOut` (matched to the tab indicator) |
| "today" heartbeat | **620 ms** per half-cycle, opacity 1.0 → 0.2, `easeInOut`, infinite reverse |
| mode-toggle thumb | **260 ms**, `easeOutCubic` |
| mode-segment label | **200 ms** |
| countdown tick | **1 s**, re-renders only on a label change |

Every animation helper respects the OS **reduce-motion** setting: the pulse
stops dead, the fade/slide plays instantly. Reproduce with
`@media (prefers-reduced-motion: reduce)`.

#### Reference viewport

The app is designed at **375 × 812 @1x** and scales from there; the progress
strip's ellipsis rule (§10) is calibrated against the 343pt of usable width
that leaves.

---

### 30. Complete copy inventory

Every user-visible string in the classroom, verbatim. Placeholders in braces.

#### Chrome

| String | Where |
|---|---|
| `Course` | app-bar title fallback when no title is known |
| `Your progress` | progress-strip caption |
| `{completed} of {total} classes` | progress-strip count |
| `{completed}/{total} complete` | picker-sheet header |
| `Discussions` | FAB tooltip |
| `Course chat` | FAB tooltip |
| `Live Classes` / `Course Content` | mode toggle (never rendered today) |
| `Course content` | picker-sheet title |

#### Day strip / picker badges

`Locked` · `Live now` · `Completed` · `Today` · `Scheduled` ·
`Offer` · `Payment` · `Notice` · `Ad` · `Info` · `D1`…`Dn` ·
`Free preview`

#### Hero

| String |
|---|
| `Select a class` / `Select a lesson` (title fallbacks) |
| `Live now` / `Completed` / `Today` / `Scheduled` |
| `Ended · {day}` |
| `Starts in {…}` / `Ends in {…}` |
| `Locked for now` |
| `This class unlocks when your enrollment is active.` |
| `{bundleTitle} covers this class ({n} class{es}).` |
| `Unlock for free` / `Unlock for Rs. {price}` |
| `Join live class` / `Join class` |
| `Watch recording` / `Open recording` |
| `Join class link not available yet` |
| `No link or recording has been posted for this class.` |
| `It shows up here the moment your instructor publishes it.` |

#### Tabs and lists

| String |
|---|
| `Notes` · `Resources` · `Assignments` · `Announcements` |
| `No notes for this class yet.` |
| `No resources for this class yet.` |
| `No assignments for this class yet.` |
| `No announcements for this class yet.` |
| `This class unlocks when your enrollment is active.` |
| `This course has no classes yet.` |
| `Couldn't load this class's materials.` + `Retry` |
| `Open link` |
| `This resource is unavailable` |
| `Not submitted` · `Submitted` · `Graded` · `{score}/{max}` |
| `Due {date}` · `Max {maxScore}` · `Score: {…}` |
| `Submit` / `Resubmit` |

#### Submit sheet

| String |
|---|
| `Your submission` (field label) |
| `Link to your work, e.g. a repo or doc URL` (placeholder) |
| `Submit` |
| `Add a note or link before submitting` (error) |
| `Assignment submitted!` |
| `Could not submit. Please try again.` (error) |

#### Slot cards

| String |
|---|
| `OFFER` · `PAYMENT` · `NOTICE` · `AD` · `INFO` |
| `Unlocks with your enrollment` |
| `Unlock` · `Continue` · `Learn more` · `Open` · `I'm interested` |
| `Response recorded` |
| `You're in — we'll be in touch about this.` |

#### Payment slot

| String |
|---|
| `Unlocks {n} class` / `Unlocks {n} classes` / `Unlocks the next classes` |
| `Free` / `Rs. {price}` |
| `Unlock for free` / `Pay Rs. {price}` |
| `Pay by QR. Your classes unlock as soon as the payment clears.` |
| `Payment received` / `You're all paid up` |
| `Access can take a moment to land — pull to refresh if a class is still shut.` |
| `Every class in this course is yours.` |
| `Choose an installment` (sheet header) · `Owned` (badge) |

#### Checkout outcomes

| String |
|---|
| `Payment successful 🎉` |
| `Your classes are unlocked and ready to go.` |
| `Back to class` (dialog CTA) |
| `Payment is still processing.` + `Check again` |
| `Payment failed.` + `Retry` |
| `Payment proof submitted! An admin will review it shortly.` |
| `Something went wrong` |
| `This course isn't available for enrolment in the app right now.` (iOS/macOS only — **drop on web**) |

#### Failure snackbars

| String |
|---|
| `Couldn't open the live class` |
| `Couldn't open this recording` |
| `Couldn't open this file` |
| `Couldn't open this resource` |
| `Couldn't open the link` |
| `Couldn't open this link` |
| `Couldn't open this video` |

#### Media chrome

| String |
|---|
| `Watch on Google Drive` / `Watch this recording` + `Opens outside the app` |
| `Close` · `Open in YouTube` · `Open in Google Drive` (tooltips) |
| `This video couldn't be played here` + `Open externally` |
| `Couldn't load the page` · `Check your connection and try again, or open it in your browser.` · `Try again` · `Open in browser` |

#### Screen-level failure

Title and message come from the failure mapper (§3): e.g. `No connection` /
`No internet connection. Please check your network.`, or `Session expired` /
`Your session has expired. Please sign in again.`, plus a `Try again` button.

---

### 31. Edge cases and traps the web build must obey

Each of these was a real bug. They are listed with the reason, because the
reader is about to reimplement them and will otherwise "fix" them.

1. **Only sort modules on `order` when at least one row has it.** `/modules`
   stopped sending `order`; sorting an all-zero key with a non-stable sort
   visibly shuffles the feed between rebuilds.

2. **Never take `isUnlocked` from the module-detail response.** It does not
   send the field, and a missing `isUnlocked` parses as **`true`**. Merging
   naively unlocks every locked class the student opens.

3. **Never take `type` from a detail response unless it is a slot type.** A
   detail payload that omits `type` parses as `regular`, which turns a slot
   card into a phantom class with a day number and five content requests.

4. **Never fetch detail or content for a locked module.** The single-module
   endpoint answers `403` rather than degrading; the content endpoints have
   nothing to give. The list already blanked `offerData`; `title` and
   `description` stay readable and carry the lock message.

5. **Re-fetch a day's detail on every selection.** Link publication, going
   live and a recording landing all happen while the screen is open.
   Conversely, **do not** re-fetch a day's *content* on re-selection — that is
   deduped. Two endpoints, two policies, both intentional.

6. **An empty `recordedClassUrl` arrives as `""`, not `null`.** Same for
   `joinClassUrl` and `offerData.ctaUrl`. Trim-and-check every one of them;
   handing `""` to a browser opens a blank tab.

7. **A finished class can still carry a live link, and the link wins.** Do not
   assume `status == "completed"` ⇒ show the recording.

8. **`isToday` must read the date, not the status.** The backend flips a class
   to `completed` the moment it ends, so today's class stops being
   `scheduled` by lunchtime while still being today's class.

9. **Distinguish "which day is this" from "act on this now".** Only
   `isToday && isUnlocked && !hasEnded` gets the taller chip, the solid badge
   and the heartbeat. A blinking padlock invites a tap that goes nowhere.

10. **Never auto-open a slot card.** They read as unlocked, so the auto-pick
    must filter them or the screen can open on an advertisement.

11. **An unknown `type` is a card, not a class.** Guessing "class" mints a
    bogus day tab and fires content requests at a module that has none.

12. **Read `offerData` fields only when the layout uses them.** The backend
    stores whatever it is sent; a `choices` array on a `cta` card must not
    render, and a `ctaUrl` on a `choices` card must not surface a stray link.

13. **A choice's `id` goes back, never its index.** The ids are uuids, stable
    across admin edits.

14. **`choices[].couponId` applies nothing.** It is a reference so a card can
    *name* a code; the student still types it at checkout.

15. **Freeze the choice list after answering.** One response per student —
    re-tapping just fails.

16. **Notices belong above the class card, not in the day strip.** And
    removing them from the strip must not renumber any `Dn` chip (the
    numbering counts non-slot modules).

17. **Day numbering runs *around* slot cards**, which keep their API position.

18. **A class-less course must emit an explicit empty state**, not sit on
    `idle`. `moduleId == null` on a `success` is what makes the tabs say
    "This course has no classes yet." instead of shimmering forever.

19. **Three different empty messages.** Locked ≠ empty ≠ no-classes. Saying
    "No notes for this class yet." to someone who has not paid is a lie.

20. **A per-module failure is only a failure when all four lists failed.** A
    day simply may not have notes. `progress` and `submissions` failures never
    block the tabs.

21. **Drop a stale per-module response.** If the selection moved on while a
    fetch was in flight, discard it — otherwise the wrong content lands.

22. **Never sell an owned bundle again.** An owned bundle sitting over a
    still-locked module means the backend has not caught up. Show the plain
    lock note, not a second purchase.

23. **"Next installment" is the lowest `order` not owned**, not the next one
    the API happened to list.

24. **`hasLockedClasses` counts classes only.** A locked *ad* card must not
    make the paid-up panel claim access is still landing.

25. **The classroom's checkout sheet hides "Full course".** The student is
    already inside; re-buying the whole course is not an option. `displayPrice`
    is passed as 0 precisely because nothing reads it — keep the two in step.

26. **A completed payment reloads in place, it does not navigate.** The student
    is already in the course; what changed is which classes are theirs.

27. **A resumed manual order re-enters through `awaitingProof`, not
    `submitted`** — so one "open the sheet" branch covers both a fresh and a
    resumed order without risking a duplicate sheet. The platform gate is
    therefore repeated *inside* the listener, not only at the button.

28. **The iOS/macOS purchase gate is a store rule, not a preference** — and it
    is exactly what the web build exists to lift. Remove the gate; keep every
    other guard.

29. **Only YouTube plays in-app, via the IFrame API.** Drive gets a
    `/preview` WebView; everything else is handed out. Drive-style embeds
    break *silently*, which is why this is not worth "simplifying".

30. **No pull-to-refresh on the success state**, deliberately: a screen-wide
    vertical drag would fight both the player and the tab lists. Refresh lives
    on the failure state, the per-module retry, and the post-payment reload.

31. **One coordinated scroll.** The hero must travel up with the tab list while
    only the sub-tab bar pins, and every list must reserve the strip the pinned
    bar covers. An empty tab must still scroll, so the header can be dragged
    away from it.

32. **The progress count needs an ellipsis, not a spacer.**
    `11 of 11 classes · 100%` overflows a 375pt phone.

33. **One ticker, in a leaf.** A one-second timer above the countdown pill
    rebuilds the player, the day tabs and every tab body once a second.

34. **`dueAt` is printed and nothing else.** No late badge, no block on
    submitting after it. Adding one is new behaviour — say so.

35. **Resubmission is always allowed**, including after grading, and the form
    pre-fills with the previous notes.

36. **Assignment submissions are JSON.** Only the payment-proof upload is
    multipart.

37. **The submissions map is fetched once per screen load** and never
    refreshed on module change — a submission made elsewhere will not appear
    until reload. Worth improving on the web; note it if you do.

38. **HTML is stripped, not rendered.** If you render it properly, re-derive
    the line clamps.

39. **`stripHtml` decodes entities even with no tags** — `&amp;` in a
    tag-free string must still become `&`.

40. **The picker sheet's subtitle reads `startTime`, the hero reads
    `startsAt`.** They disagree for an off-schedule class. Use `startsAt` in
    both on the web.

---

### 32. Backend gaps

Gaps that affect the classroom specifically. Everything here is verified
against the parsers.

#### Undocumented but load-bearing

1. **`docs/student_api.md` does not mention `/modules` at all.** The entire
   classroom — the module feed, module detail, `respond`, bundles, notes,
   resources, assignments, announcements, module progress and assignment
   submissions — is absent from the student API reference. The only written
   contract is a hand-off note (`lib/temp.md` §3, §5). **Ask for these 13
   endpoints to be documented properly**, with response shapes, in the student
   API doc.
2. **`GET /courses/:id/modules/bundles` is undocumented**, including the
   caller-scoped ownership half (`isUnlocked`, `ownedModuleIds`, `pricePaid`,
   `purchasedAt`, `access`) that the whole unlock UI depends on.
3. `docs/student_api.md`'s "Implementation status" table is stale and
   contradicts reality on five rows. It should be deleted or regenerated.

#### Fields the backend documents but the app does not parse

4. **`cancellationReason`** — documented on a module
   (`{ "status": "cancelled", "cancellationReason": "Teacher unwell — class
   moved to Friday" }`), fires a `class_cancelled` push, and the backend note
   explicitly asks clients to show it inline on the day strip *in case the
   student missed the push*. **`CourseModuleModel` does not parse it and no UI
   renders it.** A cancelled class currently shows as an unrecognised status
   with no explanation. **The web build should implement this.**
5. **`status: "draft"` and `status: "cancelled"`** both fall through to
   `unknown` in the status parser, which means neither gets a badge, a glyph
   or a chip tint — a cancelled class is visually identical to an untimed
   future one. Add both to the enum.

#### Fields the app parses but never uses

6. `bundleId` on a module — explicitly legacy; safe to stop sending.
7. `isPublished`, `isAdminCreated` on a module.
8. `order` on a resource and on an assignment (lists render in API order —
   either honour them or stop sending them).
9. `createdAt` on a note; `gradedAt` and `submittedAt` on a submission;
   `files[]` on a submission (the student's own uploads are never shown back to
   them, which is arguably a bug worth fixing on the web).
10. `description` on a resource.
11. The whole of `GET /modules/:id/progress/me` — fetched on every day opened,
    displayed nowhere. Either wire it up or drop the call.
12. `assignment` embedded in a `submissions/mine` row.

#### Fields the app reads that the backend does not document

13. **`offerData.videoUrl`** — the app turns a slot card's hero into a video
    player when present, but `IOfferData` in the backend note lists only
    `ctaUrl`, `image`, `layout`, `choices`. Add it to the documented shape (or
    confirm it is real; it is used in production by the payment slot too).

#### Missing endpoints / capabilities

14. **No module-level progress write.** `GET /modules/:id/progress/me` returns
    `watchedSeconds`, implying a writer, but none is documented and
    `PUT /lessons/:lessonId/progress` is lesson-scoped in a UI that has no
    lessons. **Ask for `PUT /modules/:moduleId/progress`** taking
    `{ watchedSeconds?, isCompleted? }`.
15. **No "mark this class complete".** Nothing in the app can move
    `completedModules`. What actually advances it is **UNVERIFIED** — ask.
16. **No `myReview`-style shortcut for assignments.** To know whether the
    student has submitted, the app must pull the course-wide
    `submissions/mine` list. A `mySubmission` field on
    `GET /modules/:id/assignments` would remove a request and let the tile
    refresh per module.
17. **No file-upload path for assignment submissions.** The request contract
    accepts `files[{url, name, cloudinaryPublicId}]`, which presumes a
    client-side Cloudinary upload, but no signing endpoint is documented.
    **Ask for either a direct multipart submission endpoint or a signed-upload
    endpoint**, plus the accepted MIME types and the size limit — both
    **UNVERIFIED** today.
18. **Quiz response shapes** (§25) — the graded-result body, the quiz list and
    detail shapes, the question-type vocabulary, attempt limits and timers are
    all undocumented and unimplemented.
19. **Session and attendance shapes** (§26) — entirely undocumented.
20. **Q&A list/detail shapes** (§27) — undocumented. And a decision is needed:
    `/questions` versus the shipped `/forum` tree. Two overlapping discussion
    APIs is a gap in itself.
21. **`?courseId` / filtering on the per-module content endpoints.** Notes,
    resources, assignments and announcements are all per-module with no
    batching, so opening a day costs **five** requests. A single
    `GET /modules/:id/content` (or a `?include=` on module detail) would make
    a day open in one round trip — worth asking for, especially for the web
    where five parallel requests per tab click is more visible.

#### Client-side bugs to fix rather than port

22. The "no modules **and** no curriculum sections, both succeeding" branch in
    `LearnCubit.load` performs an invalid cast and throws (§4). Emit a proper
    empty state.
23. `LearnState.copyWith` cannot clear `failure` or `selectedModuleId` (§5).
24. The picker sheet reads `startTime` where the hero reads `startsAt` (§22,
    trap 40).
25. `course_detail_screen.dart.part` is orphaned, uncompiled dead code whose
    `onSubmit` wiring does not type-check. Delete it rather than reviving it.


---

## Part 6 — My Learning, Enrolments, Wishlist & Certificates

### Scope

This document specifies **the student's own shelf**: the My Learning tab (the
list of enrolments with progress), the Wishlist (saved courses, plus the heart
toggle that appears on course cards all over the app), the "rate this course"
affordance that appears on a finished enrolment, and **certificates** — which
in the mobile app are two unused path constants and a "coming soon" menu row,
nothing more.

Everything here is derived from the Flutter app's code and from
`docs/student_api.md`. File paths appear only as provenance in parentheses; the
behaviour, field names, copy strings and numbers are restated in full so this
page stands alone. Where the repo does not answer a question it is marked
**UNVERIFIED** rather than guessed.

Siblings you will need:
**Part 0** (HTTP client, `Result`, the `Failure`
taxonomy, the paginated envelope, DI), **Part 1** (session, guest
mode, login gates, the Profile menu), **Part 2** (the
full `CourseModel` field table and the card anatomy this document reuses),
**Part 3** (reviews, the write-review sheet in full),
**Part 4** (how an enrolment is *created*
— `POST /enrollments/intent`, transactions, refunds), and
**Part 5** (the course player that "Continue
learning" opens, and `GET /courses/:id/progress`).

### 1. Surfaces, routes and ownership

| Surface | Route name | Route path | Screen widget | Cubit | DI lifetime |
|---|---|---|---|---|---|
| My Learning tab | `my-learning` | `/my-learning` | `MyLearningScreen` | `MyLearningCubit` | cubit: **factory** (new per mount); `LearningService`: lazy singleton |
| Wishlist tab | `wishlist` | `/wishlist` | `WishlistScreen` | `WishlistCubit` | cubit: **lazy singleton** (app-wide); `WishlistService`: lazy singleton |
| Wishlist heart on a card | — | — | `WishlistHeartButton` | the same `WishlistCubit` singleton | — |
| Rate-this-course sheet | — | — | `WriteReviewSheet` (bottom sheet, not a route) | `WriteReviewCubit` (factory) | — |
| Certificates | **none** | **none** | — | — | — |

Both tabs are `StatefulShellBranch`es of a single
`StatefulShellRoute.indexedStack` (`lib/config/router/app_router.dart`), in this
branch order:

| Index | Tab | Inactive icon | Active icon | Semantics label |
|---|---|---|---|---|
| 0 | Home | `home_outlined` | `home_rounded` | `Home` |
| 1 | Explore | `explore_outlined` | `explore_rounded` | `Explore` |
| 2 | My Learning | `play_circle_outline_rounded` | `play_circle_rounded` | `My Learning` |
| 3 | Wishlist | `favorite_border_rounded` | `favorite_rounded` | `Wishlist` |
| 4 | Profile | `account_circle_outlined` | `account_circle_rounded` | `Profile` |

Because it is an indexed stack, **each tab keeps its own navigation stack and
scroll position**, and a tab's screen stays mounted once first visited. For the
web build: the equivalent is keeping the route component mounted (or caching its
state) rather than remounting on every tab switch — the app never re-fetches My
Learning on a tab switch, only on first mount and on pull-to-refresh.

Both are also reachable from **Profile → Activity** as menu rows (`goNamed`, so
they switch the tab rather than pushing):

| Row | Icon | Destination |
|---|---|---|
| `My Learning` | `school_outlined` | `/my-learning` |
| `Wishlist` | `favorite_border_rounded` | `/wishlist` |
| `My Transactions` (subtitle `Orders and payment status`) | `receipt_long_outlined` | pushes the transactions list — see `05-…` |
| `Certificates` | `workspace_premium_outlined` | **nothing** — snackbar `Certificates is coming soon` |

**Guests are not redirected away from either route.** The router's redirect
guard lets a guest sit anywhere except splash/onboarding, so `/my-learning` and
`/wishlist` render and then show their own in-page sign-in gate (§15). This is
deliberate: a guest who taps the tab should see what the tab is *for*, not be
bounced to a login form.

#### Which cubit provides what

* `MyLearningScreen` creates its own `MyLearningCubit` via
  `BlocProvider(create: (_) => locator<MyLearningCubit>()..load())` — the load
  fires exactly once, at mount.
* `WishlistScreen` does **not** create a cubit. It reads the app-wide
  `WishlistCubit` that `MainNavigationScreen` (the shell) provides with
  `BlocProvider.value`. The shell also calls `..ensureLoaded()` on it during
  `build`.
* The course-detail screen is a **root-level route pushed above the shell**, and
  it provides the same singleton itself
  (`BlocProvider<WishlistCubit>.value(value: locator<WishlistCubit>()..ensureLoaded())`)
  so its app-bar heart works outside the shell's provider scope.

On the web the equivalent is one shared wishlist store (a context/store/atom at
app root) that every card subscribes to — see §11 for why this must be one
instance and not per-page state.

---

### 2. Endpoint inventory — defined vs. actually called

Base URL `https://api.coursefisher.com`. All of these require the Better Auth
session (sent as `Authorization: Bearer <token>`; see `01-…` §3) **except**
`GET /certificates/verify/:uid`, which is public.

| Method | Path | Called by the app today? | Caller |
|---|---|---|---|
| `GET` | `/enrollments/history` | **yes** | `LearningServiceImpl.fetchMyLearning` → My Learning tab |
| `GET` | `/enrollments/:id` | no — path constant exists (`ApiEndpoints.enrollmentDetail` / `.enrollment`), no caller | — |
| `GET` | `/enrollments/course/:courseId` | no — documented in `docs/student_api.md` §6, **no constant and no caller** | — |
| `PATCH` | `/enrollments/:id` | no — documented (`status` ∈ `active｜completed｜cancelled｜refunded`), never called. There is **no self-service cancel UI** | — |
| `POST` | `/enrollments/intent` | yes — checkout only, see `05-…` | `CheckoutCubit` |
| `GET` | `/wishlists` | **yes** | `WishlistServiceImpl.fetchWishlist` |
| `POST` | `/wishlists` | **yes** | `WishlistServiceImpl.addToWishlist` |
| `DELETE` | `/wishlists/:id` | **yes** | `WishlistServiceImpl.removeFromWishlist` |
| `GET` | `/certificates` | **no** — constant `ApiEndpoints.certificates` exists, zero callers | — |
| `GET` | `/certificates/verify/:uid` | **no** — constant `ApiEndpoints.verifyCertificate(uid)` exists, zero callers. Public | — |
| `GET` | `/courses/:courseId/progress` | yes — the **player's** course header, not My Learning. See `06-…` | `LearnServiceImpl.fetchCourseProgress` |
| `GET` | `/courses/:courseId/reviews` | yes — used by the rate sheet to find "my" review (§8) | `CourseServiceImpl.fetchReviews` |
| `POST`/`PATCH`/`DELETE` | `/courses/:courseId/reviews[/:id]` | yes — the rate sheet | `WriteReviewCubit` |

**There is no `GET /enrollments`.** The list endpoint is
`GET /enrollments/history`. Do not invent the bare path.

---

### 3. `GET /enrollments/history` — request, envelope, real response

#### Request

```http
GET /enrollments/history?page=1&limit=20 HTTP/1.1
Host: api.coursefisher.com
Authorization: Bearer <session-token>
Accept: application/json
```

| Query param | Type | Sent by the app | Server default | Server max |
|---|---|---|---|---|
| `page` | int | **always `1`** | `1` (min 1) | — |
| `limit` | int | **always `20`** | `10` | `100` |

The service signature is
`fetchMyLearning({int page = 1, int limit = 20})`, and `MyLearningCubit.load()`
calls it **with no arguments**, so the two values above are literally the only
ones ever sent. Both keys are always present in the query string (they are not
omitted when default).

**Consequence: My Learning is hard-capped at 20 enrolments and has no
pagination, no infinite scroll and no "load more".** A student with 21
enrolments silently cannot see the 21st. This is a real limitation to fix on the
web, not a behaviour to reproduce (§20).

No other filters are sent. There is no server-side `status` filter in use — the
All / In progress / Completed tabs are **client-side** (§7).

#### Response envelope

The response is read by `parseJsonList`, which accepts **either** a bare JSON
array **or** the standard paginated wrapper, and reads only `data`:

```
list = (json is Array) ? json
     : (json is Object ? json["data"] : null) ?? []
```

So both of these parse identically:

```json
{ "data": [ /* … */ ], "page": 1, "limit": 20, "hasMore": false }
```

```json
[ /* … */ ]
```

`page`, `limit` and `hasMore` are **parsed by nothing** — the app discards them.
Anything that is not an array and has no `data` array yields an **empty list**,
which the UI renders as the "No courses yet" empty state, *not* as an error.

#### Real response body

This is the exact shape the endpoint returns today, pinned by a unit test
(`test/premium_smoke_test.dart`, group "EnrollmentModel"):

```json
{
  "data": [
    {
      "id": 51,
      "status": "active",
      "accessType": "full",
      "pricePaid": "249.99",
      "enrolledAt": "2026-08-02T14:24:55.527Z",
      "completedAt": null,
      "courseId": 19,
      "course": {
        "id": 19,
        "title": "The Complete Full-Stack Web Development Bootcamp",
        "slug": "complete-full-stack-web-development-bootcamp",
        "thumbnail": "https://example.com/thumb.jpg",
        "teacher": { "id": "jR4JL9s0", "name": "Nabin Dhami " }
      },
      "progress": {
        "totalModules": 11,
        "completedModules": 0,
        "progressPercent": 0,
        "unlockedModules": 11,
        "hasLockedModules": false
      }
    }
  ],
  "page": 1,
  "limit": 20,
  "hasMore": false
}
```

Two things to notice, both load-bearing:

1. **The embedded `course` is a trimmed summary**, not a course. It carries
   `id`, `title`, `slug`, `thumbnail` and a minimal `teacher` — and nothing
   else. No `price`, no `isFree`, no `level`, no `avgRating`, **no
   `startHour`/`endHour`, no `startTime`/`endTime`, no `durationValue`**. Every
   card element driven by those fields therefore hides on this screen today
   (§4, §19).
2. **The API sends a trailing space in the teacher's name** (`"Nabin Dhami "`).
   The parser trims it (`TeacherModel.name` is `(json['name'] ?? '').trim()`).
   Trim it on the web too, or the byline gets a visible hanging space before any
   following punctuation.

#### Failure modes

The request goes through the shared Dio client, so failures arrive as the normal
`Failure` union (see `01-…` §5). The relevant ones here:

| Condition | `Failure` variant | Error-view title | Error-view message |
|---|---|---|---|
| Offline / socket error | `network` | `No connection` | `No internet connection. Please check your network.` |
| Timeout | `timeout` | `Timed out` | `The request timed out. Please try again.` |
| `401`/`403` | `unauthorized` | `Session expired` | `Your session has expired. Please sign in again.` |
| `404` | `notFound` | `Not found` | `We couldn't find what you were looking for.` |
| Other 4xx/5xx | `server` | `Server error` | the server's own `message` |
| Parse blow-up | `unknown` | `Something went wrong` | `Something went wrong. Please try again.` |

A `401` also triggers the interceptor's app-wide session teardown, which flips
the screen to the guest gate (see `02-…`).

---

### 4. `EnrollmentModel` — complete field tables

`EnrollmentModel.fromJson` is hand-written and deliberately defensive: the
`progress` field is an object on `/enrollments/history` but may still be a bare
number elsewhere, and `course` may be trimmed or entirely absent.

#### Top level

| Field | Type | JSON key(s) accepted | Default when absent | What the UI does when absent |
|---|---|---|---|---|
| `id` | `int` (required) | `id` | `0` | nothing visible; `id` is not displayed anywhere |
| `accessType` | `AccessType` enum | `accessType` | `unknown` | the access badge still renders, reading `Enrolled` |
| `status` | `EnrollmentStatus` enum | `status` | `unknown` | row counts as neither in-progress nor completed → it appears only under the **All** tab |
| `course` | trimmed `CourseModel?` | `course` (matched as a **bare Map**, so `Map<dynamic,dynamic>` also parses) | `null` | title falls back to the literal string `Course`; thumbnail falls back to the placeholder; byline, class-time pill and Rate button all hide; **the row becomes un-tappable** (§18 trap 1) |
| `courseId` | `int?` | `courseId`, else `course.id` | `null` | only consumer is the Rate button's `courseId` |
| `progress` | `EnrollmentProgress?` | `progress` — object **or** number (see below) | `null` | `progressFraction` = `0`, so the bar renders empty and the label reads `0%` |
| `pricePaid` | `String?` | `pricePaid` (`.toString()`ed, so a number also works) | `null` | **never displayed anywhere in the app** |
| `enrolledAt` | `DateTime?` | `enrolledAt`, else `createdAt` | `null` | **never displayed anywhere in the app** |
| `completedAt` | `DateTime?` | `completedAt` | `null` | **never displayed anywhere in the app** |

Date parsing is `DateTime.tryParse` on a `String` only; a numeric epoch is
ignored and yields `null`.

`pricePaid`, `enrolledAt` and `completedAt` are parsed but unused by any widget.
They are obvious wins on the web (§20).

#### `accessType` — wire values

| Wire value | Enum | Badge label | Badge icon |
|---|---|---|---|
| `"free"` | `AccessType.free` | `Free tier` | `card_giftcard_rounded` |
| `"partial"` | `AccessType.partial` | `Partial` | `pie_chart_outline_rounded` |
| `"full"` | `AccessType.full` | `Full access` | `lock_open_rounded` |
| anything else, or missing | `AccessType.unknown` | `Enrolled` | `check_circle_outline_rounded` |

The match is **exact and case-sensitive**. `"FULL"` falls through to `unknown`.

What each tier actually grants is specified in `05-…` §5; the short version, from
`docs/student_api.md` §6: access is granted while the enrolment status is
`active` **or** `completed`; `cancelled` and `refunded` grant nothing.
Course-wide quizzes, non-free resources, course *completion* and **certificates**
require **full** access — a free-tier or section-only member tracks progress on
their own lessons but never completes the course.

#### `status` — wire values

| Wire value | Enum | Grants access? |
|---|---|---|
| `"active"` | `EnrollmentStatus.active` | yes |
| `"completed"` | `EnrollmentStatus.completed` | yes |
| `"cancelled"` | `EnrollmentStatus.cancelled` | no |
| `"refunded"` | `EnrollmentStatus.refunded` | no |
| anything else, or missing | `EnrollmentStatus.unknown` | — |

Again exact and case-sensitive.

Note that **`cancelled` and `refunded` enrolments are still listed** by My
Learning. They are neither `isActive` nor `isCompleted`, so they show under
**All** only, with an access badge and a progress bar, and no visual marker that
they are dead. That is current behaviour, not a design intent — see §20.

#### `EnrollmentProgress` (the `progress` object)

```json
"progress": {
  "totalModules": 11,
  "completedModules": 0,
  "progressPercent": 0,
  "unlockedModules": 11,
  "hasLockedModules": false
}
```

| Field | Type | Key | Default | Meaning |
|---|---|---|---|---|
| `totalModules` | `int` | `totalModules` | `0` | modules in the cohort |
| `completedModules` | `int` | `completedModules` | `0` | modules this student finished |
| `progressPercent` | `double` | `progressPercent` (any `num`) | `0` | completion on a **0–100** scale |
| `unlockedModules` | `int` | `unlockedModules` | `0` | how many modules this `accessType` unlocks |
| `hasLockedModules` | `bool` | `hasLockedModules` | `false` | `true` when part of the curriculum is still gated (a `partial` enrolment) |

Derived: `fraction = clamp(progressPercent / 100, 0, 1)` — this is what every
progress bar consumes.

**Only `progressPercent` is rendered anywhere.** `totalModules`,
`completedModules`, `unlockedModules` and `hasLockedModules` are parsed and then
never read by a widget. "5 of 11 modules" and a "3 modules still locked" hint are
free wins on the web (§20).

##### The scalar fallback

`progress` is also accepted as a **bare number**, which is how it used to arrive
and may still arrive from `GET /enrollments/:id`:

```
EnrollmentProgress.fromScalar(v):
  progressPercent = clamp(v > 1 ? v : v * 100, 0, 100)
  every module count stays 0 / false
```

So `"progress": 0.6` and `"progress": 60` both mean 60 %. The ambiguity at
exactly `1` resolves as **1 %**, not 100 % (`v > 1` is false, so it is
multiplied by 100 → `100`… careful: `1 * 100 = 100`, i.e. **100 %**. A value of
`1` therefore means fully complete, and a value of `0.5` means 50 %. A literal
`1 %` cannot be expressed in the scalar form.) Reproduce this rule exactly if
you consume `/enrollments/:id`.

Any other JSON type for `progress` (string, array, `null`) yields
`progress == null`.

#### The embedded course

Parsed by the full `CourseModel.fromJson` (complete table in `03-…` §5), but the
payload only fills in a handful of fields. Concretely, for the body in §3:

| `CourseModel` field | Value from `/enrollments/history` |
|---|---|
| `id` | `19` |
| `title` | the real title |
| `slug` | the real slug |
| `thumbnail` | the real URL |
| `teacher` | `{ id, name }` (name trimmed) |
| `description` | `""` (empty string fallback — the key is absent) |
| `isFree` | `false` (fallback) |
| `level` | `CourseLevel.unknown` |
| `type` | `CourseType.unknown` |
| `isFeatured` | `false` |
| `avgRating`, `price`, `discountedPrice` | `null` |
| `startHour`, `endHour` | `null` → `classTimeLabel == null` → **the class-time pill hides** |
| `startDate`, `endDate`, `durationValue`, `durationUnit` | `null` → `durationLabel == null` → **the course-length text hides** |

This is why the My Learning cards look plainer than the Home rails: the list
payload is thin. See §19 — the fix is server-side.

One parsing subtlety worth carrying over: `EnrollmentModel` matches the nested
`course` as a **bare map** (`is Map`) rather than `Map<String, dynamic>`,
because a cached or re-spread body arrives as `Map<dynamic, dynamic>` and a
strict check silently produced `course == null`. In a JS/TS web build this is a
non-issue, but the *lesson* transfers: never let a shape mismatch degrade
silently to "no course" — a card titled `Course` with no thumbnail is worse than
a visible error.

---

### 5. Values the client derives from an enrolment

All computed on the client; none of these come from the server.

| Derived value | Formula | Used by |
|---|---|---|
| `progressFraction` | `progress?.fraction ?? 0` — i.e. `clamp(progressPercent/100, 0, 1)`, or `0` when `progress` is absent | every progress bar, the `%` labels, the resume pick |
| `isCompleted` | `status == completed` **OR** `progressFraction >= 1.0` | the `Completed` tab, the green tick, whether the Rate button shows |
| `isActive` | `status == active` **AND** `!isCompleted` | the `In progress` tab, the resume pick |
| percent label | `round(progressFraction * 100)` | `"{n}%"` on both cards |

Note the **OR** in `isCompleted`: an enrolment whose status is still `active`
but whose `progressPercent` has reached 100 counts as completed — it leaves the
`In progress` tab, gains the green tick, and gains the Rate button. Reproduce
that, or a student who finishes a course before the backend flips the status will
be told they are still in progress.

Note the **AND** in `isActive`: a 100 %-complete `active` enrolment is *not*
active, so it is never picked as the resume candidate.

State-level derivations (on `MyLearningState`):

| Value | Formula |
|---|---|
| `visible` | `all` → every enrolment; `inProgress` → `where(isActive)`; `completed` → `where(isCompleted)` |
| `inProgressCount` | `count(isActive)` |
| `completedCount` | `count(isCompleted)` |
| total ("Enrolled") | `enrollments.length` — every row, including `cancelled`/`refunded`/`unknown` |
| `continueLearning` | of `where(isActive)`, sorted by `progressFraction` **descending**, take the first; `null` if none |

`continueLearning` picking the *most*-progressed active enrolment is deliberate:
"Continue learning" should point at the course you are actually in the middle
of, not at whatever the API listed first.

The three counts do not sum to the total in general: an `unknown`,
`cancelled` or `refunded` row is in neither the in-progress nor the completed
count, and the `completed` filter can contain an `active`-status row (see the OR
above).

---

### 6. The My Learning screen, top to bottom

Shell: `BaseScaffoldWrapper` with `onPullToRefresh: cubit.load` and
`extendBehindNavBar: true`. The wrapper supplies the safe area and the **only**
horizontal screen padding (16 px each side) — do not add your own. Because it
extends behind the floating nav pill, every scrollable inside adds
`16 + safeAreaBottom` as bottom padding so the last card clears the pill.

#### 6.1 Header (always rendered, in all states)

| Order | Element | Style |
|---|---|---|
| 1 | 16 px gap | — |
| 2 | `My Learning` | `headlineSmall` (18 sp, w700) overridden to **w800** |
| 3 | 4 px gap | — |
| 4 | `Track your progress and keep the streak alive` | `bodyMedium` (14 sp, w400, line-height 1.4), colour `onSurfaceVariant` (`#6A6F73`) |
| 5 | 24 px gap | — |
| 6 | the body, in an `Expanded` | cross-faded — see 6.6 |

The header is outside the state switcher, so it never flickers.

#### 6.2 Loading state

A `SingleChildScrollView` (always-scrollable, so pull-to-refresh still answers
a drag) containing a skeleton that mirrors the loaded layout:

| Order | Skeleton block |
|---|---|
| 1 | a row of **3** equal-width shimmer boxes, **88 px** tall, 8 px apart (the stats row) |
| 2 | 24 px gap |
| 3 | one shimmer box **168 px** tall (the continue-learning hero) |
| 4 | 24 px gap |
| 5 | one shimmer box **44 px** tall (the filter tabs) |
| 6 | 16 px gap |
| 7 | **3 ×** [shimmer box **112 px** tall + 16 px gap] (enrolment cards) |

`ShimmerBox` is a 4 px-radius rounded rect that sweeps a highlight across itself
on a **1200 ms** repeating linear animation: a horizontal gradient of
`[base, highlight, base]` at stops `0.35 / 0.5 / 0.65`, with the gradient's
begin/end alignment animating from `(-1, 0)→(1, 0)` to `(-3, 0)→(-1, 0)`.
`base` = `surfaceContainerHigh` (`#E9E9E9`), `highlight` = `base` with 5 %
`onSurface` blended over it.

#### 6.3 Error state

`AppErrorView(failure, onRetry: cubit.load)`, centred inside an
always-scrollable viewport at least as tall as its parent (so the pull gesture
still reaches the refresh indicator — that matters most exactly here):

| Order | Element |
|---|---|
| 1 | the failure's icon, **56 px**, colour `error` (`#B3261E`) |
| 2 | 16 px gap |
| 3 | the failure's **title**, `titleLarge` (18 sp w700), centred |
| 4 | 8 px gap |
| 5 | the failure's **displayMessage**, `bodyMedium` / `onSurfaceVariant`, centred |
| 6 | 24 px gap |
| 7 | `FilledButton.icon` — `refresh_rounded` + label **`Try again`** |

Icon and title per variant: `network` → `wifi_off_rounded` / `No connection`;
`timeout` → `timer_off_rounded` / `Timed out`; `unauthorized` →
`lock_outline_rounded` / `Session expired`; `notFound` → `search_off_rounded` /
`Not found`; `validation` → `rule_rounded` / `Check your input`; `cache` →
`sd_card_alert_outlined` / `Storage error`; `cancelled` → `cancel_outlined` /
`Cancelled`; `server` and `unknown` → `error_outline_rounded` / `Server error`
and `Something went wrong`.

The retry button is shown whenever `onRetry` is supplied, which it always is
here — so even a non-retryable failure gets a Try again.

#### 6.4 Empty state (zero enrolments)

`PremiumEmptyView`, centred in an always-scrollable viewport, 32 px padding:

| Order | Element |
|---|---|
| 1 | a **96 × 96** circle with a top-left→bottom-right gradient of `primary` at 18 % → 6 % alpha, containing `school_rounded` at **44 px** in `primary` (`#E91E64`) |
| 2 | 24 px gap |
| 3 | `No courses yet` — `titleMedium` (15 sp) overridden to **w800**, centred |
| 4 | 8 px gap |
| 5 | `Browse the catalog and enroll to start building your skills.` — `bodyMedium` / `onSurfaceVariant`, centred |
| 6 | 24 px gap |
| 7 | `FilledButton` **`Explore courses`** → `goNamed('home')` (switches to the Home tab; does not push) |

#### 6.5 Success state — the loaded list

A `ListView` (always-scrollable; bottom padding `16 + safeAreaBottom`) with
these children in order:

**(a) Stats row.** Three equal `Expanded` tiles, 8 px apart:

* Container: `surfaceContainerLow` (`#F5F5F5`), radius **6** (`radius + 2`),
  1 px border of `outlineVariant` (`#D1D7DC`) at **60 % alpha**, padding
  16 px vertical / 8 px horizontal.
* Inside, centred column: icon **20 px** in `primary`; 8 px gap; the value in
  `titleMedium` **w800**; 2 px gap; the label in `labelSmall` (11 sp, w600,
  letter-spacing 0.2) in `onSurfaceVariant`.

| Tile | Value | Label | Icon |
|---|---|---|---|
| 1 | `inProgressCount` | `In progress` | `play_circle_outline_rounded` |
| 2 | `completedCount` | `Completed` | `verified_outlined` |
| 3 | `enrollments.length` | `Enrolled` | `menu_book_rounded` |

**(b) Continue-learning hero** — rendered **only when
`state.continueLearning != null`**, preceded by a 24 px gap that lives *inside*
the same conditional (so no gap is left behind when there is nothing to resume).

**(c)** 24 px gap.

**(d) Filter tabs** (always rendered in the success state — see 6.7).

**(e)** 16 px gap.

**(f)** Either the per-filter empty state (§6.8) or, for each visible
enrolment, an `EnrollmentCard` with 16 px bottom padding.

#### 6.6 The state switcher

The body is wrapped in `AnimatedContentSwitcher(expand: true)` — a 350 ms
cross-fade plus a 3.5 %-of-height upward slide (`switchInCurve: easeOutCubic`,
`switchOutCurve: easeInCubic`), keyed on a **stable key per visual state**:

| `status` | Key |
|---|---|
| `initial`, `loading` | `loading` |
| `failure` | `failure` |
| `success` and `enrollments.isEmpty` | `empty` |
| `success` and non-empty | `content` |

Because flipping a filter does not change the key, **switching tabs does not
re-animate the body** — the list just changes. Reproduce that: a full
cross-fade on every tab click reads as a page reload.

#### 6.7 The filter tabs

A segmented control, not real tabs:

* Outer container: `surfaceContainerLow`, radius **8** (`radius + 4`), 4 px
  padding, three `Expanded` children.
* Each tab is an `AnimatedContainer` (**200 ms**), 10 px vertical padding,
  radius **4**, centred label in `labelMedium` (12 sp) overridden to **w700**.
* **Selected**: background `surfaceContainerLowest` (`#FFFFFF`), label colour
  `primary` (`#E91E64`), plus a shadow — `shadow` at 8 % alpha, blur 8, offset
  `(0, 2)`.
* **Unselected**: transparent background, label `onSurfaceVariant`, no shadow.

| Enum | Label | Predicate |
|---|---|---|
| `LearningFilter.all` | `All` | everything |
| `LearningFilter.inProgress` | `In progress` | `isActive` |
| `LearningFilter.completed` | `Completed` | `isCompleted` |

Default is `all`. The filter is **cubit state**, not URL state — it is not in
the route and does not survive a reload. Selecting a filter emits immediately
(no request).

#### 6.8 Per-filter empty state

When the overall list is non-empty but the active filter matches nothing:
a `PremiumEmptyView` inside a fixed **`SizedBox(height: 360)`**, with **no
action button**:

* icon `filter_list_off_rounded`
* title `Nothing in this tab yet`
* message `Switch filters or enroll in a course to see it here.`

The stats row and the filter tabs stay on screen above it — the point is that
you can flip straight to another tab.

#### 6.9 `ContinueLearningCard` — anatomy

A fixed-height hero over the course thumbnail.

* `InkWell`, radius **12** (`radius + 8`).
* Container: **height 180**, `clipBehavior: antiAlias`, radius 12, and a glow
  shadow — `primary` at **25 %** alpha, blur **24**, offset `(0, 10)`.
* Stack, expanded:
  1. the course thumbnail (`CourseThumbnail(url: course?.thumbnail)`) — see
     6.11;
  2. a left→right linear gradient scrim, `black` **82 %** → `black` **35 %**;
  3. 16 px padding, a column with `spaceBetween`:
     * **top row**: a chip reading **`CONTINUE LEARNING`** with letter-spacing
       **0.8**; then, *only if* `course.durationLabel != null`, an 8 px gap and
       a second chip with that label (e.g. `8 weeks`). Both chips: white at 20 %
       alpha, radius **20**, padding 10 px × 4 px, `labelSmall` **w800** in
       white.
     * **bottom column**:
       - the course title, `titleMedium` **w800** white, **max 2 lines**,
         ellipsised; falls back to the literal `Course` when there is no
         embedded course;
       - if `course.classTimeLabel != null`: 6 px gap, then the class-time pill
         in its **on-dark** variant (white tint, 18 % fill, 35 % border);
       - 8 px gap;
       - a row: the progress bar (`Expanded`, **height 7**), 8 px, the percent
         label `"{n}%"` in `labelMedium` **w700** white, 8 px, and a white
         `CircleAvatar` of **radius 16** holding a black `play_arrow_rounded`.

The 180 px height is chosen to fit the tallest content (two-line title + the
schedule pill) with headroom for larger system text. The duration chip rides in
the *top* row rather than under the title precisely because the card is a fixed
height and the top row has the space.

**Tap → the course player**, not course detail:
`pushNamed('learn', pathParameters: {courseId: <id>}, extra: course.title)` →
path `/courses/:courseId/learn`. The title is passed through route `extra` so
the player's app bar reads correctly before its own fetch lands. **The id used
is `enrollment.course?.id`** — if the embedded course is missing, the tap is a
no-op (§18 trap 1).

The progress bar (`GradientProgressBar`) is a rounded bar clipped to
`radius = height`: a full-width track in `surfaceContainerHighest` (`#E3E3E3`)
with an overlaid fill of width `maxWidth * clamp(value, 0, 1)` painted with a
horizontal gradient from `primary` to `primary` at 60 % alpha. Default height
6 px; the hero passes 7.

#### 6.10 `EnrollmentCard` — anatomy

One row per enrolment.

* `InkWell`, radius **8** (`radius + 4`).
* Container: padding **8 px** all round, background `surfaceContainerLowest`
  (`#FFFFFF`), radius 8, 1 px border `outlineVariant` at 60 % alpha, shadow
  `shadow` at **5 %** alpha / blur **16** / offset `(0, 6)`.
* Row, `crossAxisAlignment: start`:
  * a **96 × 96** thumbnail, clipped to radius **4**;
  * 16 px gap;
  * an `Expanded` column:
    1. title — `labelLarge` (14 sp) **w700**, max 2 lines, ellipsised; falls
       back to `Course`;
    2. if the embedded course exists: 2 px gap, then the **byline row**;
    3. if `classTimeLabel != null`: 5 px gap, then the class-time pill (light
       variant);
    4. 8 px gap;
    5. a row: the progress bar (`Expanded`, default height 6), 8 px, then
       **either** — when `isCompleted` — a `verified_rounded` icon at **18 px**
       in the success green (`#006C45` light / `#79FFBC` dark), **or** the
       percent label `"{n}%"` in `labelSmall` **w700** `primary`;
    6. 4 px gap;
    7. the **access badge**;
    8. if `isCompleted` **and** a course id is resolvable: the dense **Rate**
       button, right-aligned, **on its own line**.

The Rate button gets its own line on purpose: sharing the badge's row leaves
about 11 px too little for the widest badge label (`Full access`), which then
ellipsises.

**Tap → course detail**, not the player:
`pushNamed('courseDetail', pathParameters: {id: <id>})` → `/courses/:id`. Again
the id is `enrollment.course?.id`, so a row with no embedded course is
un-tappable.

Access badge chrome: padding 8 px × 3 px, background `surfaceContainerHigh`
(`#E9E9E9`), radius **20**, then a min-size row of [icon **12 px**
`onSurfaceVariant`, 4 px gap, label `labelSmall` **w600** `onSurfaceVariant`,
max 1 line, ellipsised]. Labels and icons per `accessType` are in §4.

Dense Rate button: a `TextButton` with 4 px horizontal padding, minimum size
`(0, 32)`, shrink-wrapped tap target, compact visual density, containing a
min-size row of [`star_border_rounded` at **14 px**, 2 px gap, the word
**`Rate`** in `labelSmall` **w700**]. It is hand-rolled rather than
`TextButton.icon` so the icon/label gap is 2 px instead of the default 8 — in
this narrowed column those 6 px cost the access badge characters it cannot
spare.

#### 6.11 Shared card pieces (reused from the catalog)

Full specs live in `03-…` §8; restated here because these three appear on My
Learning and the wishlist grid.

* **`CourseThumbnail`** — the course image with a placeholder/loading/error
  fallback. All three fall back to a `surfaceContainerHigh` block; the loading
  state centres a 2 px-stroke circular indicator, the empty/error states centre
  a `play_circle_outline` icon in `onSurfaceVariant`. Media corners default to
  **0** (square, Udemy-style); the two callers here clip them to 4 px / the
  card's own radius themselves.
* **`CourseByline`** — one row: the teacher's name on the left
  (`Expanded`, `bodySmall` 13 sp, `onSurfaceVariant`, 1 line, ellipsised) and
  the course length on the right (an `event_rounded` icon at 12 px, 3 px gap,
  `durationLabel` in `bodySmall` **w600**, both `onSurfaceVariant`), separated
  by an 8 px gap. If there is no teacher the left half becomes a `Spacer`. **If
  both halves are missing the whole row collapses to nothing** — which is what
  happens on My Learning today for the duration half, since the trimmed course
  carries no dates. Sharing one row is deliberate: these cards sit in fixed
  heights, and a line of its own would push the price out the bottom.
* **`CourseClassTime`** — the cohort's recurring daily window, e.g.
  `6:00 AM - 8:00 AM`. Padding 6 px × 2 px, radius **4**, fill `tint` at 7 %
  (18 % on dark), 1 px border `tint` at 18 % (35 % on dark), then
  [`schedule_rounded` 12 px, 4 px gap, the label in `labelSmall` **w700**],
  where `tint` is `primary` normally and white in the `onDark` variant. The
  label **scales down** rather than ellipsising (a half-shown time is worse than
  a slightly smaller one). Renders nothing when `classTimeLabel == null`.

`classTimeLabel` is built from `startHour`/`endHour`: `"{start} - {end}"`, or
just the start when there is no end, or just the end when there is no start, or
`null` when neither parses. Hours are normalised to 24-hour `HH:mm` from any of
`"18:00"`, `"18:00:00"`, `"6:00 PM"`, a bare hour (`18` or `"18"`) or a full ISO
timestamp (read as local wall-clock), then formatted to 12-hour with `AM`/`PM`.
Anything unreadable → `null` → the row hides rather than printing junk.

`durationLabel` prefers `durationValue` + `durationUnit` (pluralised: `1 day`,
`10 days`), where the unit is lower-cased, de-pluralised and must be one of
`hour｜day｜week｜month｜year` — an unrecognised unit (e.g. `"sessions"`) is
discarded. Otherwise it measures `endDate - startDate` in days: `< 14` → days,
`< 60` → `round(days/7)` weeks, `< 365` → `round(days/30)` months, else
`round(days/365)` years. `<= 0` days or missing dates → `null`.

---

### 7. `MyLearningCubit` — state machine, filters, refresh

#### State

```
MyLearningState {
  status:       initial | loading | success | failure   (default: initial)
  enrollments:  List<EnrollmentModel>                    (default: [])
  filter:       all | inProgress | completed             (default: all)
  failure:      Failure?                                 (default: null)
}
```

#### Transitions

| From | Trigger | To |
|---|---|---|
| `initial` | mount → `load()` | `loading` |
| `loading` | `Result.success(list)` | `success`, `enrollments = list` |
| `loading` | `Result.failure(f)` | `failure`, `failure = f` |
| `failure` | tap `Try again` → `load()` | `loading` → … |
| `success` | pull-to-refresh → `load()` | **`loading`** → … |
| any | `setFilter(f)` | same status, `filter = f`, **no request** |

Three properties of this machine matter for the web:

1. **There is exactly one load path.** `load()` is called from three places —
   mount, the error view's retry, and pull-to-refresh — and behaves identically
   in all three.
2. **A refresh replaces the content with the skeleton.** `load()` sets
   `status = loading` unconditionally, and the switcher's key for `loading` is
   `loading`, so pulling to refresh a populated list swaps the list out for the
   shimmer and back. This is the shipped behaviour. On the web, prefer keeping
   the stale list visible under a spinner — it is strictly better, and nothing
   depends on the swap.
3. **A failed refresh loses the data.** On failure the state becomes `failure`
   with `enrollments` still populated but the body switched to the error view,
   so the previously visible list disappears behind it. `copyWith` never clears
   `failure`, so a stale failure object lingers in state after a later success —
   harmless, because only `status` selects the body.

`safeEmit` guards the post-`await` emit against a closed cubit (the user
switching tabs mid-flight); see `01-…` §7 for the web analogue (an abort
controller / mounted check).

There is **no polling, no cache-freshness window and no throttle** on this
screen. Unlike the advertisement inventory (`03-…`), My Learning has no
staleness timer: mount once, then only manual refresh.

---

### 8. Rating a finished enrolment

#### Where the affordance appears

| Surface | Condition | Presentation |
|---|---|---|
| **My Learning card** | `enrollment.isCompleted` **AND** (`enrollment.courseId ?? course.id`) is non-null | the **dense** variant: a small right-aligned text button, `star_border_rounded` 14 px + the word `Rate` |
| **Course detail**, at the end of the reviews section | `state.hasPurchased`, i.e. the course preview's `myEnrollmentStatus == "active"` | the full variant: an **outlined**, full-width button, `star_border_rounded` 20 px + `Rate this course` |

Note the two gates are different, and both are intentional:

* course detail gates on *having access* (the write endpoints answer `403` to
  anyone not enrolled), so any active enrolment can rate;
* My Learning gates on *having finished* (`isCompleted`) — because finishing a
  course is when people actually rate it, and putting the prompt on every row
  would nag.

Also note the My Learning gate uses `courseId ?? course?.id` — the **only**
place on that screen that falls back to the top-level `courseId`. The card's own
tap target does not (§18 trap 1).

#### What it opens

A bottom sheet titled **`Rate this course`** (not a route — it opens from two
places and must not own a URL in the mobile app). It is fully specified in
`04-…`; the essentials:

1. On open, `WriteReviewCubit.load(courseId)` fetches
   `GET /courses/:courseId/reviews?page=1&limit=100` and scans for a review
   whose `student.id` equals the signed-in `AuthUser.id`. If found, the form is
   pre-filled and switches to edit/delete mode. A **failed** lookup is not
   fatal: the sheet opens as a blank create form.
2. Body: the course title (if passed) in `bodyMedium`/`onSurfaceVariant`,
   centred, max 2 lines; 16 px; a 1–5 star input; 8 px; a rating label; 24 px; a
   5-line comment box, hint
   `Tell other students what this course was like (optional)`, hard-limited to
   **1000** characters; the inline error, if any, in `bodySmall`/`error`; 16 px;
   the submit button; then, in edit mode, a 4 px gap and a `Delete review` text
   button in `error`.
3. Rating labels: `0` → `Tap a star to rate`; `1` → `Awful — not what I
   expected`; `2` → `Poor — needs work`; `3` → `Average — could be better`;
   `4` → `Good — worth taking`; `5` → `Amazing — loved it`. The label is
   `titleSmall` **w700**, coloured `onSurfaceVariant` at 0 stars and the rating
   orange (`#B4690E`) otherwise.
4. Submit is enabled only when `rating > 0` and the sheet is idle. A star is
   required; the comment is not.
5. Requests:
   * create → `POST /courses/:courseId/reviews` with `{ "rating": n }`, plus
     `"comment"` **only when non-empty** (an empty box must not store `""`);
   * edit → `PATCH /courses/:courseId/reviews/:id` with `{ "rating": n,
     "comment": "…" }` — here `comment` is **always** sent, even empty, because
     an emptied box means "remove my comment" and omitting the key would leave
     the old text;
   * delete → `DELETE /courses/:courseId/reviews/:id`, confirmed first by an
     alert titled `Delete review?` with body `Your rating and comment will be
     removed from this course.` and actions `Cancel` / `Delete` (the latter in
     `error`).
6. On success the sheet pops with a result, and **the caller** — not the sheet —
   shows the snackbar: `Thanks for rating this course!` on save,
   `Your review was deleted.` on delete. Firing it from inside would race the
   pop and be swallowed.
7. On failure the sheet stays open, returns to `ready`, and shows the failure's
   `displayMessage` inline — **the typed comment is preserved**. Do not clear
   the form on error.

#### The refresh callback

Each entry point passes an `onChanged` callback that runs **after** the sheet
closes and only when the review actually changed:

* My Learning passes `cubit.load` — the whole list re-fetches (the course's
  average moves, and the row may gain a rating).
* Course detail passes `detailCubit.retry` — the average, the histogram and the
  review list all move.

The callback is captured up front at the call site, because by the time it fires
the button's own context may be gone.

#### Known hole

There is **no way to ask the backend "did I already review this?"** — no
`GET /courses/:id/reviews/mine`, and the course preview carries no `myReview`.
The scan in step 1 only sees **published** reviews, so a review the admin has
not published yet is invisible: the student is shown a blank form and the `POST`
comes back as a duplicate (`400`/`409`), which surfaces as the inline server
message. Verified in the code. See §19.

---

### 9. Wishlist endpoints — requests, responses, and the four shapes the parser accepts

`docs/student_api.md` §9 documents only three lines and one request body. The
response shapes below are what the client is built to survive, not a documented
contract — treat the field tables in §10 as the authority on *parsing*, and §19
as the list of things to pin down with the backend.

#### 9.1 `GET /wishlists`

```http
GET /wishlists?page=1&limit=20 HTTP/1.1
Authorization: Bearer <session-token>
```

| Query param | Sent by the app | Server default | Server max |
|---|---|---|---|
| `page` | **always `1`** | `1` | — |
| `limit` | **always `20`** | `10` | `100` |

`WishlistCubit.load()` calls `fetchWishlist()` with no arguments, so again the
values above are the only ones ever sent. **The wishlist is therefore capped at
20 saved courses with no pagination** — and this cap is worse than My
Learning's, because the cap silently breaks the *hearts*: a course saved as the
25th item reads "not saved" everywhere in the app, and tapping its heart issues
a duplicate `POST`. (UNVERIFIED: what the backend does with a duplicate
`POST /wishlists` — §21.)

Parsed by `parseJsonList`, so a bare array and a `{ "data": [...] }` envelope
are equally acceptable, and anything else yields an empty list rendered as the
empty state.

Expected response (the shape the smoke tests and unit tests use):

```json
{
  "data": [
    { "id": 10, "course": { "id": 3, "slug": "course-3", "title": "UI/UX", "isFree": false, "price": "1500.00" } },
    { "id": 11, "course": { "id": 4, "slug": "course-4", "title": "Firebase", "isFree": false, "price": "1500.00" } }
  ],
  "page": 1, "limit": 20, "hasMore": false
}
```

`id` here is the **wishlist entry id**, and it is what `DELETE /wishlists/:id`
takes. It is *not* the course id. Getting this wrong deletes the wrong row or
404s — see §10 and §18 trap 4.

**UNVERIFIED:** whether the embedded `course` on `/wishlists` is the full list
shape (with `startHour`/`endHour`, `avgRating`, `level`, `discountedPrice`) or a
trimmed summary like `/enrollments/history`'s. The wishlist card renders a level
badge, a rating chip, a class-time pill, a byline and a price tag, so it *wants*
the full list shape; `docs/student_api.md` does not say, and nothing in the repo
records a live response. Assume the full list shape and make the card degrade
gracefully (every one of those five elements already hides when its data is
absent).

#### 9.2 `POST /wishlists`

```http
POST /wishlists HTTP/1.1
Authorization: Bearer <session-token>
Content-Type: application/json

{ "courseId": 42 }
```

That is the entire body — exactly one key, an integer. Documented verbatim in
`docs/student_api.md` §9. Request bodies are validated strictly and unknown
fields are rejected, so do not add anything.

The response is parsed as **a single object** (not a list, not an envelope):
`WishlistItemModel.fromJson(json)`. A `{ "data": { … } }` wrapper would **not**
parse here — unlike the `GET`, this parser does not unwrap `data`. Expected:

```json
{ "id": 99, "course": { "id": 42, "slug": "course-42", "title": "Added", "isFree": false, "price": "1500.00" } }
```

What the client needs out of this response is **the real entry `id`**, so that a
later removal can address the right row. Everything else it already has.

#### 9.3 `DELETE /wishlists/:id`

```http
DELETE /wishlists/10 HTTP/1.1
Authorization: Bearer <session-token>
```

`:id` is the **wishlist entry id**. The response body is parsed by `(_) {}` —
i.e. **ignored entirely**; any 2xx is success, and the client never looks at
what comes back. A `204 No Content` is fine.

---

### 10. `WishlistItemModel` — field table and key precedence

```
WishlistItemModel { id: int, course: CourseModel }
```

`id` is the wishlist **entry** id (for `DELETE`); `course` is the saved course.
Because the response shape is undocumented, the parser handles **four** shapes.
Reproduce this precedence exactly if your backend is the same one.

#### Resolving the course

```
raw = json["course"] ?? json["Course"] ?? json["courseDetail"]
```

The first of those three keys that is present **and non-null** wins; it must be
an object. If one is found, the item is `{ id: <entry id>, course: parse(raw) }`.

If none is found, **the row itself is treated as the course payload**, with one
correction: `courseId` (or `course_id`), when it is an integer, overrides the
row's own `id` as the course's id. So:

```json
{ "id": 7, "courseId": 42, "title": "Flutter", "slug": "flutter" }
```

parses as entry `7` wrapping course `42` — not course `7`. This matters because
every heart in the app compares `item.course.id` against a course id, and the
card navigates to it.

#### Resolving the entry id

```
explicit = json["wishlistId"] ?? json["wishlist_id"]
entryId  = (explicit is int) ? explicit : (json["id"] as int? ?? 0)
```

Two things are load-bearing here:

1. **An explicit `wishlistId` wins over `id`, and the order matters.** On a flat
   course payload, `id` is the *course*, so reading `id` first pointed
   `DELETE /wishlists/:id` at the course id — removal deleted the wrong row, or
   404'd. Only when no entry id is spelled out is `id` taken as the entry's.
2. **A `wishlistId` sent as a string is ignored.** The check is `is int`, so
   `"wishlistId": "7"` falls through to `json["id"]`. If your backend sends
   numeric strings, coerce before applying this rule.

Missing everything → entry id `0`, which will not delete anything.

#### The four accepted shapes

| # | Shape | Example | Parses to |
|---|---|---|---|
| 1 | row wrapping an embedded course | `{ "id": 7, "courseId": 42, "course": { "id": 42, … } }` | entry `7`, course `42` |
| 2 | same, but the nested object is untyped (a cached / re-spread body) | `{ "id": 7, "course": <Map<dynamic,dynamic>> }` | entry `7`, course `42` — the nested value is matched as a **bare map**, not a typed one |
| 3 | flat course payload, no nested course, but a `courseId` | `{ "id": 7, "courseId": 42, "title": "Flutter" }` | entry `7`, course `42` |
| 4 | flat course payload carrying its own `wishlistId` | `{ "id": 42, "slug": …, "title": …, "wishlistId": 7 }` | entry `7`, course `42` |

All four are pinned by `test/wishlist_load_test.dart`.

#### The `CourseModel` inside

Parsed by the same `CourseModel.fromJson` as everywhere else — the complete
field table, every alias and every fallback is in `03-…` §5. For this surface
the fields that matter are: `id`, `title`, `thumbnail`, `level` (the badge),
`teacher.name` and the duration pair (the byline), `startHour`/`endHour` (the
class-time pill), `avgRating` (the rating chip) and `isFree`/`price`/
`discountedPrice` (the price tag).

One caveat inherited from that parser: `category`, `teacher` and `sections` are
matched with a **strict** `Map<String, dynamic>` check, unlike the wishlist and
enrolment wrappers. A freshly decoded HTTP body is fine; a re-spread or cached
body with an untyped nested `teacher` silently loses the instructor name. Not a
concern in a JS/TS web build, but worth knowing if you port the parser.

---

### 11. `WishlistCubit` — the app-wide store, session binding, optimistic toggle, rollback

#### Why it is a singleton

The hearts on every course card and the Wishlist tab read from **one** store, so
toggling a heart anywhere updates everywhere immediately. Registered as a lazy
singleton in DI; the shell and the course-detail screen both hand out the *same*
instance via `BlocProvider.value`. A per-page copy would leave the Home rail's
heart and the wishlist grid disagreeing.

On the web: one app-level store. Every card subscribes to a derived
`isWishlisted(courseId)` selector, not to the whole list, so saving one course
does not re-render every card (the app uses `context.select` for exactly this).

#### State

```
WishlistState {
  status:     initial | loading | success | failure   (default: initial)
  items:      List<WishlistItemModel>                  (default: [])
  failure:    Failure?
  feedback:   String?     // one-shot user-facing message
  feedbackId: int         // increments with each new message (default 0)
}
```

`isWishlisted(courseId)` = `items.any(item => item.course.id == courseId)`.

The `feedback` / `feedbackId` pair is a **one-shot message channel**: the
listener fires only when `feedbackId` changes, so the message is shown once and
not re-shown on every rebuild. `copyWith` deliberately carries both forward
unchanged and has no parameters for them; only `withFeedback(message)` bumps the
id. Reproduce the pattern (or use a real event/toast queue) — a plain `error`
string in state gets re-rendered as a duplicate toast.

The listener itself lives in **the navigation shell**
(`MainNavigationScreen`), keyed on `previous.feedbackId != current.feedbackId`,
and calls `showSnackBar(message, isError: true)` — a floating snackbar on an
`error`-coloured background, 4 s. There is **no second listener** anywhere: the
course-detail screen, which also provides this cubit, does not register one.
Put the handler at app root on the web so a failed toggle is reported from
wherever it happened.

#### Loading is driven by the auth session, not by the widget tree

This is the single most important design point in the feature, and it was a real
bug before it was a design:

* The cubit's constructor subscribes to the `AuthCubit` stream.
* It also checks the session **synchronously in the constructor** and calls
  `ensureLoaded()` immediately if already authenticated — because the stream
  only reports *changes*, and by the time this lazy singleton is first resolved
  the session is usually already live, with no change left to wait for.
* On the stream: `isAuthenticated` → `ensureLoaded()`. Otherwise (signed out, or
  the session died on a `401` elsewhere) → `reset()` if the status is not
  already `initial`.

It used to depend solely on someone calling `ensureLoaded()` from a `build`,
which meant the fetch only happened if the navigation shell happened to rebuild
after sign-in. On the runs where it did not, **every heart in the app read "not
saved" and the Wishlist tab sat empty until a manual pull-to-refresh.**

`reset()` emits a fresh `WishlistState()` — back to `initial` with no items.
Both halves matter: the next user must not inherit the previous account's saved
courses, *and* the status must return to `initial` so a fresh sign-in actually
refetches instead of finding a non-`initial` status that `ensureLoaded` skips.

All four of these behaviours are pinned by `test/wishlist_load_test.dart`:
a cubit resolved into a live session loads itself; a guest fetches nothing and
then loads on sign-in; signing out clears and rearms; a failed load is retried.

#### `ensureLoaded()` vs `load()`

```
ensureLoaded():
  if status in { loading, success }: return          // no-op
  await load()                                       // includes retrying a failure

load():
  if not authenticated: return                       // guests never hit /wishlists — it would just 401
  emit(status = loading)
  result = GET /wishlists?page=1&limit=20
  success -> emit(status = success, items = list)
  failure -> emit(status = failure, failure = f)
```

`ensureLoaded` is safe to call from a render pass (the shell and course detail
both do, on every build). Note that it **does** retry a previous `failure`: a
network blip at launch would otherwise leave every heart in the app wrong until
the user happened to open the Wishlist tab and pull to refresh.

Pull-to-refresh on the Wishlist tab calls **`load()`** directly, bypassing the
`ensureLoaded` guard — so a refresh always refetches.

#### `toggle(course)` — the optimistic path

```
toggle(course):
  if not authenticated: return                       // never fire the write endpoint for guests
  existing = items.firstWhere(item => item.course.id == course.id)  // or null
  existing != null ? _remove(existing) : _add(course)
```

**Add:**

1. Optimistically prepend a placeholder entry with a **negative id**:
   `{ id: -course.id, course }`. The heart fills instantly.
2. `POST /wishlists { courseId }`.
3. On success, replace the entry whose `course.id` matches with the **server's**
   entry — so a later removal has a real id to address.
4. On failure, drop the entry (filtering by `course.id`) and raise the one-shot
   message **`Couldn't save to wishlist`**.

**Remove:**

1. Capture `previous = items`.
2. Optimistically filter out every entry whose `course.id` matches. The heart
   empties instantly.
3. **If the entry's id is negative, stop here** — the add is still in flight or
   never persisted, so there is no server row to delete and the optimistic
   removal is all that can safely be done.
4. Otherwise `DELETE /wishlists/{entryId}`.
5. On failure, restore **the whole captured `previous` list** and raise
   **`Couldn't remove course`**.

Two rollback caveats to be aware of when porting:

* The remove rollback restores the entire previous array, so a *concurrent*
  toggle of a different course that landed in between is clobbered. Rare but
  real; a web build can roll back only the one entry.
* The negative-id sentinel means an add that fails *after* a remove was queued
  against it silently leaves nothing behind — which is the correct outcome, but
  do not "optimise" step 3 away.

`toggle` is fire-and-forget from the UI's point of view: the heart never shows a
spinner and never disables itself. Double-tapping fast can issue a `POST` and a
`DELETE` in quick succession; there is no in-flight lock. (UNVERIFIED: whether
the backend tolerates that ordering — §21.)

---

### 12. The wishlist heart — where it appears, how it animates, the guest path

#### Where it appears (exhaustively)

| Surface | Card | Position | `size` | Background chip |
|---|---|---|---|---|
| Home → "Recommended for you" rail | `CourseCard` | thumbnail, 6 px from right/top | 18 | yes |
| Home → "Featured courses" rail | `FeaturedCourseCard` | thumbnail, 6 px from right/top | 18 | yes |
| Home → "Popular courses" rail | `CourseCard` | thumbnail, 6 px from right/top | 18 | yes |
| Wishlist grid | `WishlistCourseCard` | thumbnail, 6 px from right/top | 18 | yes |
| Course detail | app-bar action, rightmost, 16 px right padding | — | **20** (default) | yes |

**Where it does *not* appear** — and this is current behaviour, not an
oversight to reproduce blindly: `CourseListTile` (used by **Search**, the
**instructor profile**'s "My courses", and course detail's "Students also
bought") accepts a `trailing` widget but **no caller passes a heart**. Neither
does the Explore tab. So a student cannot save a course from search results. An
obvious web improvement (§20).

#### Appearance

* Icon: `favorite_rounded` when saved, `favorite_border_rounded` when not.
* Colour: `primary` (`#E91E64`) when saved; otherwise `onSurface` (`#1C1D1F`)
  when it sits on a background chip, or `onSurfaceVariant` (`#6A6F73`) when it
  does not.
* With `filledBackground` (the default, and what every caller uses): the icon
  sits in a circle — 6 px padding, fill `surface` at **90 %** alpha, shadow
  `shadow` at 15 % alpha / blur 6 / offset `(0, 2)`. Without it: just 4 px
  padding.
* Hit testing is **opaque**, so the whole chip is tappable, and the tap does
  **not** fall through to the card beneath it.

#### Animation

A single `AnimationController`: duration **220 ms**, `lowerBound 0.85`,
`upperBound 1.0`, initial value `1.0`, driving a `ScaleTransition`. On tap it
runs `reverse()` (scale down to 0.85) and **then** `forward()` (back to 1.0) —
a quick squash-and-pop, ~440 ms end to end. The animation is fired
**unconditionally on tap**, before and independent of the request, so the heart
feels instant even if the write later fails and the fill reverts.

#### The guest path

`_onTap` reads the auth state **directly from the DI singleton**, not from the
widget tree:

```
if (!AuthCubit.state.isAuthenticated):
    promptLogin(context, message: 'Log in to save courses')
    return
```

`promptLogin` shows the message as a snackbar, waits **1 second** so it can
actually be read, then — if still mounted — navigates with
**`goNamed('login')`**. `go`, not `push`: the auth flow is redirect-driven, and
pushing login onto the shell leaves it stranded on top after sign-in (the guard
swaps the underlying route but cannot pop an imperative page). Replacing the
stack lets the post-login redirect cleanly move login → home.

So a guest tapping a heart: sees `Log in to save courses`, then lands on the
login screen one second later. No request is issued, and `toggle()` also
short-circuits for guests as a second line of defence.

#### Shared state across screens

Because all five call sites read the same singleton through a selector
(`isWishlisted(course.id)`), saving a course from the Home rail instantly fills
the heart on the course-detail page and adds a tile to the Wishlist tab without
any refetch. Removing it from the Wishlist grid empties the heart on Home.

There is one thing this does **not** do: removing the last item from the
wishlist grid does not re-run `load()`, so the grid's empty state appears from
the optimistic local list. Correct, and much faster than a refetch.

---

### 13. The Wishlist screen, top to bottom

Shell: `BaseScaffoldWrapper` with `onPullToRefresh: cubit.load` and
`extendBehindNavBar: true`. Same 16 px screen padding rule as My Learning.

#### 13.1 Header (always rendered, in all states)

| Order | Element |
|---|---|
| 1 | 16 px gap |
| 2 | a row, bottom-aligned: on the left a column with **`Wishlist`** in `headlineSmall` **w800**, a 4 px gap, and `Courses you're saving for later` in `bodyMedium`/`onSurfaceVariant`; on the right the **count pill** |
| 3 | 24 px gap |
| 4 | the body, in an `Expanded`, cross-faded |

**Count pill** — rendered **only** when `status == success` **and** `items` is
non-empty. Padding 12 px × 6 px, background `primaryContainer` (`#FFD9E2`),
radius **20**, text `"{n} saved"` in `labelMedium` **w700** coloured
`onPrimaryContainer` (`#3E001B`). `n` is `items.length`, i.e. it reflects
optimistic changes immediately.

#### 13.2 States

Same key scheme as My Learning (`loading` / `failure` / `empty` / `content`),
same `AnimatedContentSwitcher(expand: true)` 350 ms cross-fade.

**Loading** — the grid itself, filled with **6** `ShimmerBox`es of height
**210**. Same grid geometry as the real content, so the swap does not jump.

**Failure** — `AppErrorView(failure, onRetry: cubit.load)`, identical chrome to
§6.3.

**Empty** — `PremiumEmptyView`:

* icon `favorite_rounded`
* title `Your wishlist is empty`
* message `Tap the heart on any course to save it here and come back later.`
* action `Browse courses` → `goNamed('home')`

**Content** — the grid.

#### 13.3 Grid geometry

`GridView.count`:

| Property | Value |
|---|---|
| columns | **2** |
| cross-axis spacing | 16 px |
| main-axis spacing | 16 px |
| `childAspectRatio` | **0.60** (width ÷ height, so each tile is 1⅔ × as tall as it is wide) |
| bottom padding | `16 + safeAreaBottom` |
| physics | **always scrollable** |

The 0.60 ratio is tuned to the tallest possible tile: thumbnail + two-line
title + byline + schedule pill + rating + price.

`AlwaysScrollableScrollPhysics` is **required, not cosmetic**: a wishlist with
only two cards does not overflow a phone viewport, and without it there is
nothing to overscroll, so the pull-to-refresh gesture never reaches the refresh
indicator — pull-to-refresh looks wired up and silently does nothing on exactly
the short lists that users have. Pinned by a regression test ("Wishlist
pull-to-refresh refetches on a short grid").

#### 13.4 `WishlistCourseCard` — anatomy

* `InkWell`, radius **8** (`radius + 4`).
* Container: background `surfaceContainerLowest` (`#FFFFFF`), radius 8, 1 px
  border `outlineVariant` at 60 % alpha, shadow `shadow` at 5 % / blur **14** /
  offset `(0, 6)`, `clipBehavior: antiAlias`.
* Column, cross-axis start:
  1. an `AspectRatio` of **16 / 10** holding a stack: the thumbnail, a
     **level badge** pinned 6 px from left/top, and the **heart** pinned 6 px
     from right/top at size 18;
  2. 8 px padding around a column:
     * the title — `labelLarge` **w700**, max 2 lines, ellipsised;
     * 2 px gap, then the **byline** (teacher + duration);
     * if `classTimeLabel != null`: 5 px gap, then the class-time pill;
     * 4 px gap, then the **rating chip**;
     * 4 px gap, then the **price tag**.

**Level badge** (`CourseLevelBadge`): renders **nothing** when
`level == unknown`. Otherwise a capitalised label (`Beginner` / `Intermediate` /
`Advanced`) in `labelSmall` **w700** white with 0.3 letter-spacing, on a
top-left→bottom-right gradient of black 55 % → black 40 %, radius **6**
(`radius + 2`), 0.8 px white border at 18 % alpha, padding 8 px × 3 px.

**Rating chip** (`CourseRatingChip`): renders **nothing** when
`avgRating == null`. Otherwise the average to one decimal in `labelMedium`
**w700** coloured `#B4690E`, then 3 px, then five 14 px stars in `#E59819` —
`star_rounded` while `rating >= i + 1`, `star_half_rounded` while
`rating >= i + 0.5`, else `star_border_rounded`.

**Price tag** (`CoursePriceTag`):
* `isFree` → the word **`Free`** in `titleSmall` **w700** in the success green.
* else if `displayPrice` (= `discountedPrice ?? price`, parsed as a double) is
  `null` → renders nothing.
* else `Rs. {displayPrice rounded to 0 dp}` in `titleSmall` **w700**
  `onSurface`, and — when there is a discount and an original price — 4 px, then
  `Rs. {originalPrice rounded to 0 dp}` in `bodySmall`/`onSurfaceVariant` with
  a **line-through**.
* The whole row is wrapped in a scale-down `FittedBox` aligned left, which
  guards against overflow on the narrow 2-up grid when both prices show.

`hasDiscount` is `discountedPrice != null && discountedPrice != price` — a
string comparison, so `"1500.00"` vs `"1500.0"` would read as a discount of 0 %.

#### 13.5 Interactions

| Gesture | Effect |
|---|---|
| Tap a tile (anywhere but the heart) | `pushNamed('courseDetail', pathParameters: {id: item.course.id})` → `/courses/:id` |
| Tap the heart | `WishlistCubit.toggle(course)` → optimistic removal; the tile disappears from the grid immediately |
| Pull down | `cubit.load()` — refetch. **Note this swaps the grid for the 6-box skeleton** while in flight, exactly as on My Learning |

There is **no** "remove" button, no swipe-to-delete, no confirmation and no undo.
The heart is the entire remove interaction. A failed removal restores the tile
and raises the `Couldn't remove course` snackbar.

Removing the last tile flips the body key from `content` to `empty`, so the
empty state cross-fades in.

---

### 14. Certificates — what exists today, and what the web should build

#### 14.1 What exists in the app today: nothing user-facing

This is verified by exhaustive grep across `lib/`, `test/` and `docs/`:

| Thing | Status |
|---|---|
| `ApiEndpoints.certificates = '/certificates'` | **defined, zero callers** |
| `ApiEndpoints.verifyCertificate(uid) = '/certificates/verify/$uid'` | **defined, zero callers** |
| A certificate model | **does not exist** |
| A certificate service | **does not exist** |
| A certificate screen, sheet, card or route | **does not exist** |
| Profile → Activity → `Certificates` | exists, and does nothing: `showSnackBar('Certificates is coming soon')` |
| `CourseModel.hasCertificate` | exists — a marketing flag on the course, read only by course detail |
| Notification type `certificate_issued` | exists — see below |
| Notification target type `certificate` | exists — routes to a **fallback** |

So: **the app never calls either certificates endpoint, and a student cannot see
a certificate anywhere.** Do not describe existing behaviour that is not there.

The two places "certificate" surfaces in the UI are both indirect:

1. **Course detail → "This course includes"** shows the row
   `Certificate of completion` (with its icon) **only when
   `course.hasCertificate == true`** — i.e. `hasCertificate` or the alias
   `certificate` came back exactly `true` on `GET /courses/:id/preview`. It is
   a promise about the course, not a link to a document. Full spec in `04-…`.
2. **Notifications.** A `certificate_issued` notification exists and is
   delivered (icon `workspace_premium_rounded`, fallback label
   `Certificate issued`, grouped under the `courseUpdates` preference toggle
   alongside announcements and publish/unpublish). Its `target.type` is
   `certificate` and `target.id` is the certificate id — which the app
   **ignores**, because there is nothing to open. The deep-link resolver maps it
   to the notification's course if one is named, and otherwise to the
   **My Learning tab**, on the reasoning that My Learning is where a finished
   course and its certificate would be found. A real message from the live
   system looks like
   `You earned a certificate for Flutter Basics`. See the notifications doc for
   the payload.

`docs/student_api.md` §6 also records the eligibility rule, which the web must
enforce in its own copy: **completion and certificates are earned by
full-access students only.** Free-tier and section-only members track progress
on their own lessons but do not complete the course or receive a certificate
until they buy full access.

#### 14.2 The endpoints, as documented

| Method | Path | Auth | Description (verbatim from `docs/student_api.md` §7) |
|---|---|---|---|
| `GET` | `/certificates` | session | "My earned certificates" |
| `GET` | `/certificates/verify/:uid` | **public — no authentication** | "verify a certificate by UID" |

And the one behavioural note the doc gives:

> The `verify` endpoint requires **no authentication** — anyone with the
> certificate UID can confirm authenticity (useful for sharing/employers).

`:uid` is a **string** identifier, distinct from a numeric certificate id. (The
architecture doc's id-type table records it as such: "Certificate → **string
UID** → `GET /certificates/verify/:uid`".) The `certificate_issued`
notification's `target.id`, by contrast, is an **integer** certificate id — so
**the notification payload does not carry the UID the verify endpoint needs**.
Anything that turns a notification into a verify link has to go through
`GET /certificates` to find the UID. Flag this to the backend (§19).

#### 14.3 Payloads — UNVERIFIED

**There is no response example for either endpoint anywhere in this repo, and no
model to infer field names from.** `docs/student_api.md` documents the two
paths and nothing else. Do not invent a schema and present it as the contract.

What a certificate plausibly needs, as a **request to the backend** rather than
a specification (mark every one of these UNVERIFIED in your build):

| Likely field | Why the UI needs it |
|---|---|
| `uid` (string) | the shareable/verifiable identifier — the `:uid` in the verify path |
| `id` (int) | matches the `certificate_issued` notification's `target.id` |
| `courseId` + `course { id, title, slug, thumbnail }` | to name the achievement and link to the course |
| `studentName` | printed on the certificate, and shown by a public verify page |
| `issuedAt` (ISO) | "Issued 12 Jan 2026" |
| `fileUrl` / `pdfUrl` | the downloadable artifact, if one exists |
| `verifyUrl` | a canonical public URL, so sharing does not require string-building |

Assume the list envelope follows the house convention
(`{ data, page, limit, hasMore }`, `page` default 1, `limit` default 10, max
100) because every other list endpoint does — but confirm it.

#### 14.4 How a website should surface certificates — a recommendation

Everything in this subsection is **a recommendation for the new web build, not
existing behaviour.** The mobile app does none of it.

Certificates are the clearest case where the web can beat the app outright,
because a certificate's whole purpose is to be seen by someone who is not the
student — and the app has no way to show it to them.

**(a) `/account/certificates` — the student's own list (session required).**
Reads `GET /certificates`. Mirror the My Learning conventions exactly:
`AppErrorView`-equivalent on failure with a `Try again`; a
`PremiumEmptyView`-equivalent on empty (suggested copy: title
`No certificates yet`, message
`Finish a course with full access to earn your first certificate.`, action
`Go to My Learning`); a shimmer grid while loading. Each card: the course
thumbnail, the course title, `Issued {date}`, and two actions — **Download**
(if a file URL exists) and **Copy verification link**.

**(b) `/verify/:uid` — a public verification page (no session).** This is the
win. Reads `GET /certificates/verify/:uid`, which is already public, and renders
a plain, printable confirmation: the student's name, the course, the issue date,
and an unambiguous verdict badge. It must:

* be server-rendered and crawlable, with per-certificate `<title>` and Open
  Graph tags, so a link pasted into LinkedIn or an email previews properly;
* work with **no session**, and never show app chrome that implies the viewer
  needs an account;
* handle the not-found case as a first-class state, not an error page —
  suggested copy: `We couldn't verify this certificate.` plus
  `Check the code and try again.` A `404` here means "not genuine", and saying
  so plainly is the entire product;
* never expose anything beyond what is needed to verify. Do not render the
  student's email, their other courses, or their enrolment history on a page any
  stranger can open. If `GET /certificates/verify/:uid` returns more than the
  verification facts, filter it server-side before it reaches the page.

**(c) Entry points.** Link the list from the account menu (replacing the
mobile app's dead `Certificates is coming soon` row). On a completed enrolment
card in the web My Learning, add a `View certificate` action next to `Rate` —
gated on the enrolment being `accessType: "full"` **and** complete, per the
eligibility rule above. Resolve a `certificate_issued` notification to the
certificate's page instead of falling back to My Learning.

**(d) Do not** build a certificate *renderer* on the client from raw fields
unless the backend confirms there is no server-generated artifact. If there is a
PDF, link it; a client-drawn certificate and a server PDF that disagree is worse
than either.

---

### 15. Permissions and gating matrix

| Surface / action | Session? | Enrolment? | What a guest sees |
|---|---|---|---|
| Route `/my-learning` | **yes** for content; the route itself is open | — | the sign-in gate below |
| Route `/wishlist` | **yes** for content; the route itself is open | — | the sign-in gate below |
| `GET /enrollments/history` | yes (`401` otherwise) | — | never requested for a guest (the screen renders the gate before providing the cubit) |
| `GET /wishlists` | yes (`401` otherwise) | — | **never requested** — `load()` returns early when unauthenticated |
| `POST` / `DELETE /wishlists` | yes | — | **never requested** — the heart prompts login first, and `toggle()` also returns early |
| Tapping a heart | yes | — | snackbar `Log in to save courses`, then the login screen after 1 s |
| Continue learning → the player | yes | yes — see `06-…` for the player's own access rules | n/a |
| Enrolment card → course detail | no (course detail is public) | no | the normal public course page |
| Rate this course | yes | **yes** — the write endpoints answer `403` to anyone not enrolled | the CTA is not rendered at all |
| `GET /certificates` | yes | (full access, per the eligibility rule) | n/a — never called |
| `GET /certificates/verify/:uid` | **no — public** | no | n/a — never called |

#### The two gate screens, verbatim

Both are `LoginRequiredView`, which is a `PremiumEmptyView` with the action
label **`Log in`** wired to `goNamed('login')` (again `go`, not `push`, for the
redirect-driven auth flow). Chrome is identical to §6.4 — the 96 px gradient
medallion, the w800 title, the `onSurfaceVariant` message, the filled button.

| Tab | Icon | Title | Message |
|---|---|---|---|
| My Learning | `school_outlined` | `Start learning` | `Log in to enroll in courses and track your progress here.` |
| Wishlist | `favorite_border_rounded` | `Save your favourites` | `Log in to add courses to your wishlist and pick up where you left off.` |

Both gates render inside a `BaseScaffoldWrapper` with `extendBehindNavBar: true`
and **no** `onPullToRefresh` — there is nothing to refresh.

Pinned by a smoke test: for a guest, My Learning shows `Start learning` and
`Log in`, and the string `My Learning` is **absent** — i.e. the gate replaces
the whole screen including its header.

---

### 16. Design tokens used by these surfaces

Never hardcode these; they come from the theme. The app currently forces **light
mode**, so the light values are what ship.

#### Spacing (the only scale)

`xs 4` · `sm 8` · `md 16` · `lg 24` · `xl 32`

#### Radii (the only two knobs)

`radius = 4` (interactive surfaces) · `radiusImage = 0` (media). Derived values
used here: `radius + 2 = 6` (stat tile, level badge), `radius + 4 = 8`
(enrolment card, wishlist card, filter-tab container), `radius + 8 = 12` (the
continue-learning hero). Pills that read as capsules use a literal **20** (the
access badge, the count pill, the overlay chips).

#### Colours (light)

| Role | Hex | Used for |
|---|---|---|
| `primary` | `#E91E64` | stat icons, selected filter label, percent labels, heart-when-saved, class-time pill tint, the hero's glow, the empty-state medallion and icon |
| `onPrimary` | `#FFFFFF` | filled buttons |
| `primaryContainer` | `#FFD9E2` | the wishlist count pill |
| `onPrimaryContainer` | `#3E001B` | the count pill's text |
| `surface` | `#FFFFFF` | page background; the heart chip at 90 % alpha |
| `onSurface` | `#1C1D1F` | titles, prices, the unsaved heart on a chip |
| `onSurfaceVariant` | `#6A6F73` | every piece of meta text, badge labels, unselected filter labels |
| `surfaceContainerLowest` | `#FFFFFF` | card backgrounds, the selected filter tab |
| `surfaceContainerLow` | `#F5F5F5` | stat tiles, the filter-tab container |
| `surfaceContainerHigh` | `#E9E9E9` | access badge, thumbnail placeholder, shimmer base |
| `surfaceContainerHighest` | `#E3E3E3` | the progress bar's track |
| `outlineVariant` | `#D1D7DC` | every hairline border (always at **60 %** alpha on these cards) |
| `shadow` | `#000000` | card shadows at 5 %, the heart chip at 15 %, the selected filter tab at 8 % |
| `error` | `#B3261E` | the error view's icon, the `Delete review` button, error snackbars |
| success (`lightSuccessColor`) | `#006C45` | the completed tick, the word `Free` |
| `ratingStar` | `#E59819` | the five stars |
| `ratingText` | `#B4690E` | the numeric average, the rating label in the sheet |

#### Typography

One family — **Inter** — everywhere on these surfaces. (The serif, **Lora**, is
reserved for `display*` hero headlines and is not used here.) Sizes are in `sp`
against a 375 × 812 design frame:

| Style | Size | Weight | Extra | Where |
|---|---|---|---|---|
| `headlineSmall` | 18 | 700 → overridden to **800** | letter-spacing −0.3 | `My Learning`, `Wishlist` |
| `titleLarge` | 18 | 700 | −0.3 | the error view's title |
| `titleMedium` | 15 | 700 → **800** in empty states | −0.2 | stat values, the hero's course title, empty-state titles |
| `titleSmall` | 14 | 600 → **700** | 0 | prices, the `Free` label, the rating label |
| `bodyMedium` | 14 | 400 | line-height 1.4 | the header subtitles, empty/error messages |
| `bodySmall` | 13 | 400 → **600** for the duration | 1.35 | the byline |
| `labelLarge` | 14 | 700 | 0 | card titles |
| `labelMedium` | 12 | 600 → **700** | 0 | the count pill, the filter labels, the hero's percent |
| `labelSmall` | 11 | 600 → **700**/**800** | 0.2 | stat labels, badges, chips, the `Rate` label, the percent on the enrolment card |

#### Motion

| What | Duration | Curve |
|---|---|---|
| State cross-fade (`AnimatedContentSwitcher`) | 350 ms | in `easeOutCubic`, out `easeInCubic`; plus a 3.5 %-height slide up |
| Filter-tab selection | 200 ms | implicit |
| Heart squash-and-pop | 220 ms each way (~440 ms total) | linear, 0.85 → 1.0 |
| Shimmer sweep | 1200 ms, repeating | linear |

Both `AnimatedContentSwitcher` and the entrance-reveal helper honour the OS
reduce-motion setting; the web equivalent is
`@media (prefers-reduced-motion: reduce)`. Note that **neither screen uses the
entrance-stagger helper** — no `FadeSlideIn` on My Learning or Wishlist, because
their content lives in recycling scroll views that would re-animate on
scroll-back.

---

### 17. Copy index — every user-visible string on these surfaces

| Context | Exact string |
|---|---|
| My Learning title | `My Learning` |
| My Learning subtitle | `Track your progress and keep the streak alive` |
| Stat labels | `In progress` · `Completed` · `Enrolled` |
| Filter labels | `All` · `In progress` · `Completed` |
| Hero chip | `CONTINUE LEARNING` |
| Card title fallback (no embedded course) | `Course` |
| Access badges | `Full access` · `Partial` · `Free tier` · `Enrolled` |
| Dense rate button | `Rate` |
| Full rate button | `Rate this course` |
| My Learning gate title / message | `Start learning` / `Log in to enroll in courses and track your progress here.` |
| My Learning empty | `No courses yet` / `Browse the catalog and enroll to start building your skills.` / action `Explore courses` |
| Filter empty | `Nothing in this tab yet` / `Switch filters or enroll in a course to see it here.` |
| Wishlist title | `Wishlist` |
| Wishlist subtitle | `Courses you're saving for later` |
| Count pill | `{n} saved` |
| Wishlist gate title / message | `Save your favourites` / `Log in to add courses to your wishlist and pick up where you left off.` |
| Wishlist empty | `Your wishlist is empty` / `Tap the heart on any course to save it here and come back later.` / action `Browse courses` |
| Heart, guest | `Log in to save courses` |
| Add failed | `Couldn't save to wishlist` |
| Remove failed | `Couldn't remove course` |
| Error view retry | `Try again` |
| Gate action | `Log in` |
| Review sheet title | `Rate this course` |
| Review comment hint | `Tell other students what this course was like (optional)` |
| Review submit | `Submit review` / `Update review` |
| Review delete | `Delete review` |
| Review delete confirm | `Delete review?` / `Your rating and comment will be removed from this course.` / `Cancel` / `Delete` |
| Review saved | `Thanks for rating this course!` |
| Review deleted | `Your review was deleted.` |
| Rating labels | `Tap a star to rate` · `Awful — not what I expected` · `Poor — needs work` · `Average — could be better` · `Good — worth taking` · `Amazing — loved it` |
| Profile → Certificates | `Certificates is coming soon` |
| Level badges | `Beginner` · `Intermediate` · `Advanced` |
| Price | `Free` · `Rs. {n}` |

Note the deliberate spelling inconsistency in the shipped copy:
British **`favourites`** in the wishlist gate title, American **`catalog`** and
**`enroll`** elsewhere. Reproduce or normalise as you like, but decide
deliberately.

---

### 18. Traps checklist — do not "fix" these

1. **The enrolment row's tap target uses `course.id`, not `courseId`.** Both the
   `EnrollmentCard`'s `onTap` and the hero's resume both read
   `enrollment.course?.id`, so an enrolment whose embedded `course` object is
   absent renders (as `Course`, with a placeholder thumbnail) but **cannot be
   opened** — the tap is a silent no-op. The Rate button on the same card
   correctly uses `courseId ?? course?.id`. This asymmetry is a **bug**, not a
   convention: on the web, resolve the course id as `courseId ?? course?.id`
   everywhere, and hide or disable the row when neither exists.
2. **The card opens course *detail*; only the hero opens the *player*.** Tapping
   an enrolment row goes to `/courses/:id`, not `/courses/:id/learn`. Reproduce
   this if you want parity, but consider that a student on My Learning almost
   always wants the classroom.
3. **`isCompleted` is an OR.** A 100 %-progress enrolment whose status is still
   `active` counts as completed. Do not "simplify" it to a status check.
4. **`DELETE /wishlists/:id` takes the wishlist *entry* id.** Reading the row's
   `id` before checking for an explicit `wishlistId` pointed the delete at the
   *course* id — removal deleted the wrong row or 404'd. Precedence is
   `wishlistId` → `wishlist_id` → `id`.
5. **A wishlist row without a nested `course` is the course payload — but its
   `courseId` is the course, not its `id`.** Taking the row's `id` as the course
   id made every heart compare against the wrong number.
6. **Guests never touch `/wishlists`.** Both `load()` and `toggle()` return
   early when unauthenticated, and the heart prompts login before either is
   reached. Do not "simplify" to a single 401-handling path: a `401` from this
   endpoint would tear down the session app-wide.
7. **The wishlist store loads off the auth session, not the widget tree.** It
   subscribes to auth changes *and* fires synchronously in its constructor if
   the session is already live. Dropping either half reintroduces the bug where
   every heart in the app read "not saved" until someone manually refreshed.
8. **Sign-out must reset to `initial`, not just clear the items.** Clearing
   `items` while leaving `status == success` means the next sign-in's
   `ensureLoaded()` short-circuits and the next account's wishlist never loads.
9. **`ensureLoaded()` retries a previous failure** but skips a load that is in
   flight or already finished. All three branches are load-bearing.
10. **A negative wishlist entry id means "not persisted yet"**, and removal must
    stop after the optimistic update rather than calling
    `DELETE /wishlists/-3`.
11. **The one-shot feedback channel is id-gated.** Show the message when the id
    changes, not when the string is non-null, or every rebuild re-toasts.
12. **Both list grids/lists must be always-scrollable**, or pull-to-refresh
    silently dies on short lists. Regression-tested.
13. **Empty and error states must scroll too.** They are naturally short, and a
    non-scrolling body swallows the pull gesture entirely — in exactly the state
    where a user reaches for it. The app wraps them in a viewport at least as
    tall as the parent.
14. **The state-switcher key must not change when the filter changes**, or every
    tab click plays a 350 ms cross-fade and reads as a page reload.
15. **A gap belongs to the widget below it, and a section that can vanish owns
    its own gap.** The hero's 24 px top gap sits *inside* the
    `if (resume != null)` branch, so a student with nothing to resume gets no
    dead space. Never write the gap as a sibling of something that can collapse.
16. **The class-time label scales down, it does not ellipsise.** A half-shown
    time is worse than a slightly smaller one.
17. **The price row is a scale-down `FittedBox`.** On the 2-up wishlist grid,
    a discounted price plus a struck-through original overflows otherwise.
18. **Trim the teacher's name.** The API ships `"Nabin Dhami "`.
19. **`hasCertificate == true` is a marketing claim on the course, not a
    certificate.** Do not link it to `/certificates`.
20. **`limit=20` with no pagination is a cap, not a page size.** See §19/§20 —
    reproducing it faithfully reproduces a data-loss bug.

---

### 19. Backend gaps

Each of these is verified against the code. They are the asks for the backend
team, in rough priority order.

1. **Class schedule and course length are missing from `/enrollments/history`
   (and probably `/wishlists`).** Every course card in the app shows the
   cohort's recurring daily window from `startHour`/`endHour` and its overall
   length from `durationValue`/`durationUnit` or `startTime`/`endTime`. The
   trimmed course on `/enrollments/history` carries **none** of them, so the
   class-time pill and the duration text are dead on the My Learning cards and
   the continue-learning hero — the very screen where knowing "class is at
   6 AM" matters most. **Ask for `startHour`, `endHour`, `startTime`, `endTime`,
   `durationValue` and `durationUnit` on the embedded course of `/enrollments`
   and `/wishlists`**, exactly as `/courses` already sends them. (Verified: the
   documented and live list shape in `docs/student_api.md` omits them.)
2. **No pagination on either list, because the client sends a fixed
   `limit=20`.** That is a client bug, but the server can help: confirm whether
   `hasMore` is reliable on both endpoints so a web build can page properly,
   and consider raising the default. (Also UNVERIFIED: neither endpoint returns
   a `total`, mirroring `/advertisements`.)
3. **The wishlist response shape is undocumented.** `docs/student_api.md` §9
   documents only the three paths and the `POST` body. The client guesses across
   four shapes as a result. **Ask for the `GET /wishlists` and
   `POST /wishlists` response bodies to be written down**, and specifically for
   the entry id to be unambiguous — either always nest the course under
   `course`, or always name the entry id `wishlistId`.
4. **No `myReview` on the course preview.** There is no
   `GET /courses/:id/reviews/mine`, so the rate sheet pages the *published*
   review list (`limit=100`) and matches `review.student.id` against the
   signed-in user. The hole: an unpublished review is invisible there, so the
   student gets a blank form and the `POST` comes back as a duplicate.
   **Ask for a nullable `myReview` field on `GET /courses/:id/preview`** — one
   field removes a request and closes the hole.
5. **Certificates have no documented payload at all.** Two paths, no schema, no
   example. **Ask for the `GET /certificates` item shape and the
   `GET /certificates/verify/:uid` response**, and specifically: does an item
   carry a `uid` (the verify path's parameter) as well as an `id` (what the
   `certificate_issued` notification's `target.id` carries)? Right now a
   notification cannot be turned into a verify link, because the two
   identifiers are different types and only one is in the payload.
6. **`certificate_issued` has nowhere to land.** The notification is delivered
   and then resolves to a course page or the My Learning tab. Once the
   certificate payload exists, give the target a real destination.
7. **Module counts arrive but say nothing about which modules.** `progress`
   carries `totalModules`, `completedModules`, `unlockedModules` and
   `hasLockedModules`, all of which the app parses and ignores. They are enough
   for "5 of 11 modules" and a "some modules still locked" hint without any new
   fields — this one is a client gap, listed here so the backend knows the data
   is being used.
8. **No self-service cancel.** `PATCH /enrollments/:id` with
   `{ "status": "cancelled" }` is documented and never called; there is no UI.
   Worth deciding deliberately for the web (and note that `cancelled` and
   `refunded` enrolments currently still appear in the list with no marker that
   they are dead).
9. **`GET /enrollments/:id` may still send `progress` as a bare number** — the
   client's scalar fallback exists for exactly that. If the two endpoints now
   agree on the object shape, say so and the fallback can go.

---

### 20. Recommendations for the web build

Distinct from §19 — these are things the web should do **better** than the app,
not backend asks.

1. **Paginate both lists properly.** Replace the fixed `limit=20` with real
   paging (or infinite scroll) driven by `hasMore`. On the wishlist this is not
   cosmetic: the cap corrupts the heart state for anyone with more than 20 saved
   courses.
2. **Keep stale content visible during a refresh.** Both cubits set
   `status = loading` on refresh, which swaps the content for a skeleton. Show
   the existing list under a subtle indicator instead, and on a *failed* refresh
   keep the list and show a non-blocking error — the app currently replaces the
   list with a full-screen error view and loses it from view.
3. **Resolve the course id as `courseId ?? course.id` everywhere** (§18 trap 1),
   and disable the row rather than silently ignoring the click when neither
   exists.
4. **Put the heart on search results, Explore and "Students also bought."** The
   shared list-tile component already accepts a trailing slot; no caller uses
   it. Saving a course from search is the most natural moment to save one.
5. **Render the data that is already on the wire**: `pricePaid`, `enrolledAt`,
   `completedAt`, and the four module counts are all parsed and never shown. A
   completed card could read "Completed 3 Aug 2026 · 11 of 11 modules"; a
   partial one could say "3 modules still locked" and link to the bundle
   upsell.
6. **Mark dead enrolments.** `cancelled` and `refunded` rows look identical to
   live ones. Badge them, or move them behind a filter.
7. **Make the My Learning filter a URL parameter** (`?filter=in-progress`) so
   the state is shareable and survives a reload. In the app it is cubit-local
   and lost on every remount.
8. **Roll back only the affected entry on a failed wishlist removal**, not the
   whole previous array, and add an in-flight lock per course so a fast
   double-tap cannot issue `POST` and `DELETE` out of order.
9. **Deduplicate the "rate" gate.** Course detail gates on *active*, My Learning
   on *completed*. Pick one rule per surface deliberately and document it in the
   UI copy, because a student who can rate from one screen and not the other
   reads it as a bug.
10. **Build the public verify page** (§14.4b). It is the single biggest thing
    the web can do that the app structurally cannot, and the endpoint is already
    public.
11. **Row-level toasts, app-level handler.** The failed-toggle message is raised
    by a listener that lives only in the tab shell; a failure triggered from the
    course-detail page has no listener of its own. Put the handler at app root.
12. **Sell from these surfaces.** The iOS app cannot offer a purchase path at
    all (`inAppPurchasesAvailable` is false on iOS/macOS, and a paid course
    there shows
    `This course isn't available for enrolment in the app right now.`). The web
    has no such constraint, and the wishlist is the highest-intent list a
    student has: an "Enrol now" action on a wishlist tile, and a price-drop or
    "class starts in 3 days" note, are web-only wins. Neither surface has any
    purchase gating today — a wishlist is not a purchase — so nothing has to be
    unwound first.

---

### 21. UNVERIFIED items

Everything below is genuinely unanswered by this repo. Do not treat any of it as
specified.

1. **The `GET /wishlists` response body.** Which of the four shapes the server
   actually sends, and whether the embedded course is the full list shape or a
   trimmed summary. The wishlist card renders a level badge, rating chip,
   class-time pill, byline and price tag — all five hide when absent, so the
   card degrades safely either way, but the visual result differs completely.
2. **The `POST /wishlists` response body**, including whether it returns the
   created entry with a real `id` (the client depends on getting one, or a later
   removal cannot address the row) and what it does on a **duplicate** — `409`,
   `200` with the existing row, or a fresh duplicate entry. The client has no
   duplicate handling.
3. **Whether `DELETE /wishlists/:id` is idempotent** — the client ignores the
   response entirely, so a `404` on an already-deleted row surfaces as
   `Couldn't remove course` and restores a tile that is in fact gone.
4. **Out-of-order writes.** There is no in-flight lock on the heart, so a fast
   double-tap can issue `POST` then `DELETE` (or the reverse) within
   milliseconds. Whether the backend handles that safely is untested.
5. **Both certificates payloads** (§14.3) — no example, no model, no field
   names, no envelope confirmation anywhere in the repo.
6. **Whether `GET /certificates` requires full access or merely a session**, and
   what it returns for a student with none (an empty `data` array, or a `403`).
7. **Whether `GET /certificates/verify/:uid` leaks anything beyond the
   verification facts** — critical, since the page that consumes it is public.
8. **The `:uid` format** (length, character set, whether it is URL-safe
   unescaped).
9. **`GET /enrollments/history` for a `cancelled`/`refunded` enrolment** —
   whether those rows are actually returned. The client parses and displays them
   if they are; nothing in the repo confirms the server sends them.
10. **`GET /enrollments/:id` and `GET /enrollments/course/:courseId` response
    bodies.** Neither is called by the app. The only hint is the client's
    tolerance for a scalar `progress` on the former.
11. **Whether `hasMore` is accurate** on `/enrollments/history` and
    `/wishlists`. The app never reads it.
12. **Whether either list endpoint returns a `total`.** The house envelope does
    not include one, and `/advertisements` is confirmed not to.
13. **Cross-route snackbar visibility** — the wishlist feedback listener lives
    in the tab shell, while course detail is a route pushed above it. Whether a
    failed toggle initiated from course detail visibly surfaces there is
    untested on a device.
14. **The precise wishlist ordering.** `GET /wishlists` is rendered in the order
    it arrives (with optimistically added items **prepended**), and no sort is
    applied client-side. Whether the server orders by creation date, and in
    which direction, is unrecorded.
