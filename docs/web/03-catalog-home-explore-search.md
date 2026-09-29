# Catalog — Home, Explore, Search, Categories, Instructors

**Scope.** This chapter specifies the entire *browse* surface of Course Fisher: the
Home dashboard, the Explore tab, the course Search screen, categories, the course
card/list components every surface shares, and the instructor profile page. It
covers every HTTP call these surfaces make (`GET /courses`, `GET /courses/recommended`,
`GET /categories`, `GET /banners`, `GET /instructors/:id`), the complete `CourseModel`
field set with every accepted JSON alias, the per-section state machines, the exact
copy strings, spacing and colours, and the backend gaps that currently hide parts of
the UI. Course **detail** (`GET /courses/:id/preview`, modules, bundles, reviews),
**enrollment/checkout**, **wishlist**, **My Learning** and **advertisements** are
peers of this chapter and are only cross-referenced here. Everything needed to
rebuild these screens on the web is restated in full below; file paths appear only in
parentheses as provenance. Anything the repository does not answer is marked
`UNVERIFIED`.

## Contents

1. Surfaces, routes and ownership
2. Endpoint inventory — catalogue
3. Endpoint reference — requests and responses
4. Envelopes, pagination, errors and timeouts
5. CourseModel — the complete field table
6. Derived values computed on the client
7. Supporting models
8. Card anatomy
9. Home page composition, in order
10. Home vertical-space rules (two rules, both load-bearing)
11. Home state machine, caching and refresh
12. Explore tab
13. Search screen
14. Instructor profile
15. Permissions, gating and guest behaviour
16. Design tokens used by this surface
17. Traps checklist — do not "fix" these
18. Backend gaps
19. Notes for the web build

---

## 1. Surfaces, routes and ownership

The mobile app hosts five bottom-tab branches in one stateful shell, each keeping its
own navigation stack and scroll position. Two of them belong to this chapter.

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

## 2. Endpoint inventory — catalogue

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

## 3. Endpoint reference — requests and responses

### 3.1 `GET /courses` — browse / search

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

### 3.2 `GET /courses/recommended`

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

### 3.3 "Featured courses" — client-side filter, no server filter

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

### 3.4 `GET /categories`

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

### 3.5 `GET /banners`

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

### 3.6 `GET /instructors/:id`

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

## 4. Envelopes, pagination, errors and timeouts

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

## 5. CourseModel — the complete field table

This is the single most important table in the spec set: every browse surface, the
wishlist, My Learning and course detail all render this one model. Aliases are listed in
the order they are tried. "List" means the field arrives on `/courses` and
`/courses/recommended`; "Detail" means it only arrives on `GET /courses/:id/preview`
(specified in the course-detail doc) — the web build should nevertheless accept all of
them everywhere, exactly as the app does.

### 5.1 Core identity and content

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

### 5.2 Prices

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

### 5.3 Class schedule — `startHour` / `endHour`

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

### 5.4 Cohort dates and course length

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

### 5.5 Detail-oriented fields (nullable; each hides its own section)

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

## 6. Derived values computed on the client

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

## 7. Supporting models

### 7.1 `CategoryModel`

| Field | Key | Type | Default |
|---|---|---|---|
| `id` | `id` | int | `0` |
| `slug` | `slug` | String | `''` |
| `title` | `title` | String | `''` |
| `description` | `description` | String? | null — never rendered by any catalog surface |

Used as the Home filter chips, the Explore "Browse categories" rows, the nested
`course.category`, and the interests picker on the preferences screen.

### 7.2 `TeacherModel` — the lightweight instructor embedded in course payloads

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

### 7.3 `InstructorModel`

Fields and aliases are in §3.6. Two behaviours belong to the model rather than the
screen:

* `initials` — uppercase first letters of the first two whitespace-separated name parts
  (`"Hitesh Choudhary"` → `HC`); `?` when the name is blank. Used for the avatar
  fallback.
