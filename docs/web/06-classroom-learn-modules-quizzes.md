# The Classroom: Learn Screen, Modules, Quizzes, Assignments, Attendance

## Scope

This chapter specifies **the classroom** — the screen an enrolled student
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

Sibling chapters in `docs/web/`: `01-architecture-and-api-foundation.md`
(Architecture & API Foundation — envelope, errors, auth headers),
`04-course-detail-and-curriculum.md` (Course Detail — the pre-enrolment page and
its `myEnrollmentStatus` gate),
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments — the
checkout in full; **the website's checkout is manual bank-QR only**, and eSewa is
recorded there as out-of-scope reference),
`08-community-forum-and-chat.md` (Community & Chat — the two FAB destinations
from this screen), `09-notifications.md` (Notifications — the deep links that
open this screen).

## Contents

1. [Implementation matrix — what exists, what does not](#1-implementation-matrix--what-exists-what-does-not)
2. [Route, entry points and access control](#2-route-entry-points-and-access-control)
3. [Endpoint inventory](#3-endpoint-inventory)
4. [Load order and the request fan-out](#4-load-order-and-the-request-fan-out)
5. [`LearnCubit` state machine](#5-learncubit-state-machine)
6. [The modules feed — `GET /courses/:courseId/modules`](#6-the-modules-feed--get-coursescourseidmodules)
7. [Module detail — `GET /courses/:courseId/modules/:moduleId` and the merge rules](#7-module-detail--get-coursescourseidmodulesmoduleid-and-the-merge-rules)
8. [Which day opens — the auto-selection algorithm](#8-which-day-opens--the-auto-selection-algorithm)
9. [The day strip](#9-the-day-strip)
10. [The class hero card](#10-the-class-hero-card)
11. [The class countdown](#11-the-class-countdown)
12. [Slot cards and `POST .../respond`](#12-slot-cards-and-post-respond)
13. [The payment slot and in-classroom checkout](#13-the-payment-slot-and-in-classroom-checkout)
14. [Locked classes and the unlock path — bundles](#14-locked-classes-and-the-unlock-path--bundles)
15. [Per-module content — `ModuleContentCubit`](#15-per-module-content--modulecontentcubit)
16. [Notes](#16-notes)
17. [Resources](#17-resources)
18. [Announcements](#18-announcements)
19. [Assignments and submissions](#19-assignments-and-submissions)
20. [Progress](#20-progress)
21. [Course Content mode — the curriculum](#21-course-content-mode--the-curriculum)
22. [The "Course content" picker sheet](#22-the-course-content-picker-sheet)
23. [Media playback](#23-media-playback)
24. [HTML rendering](#24-html-rendering)
25. [Quizzes — not implemented](#25-quizzes--not-implemented)
26. [Live classes, sessions and attendance — not implemented](#26-live-classes-sessions-and-attendance--not-implemented)
27. [Q&A `/questions` — not implemented](#27-qa-questions--not-implemented)
28. [Lesson progress — not implemented](#28-lesson-progress--not-implemented)
29. [Layout, spacing and motion tokens](#29-layout-spacing-and-motion-tokens)
30. [Complete copy inventory](#30-complete-copy-inventory)
31. [Edge cases and traps the web build must obey](#31-edge-cases-and-traps-the-web-build-must-obey)
32. [Backend gaps](#32-backend-gaps)

---

## 1. Implementation matrix — what exists, what does not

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

## 2. Route, entry points and access control

### Route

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

### Entry points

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

### Access control — exactly what each visitor sees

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

### The two peer destinations

A floating pill docks two actions bottom-right, 56×56 each with a 1px ×
24px divider between them, lifted `16px` clear of the bottom edge:

| Icon | Tooltip | Destination |
|---|---|---|
| `forum_outlined` | `Discussions` | `/courses/{courseId}/forum` (route name `course-forum`), course title as `extra` |
| `chat_bubble_outline_rounded` | `Course chat` | `/courses/{courseId}/chat` (route name `course-chat`), course title as `extra` |

Both are peers of the classroom, not children — see
`08-community-forum-and-chat.md` (Community & Chat). They are one `Material`
rather than two FABs (two FABs
on one route collide on hero tags).

---

## 3. Endpoint inventory

Base URL `https://api.coursefisher.com`. Every endpoint below requires the
session bearer token (`Authorization: Bearer <token>`); none is public.
`Content-Type: application/json`. Client timeouts: **connect 3 min, receive
3 min** (`AppConfig`), which is generous by design — Nepali mobile networks.

### Implemented and called by the classroom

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

### Declared in the app but never called

`GET /courses/:courseId/quizzes`, `GET /quizzes/:id`,
`POST /quizzes/:id/attempts`, `GET /courses/:courseId/questions`,
`GET /questions/:id`, `POST /questions/:id/answers`, `PATCH|DELETE /answers/:id`,
`GET /courses/:courseId/sessions`, `GET /sessions/:id`,
`GET /courses/:courseId/attendance/me`,
`PUT /lessons/:lessonId/progress`, `GET /certificates`,
`GET /certificates/verify/:uid`.

See §§25–28 for their documented contracts.

### Response envelope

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

### Error handling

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

## 4. Load order and the request fan-out

On mount the classroom creates **four** independent state containers:

1. `LearnCubit` — created and `load(courseId, courseTitle, initialModuleId)`
   called immediately.
2. `ModuleContentCubit` — created idle; driven by the selection.
3. `ManualCheckoutCubit` — manual bank-QR checkout. **This is the live one, and
   the one the website builds.**
4. `CheckoutCubit` — eSewa checkout, currently unreachable by tap (see §13) and
   **out of scope for the website**.

### `LearnCubit.load` — five requests, fully concurrent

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

### The selection → content cascade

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

### Skeleton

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

### Refresh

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

## 5. `LearnCubit` state machine

### Status

```
LearnStatus = loading | success | failure
```

There is no `idle` — the cubit is constructed at `loading` and `load()` is
called synchronously on creation.

### State shape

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

### Derived getters (reimplement these exactly)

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

### Commands

| Command | Effect |
|---|---|
| `load(courseId, {courseTitle, initialModuleId})` | §4 |
| `selectModule(moduleId)` | sets `selectedModuleId`, forces `mode = liveClasses`, then fires the detail fetch (skipped if locked) |
| `selectLesson(sectionId, lessonId)` | sets both ids and `mode = courseContent` (unreachable today) |
| `setMode(mode)` | sets `mode` (unreachable today) |
| `submitAssignment(assignmentId, notes) → Future<bool>` | `POST` endpoint 13; on success folds the returned submission into `submissionsByAssignmentId`. Returns `true`/`false` — **no optimistic update, no rollback**: the map changes only after the server confirms. |
| `respondToOffer(moduleId, {choiceId}) → Future<Failure?>` | `POST` endpoint 3; on success sets `hasResponded = true` on that module locally. Returns `null` on success, the `Failure` otherwise. Again **not optimistic** — the card flips only after the POST returns. |
| `retry()` | re-runs `load` with the stored `courseId` and current `courseTitle`; drops `initialModuleId` |

### Two `copyWith` quirks to be aware of (and to fix, not copy)

`LearnState.copyWith` uses `x ?? this.x` for **every** field, including the
nullable ones. Therefore:

- `failure` can never be **cleared** by a `copyWith` — once set it persists.
  In practice this is harmless because the failure path always emits a fresh
  `LearnState(...)` rather than a `copyWith`.
- `selectedModuleId` can never be set back to `null`. Same mitigation.

A web implementation with explicit "clear" semantics is strictly better; just
make sure the *observable* behaviour matches (failure and selection are only
ever reset by a full reload).

### `safeEmit`

Every emit after an `await` goes through a guard that drops the emit if the
container has been disposed. Reimplement as an "is this component still
mounted / is this request still the current one" check; without it, navigating
away mid-load throws.

---

## 6. The modules feed — `GET /courses/:courseId/modules`

The single most important endpoint in the classroom. **Enrolled students only**
(`403` otherwise). Returns every *published* module the caller may see, already
in display order.

### Request

```http
GET /courses/12/modules
Authorization: Bearer <token>
```

No query parameters are sent. (The backend note describes no filters here
either.)

### Response — realistic example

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

### Field table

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

### Sorting

```
if (any module has a non-null `order`) sort ascending by (order ?? 0)
else keep API order untouched
```

The conditional is load-bearing: the current `/modules` response **stops
sending `order`**, and sorting an all-zero key is not stable in Dart, so an
unconditional sort visibly shuffles the feed between rebuilds. Copy the
condition.

### `type` — the five slot kinds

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

### Tab labels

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

### Status / lock derivations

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

## 7. Module detail — `GET /courses/:courseId/modules/:moduleId` and the merge rules

### Why it exists

The list payload is **trimmed**: no `joinClassUrl`, no `recordedClassUrl`, no
schedule, and for slot cards often no `offerData` and no `description`. Every
one of those lives only on the single-module endpoint. So the classroom fetches
detail for whatever module is selected.

### When it fires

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

### Request / response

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

### The merge — never replace the row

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

### `offerData` — one shape, five dresses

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

## 8. Which day opens — the auto-selection algorithm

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

### Step 2, "the day to open"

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

### Course Content selection (vestigial)

Alongside the module pick, `load` also computes the first `(sectionId,
lessonId)` pair: the first section that has lessons, and its first lesson;
falling back to `(sections.first.id, null)`. Stored but unreachable (§21).

---

## 9. The day strip

Rendered **only when `dayStripModules.length > 1`** — a single-day cohort gets
no strip at all. It is a horizontally scrollable tab bar, left-aligned,
`8px` top padding, `10px` bottom, with a `0.5px` bottom hairline in
`outlineVariant`. Horizontal padding `12px` (= `16 − 4`), per-tab label padding
`4px` each side.

Selection lives on the cubit, not on the tab controller: tapping a chip calls
`selectModule(id)` and the controller follows the state. This keeps the strip
in step with the picker sheet and the auto-pick.

### Chip geometry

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

### Status colour and glyph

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

### Fill, edge and label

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

### The heartbeat

`isOpenToday && !isSlot` wraps the chip's **glyph** (never the chip body — that
would strobe the whole header) in a soft pulse: opacity `1.0 → 0.2`,
`620 ms` per half-cycle, `easeInOut`, reversing forever. It **stops entirely
under the OS "reduce motion" setting** (the widget reads the accessibility flag
on every build, so it also reacts to the flag flipping while on screen).

Everything else holds perfectly still — including a locked class on its own
day.

### No shared indicator

There is no tab-bar underline or pill indicator. A single indicator can draw
only one shape, and slot chips are square while day chips are pills, so **each
chip paints its own selected fill**. The label colour animates with the fill
over the same 200 ms (a glyph that flipped to white instantly over a
still-pinking chip is the flicker this avoids).

### Notices are not in the strip

`type: "notification"` modules are filtered out of the strip and rendered
instead as full cards **pinned above the class hero**, inside the scrolling
header, ahead of everything else. Rationale: "the teacher is absent today" is
worthless if the student has to find it between D4 and D5. They scroll away
with the header rather than pinning, so they never cost the notes list a row.

---

## 10. The class hero card

### Page composition (live-classes mode, a class selected)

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

### Hero card chrome

- padding `16px` all round
- background: a diagonal gradient of `primary` at `alpha 0.08` → `alpha 0.02`
  (top-left → bottom-right)
- border `1px` `primary` at `alpha 0.16`, corner radius **12px** (`radius + 8`)
- swapped through the 350 ms cross-fader keyed on the module id, so changing
  day animates
- outer padding `16px` L/R, `16px` top, `4px` bottom

### Row 1 — day badge + status badge (a wrapping row, 8px gap, 4px run gap)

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

### Row 2 — title

`module.title`, max **2 lines**, ellipsis, weight 800, line-height 1.25.

### Row 3 — the class time panel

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

### Row 4 — the brief

`module.description`, HTML-stripped, max **2 lines**, ellipsis,
`onSurfaceVariant`, line-height 1.45, `8px` above. Hidden when blank.

### Row 5 — the one action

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

### The note panel's shape

Deliberately the same footprint as the button it replaces — `16px` padding,
`surface` at `alpha 0.75`, radius `8px`, `1px` `outlineVariant` border, a
34×34 circular grey glyph holder (`onSurfaceVariant` at `alpha 0.08`, 18px
glyph), `16px` gap, then title (weight 700) over a 2px gap and caption
(`onSurfaceVariant`, line-height 1.35). Without it the card collapses into a
stray grey sentence when a link is missing.

### The app-bar progress strip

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

## 11. The class countdown

A live pill that appears **only for a deadline that falls on today's local
date**. On any other day a ticking number says nothing a date does not.

### Timing logic, exactly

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

### Ticker discipline (copy this)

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

### Appearance

`8px` left margin, `8px`/`3px` padding, radius `8px`, background = tint at
`alpha 0.10`. Tint: **error red** while the class is running (`live: true`),
**brand pink** before it starts. Glyph 13px — `sensors_rounded` when live,
`timer_outlined` before — then `5px` and the label (`labelSmall`, weight 800,
tinted).

Sized to its content and nothing more, so a caller can drop it into a row and
get an empty slot back on the days it has nothing to say.

### It does **not** use `startHour` / `endHour`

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

## 12. Slot cards and `POST .../respond`

When the selected tab is a slot card (`type != "regular"`), the whole body
below the day strip is replaced by a single scrollable card, padded `16px`,
entering with a fade+slide. The four sub-tabs are **not** rendered, and **no
per-module content is fetched**.

A `payment` card gets its own layout (§13). The other three share one card.

### Slot card anatomy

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

### Slot body, decided in this order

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

### The choice list (a poll)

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

### `POST /courses/:courseId/modules/:moduleId/respond`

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

### On success / failure

- success → the module's `hasResponded` flips to `true` **locally** (no
  refetch), the picked row stays highlighted, and a snackbar says
  `You're in — we'll be in touch about this.`
- failure → the picked highlight is **not** applied, and the failure's own
  `message` is shown as an error snackbar

Only `offer` accepts a response. `payment`, `notification` and `ad` are
one-way; the app never calls `respond` for them and passes no responder
callback at all, so the code path cannot fire.

---

## 13. The payment slot and in-classroom checkout

A `type: "payment"` module is a paywall, and it is drawn as a **checkout
step**, not as another promo card with a link on it. It is the one slot type
asking for money, and the classroom already owns the checkout flow.

### The problem it solves

A payment card **carries no price of its own**. It says *that* the way on costs
money; the course's installment ladder says *what*. So the section leads with
the module's own pitch, then states the exact thing being bought — which
installment, how many classes, how much — and ends in one button.

### Layout, top to bottom

1. **Hero media** — same rules as a slot card (`videoUrl` wins over `image`,
   both 16:9, clipped to radius `8px`), `16px` gap after. A paywall that came
   with a pitch video plays it.
2. Type tag row: `payments_rounded` glyph 13px in `primary`, `5px`,
   `PAYMENT` in `primary`, weight 800, letter-spacing 0.8
3. `4px`, the module `title` (weight 800, line-height 1.25)
4. `4px`, the HTML-stripped `description` in `onSurfaceVariant`,
   line-height 1.45 (hidden when blank)
5. `16px`, then **either** the price panel **or** the paid-up panel

### Price panel — when `nextPayableBundle != null`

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
  (The eSewa wording — `Pay with eSewa or by QR. …` — is commented out, and
  would only be restored in lockstep with re-enabling the gateway row. **The
  website keeps the QR-only wording**, since manual bank-QR is its only method.)

The CTA is **absent entirely** (`onPay == null`) when there is nothing to
sell — rather than sitting there flat.

### Paid-up panel — when `nextPayableBundle == null`

Success-green at `alpha 0.08`, radius `8px`, `1px` green at `alpha 0.35`,
`16px` padding, a 22px `verified_rounded` glyph, `16px` gap, then:

| `hasLockedClasses` | Title | Caption |
|---|---|---|
| `true` | `Payment received` | `Access can take a moment to land — pull to refresh if a class is still shut.` |
| `false` | `You're all paid up` | `Every class in this course is yours.` |

Telling these apart matters: only one of them is worth waiting on. Note
`hasLockedClasses` counts **non-slot** modules only — a locked *ad* card must
not make the panel claim access is still landing.

### Which bundle is being sold

`nextPayableBundle` = **the lowest `order` among the bundles the student does
not own**, not merely the next one the API happened to list. Pinned by a test
that serves them out of order with the paid-for rung in the middle.

### The gate — read this before implementing the web CTA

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

### Opening the sheet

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
**manual bank-QR** — the eSewa row is commented out of the sheet, so
`_PaymentMethod.esewa` is currently unreachable, though the whole eSewa code
path is intact behind it. Full contract in
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §7.
**On the website manual bank-QR is the only method**, so there is no method
chooser to render here — only the installment ladder and the coupon field.

### Reacting to checkout — the classroom's listeners

The classroom does **not navigate** on a completed payment. The student is
already inside the course; what changed is which classes are theirs. So every
terminal state reloads the player in place.

**Manual bank-QR (`ManualCheckoutCubit`) — the live path, and the one the
website builds:**

| Status | Action |
|---|---|
| `awaitingProof` | **if the platform can sell**, open the QR + upload surface. This single branch covers both a fresh order and a **resumed** one. |
| `submitted` | `LearnCubit.retry()` and message `Payment proof submitted! An admin will review it shortly.` |
| `enrolled` | `LearnCubit.retry()` + the confetti dialog (the free short-circuit) |
| `failure` | error message (fallback `Something went wrong`) |
| `idle`, `processing`, `submittingProof` | nothing |

Note what is *not* here: no `paymentPending`, no `paymentFailed`, no "check
again". A manual order settles when staff act, and the classroom finds out by
reloading — `LearnCubit.retry()` re-reads the modules and their `isUnlocked`
flags. Build that, not a poll.

**eSewa (`CheckoutCubit`) — documented app behaviour, unreachable by tap, and
out of scope for the website:**

| Status | Action |
|---|---|
| `enrolled`, `unlocked` | `LearnCubit.retry()` **and** a confetti success dialog: title `Payment successful 🎉`, message `Your classes are unlocked and ready to go.`, CTA label `Back to class` |
| `paymentPending` | snackbar with the cubit's `message` (fallback `Payment is still processing.`) and a trailing action **`Check again`** → `confirmPayment()` |
| `paymentFailed` | snackbar with `message` (fallback `Payment failed.`) and a trailing action **`Retry`** → `retryPayment()` |
| `failure` | error snackbar with the failure's display message (fallback `Something went wrong`) |
| `idle`, `processing`, `verifying`, `awaitingGateway` | nothing — the cubit opens the native sheet itself on `awaitingGateway`; the rest are transient |

### The resumed manual order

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

## 14. Locked classes and the unlock path — bundles

### `GET /courses/:courseId/modules/bundles`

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

### How the classroom uses them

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

## 15. Per-module content — `ModuleContentCubit`

One container holding **one module's** Notes / Resources / Assignments /
Announcements (+ its progress). It is a **single slot describing one module**,
which constrains how it may be used (see the note at the end).

### Status

```
ModuleContentStatus = idle | loading | success | failure
```

`failure` means *everything the module hangs off of* failed to load — i.e. the
requests themselves failed. It does **not** mean the module is empty. An empty
module is a `success` with empty lists.

### State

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

### Commands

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

### The sub-tab bar

Four fixed tabs, **centre-aligned**, horizontally scrollable, `16px` label
padding each side, `0.5px` `outlineVariant` bottom hairline, `surface`
background (it pins over a scrolling list, so it must be opaque). Selected
label `primary` weight 700; unselected `onSurfaceVariant` weight 600. The
indicator is a **label-width underline**, `2.5px` thick in `primary`, radius
`4px`, inset `2px` from the bottom — not the app's global full-tab pill, which
clips on the last item when the bar scrolls. Pinned height = `kTextTabBarHeight`
(48px), fixed (min == max) so it pins rather than collapsing.

Tab order is always `Notes · Resources · Assignments · Announcements`.

### Tab body states

| `status` | Body |
|---|---|
| `idle` or `loading` | the tab skeleton: three `76px` shimmer cards, `8px` apart, inset `24 / 16 / 24 / 32` |
| `failure` | a centred panel: `cloud_off_rounded` 32px in `onSurfaceVariant`, `8px`, `Couldn't load this class's materials.` centred in `onSurfaceVariant`, `8px`, an **outlined** `Retry` button → `load(moduleId, force: true)` |
| `success` | the four lists |

Note `failure` replaces **all four tabs at once**, not one — it means the
module's whole content fan-out failed.

### Empty text — three different messages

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

## 16. Notes

### `GET /modules/:moduleId/notes`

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

### Tile

`surfaceContainerLow` background, radius `8px`, `1px` `outlineVariant` at
`alpha 0.6`, `16px` padding, `8px` bottom margin, full width.

Row 1: `sticky_note_2_outlined` 18px in `primary`, `8px`, then the title.
Then `8px` and the stripped content. Then `4px` and the file rows.

### The attachment row (shared by notes and assignments)

A tappable row, `4px` vertical padding: `attach_file_rounded` 16px in
`primary`, `4px`, the file's display name (1 line, ellipsis, `primary`,
weight 600), then `open_in_new_rounded` 14px in `primary` on the right.

Tap → open the file URL **externally** (new tab on the web). On failure:
snackbar `Couldn't open this file` in error style.

### `FileRef`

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

## 17. Resources

### `GET /modules/:moduleId/resources`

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

### Tile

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

## 18. Announcements

### `GET /modules/:moduleId/announcements`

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

### Tile

`surfaceContainerLow`, radius `8px`, `1px` `outlineVariant` at `alpha 0.6`,
`16px` padding, `8px` bottom margin.

Title → 2px → date → `8px` → stripped content → `4px` → the link row:
`link_rounded` 16px in `primary`, `4px`, `Open link` in `primary` weight 700.
Tap opens externally; on failure snackbar `Couldn't open the link` in error
style.

There is no per-announcement read state and no ordering field.

---

## 19. Assignments and submissions

### `GET /modules/:moduleId/assignments`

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

### `GET /courses/:courseId/module-assignments/submissions/mine`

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

### Assignment tile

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

### The submit sheet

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

### `POST /module-assignments/:assignmentId/submissions`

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

### Resubmission rules, restated

- always allowed, at any status, before or after the due date
- the form pre-fills with the previous `notes`, so the student edits rather
  than retypes
- a resubmission clears the graded panel implicitly, because the returned
  submission comes back `submitted` (no score, no feedback)

---

## 20. Progress

### `GET /courses/:courseId/progress` — the only progress actually shown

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

### `GET /modules/:moduleId/progress/me` — fetched, never shown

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

### There is no progress *reporting* at all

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

## 21. Course Content mode — the curriculum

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

### `GET /courses/:courseId/curriculum`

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

## 22. The "Course content" picker sheet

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

### Live-classes list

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

### Curriculum list

Section headers (`24 / 16 / 24 / 4`, `labelLarge` weight 800 in
`onSurfaceVariant`) each followed by their lessons as the same row widget:
leading icon `lock_outline_rounded` (`onSurfaceVariant`) or
`play_circle_outline_rounded` (`primary`) at 20px, title, subtitle
`Free preview` when `isPlayablePreview`, no trailing badge. Tap →
`selectLesson(sectionId, lessonId)` then close.

### The item header (Course-Content mode only)

Above the body, inset `24 / 16 / 24 / 8`, keyed to the selection so it
cross-fades:

- title: the lesson's, falling back to `Select a lesson` (in live-classes mode
  it would be the module's, falling back to `Select a class`)
- `4px`, then `Free preview` in `primary` weight 700 when the lesson is a
  playable preview
- `8px`, then the stripped `description`, max **3** lines, ellipsis,
  `onSurfaceVariant`, line-height 1.4

---

## 23. Media playback

Three and only three kinds of URL, dispatched by **inspecting the URL**, never
by a type field.

### URL classification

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

### The dispatcher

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

### The full-screen player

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

### Why the raw embed is not used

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

### The inline 16:9 player (header slot)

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

### Video thumbnails (slot cards and the payment slot)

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

### Downloads

**There is no download anywhere in the classroom.** Every file — note
attachment, resource, assignment brief — is *opened externally*, i.e. handed to
the OS/browser, which then decides whether to preview or download it. No
progress UI, no offline cache, no "saved for offline" state.

A web build gets this for free with `target="_blank" rel="noopener"` (or a
`download` attribute, which is a deliberate change of behaviour).

### The in-app browser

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

### `openExternalUrl` semantics (reimplement exactly)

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

## 24. HTML rendering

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

## 25. Quizzes — not implemented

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

## 26. Live classes, sessions and attendance — not implemented

### What the app actually does about live classes

Everything — the join link, the schedule, the countdown, the recording — comes
from the **module** payload described in §§6–11. There is **no** session
object, no roster, no attendance record, and no check-in anywhere in the app.

### The three unused endpoints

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

### Relationship to modules — an open design question

A `sessions` row and a `regular` module both look like "one occurrence of a
class", and the app uses only the latter. Whether they are the same rows under
two names, whether attendance is keyed by session id or module id, and whether
`progress.completedModules` is in fact driven by attendance — all
**UNVERIFIED**. Resolve this with the backend before building an attendance
view on the web, or you will build a second, disagreeing notion of "a class".

---

## 27. Q&A `/questions` — not implemented

`docs/student_api.md` §7 documents a full question/answer tree. **The app
implements none of it** — `courseQuestions`, `question`, `questionAnswers` and
`answer` are called by nothing.

The shipped discussion surface is the **course forum**, a *different* API:
`/courses/:courseId/forum/threads`, `/forum/threads/:id`,
`/forum/threads/:id/posts`, `/forum/posts/:id`, plus vote and report
endpoints — reached from the classroom's `Discussions` FAB. That is specified
in `08-community-forum-and-chat.md` (Community & Chat). The classroom's only
other peer is the course chat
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

## 28. Lesson progress — not implemented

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

## 29. Layout, spacing and motion tokens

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

### Motion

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

### Reference viewport

The app is designed at **375 × 812 @1x** and scales from there; the progress
strip's ellipsis rule (§10) is calibrated against the 343pt of usable width
that leaves.

---

## 30. Complete copy inventory

Every user-visible string in the classroom, verbatim. Placeholders in braces.

### Chrome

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

### Day strip / picker badges

`Locked` · `Live now` · `Completed` · `Today` · `Scheduled` ·
`Offer` · `Payment` · `Notice` · `Ad` · `Info` · `D1`…`Dn` ·
`Free preview`

### Hero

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

### Tabs and lists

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

### Submit sheet

| String |
|---|
| `Your submission` (field label) |
| `Link to your work, e.g. a repo or doc URL` (placeholder) |
| `Submit` |
| `Add a note or link before submitting` (error) |
| `Assignment submitted!` |
| `Could not submit. Please try again.` (error) |

### Slot cards

| String |
|---|
| `OFFER` · `PAYMENT` · `NOTICE` · `AD` · `INFO` |
| `Unlocks with your enrollment` |
| `Unlock` · `Continue` · `Learn more` · `Open` · `I'm interested` |
| `Response recorded` |
| `You're in — we'll be in touch about this.` |

### Payment slot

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

### Checkout outcomes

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

### Failure snackbars

| String |
|---|
| `Couldn't open the live class` |
| `Couldn't open this recording` |
| `Couldn't open this file` |
| `Couldn't open this resource` |
| `Couldn't open the link` |
| `Couldn't open this link` |
| `Couldn't open this video` |

### Media chrome

| String |
|---|
| `Watch on Google Drive` / `Watch this recording` + `Opens outside the app` |
| `Close` · `Open in YouTube` · `Open in Google Drive` (tooltips) |
| `This video couldn't be played here` + `Open externally` |
| `Couldn't load the page` · `Check your connection and try again, or open it in your browser.` · `Try again` · `Open in browser` |

### Screen-level failure

Title and message come from the failure mapper (§3): e.g. `No connection` /
`No internet connection. Please check your network.`, or `Session expired` /
`Your session has expired. Please sign in again.`, plus a `Try again` button.

---

## 31. Edge cases and traps the web build must obey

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

## 32. Backend gaps

Gaps that affect the classroom specifically. Everything here is verified
against the parsers.

### Undocumented but load-bearing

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

### Fields the backend documents but the app does not parse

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

### Fields the app parses but never uses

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

### Fields the app reads that the backend does not document

13. **`offerData.videoUrl`** — the app turns a slot card's hero into a video
    player when present, but `IOfferData` in the backend note lists only
    `ctaUrl`, `image`, `layout`, `choices`. Add it to the documented shape (or
    confirm it is real; it is used in production by the payment slot too).

### Missing endpoints / capabilities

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

### Client-side bugs to fix rather than port

22. The "no modules **and** no curriculum sections, both succeeding" branch in
    `LearnCubit.load` performs an invalid cast and throws (§4). Emit a proper
    empty state.
23. `LearnState.copyWith` cannot clear `failure` or `selectedModuleId` (§5).
24. The picker sheet reads `startTime` where the hero reads `startsAt` (§22,
    trap 40).
25. `course_detail_screen.dart.part` is orphaned, uncompiled dead code whose
    `onSubmit` wiring does not type-check. Delete it rather than reviving it.
