# Course Detail, Curriculum, Reviews, Announcements, Resources

## Scope

This chapter specifies the **course conversion page** and every course sub-page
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

Not covered here (siblings in `docs/web/`): checkout, payment and transactions —
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments), where
the website's checkout is **manual bank-QR only** and eSewa/Khalti are recorded
as out-of-scope reference; the course player ("learn") screen and per-module
content — `06-classroom-learn-modules-quizzes.md` (The Classroom); Home, Explore,
Search and the shared `CourseModel` field table —
`03-catalog-home-explore-search.md` (Catalog); the wishlist and My Learning —
`07-my-learning-wishlist-certificates.md` (My Learning, Wishlist &
Certificates); the advertisement inventory itself (only its three slots on this
page are specified below) — `10-advertisements-and-banners.md` (Advertisements &
Banners); auth and session handling — `02-auth-and-account.md` (Auth, Session &
Account).

**What this page must know about payment is only this:** the CTA reads
`myEnrollmentStatus` (§8), and a purchase it starts hands off to the manual
bank-QR flow. This page never touches a gateway, a redirect, or a payment-status
endpoint.

API host: `https://api.coursefisher.com`. Dio `connectTimeout` and
`receiveTimeout` are both **3 minutes** (`lib/config/env/app_config.dart`).

---

## Contents