* `hasProfile` — true when there is more than a bare id + name (any of headline, bio,
  rating, reviewsCount, studentsCount, coursesCount, or a non-empty course list). The
  course-detail page uses it to decide whether "View profile" is worth offering.
* `mergedWith(other)` — the asymmetric merge specified in §14.

### 7.4 `CourseSectionSummary` / `CourseLessonSummary` (detail-only, summarised here)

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

### 7.5 `HomeData` — the dashboard aggregate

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

## 8. Card anatomy

Three card layouts share one set of meta elements. Every measurement below is a logical
pixel at a 375 pt-wide design width (the app's design size is 375 × 812 and scales
type with the viewport; the web can treat these as CSS px at ~375 px and scale up).

### 8.1 Shared meta elements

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

### 8.2 Why the course length shares the byline row

`CourseByline` puts the instructor name and `durationLabel` on **one** row: name in an
`Expanded` (1 line, ellipsis, `bodySmall` grey `#6A6F73`), then an 8 px gap, then the
duration as a 12 px calendar glyph + 3 px + `bodySmall` **w600** grey. If there is no
teacher, the left side becomes a spacer so the duration stays right-aligned; if both are
missing the row collapses entirely.

This is deliberate: these cards sit in rails and grid cells that are as tall as their
tallest card, and giving the length a line of its own pushed the price out of the bottom
of the card. The length is a useful fact, not a headline, which is why it is quiet grey
meta text rather than a badge.

### 8.3 `CourseCard` — the rail card (Recommended, Popular, and the wishlist grid)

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

### 8.4 `FeaturedCourseCard` — the large-photo rail card

Fixed width **300**, otherwise identical in structure with three differences: badges sit
at `(8,8)`, the title is `titleMedium` (15 px) **w800** at line-height 1.2, and the
schedule gap is 6 instead of 5. The whole card is an ink-well with radius 4. Measured
heights: **290 px** live, **334 px** at its tallest.

### 8.5 `CourseListTile` — the vertical row (Search results, instructor "My courses", course detail, related courses)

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

### 8.6 `CourseRail` — the horizontal rail container

A horizontally scrolling row whose height is **exactly its tallest child**. Children are
top-aligned (`align-items: flex-start`) so a card with less to say sits at the top of the
rail next to a taller one and every thumbnail stays on one line. Gap between cards: 16.
It builds all of its children eagerly (no virtualisation) — deliberate, because a rail
holds one section's courses and anything longer belongs behind "See all".

---

## 9. Home page composition, in order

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

### 9.1 Welcome header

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

### 9.2 Search entry (Home)

A tappable field, not a real input: white surface, 1.4 px `#D1D7DC` border, radius 4,
padding 16 × 13, a 22 px search glyph in `#1C1D1F`, 8 px gap, the placeholder
**`Search for courses`** in `bodyMedium` grey. Tapping pushes the search screen, which
autofocuses its own input.

### 9.3 Category chips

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

### 9.4 Banner carousel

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

### 9.5 Loading skeleton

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

## 10. Home vertical-space rules (two rules, both load-bearing)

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

## 11. Home state machine, caching and refresh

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

## 12. Explore tab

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

## 13. Search screen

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

## 14. Instructor profile

Route `/instructors/:id`, reached from "View profile" in a course-detail page's
Instructors section. An empty/missing path id renders the router's generic
`Not found` page (app bar `Not found`, body `Page not found`).

### 14.1 The seed-plus-merge pattern — the important part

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

### 14.2 Load state machine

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

### 14.3 Layout and copy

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

## 15. Permissions, gating and guest behaviour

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
| Any login-only *screen* (My Learning, Wishlist, Profile) | Yes | a full-screen gate: lock glyph, title **`Sign in to continue`**, a per-screen message, and a **`Log in`** button. Not part of this chapter. |

Auth-flow note for the web: the app enters login by **replacing** the stack rather than
pushing, because a pushed login page is stranded on top after the redirect moves the user
into the app. The web equivalent is a redirect with a `returnTo`, not a modal over the
catalog.

