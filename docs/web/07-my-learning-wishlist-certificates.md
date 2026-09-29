# My Learning, Enrolments, Wishlist & Certificates

## Scope

This chapter specifies **the student's own shelf**: the My Learning tab (the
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
`01-architecture-and-api-foundation.md` (HTTP client, `Result`, the `Failure`
taxonomy, the paginated envelope, DI), `02-auth-and-account.md` (session, guest
mode, login gates, the Profile menu), `03-catalog-home-explore-search.md` (the
full `CourseModel` field table and the card anatomy this chapter reuses),
`04-course-detail-and-curriculum.md` (reviews, the write-review sheet in full),
`05-enrollment-payments-transactions-refunds.md` (how an enrolment is *created*
— `POST /enrollments/intent`, transactions, refunds), and
`06-classroom-learn-modules-quizzes.md` (the course player that "Continue
learning" opens, and `GET /courses/:id/progress`).

## Contents

1. Surfaces, routes and ownership
2. Endpoint inventory — defined vs. actually called
3. `GET /enrollments/history` — request, envelope, real response
4. `EnrollmentModel` — complete field tables
5. Values the client derives from an enrolment
6. The My Learning screen, top to bottom
7. `MyLearningCubit` — state machine, filters, refresh
8. Rating a finished enrolment
9. Wishlist endpoints — requests, responses, and the four shapes the parser accepts
10. `WishlistItemModel` — field table and key precedence
11. `WishlistCubit` — the app-wide store, session binding, optimistic toggle, rollback
12. The wishlist heart — where it appears, how it animates, the guest path
13. The Wishlist screen, top to bottom
14. Certificates — what exists today, and what the web should build
15. Permissions and gating matrix
16. Design tokens used by these surfaces
17. Copy index — every user-visible string on these surfaces
18. Traps checklist — do not "fix" these
19. Backend gaps
20. Recommendations for the web build
21. UNVERIFIED items

---

## 1. Surfaces, routes and ownership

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
| `My Transactions` (subtitle `Orders and payment status`) | `receipt_long_outlined` | pushes the transactions list — see `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) |
| `Certificates` | `workspace_premium_outlined` | **nothing** — snackbar `Certificates is coming soon` |

**Guests are not redirected away from either route.** The router's redirect
guard lets a guest sit anywhere except splash/onboarding, so `/my-learning` and
`/wishlist` render and then show their own in-page sign-in gate (§15). This is
deliberate: a guest who taps the tab should see what the tab is *for*, not be
bounced to a login form.

### Which cubit provides what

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

## 2. Endpoint inventory — defined vs. actually called

Base URL `https://api.coursefisher.com`. All of these require the Better Auth
session (sent as `Authorization: Bearer <token>`; see `01-…` §3) **except**
`GET /certificates/verify/:uid`, which is public.

| Method | Path | Called by the app today? | Caller |
|---|---|---|---|
| `GET` | `/enrollments/history` | **yes** | `LearningServiceImpl.fetchMyLearning` → My Learning tab |
| `GET` | `/enrollments/:id` | no — path constant exists (`ApiEndpoints.enrollmentDetail` / `.enrollment`), no caller | — |
| `GET` | `/enrollments/course/:courseId` | no — documented in `docs/student_api.md` §6, **no constant and no caller** | — |
| `PATCH` | `/enrollments/:id` | no — documented (`status` ∈ `active｜completed｜cancelled｜refunded`), never called. There is **no self-service cancel UI** | — |
| `POST` | `/enrollments/intent` | yes — checkout only, see `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) | `ManualCheckoutCubit` (the live manual bank-QR path — the one the website builds) and `CheckoutCubit` (the eSewa path, out of scope) |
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

## 3. `GET /enrollments/history` — request, envelope, real response

### Request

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

### Response envelope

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

### Real response body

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

### Failure modes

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

## 4. `EnrollmentModel` — complete field tables

`EnrollmentModel.fromJson` is hand-written and deliberately defensive: the
`progress` field is an object on `/enrollments/history` but may still be a bare
number elsewhere, and `course` may be trimmed or entirely absent.

### Top level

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

### `accessType` — wire values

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

### `status` — wire values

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

### `EnrollmentProgress` (the `progress` object)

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

#### The scalar fallback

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

### The embedded course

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

## 5. Values the client derives from an enrolment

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

## 6. The My Learning screen, top to bottom

Shell: `BaseScaffoldWrapper` with `onPullToRefresh: cubit.load` and
`extendBehindNavBar: true`. The wrapper supplies the safe area and the **only**
horizontal screen padding (16 px each side) — do not add your own. Because it
extends behind the floating nav pill, every scrollable inside adds
`16 + safeAreaBottom` as bottom padding so the last card clears the pill.

### 6.1 Header (always rendered, in all states)

| Order | Element | Style |
|---|---|---|
| 1 | 16 px gap | — |
| 2 | `My Learning` | `headlineSmall` (18 sp, w700) overridden to **w800** |
| 3 | 4 px gap | — |
| 4 | `Track your progress and keep the streak alive` | `bodyMedium` (14 sp, w400, line-height 1.4), colour `onSurfaceVariant` (`#6A6F73`) |
| 5 | 24 px gap | — |
| 6 | the body, in an `Expanded` | cross-faded — see 6.6 |

The header is outside the state switcher, so it never flickers.

### 6.2 Loading state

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

### 6.3 Error state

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

### 6.4 Empty state (zero enrolments)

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

### 6.5 Success state — the loaded list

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

### 6.6 The state switcher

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

### 6.7 The filter tabs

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

### 6.8 Per-filter empty state

When the overall list is non-empty but the active filter matches nothing:
a `PremiumEmptyView` inside a fixed **`SizedBox(height: 360)`**, with **no
action button**:

* icon `filter_list_off_rounded`
* title `Nothing in this tab yet`
* message `Switch filters or enroll in a course to see it here.`

The stats row and the filter tabs stay on screen above it — the point is that
you can flip straight to another tab.

### 6.9 `ContinueLearningCard` — anatomy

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

### 6.10 `EnrollmentCard` — anatomy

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

### 6.11 Shared card pieces (reused from the catalog)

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

## 7. `MyLearningCubit` — state machine, filters, refresh

### State

```
MyLearningState {
  status:       initial | loading | success | failure   (default: initial)
  enrollments:  List<EnrollmentModel>                    (default: [])
  filter:       all | inProgress | completed             (default: all)
  failure:      Failure?                                 (default: null)
}
```

### Transitions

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

## 8. Rating a finished enrolment

### Where the affordance appears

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

### What it opens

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

### The refresh callback

Each entry point passes an `onChanged` callback that runs **after** the sheet
closes and only when the review actually changed:

* My Learning passes `cubit.load` — the whole list re-fetches (the course's
  average moves, and the row may gain a rating).
* Course detail passes `detailCubit.retry` — the average, the histogram and the
  review list all move.

The callback is captured up front at the call site, because by the time it fires
the button's own context may be gone.

### Known hole

There is **no way to ask the backend "did I already review this?"** — no
`GET /courses/:id/reviews/mine`, and the course preview carries no `myReview`.
The scan in step 1 only sees **published** reviews, so a review the admin has
not published yet is invisible: the student is shown a blank form and the `POST`
comes back as a duplicate (`400`/`409`), which surfaces as the inline server
message. Verified in the code. See §19.

---

## 9. Wishlist endpoints — requests, responses, and the four shapes the parser accepts

`docs/student_api.md` §9 documents only three lines and one request body. The
response shapes below are what the client is built to survive, not a documented
contract — treat the field tables in §10 as the authority on *parsing*, and §19
as the list of things to pin down with the backend.

### 9.1 `GET /wishlists`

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

### 9.2 `POST /wishlists`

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

### 9.3 `DELETE /wishlists/:id`

```http
DELETE /wishlists/10 HTTP/1.1
Authorization: Bearer <session-token>
```

`:id` is the **wishlist entry id**. The response body is parsed by `(_) {}` —
i.e. **ignored entirely**; any 2xx is success, and the client never looks at
what comes back. A `204 No Content` is fine.

---

## 10. `WishlistItemModel` — field table and key precedence

```
WishlistItemModel { id: int, course: CourseModel }
```

`id` is the wishlist **entry** id (for `DELETE`); `course` is the saved course.
Because the response shape is undocumented, the parser handles **four** shapes.
Reproduce this precedence exactly if your backend is the same one.

### Resolving the course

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

### Resolving the entry id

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

### The four accepted shapes

| # | Shape | Example | Parses to |
|---|---|---|---|
| 1 | row wrapping an embedded course | `{ "id": 7, "courseId": 42, "course": { "id": 42, … } }` | entry `7`, course `42` |
| 2 | same, but the nested object is untyped (a cached / re-spread body) | `{ "id": 7, "course": <Map<dynamic,dynamic>> }` | entry `7`, course `42` — the nested value is matched as a **bare map**, not a typed one |
| 3 | flat course payload, no nested course, but a `courseId` | `{ "id": 7, "courseId": 42, "title": "Flutter" }` | entry `7`, course `42` |
| 4 | flat course payload carrying its own `wishlistId` | `{ "id": 42, "slug": …, "title": …, "wishlistId": 7 }` | entry `7`, course `42` |

All four are pinned by `test/wishlist_load_test.dart`.

### The `CourseModel` inside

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

## 11. `WishlistCubit` — the app-wide store, session binding, optimistic toggle, rollback

### Why it is a singleton

The hearts on every course card and the Wishlist tab read from **one** store, so
toggling a heart anywhere updates everywhere immediately. Registered as a lazy
singleton in DI; the shell and the course-detail screen both hand out the *same*
instance via `BlocProvider.value`. A per-page copy would leave the Home rail's
heart and the wishlist grid disagreeing.

On the web: one app-level store. Every card subscribes to a derived
`isWishlisted(courseId)` selector, not to the whole list, so saving one course
does not re-render every card (the app uses `context.select` for exactly this).

### State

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

### Loading is driven by the auth session, not by the widget tree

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

### `ensureLoaded()` vs `load()`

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

### `toggle(course)` — the optimistic path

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

## 12. The wishlist heart — where it appears, how it animates, the guest path

### Where it appears (exhaustively)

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

### Appearance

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

### Animation

A single `AnimationController`: duration **220 ms**, `lowerBound 0.85`,
`upperBound 1.0`, initial value `1.0`, driving a `ScaleTransition`. On tap it
runs `reverse()` (scale down to 0.85) and **then** `forward()` (back to 1.0) —
a quick squash-and-pop, ~440 ms end to end. The animation is fired
**unconditionally on tap**, before and independent of the request, so the heart
feels instant even if the write later fails and the fill reverts.

### The guest path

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

### Shared state across screens

Because all five call sites read the same singleton through a selector
(`isWishlisted(course.id)`), saving a course from the Home rail instantly fills
the heart on the course-detail page and adds a tile to the Wishlist tab without
any refetch. Removing it from the Wishlist grid empties the heart on Home.

There is one thing this does **not** do: removing the last item from the
wishlist grid does not re-run `load()`, so the grid's empty state appears from
the optimistic local list. Correct, and much faster than a refetch.

---

## 13. The Wishlist screen, top to bottom

Shell: `BaseScaffoldWrapper` with `onPullToRefresh: cubit.load` and
`extendBehindNavBar: true`. Same 16 px screen padding rule as My Learning.

### 13.1 Header (always rendered, in all states)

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

### 13.2 States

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

### 13.3 Grid geometry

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

### 13.4 `WishlistCourseCard` — anatomy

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

### 13.5 Interactions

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

## 14. Certificates — what exists today, and what the web should build

### 14.1 What exists in the app today: nothing user-facing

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

### 14.2 The endpoints, as documented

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

### 14.3 Payloads — UNVERIFIED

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

### 14.4 How a website should surface certificates — a recommendation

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

## 15. Permissions and gating matrix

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

### The two gate screens, verbatim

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

## 16. Design tokens used by these surfaces

Never hardcode these; they come from the theme. The app currently forces **light
mode**, so the light values are what ship.

### Spacing (the only scale)

`xs 4` · `sm 8` · `md 16` · `lg 24` · `xl 32`

### Radii (the only two knobs)

`radius = 4` (interactive surfaces) · `radiusImage = 0` (media). Derived values
used here: `radius + 2 = 6` (stat tile, level badge), `radius + 4 = 8`
(enrolment card, wishlist card, filter-tab container), `radius + 8 = 12` (the
continue-learning hero). Pills that read as capsules use a literal **20** (the
access badge, the count pill, the overlay chips).

### Colours (light)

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

### Typography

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

### Motion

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

## 17. Copy index — every user-visible string on these surfaces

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

## 18. Traps checklist — do not "fix" these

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

## 19. Backend gaps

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

## 20. Recommendations for the web build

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
    student has: an "Enrol now" action on a wishlist tile — leading into the
    manual bank-QR checkout, the website's only payment method — and a price-drop
    or "class starts in 3 days" note, are web-only wins. Neither surface has any
    purchase gating today — a wishlist is not a purchase — so nothing has to be
    unwound first.

---

## 21. UNVERIFIED items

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