1. [Routes and entry points](#1-routes-and-entry-points)
2. [Endpoint inventory — course detail](#2-endpoint-inventory--course-detail)
3. [How the page loads (CourseDetailCubit)](#3-how-the-page-loads-coursedetailcubit)
4. [Endpoint reference with examples](#4-endpoint-reference-with-examples)
5. [Model field tables](#5-model-field-tables)
6. [Derived values and formatters](#6-derived-values-and-formatters)
7. [The course detail page, top to bottom](#7-the-course-detail-page-top-to-bottom)
8. [Access state, `hasPurchased`, and the CTA](#8-access-state-haspurchased-and-the-cta)
9. [Modules and bundles](#9-modules-and-bundles)
10. [Sections and lessons sub-pages](#10-sections-and-lessons-sub-pages)
11. [Reviews](#11-reviews)
12. [Announcements](#12-announcements)
13. [Resources](#13-resources)
14. [Promo and ad slots on this page](#14-promo-and-ad-slots-on-this-page)
15. [State machines, consolidated](#15-state-machines-consolidated)
16. [Edge cases and traps the web build must obey](#16-edge-cases-and-traps-the-web-build-must-obey)
17. [Backend gaps](#17-backend-gaps)
18. [Web-specific additions](#18-web-specific-additions)

---

## 1. Routes and entry points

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
present on every course payload. The canonical web URL is therefore
**`/courses/:id/:slug`** — the id stays in the path because the API is
id-addressed and there is no lookup-by-slug endpoint — with **`/courses/:id`
`301`-ing to it**, because that bare form is what every in-app deep link and
notification payload uses. Do **not** serve a slug-only `/courses/:slug`. Owned
by `12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation)
§2.3.

---

## 2. Endpoint inventory — course detail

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

### Two envelope shapes, always tolerate both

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

### Pagination conventions

`page` defaults to `1` (min `1`); `limit` defaults to `10`, max `100`
(`docs/student_api.md` §2). `hasMore` is `true` when another page exists.
**No screen in this chapter implements pagination UI** — see
[§16](#16-edge-cases-and-traps-the-web-build-must-obey).

### Error bodies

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
every screen in this chapter does. `Failure.isRetryable` is `true` for network,
timeout, unknown and `5xx`.

---

## 3. How the page loads (CourseDetailCubit)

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

## 4. Endpoint reference with examples

### 4.1 `GET /courses/:id/preview`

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

### 4.2 `GET /courses/:id/related`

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

### 4.3 `GET /courses/:id/modules`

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

### 4.4 `GET /courses/:id/modules/bundles`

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

### 4.5 `GET /courses/:courseId/modules/:moduleId`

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

### 4.6 `POST /courses/:courseId/modules/:moduleId/respond`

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

### 4.7 `GET /courses/:id/curriculum`

Sections → lessons for the **player's** "Course Content" tab. Same
`CourseSectionSummary` shape as the preview's `sections[]`, plus `isUnlocked` per
section (the preview omits it, which defaults it to `false`). Requires a session.
Course detail does **not** call this.

### 4.8 `GET /courses/:courseId/sections`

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

### 4.9 `GET /courses/:courseId/sections/:id`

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

### 4.10 `GET /sections/:sectionId/lessons`

```
GET /sections/3/lessons?search=&page=1&limit=10     // `search` omitted when blank
```

Returns `LessonSummary` objects (as above). Requires a session; a non-enrolled
caller gets `403` (`docs/payment_api_2.md` §4).

### 4.11 `GET /sections/:sectionId/lessons/:id`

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

### 4.12 `GET /courses/:courseId/reviews`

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

### 4.13 `POST /courses/:courseId/reviews`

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

### 4.14 `PATCH /courses/:courseId/reviews/:id`

```json
{ "rating": 2, "comment": "" }
```

- `comment` is **always sent** here, even when empty — on a PATCH an emptied box
  means "remove my comment", and omitting the key would leave the old text in
  place.

### 4.15 `DELETE /courses/:courseId/reviews/:id`

No body, no response body read (`204` or `200` both fine).

### 4.16 `GET /courses/:courseId/announcements`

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

### 4.17 `GET /courses/:courseId/resources`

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

### 4.18 `GET /resources/:id`

Documented (section-scope → section access; otherwise full-course access; else
`403`). **The app never calls it** — see [§13](#13-resources).

---

## 5. Model field tables

### 5.1 `CourseModel`

The single model behind list items, related courses and the detail payload.
Aliases are tried **in the listed order**; the first match wins.

> **Owner of record:** `03-catalog-home-explore-search.md` (Catalog) §5 holds the
> same 43 fields for the browse surface. The two tables are deliberately
> identical in content — this one annotates the **null behaviour on the detail
> page** and spells out the enum members, that one annotates the behaviour on
> **cards** and adds which endpoints populate each field. If they ever disagree,
> `03` §5 wins on the wire contract and this table wins on what the detail page
> draws. **Change both together.**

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

### 5.2 `CourseSectionSummary` (preview + curriculum)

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

### 5.3 `CourseLessonSummary` (nested in preview/curriculum sections)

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

### 5.4 `SectionModel` / `LessonSummary` / `LessonModel` (the sub-page models)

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

### 5.5 `CourseModuleModel`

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

### 5.6 `ModuleOfferData` and `ModuleOfferChoice`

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

### 5.7 `CourseBundleModel`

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

### 5.8 `InstructorModel` and `TeacherModel`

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

### 5.9 `ReviewModel`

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

### 5.10 `AnnouncementModel` and `ResourceModel`

`AnnouncementModel`: `id` (`0`), `title` (`""`), `body` (`""`), `createdAt?`
(parsed, not shown).

`ResourceModel`: `id` (`0`), `title` (`""`), `fileUrl?` (`fileUrl` **or** `url`),
`isFree` (`false`).

---

## 6. Derived values and formatters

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

### Hour parsing (`_hourFromJson`)

Normalises any of these to 24-hour `HH:mm`, and returns `null` for anything
unreadable so the row hides rather than printing junk:

- a number or numeric string — a bare hour: `18`, `"18"` → `"18:00"`
- `"18:00"`, `"18:00:00"`, `"18:00:00.000"`
- `"6:00 PM"`, `"6 pm"`, `"6:00 p.m."` (case-insensitive; `PM` adds 12 below
  noon, `12 AM` becomes `00`)
- a full ISO timestamp (detected by containing `T`) — the **local** wall-clock
  hour and minute are read out of it
- out-of-range values (`hour > 23`, `minute > 59`) → `null`

### HTML handling (`lib/core/utils/html_text.dart`)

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

## 7. The course detail page, top to bottom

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

### 7.1 Hero (always rendered)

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

### 7.2 App bar (over the hero, transparent-surface background)

Left: a 40 px white circular "glass" button (shadow `black @ 15 %`, blur 8,
offset `0,2`, icon `#1C1D1F` at 22 px) with a back arrow → pop.

Actions, left to right:
1. Receipt icon → `/transactions/course/:courseId`. **Only when `isLoggedIn`.**
2. Share icon → snackbar `"Sharing coming soon"`. (Web: implement real sharing.)
3. Wishlist heart. Filled pink when saved, outline `onSurface` otherwise, with a
   220 ms scale pulse on tap. For a guest it shows the snackbar
   **"Log in to save courses"** and then routes to login; it never 401s.

### 7.3 The sheet — 24 px padding on all four sides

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

### 7.4 Curriculum block ("Course curriculum")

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

### 7.5 Instructor card(s)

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

### 7.6 "Student feedback"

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

### 7.7 Pinned bottom CTA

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

## 8. Access state, `hasPurchased`, and the CTA

### 8.1 Where access comes from

`myEnrollmentStatus` on the **preview payload** is the sole source of truth.
There is no second call, and the field works for guests (it comes back absent,
which parses to `none`).

| Wire value | Enum | Meaning |
|---|---|---|
| `"active"` | `active` | Purchased / enrolled. Content and the extras unlock |
| `"payment_pending"` or `"paymentPending"` | `paymentPending` | An order exists but is not settled yet. On the manual bank-QR flow this is a pending order — typically one whose proof has not been uploaded, or has been uploaded and not yet reviewed |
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

### 8.2 What changes on the page when the student owns the course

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

### 8.3 CTA matrix

| Condition (checked in this order) | Caption | Value | Button label | Tap behaviour |
|---|---|---|---|---|
| `hasPurchased` | "Status" | **"Enrolled"** in success green `#006C45`, weight 800 | **"Go to course"** | Push `/courses/{id}/learn`, passing the course title as `extra` |
| `isPendingVerification` | "Status" | **"Under review"** in `#E59819` | **"Payment under review"** | Snackbar: `"Your payment is still under review. We'll notify you once it's verified."` — **no request**. A manual bank-QR proof is settled by a staff decision; there is no payment-status endpoint to poll, so a re-fetch would tell the student nothing |
| `isPaymentPending` | "Status" | **"Payment pending"** in `#E59819` | **"Check payment status"** | `CourseDetailCubit.retry()` + snackbar `"Checking your payment status…"`. Deliberately a re-fetch, not a second checkout — a fresh intent would `409` on the still-pending order |
| not signed in | "Price" / "Total" | the price | "Enroll for free" / "Enroll now" | Snackbar **"Log in to enroll in this course"**, then route to login (via `go`, replacing the stack, because the auth flow is redirect-driven) |
| `course.isFree` | "Price" | **"Free"** in success green | **"Enroll for free"** | Start checkout directly (`CheckoutCubit.startCheckout(courseId, productName: title)`) — a free course has no payment method to pick |
| paid, and purchases unavailable on this platform | "Total" | the price | "Enroll now" | Snackbar **"This course isn't available for enrolment in the app right now."** and nothing else |
| paid, purchases available | "Total" (or "Price" when a free bundle exists) | see below | "Enroll now" / "Enroll for free" | Open the payment-method sheet with `courseId`, `courseTitle`, `displayPrice`, `originalPrice`, `hasDiscount`, `discountPercent`, `bundles` |

> **Web translation of the last three rows.** The website has **no platform
> gate** — delete that row entirely. And the final row's "open the
> payment-method sheet" becomes **navigate to `/checkout/:courseId`**; the free
> row (`course.isFree`) may either navigate there too or fire the free
> short-circuit in place, since a free course has nothing to pick. The "not
> signed in" row becomes a redirect to `/login?next=/checkout/:courseId` — keep
> the message, drop the stack-replacing `go` semantics, which are a Flutter
> router detail. Checkout itself: `05-enrollment-payments-transactions-refunds.md`
> (Enrolment & Payments) §7 and §19.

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

### 8.4 Checkout transitions the page reacts to

Two short-lived checkout controllers are provided per page. The CTA listens to
both; either being busy shows the spinner.

**Manual / QR checkout — the one the website builds.** Full contract in
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §7.

| Status | Page reaction |
|---|---|
| `awaitingProof` | Open the QR/upload surface — **but return immediately when purchases are unavailable on this platform**, so a manual order resumed from a previous session cannot re-open the QR sheet at launch with no tap involved |
| `submitted` | `retry()` + message `"Payment proof submitted! An admin will review it shortly."`. **The surface must not be re-opened here** — it stays open across `awaitingProof → submitted`, and opening again would stack a second one |
| `enrolled` | `retry()` + the `"You're enrolled! 🎉"` celebration (the free short-circuit) |
| `failure` | Error message with `failure.displayMessage` |
| `idle`, `processing`, `submittingProof` | Nothing |

After `submitted`, the refreshed course comes back `payment_pending`, and a staff
approval later flips it to `active`. **That flip is the only signal.** There is no
payment-status endpoint on the manual path, so the page's job is to re-read the
preview — on mount, on focus, on refresh, and when a `transaction_completed`
notification arrives — not to poll a payment.

**Gateway checkout — documented app behaviour, out of scope for the website.**
This is the eSewa path; it is currently unreachable by tap in the app (the eSewa
row is commented out of the checkout sheet) and the website does not build it.
Recorded because the page code still listens for these states.

| Status | Page reaction |
|---|---|
| `enrolled` | `retry()` + success celebration: title `"You're enrolled! 🎉"`, message `"You now have full access to this course."`, CTA → the player |
| `unlocked` | `retry()` + celebration: `"Payment successful 🎉"` / `"Your course is unlocked and ready to go."` |
| `paymentPending` | Snackbar with the cubit's message (fallback `"Payment is still processing."`) and a trailing **"Check again"** action → `confirmPayment()` |
| `paymentFailed` | Snackbar with the message (fallback `"Payment failed."`) and a trailing **"Retry"** action → `retryPayment()` |
| `failure` | Error snackbar with `failure.displayMessage` (fallback `"Something went wrong"`) |
| `awaitingGateway`, `idle`, `processing`, `verifying` | Nothing — transient; the CTA's spinner covers them. The native gateway sheet is opened by the cubit itself |

**Do not port the last two rows to the web.** `Check again` and `Retry` drive the
eSewa status poll and `initiate`, neither of which exists on the manual path.

### 8.5 Guest experience, summarised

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

## 9. Modules and bundles

### 9.1 `ModuleType` — every value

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

### 9.2 What course detail does with the feed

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

### 9.3 Slot card anatomy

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

### 9.4 How bundles are priced and grouped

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

## 10. Sections and lessons sub-pages

These three screens are a **second, older path** into the curriculum. They are
routed and functional but have **no live entry point** from the course page — the
course-detail curriculum block renders `course.sections` inline instead. Keep
them on the web (deep links exist) but treat the inline curriculum as primary.

### 10.1 Sections screen — `/courses/:courseId/sections`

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

### 10.2 Section detail — `/courses/:courseId/sections/:sectionId`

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

### 10.3 Lesson detail — `/sections/:sectionId/lessons/:lessonId`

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

## 11. Reviews

### 11.1 Reviews list screen — `/courses/:courseId/reviews[?rating=N]`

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

### 11.2 Review tile

8 px vertical padding. Row one: five 16 px stars (`star_rounded` up to `rating`,
`star_border_rounded` after) in `#E59819`, then — when `studentName != null` —
8 px and the name in `labelLarge` weight 700. Row two, when `comment != null`:
4 px gap and the comment in `bodyMedium`/`onSurfaceVariant`.

**No date, no avatar, no "helpful" control, no per-review edit affordance**, even
though `createdAt` is parsed. A web build should show the date — it is already in
the payload.

### 11.3 The star input

A centred row of five tappable stars, default **40 px**, 4 px padding each,
`InkResponse` radius `size * 0.6`. Filled stars use `#E59819`; unfilled use
`onSurfaceVariant @ 55 %`. Each star is a semantic button labelled
`"{n} star"` / `"{n} stars"` with `selected` set when `n <= rating`. Disabled
(no tap) while a request is in flight. `rating == 0` means nothing picked.

### 11.4 Write-review sheet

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

### 11.5 Write-review state machine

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

### 11.6 One review per course, enrolled only, and the hole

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

### 11.7 Rate-course entry points

| Entry point | Condition | Variant |
|---|---|---|
| Course detail, inside "Student feedback" | `state.hasPurchased` | Full-width outlined button **"Rate this course"** with a 20 px star-outline icon. `onChanged` = reload the course page |
| My Learning enrollment card | `enrollment.isCompleted && courseId != null`, right-aligned on its own line under the access badge | Dense text button: a 14 px star-outline glyph, 2 px, then **"Rate"** in `labelSmall` weight 700. Hand-rolled spacing rather than an icon-button, because the default 8 px icon gap costs the "Full access" badge beside it characters it cannot spare. `onChanged` = the caller's review-changed handler |

Both funnel through the same `open()` helper, so the confirmation copy and the
refresh cannot drift.

---

## 12. Announcements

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

## 13. Resources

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

## 14. Promo and ad slots on this page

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

## 15. State machines, consolidated

### Course detail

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

### Reviews

```
loading ──► success (with or without items)
   │  ▲          │
   │  └──────────┤ filterByRating(n) / retry()  → back to loading
   └──► failure ─┘
```

`selectedRating` survives every transition. `reviews` is carried through
`loading` and `failure` in state but is not rendered in those states.

### Sections / section detail / lesson detail / announcements / resources

All identical three-state machines: `loading → success | failure`, with
`retry()` re-running the original load using ids the cubit stored. `success`
splits into an empty variant with its own copy. Sections additionally carries a
debounced `query`.

### Write review

See [§11.5](#115-write-review-state-machine).

---

## 16. Edge cases and traps the web build must obey

Verified against the code. Each one is a deliberate decision that a reimplementer
will otherwise "fix" back into a bug.

1. **Only the preview call is fatal.** `related`, `modules` and `bundles`
   failures collapse to empty lists. Do not show three error cards on a page
   whose main content loaded fine.

2. **Access comes from `myEnrollmentStatus`, never from a second lookup.** It
   distinguishes an unsettled order (`payment_pending`) from one whose proof is
   awaiting staff review (`pending_verification`) — two states that need
   different CTAs and different copy, and neither of which may re-open checkout.

3. **`isPendingVerification` must not trigger any request.** A manual bank-QR
   proof is resolved by a staff decision and there is no payment-status endpoint
   to poll. Re-fetching teaches the student nothing.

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

## 17. Backend gaps

Ordered by how much they cost the page.

### 17.1 Blocking or user-visible

| Gap | Effect today | Ask |
|---|---|---|
| **No `myReview` on `GET /courses/:id/preview`** | The write sheet must scan `reviews?limit=100` and match on `student.id`. An unpublished review is invisible → blank form → duplicate `POST` the student cannot resolve. Also breaks past 100 reviews | Add a nullable `myReview` object (or at least `myReviewId`) to the preview response. `load()` reads it and the whole scan disappears |
| **`ratingDistribution` / `ratingBreakdown`: counts or percentages?** Docs disagree | The page prints the raw value with a `%` sign and fills the bar at `value/100`. If the server sends counts, "73 reviews" renders as "73%" | Settle it. Percentages summing to 100 are what the UI wants; otherwise send `ratingsCount` alongside so the client can normalise |
| **`sections[]` on the preview may carry only `id`/`slug`/`title`** (`docs/student_api.md` §5 example; `CLAUDE.md` §7) | No `lessons`, so the curriculum block shows "0 lessons" per section and expands to nothing — the page's biggest content area is empty | Embed `lessons[]` on every section of the preview, each with `{id, title, type, videoDuration, isFreePreview, order}` (plus `videoUrl` for anything the caller may watch) |
| **`docs/payment_api_2.md` states the preview deliberately withholds `videoUrl` for *every* lesson, including free previews** | Then *every* curriculum row is locked and inert, including the ones marked "Preview" — a preview the student cannot preview | Send `videoUrl` for lessons the caller is entitled to (free previews and lessons in `isFree` sections), exactly as the model already expects |
| **No pagination anywhere in this area's UI** | Reviews, sections and lessons stop at 10 | Client work, but confirm `hasMore` is returned on all five list endpoints (`/advertisements` notably omits `total`) |
| **`GET /instructors/:id` returns no `id`, `name` or `image`** (verified live) | The profile screen has to merge onto a seed passed from the course page; a deep link shows a name (from `courses[0].teacher`) and no photo | Send `id`, `name` and `image`. Then the seed is purely a speed optimisation |
| **`startHour` / `endHour` are missing from the documented list shape** (`/courses`, `/courses/recommended`, `/wishlist`, `/enrollments`) | The class-time pill on cards depends on them; they are needed on list endpoints too, not only detail | Document and send them on every course-bearing list |

### 17.2 Fields the page is built for that may not be sent

Every one of these hides its section when absent, so nothing breaks — but the
page is thin without them. Accepted aliases in
[§5.1](#51-coursemodel).

`subtitle`, `ratingsCount`, `studentsCount`, `updatedAt`, `language`,
`captions`, `discountEndsAt`, `whatYouWillLearn`, `requirements`,
`lecturesCount` (parsed, never rendered), `totalDurationMinutes`,
`articlesCount`, `resourcesCount`, `hasCertificate`, `instructors[]` (rich),
`ratingDistribution`, `durationValue` / `durationUnit` (null on every course
today, so the date span is what actually renders).

### 17.3 Contradictions between the docs and the code

| Item | `docs/student_api.md` | `docs/payment_api_2.md` | The app |
|---|---|---|---|
| Course detail path | `GET /courses/:id` | `GET /courses/:id` ("the whole preview in one response") | **`GET /courses/:id/preview`** — treat this as canonical |
| Standalone review list | `GET /courses/:courseId/reviews` exists | "There are **no** standalone `:id/sections`, `:id/reviews` or `:id/resources` routes" | Calls all three. `CLAUDE.md` confirms reviews and resources work live |
| Duplicate review | `409` | `400` | Handles either as a generic server error |
| Reviews on the detail payload | not mentioned | embedded as `reviews[]` | **Not parsed** — `CourseModel` has no `reviews` field. If the preview really does embed them, the reviews screen's first request is redundant |

### 17.4 Endpoints declared but never called

`GET /courses/:id` (plain), `GET /courses/:courseId/reviews/:id`,
`GET /resources/:id`, and the alias builders `courseSection`, `sectionLesson`.
`GET /courses/:id/curriculum` is called only by the player, never by course
detail.

---

## 18. Web-specific additions

The web build is the commercial surface. Beyond parity:

1. **Selling.** The app cannot offer a paid enrolment on iOS/macOS at all
   (`inAppPurchasesAvailable == false`, CTA degrades to
   `"This course isn't available for enrolment in the app right now."`). The web
   has no such constraint: implement the **manual bank-QR checkout** and the
   bundle picker unconditionally, with no platform gate at all. **eSewa and
   Khalti are out of scope** — see
   `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §8.
   **On the web the CTA does not open a sheet and does not call `intent` itself:
   it navigates to the dedicated checkout page `/checkout/:courseId`**, which
   owns the plan picker, the coupon field, `POST /enrollments/intent` with
   `provider: "manual"`, the QR and the proof upload. Checkout is a page, not a
   sheet, so it is linkable, reloadable and safe to land on cold — see
   `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §19.3
   and `12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation)
   §29.7. This page therefore never touches a gateway redirect, and has no return
   route to expect. When the visitor is not signed in, send them to
   `/login?next=/checkout/:courseId` rather than dropping them on a bare login
   page. Note that the app deliberately **does not** tell the user "buy it on our
   website" — guideline 3.1.3(a) bars that steer — so that copy must not leak back
   into any app-facing string.
2. **Real media.** Wire the hero to `promotionalVideo`, the lesson-detail screen
   to the same player the curriculum block uses, and resource rows to
   `fileUrl`/`url` (download for files, new tab for `link` type).
3. **Render HTML properly** (sanitised) for `description`, `whatYouWillLearn`,
   `requirements`, announcement bodies, lesson `content` and section
   descriptions — keeping the "flattens to blank ⇒ hide the block" rule.
4. **SEO and sharing.** `slug` is on every payload, but **the canonical URL is
   `/courses/:id/:slug`, not `/courses/:slug`** — the API is id-addressed, so the
   id must stay in the path, and `/courses/:id` `301`s to the canonical form. This
   is owned by `12-app-shell-navigation-and-global-behaviour.md` (App Shell &
   Navigation) §2.3; follow it there. Emit a canonical link plus
   `Course`/`AggregateRating`/`Offer` structured data from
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

### Design tokens used by this page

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