---

## 16. Design tokens used by this surface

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

## 17. Traps checklist — do not "fix" these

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

## 18. Backend gaps

Fields and endpoints the backend does not currently provide, and exactly what each one
hides. Everything here is verified against the client code; where the live payload was
the evidence, that is stated.

### 18.1 Missing on the list endpoints

| Missing | Effect | Ask |
|---|---|---|
| `startHour` / `endHour` (and their aliases) are **not in the documented list shape** for `/courses`, `/courses/recommended`, `/wishlist`, `/enrollments` | the schedule pill — shown on **every** card in the app — silently disappears on any surface fed by a list endpoint | send the pair on the list endpoints, not just detail. The same pair already drives `class_reminder` notifications |
| `durationValue` / `durationUnit` are **null on every live course** | the course-length meta text falls back to the `startTime`/`endTime` span, which is what actually renders today; a course with neither shows nothing | populate the explicit pair — it is what the instructor advertised, and it takes precedence |
| `avgRating` is **null across the live catalogue** (no course has ratings yet) | the entire rating row is absent from every card, which is why the live rails measure 208 / 290 instead of 252 / 334 | nothing to fix; just do not size layouts for the rating row |
| `createdAt` is sent but **never parsed or displayed** by the client | no "new" badge, no date sort | — |
| Pagination metadata (`page`, `limit`, `hasMore`) is sent and **discarded** | no pagination anywhere | the web build should use it (§19) |

### 18.2 Missing endpoints

| Missing | Effect |
|---|---|
| **No trending/top-searches endpoint** | Explore's 12 "Top searches" keywords are hardcoded in the client (§12) |
| **No instructor list endpoint** (`GET /instructors` does not exist) | there is no instructor directory; instructors are reachable only from a course |
| **No `myReview` on the course preview, and no `GET /courses/:id/reviews/mine`** | out of scope here, but it is the reason the review flow has to scan the review list; see the reviews/course-detail doc |
| `GET /categories/:id` and `GET /banners/:id` exist but have **no caller** | no category landing page and no banner detail page exist in the app |

### 18.3 `GET /instructors/:id` is identity-blind

Verified live: the response carries `headline`, `bio`, `rating`, `reviewsCount`,
`studentsCount`, `coursesCount`, `courses[]` and **no `id`, `name` or `image`**. This
forces the seed-plus-merge design in §14 and leaves a deep link with no photo at all
(identity then comes from `courses[0].teacher`, which has a name but no image on this
endpoint).

**Ask the backend to send `id`, `name` and `image` on `GET /instructors/:id`.** That
turns the seed back into a pure speed optimisation.

### 18.4 Detail fields the browse surface also accepts but never receives

Every field in §5.5 is nullable and its section hides when absent. The ones the backend
still does not send at all — `subtitle` (under any of its six aliases), `ratingsCount`,
`studentsCount`, `updatedAt`, `language`, `captions`, `discountEndsAt`,
`whatYouWillLearn`, `requirements`, `lecturesCount`, `totalDurationMinutes`,
`articlesCount`, `resourcesCount`, `hasCertificate`, rich `instructors[]`,
`ratingDistribution` — are specified in the course-detail doc, which owns those sections.
They are listed here only so a web implementer reading the field table knows which
columns will be empty in practice.

### 18.5 Unverified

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

## 19. Notes for the web build

Everything above describes the app. These are the deltas the website needs — flagged as
recommendations, not as existing behaviour.

**The web sells; the iOS app cannot.** Apple's guideline 3.1.1 blocks the app's
QR/manual-payment mechanism, so the catalog on the web is the top of the *only*
functioning purchase funnel. Card and detail CTAs should therefore lead to a real
checkout rather than the app's blocked path. The purchase flow itself is specified in the
enrollment/payments chapter; what this chapter owes it is that **every card is a link to a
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
