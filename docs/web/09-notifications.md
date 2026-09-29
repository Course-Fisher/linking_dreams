# Notifications: List, Filters, Preferences, Live Stream, Push, Deep Links

## Scope

This chapter specifies the **entire notification subsystem**: the ten
`/notifications/*` endpoints, the full notification-type catalogue with its
icons/colours/targets, the server-computed `target` object and the complete
target→route mapping the app navigates on (including the two genuinely tricky
cases — the `transaction` target's candidate-id ambiguity and
`transaction_completed` naming a *course* while announcing an *order*), the SSE
live feed with its exact frame format and reconnect schedule, the four push
preference switches and what each actually silences, the FCM device-token
lifecycle, and every screen: the notifications list, its filter bar and filter
sheet, the bell badge, and the notification settings screen.

Everything below is derived from the Flutter app's code plus
`docs/notifications_mobile.md`, `docs/notifications_backend_contract.md` and
`docs/student_api.md`. File paths appear only as provenance in parentheses; all
behaviour, field names, copy strings, numbers and enum spellings are restated in
full so this chapter stands alone. Where the repo does not answer a question it
is marked **UNVERIFIED** rather than guessed.

**Checkout relevance.** Two notification types land on payment screens
(`transaction_initiated`, `transaction_completed`) and two on refund outcomes
(`refund_approved`, `refund_rejected`). The website ships **manual bank-QR
checkout only**, so those notifications are what tells a student their
manually-approved payment finally went through — the web build's polling/live
substitute for "a human approved my proof". Section 11 spells out which half
applies. No gateway-redirect route is invented here.

Siblings you will need: `01-architecture-and-api-foundation.md` (HTTP client,
bearer-token handling, the `Result`/`Failure` taxonomy, paginated envelopes, DI
lifetimes), `02-auth-and-account.md` (session, guest mode, login gates, the
Profile menu), `04-course-detail-and-curriculum.md` (course detail, the
destination of most notifications), `05-enrollment-payments-transactions-refunds.md`
(the transaction screens every `transaction` target opens, and the
`?courseId=` recovery on them), `06-classroom-learn-modules-quizzes.md` (the
course player that `module`/`lesson`/`assignment` targets open, and the
`?moduleId=` preselect), `07-my-learning-wishlist-certificates.md` (My
Learning, the `certificate` target's fallback).

## Contents

1. Surfaces, routes and ownership
2. Endpoint inventory — defined vs. actually called
3. Auth, base URL and request conventions
4. `GET /notifications` — query parameters, envelope, real response
5. `NotificationModel` — complete field table and absent-field behaviour
6. The notification type catalogue — all 39 values
7. Categories and `GET /notifications/filters`
8. The `target` object and the target-type vocabulary
9. Deep links — the complete target→route resolution table
10. The `transaction_completed` override, the candidate id, and `?courseId=`
11. `linkingdreams://` URLs — parsing, both schemes, and the web equivalent
12. `GET /notifications/:id`
13. Read state — `GET /notifications/unread`, `PATCH /:id/read`, `PATCH /read-all`
14. `GET /notifications/stream` — SSE frame format, events, backoff, merge, de-dup
15. `GET` / `PATCH /notifications/preferences`
16. Device tokens — `POST` / `DELETE /notifications/device-tokens`
17. Push (FCM) — token lifecycle, three delivery states, the resume retry
18. `NotificationCubit` — the app-wide state machine
19. `NotificationPreferencesCubit` — state machine
20. The notifications list screen, top to bottom
21. The filter bar and the filter sheet
22. The bell and its badge
23. The notification settings screen
24. Permissions and gating matrix
25. Design tokens used by these surfaces
26. Copy index — every user-visible string
27. Traps checklist — do not "fix" these
28. **The web build** — what a browser can and cannot do here
29. Backend gaps
30. UNVERIFIED items

---

## 1. Surfaces, routes and ownership

| Surface | Route name | Route path | Screen | Cubit | DI lifetime |
|---|---|---|---|---|---|
| Notifications list | `notifications` | `/notifications` | `NotificationsScreen` | `NotificationCubit` | cubit: **lazy singleton** (app-wide) |
| Notification settings | `notification-settings` | `/profile/notifications` | `NotificationSettingsScreen` | `NotificationPreferencesCubit` | cubit: **factory** (new per mount) |
| Bell + unread badge | — (widget) | rendered in the Home header | `NotificationBell` | reads `NotificationCubit` off the locator | — |

Services (all lazy singletons): `NotificationService` → `NotificationServiceImpl(ApiClient)`,
`NotificationStreamService` → `NotificationStreamServiceImpl(ApiClient)`,
`PushService` → `FirebasePushService()`
(provenance: `lib/core/di/service_locator.dart`).

**Why `NotificationCubit` is a singleton, and why it matters on the web too.**
The bell badge (Home header) and the list must never disagree: marking one row
read on the list has to drop the badge in the same frame, and an SSE arrival has
to bump both. The cubit also *owns the session* — the SSE socket and the
device token belong to the signed-in session, not to a screen. One session, one
stream, one device token. On the web this is a single app-wide store (Redux
slice / Zustand store / React context), never per-route state.

**Route placement.** `/notifications` and `/profile/notifications` live
*outside* the tab shell: the bell, a push tap and the Profile menu all push them
on top of whatever tab is showing (`lib/config/router/app_router.dart`). Neither
is redirect-guarded — a guest can reach `/notifications`, and the **screen**
shows the sign-in gate (§24). On the web, both should be ordinary top-level
routes reachable while signed out, rendering the gate rather than bouncing to
login.

Entry points into `/notifications`:

- the bell in the Home header (`NotificationBell`, hidden entirely for guests);
- a tapped push notification with **no** destination (`_PushTapListener`
  fallback);
- deliberate navigation.

Entry points into `/profile/notifications`:

- Profile → Settings → **Notifications** (subtitle "Choose what gets pushed to
  this device");
- the ⚙ (`settings_outlined`) action in the notifications list app bar, tooltip
  "Notification settings".

---

## 2. Endpoint inventory — defined vs. actually called

All ten paths are declared in `lib/core/network/api_endpoints.dart`. "Called"
means some code path in the shipped app actually issues the request.

| # | Method | Path | Called by the app? | Purpose |
|---|---|---|---|---|
| 1 | `GET` | `/notifications` | ✅ constantly | The list. Source of truth. |
| 2 | `GET` | `/notifications/unread` | ✅ after every list load | `{ unreadCount }` for the badge. |
| 3 | `GET` | `/notifications/:id` | ❌ **implemented, never called** | One notification. `404` if not the caller's. |
| 4 | `PATCH` | `/notifications/:id/read` | ✅ | Mark one read; returns the updated row. |
| 5 | `PATCH` | `/notifications/read-all` | ✅ | Mark every one of the caller's read. |
| 6 | `GET` | `/notifications/filters` | ✅ once per session | Advisory chip set for the filter UI. |
| 7 | `GET` | `/notifications/preferences` | ✅ on settings open | The four push switches. |
| 8 | `PATCH` | `/notifications/preferences` | ✅ per toggle | Partial update. |
| 9 | `POST` | `/notifications/device-tokens` | ✅ on session start / token rotation | Register this device for push. |
| 10 | `DELETE` | `/notifications/device-tokens/:token` | ✅ on explicit sign-out | Unregister this device. |
| 11 | `GET` | `/notifications/stream` | ✅ held open for the session | SSE live feed. |

> **Methods: PATCH, not POST.** The read endpoints are `PATCH /notifications/:id/read`
> and `PATCH /notifications/read-all` — verified in
> `NotificationServiceImpl` (`_apiClient.patch(...)`) and in both
> `docs/student_api.md` §10 and `docs/notifications_mobile.md` §4. If any
> internal note says `POST`, it is wrong. Send `PATCH`.

Admin routes (`POST /notifications`, `POST /notifications/broadcast`,
`PATCH /notifications/:id`, `DELETE /notifications/:id`) exist server-side and
are **deliberately absent** from the client surface. Do not build them into the
student website.

`GET /notifications/:id` is implemented in the service layer
(`fetchNotification(int id)`) and faked in tests, but **nothing in the UI calls
it**. A push carries `notificationId`, which would be the natural caller — the
app instead reconciles the whole list and routes by target. Keep the endpoint
available on the web (a `/notifications/:id` permalink page is a reasonable web
addition, see §28) but know the mobile app never proved it.

---

## 3. Auth, base URL and request conventions

- **Base URL**: `https://api.coursefisher.com` (`AppConfig.init()` in
  `lib/config/env/app_config.dart`). Notification paths carry **no `/api`
  prefix** — the full URL is `https://api.coursefisher.com/notifications`.
  (Only the Better Auth routes live under `/api/auth/...`.)
- **Every notification route requires a session.** The bearer token is attached
  by an interceptor as `Authorization: Bearer <token>` on every request,
  including the SSE one. The token is captured from the `set-auth-token`
  response header on auth calls and persisted (see
  `02-auth-and-account.md`).
- **Timeouts**: `connectTimeout` and `receiveTimeout` are both **3 minutes**
  app-wide. The SSE request overrides `receiveTimeout` to **zero (disabled)** —
  see §14.
- **Content type**: `application/json`; responses parsed as JSON — except the
  SSE request, which is read as a raw byte stream.
- **A 401 on any of these paths tears the session down app-wide.** The
  interceptor reports it, `AuthCubit` flips to signed-out, and
  `NotificationCubit` observes that and ends its own session (§18). The web must
  do the same: one 401 → clear session → stop the stream → drop the badge.
- **List format for repeated params**: `?type=a&type=b` (Dio's default
  `ListFormat.multi`). Not `type[]=a`, not `type=a,b`.
- **Failures never throw into the UI.** Every call returns
  `Success(value)` or `ResultFailure(Failure)`; the `Failure` taxonomy
  (`network`, `timeout`, `server`, `validation`, `unauthorized`, `notFound`,
  `cancelled`, `cache`, `unknown`) each carry an `icon`, `title` and
  `displayMessage` the error view renders. See `01-architecture-and-api-foundation.md`.

---

## 4. `GET /notifications` — query parameters, envelope, real response

### Request

```http
GET /notifications?page=1&limit=20&isRead=false&category=commerce&type=enrollment&type=announcement
Authorization: Bearer <token>
```

Built by `NotificationQuery.toQueryParameters({page, limit})`
(`models/notification_query.dart`). Only non-empty values are sent:

| Param | Type | App value | Server default | Emitted when |
|---|---|---|---|---|
| `page` | number, 1-based | always | `1` | always |
| `limit` | number | **`20`** (`NotificationCubit._pageSize`) | `10` | always |
| `isRead` | boolean | `true` / `false` | — (all) | only when the read-state filter is not "All" |
| `category` | string | one of `commerce`, `content`, `account`, `review` | — | only when a category chip is on |
| `type` | string, **repeatable** | any `NotificationType` wire value | — | only when ≥1 type chip is on |

Semantics:

- `isRead` omitted ⇒ read and unread both returned.
- `category` **intersects** with `type` when both are present (it does not
  replace it). It is a *named bundle of types* resolved server-side; the client
  has no local mapping for it (this is why the SSE splice cannot evaluate it —
  §14).
- Ordering is **newest first**, server-side. The client relies on this: the
  date-group headers are emitted by walking the list in order and only inserting
  a header when the group changes (§20). An out-of-order page would produce
  repeated "TODAY" bands.
- There is **no search parameter** and no date-range parameter. Do not invent
  them.

### Response — the documented shape

```jsonc
// GET /notifications?page=1&limit=10
{
  "data": [
    {
      "id": 1042,
      "type": "class_reminder",
      "relatedId": 88,            // meaning depends on `type`; DISPLAY/LOG ONLY
      "message": "Your class \"Intro to Algebra\" starts in 60 minutes.",
      "imageUrl": null,           // optional thumbnail
      "isRead": false,
      "targetType": null,         // RAW COLUMN — almost always null. Never route on it.
      "targetCourseId": null,     // RAW COLUMN — ditto.
      "createdAt": "2026-08-16T09:00:00.000Z",
      "target": { "type": "module", "id": 88, "courseId": 12 },  // COMPUTED — route on THIS
      "deepLink": "linkingdreams://module/88?courseId=12"        // COMPUTED — for FCM consumers
    }
  ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

Note there is **no `total`**. Paging is driven by `hasMore` alone.

### Envelope tolerance — three accepted shapes

`NotificationPage.fromJson` (`models/notification_page.dart`) accepts all of
these, and the web parser should too (the backend has shipped more than one):

1. **A bare array** — `[ {...}, {...} ]` ⇒ `page = 1`,
   `limit = array.length`, `hasNextPage = false`.
2. **Top-level paging** (documented) — `{ data, page, limit, hasMore }`.
3. **Legacy nested paging** — `{ data, meta: { page, limit, hasNextPage } }`.

Resolution order for each field is `map[key] ?? meta[key]`, so a hybrid
response works. Then:

| Field | Source | Fallback |
|---|---|---|
| `items` | `data[]` (or the bare array) | `[]` |
| `page` | `page` | `1` |
| `limit` | `limit` | `data.length` |
| `hasNextPage` | `hasMore`, else `hasNextPage` | **`limit != null && data.length >= limit`** |

> **The `hasNextPage` inference is load-bearing.** With neither flag present, a
> *full* page implies there may be another. Defaulting to `false` would silently
> cap the list at page one — a bug that looks like "the backend only has 20
> notifications". Keep the inference.

---

## 5. `NotificationModel` — complete field table and absent-field behaviour

Parser: `NotificationModel.fromJson` (`models/notification_model.dart`). This is
the **user shape**, and it is byte-identical across `GET /notifications` rows,
`GET /notifications/:id`, and the SSE `event: notification` payload.

| JSON key | Type | Nullable | Parsed to | Absent / malformed ⇒ | UI use |
|---|---|---|---|---|---|
| `id` | number | no | `int id` | **`0`** (not an error — the row still renders) | list key, `PATCH /:id/read` |
| `type` | string | may be absent | `NotificationType type` + `String rawType` | `type = unknown`, `rawType = ''` | icon, tint, type label, filter round-trip |
| `relatedId` | number | yes | `int? relatedId` | `null` | **display/log only**, plus the one `transaction_completed` override (§10) |
| `message` | string | no | `String message` | **`''`** (row renders blank) | the row's primary line — the only text shown |
| `imageUrl` | string | yes | `String? imageUrl` | `null`; a whitespace-only string also becomes `null` | replaces the icon medallion with a circular thumbnail |
| `isRead` | boolean | no | `bool isRead` | **`false`** (assumed unread) | unread wash + weight + dot; swipe affordance |
| `createdAt` | ISO-8601 string | no | `DateTime createdAt` **converted to local time** | **`DateTime.now()`** | age label, date group |
| `target` | object | yes | `NotificationTarget? target` | `null` ⇒ no destination | **the only routing input** |
| `deepLink` | string | yes | `String? deepLink` (trimmed; empty ⇒ null) | `null` | **never routed on for in-app rows**; debug inspector + logs only |
| `targetType` | string | yes | **ignored entirely** | — | — |
| `targetCourseId` | number | yes | **ignored entirely** | — | — |

Derived getters:

- `hasTarget` ⇒ `target?.isResolvable ?? false`. "The server gave this a
  destination." **Not** the same as "the app can open it" — see `canOpen` in §9.
- `copyWith({bool? isRead})` is the **only** mutation. It carries `target`,
  `deepLink`, `rawType` and everything else through unchanged. This matters
  because `PATCH /:id/read` returns the *raw* row **without** `target`/`deepLink`
  — so the response is never used to replace the in-memory row; the optimistic
  `copyWith(isRead: true)` keeps the target it already had.

Two deliberate lenient choices to reproduce:

1. **A malformed or absent `createdAt` falls back to "now"** rather than
   dropping the row. One bad timestamp must not sink a whole page; the row still
   renders at the top of the newest-first list.
2. **An unrecognised `type` becomes `unknown`** rather than throwing, so a type
   the server adds after the client ships still renders — it just gets the
   generic bell icon and a de-underscored label. Routing is unaffected either
   way, because the destination comes from `target`, never from `type`.

### `targetType` / `targetCourseId` — the two fields you must ignore

These are the **raw database columns** on the notification row. They are `null`
for every type except `class_cancelled`. The effective target is computed by a
server-side fallback table and returned as the separate `target` object. Routing
on the raw columns gives you "no destination" for ~95% of notifications. They
appear in the app's debug log line only so a *mismatch* against the computed
`target` is visible.

---

## 6. The notification type catalogue — all 39 values

Wire values, and what the client does with each. Source of truth:
`models/notification_type.dart` (enum + `studentFacing` set),
`presentation/widgets/notification_visuals.dart` (icon + tint).

**Icon names are Material Symbols/Icons names** — map them to your own icon set;
the *grouping* is what matters. **Tint** is stated as a token: `primary` =
brand pink `#E91E64`; `success` = `#006C45` (light theme); `error` = the theme
error red; `ratingText` = `#B4690E` (deep amber); `ratingStar` = `#E59819`
(amber); `onSurfaceVariant` = muted grey.

The tint palette is intentional: **green = money arrived, red = money didn't or
a class is off, amber = pending money / a class alarm, gold = social activity,
grey = account chatter, pink = course progress and rewards.** A student
scanning a long list reads the colour before the text.

### 6a. Types a student account actually receives (23)

`NotificationType.studentFacing` — the set the filter sheet is allowed to offer,
so no chip can come back permanently empty.

| Wire `type` | Fires when | `target.type` (server) | Icon | Tint |
|---|---|---|---|---|
| `welcome` | Account created | `profile` | `waving_hand_rounded` | `onSurfaceVariant` |
| `enrollment` | Enrolled in a free course | `course` | `school_rounded` | `primary` |
| `transaction_initiated` | Paid checkout started | `transaction` | `hourglass_top_rounded` | `ratingText` (amber — pending) |
| `transaction_completed` | Payment confirmed **or rejected** | `course` (**app overrides → receipt**, §10) | `receipt_long_rounded` | `success` |
| `refund_approved` | Admin approved a refund | `transaction` | `price_check_rounded` | `success` |
| `refund_rejected` | Admin rejected a refund | `transaction` | `money_off_rounded` | `error` |
| `course_published` | An enrolled course was published | `course` | `play_circle_rounded` | `primary` |
| `course_unpublished` | An enrolled course was unpublished | `course` | `pause_circle_rounded` | `primary` |
| `course_completed` | Finished all content | `course` | `verified_rounded` | `primary` |
| `certificate_issued` | Certificate auto-generated | `certificate` | `workspace_premium_rounded` | `primary` |
| `quiz_passed` | Scored at/above the pass mark | `course` (**not** the quiz) | `quiz_rounded` | `primary` |
| `announcement` | Instructor posted a course/lesson announcement | `course` (`target.id` is the **course** id) | `campaign_rounded` | `primary` |
| `qa_answer` | Someone answered the student's question | `qa_question` | `forum_rounded` | `ratingStar` |
| `module_assignment` | New assignment in a live-class module | `assignment` | `assignment_rounded` | `primary` |
| `module_note` | Instructor posted a note to a module | `module` | `sticky_note_2_rounded` | `primary` |
| `module_resource` | Instructor posted a resource to a module | `module` | `folder_rounded` | `primary` |
| `module_announcement` | Instructor posted an announcement to a module | `module` | `campaign_rounded` | `primary` |
| `module_query` | Staff replied to the student's module query | `module` | `forum_rounded` | `ratingStar` |
| `forum_reply` | Someone replied to the student's thread/post | `forum_thread` | `chat_bubble_outline_rounded` | `ratingStar` |
| `class_reminder` | 60 min before / at the start of an enrolled live class | `course` (the recurring schedule, **not** one module) | `alarm_rounded` | `ratingText` |
| `class_cancelled` | A scheduled live class was cancelled | `module` (one `course_modules` row) | `event_busy_rounded` | `error` |
| `promotion` | Admin promotional/discount broadcast | `course` **if scoped to one course, else `null`** | `local_offer_rounded` | `primary` |
| `review` | **Manual admin send only** — no automatic trigger | `course` | `star_rounded` | `ratingStar` |

### 6b. Instructor / admin-only types (15) — handled but never expected

Listed so a stray one renders with a proper label and icon instead of "unknown".
They are **excluded from the filter sheet** (a chip for them could only ever
return an empty list). Route purely by their `target`, like anything else.

| Wire `type` | Icon | Tint |
|---|---|---|
| `refund_requested` | `assignment_return_rounded` | `ratingText` |
| `course_rejected` | `error_outline_rounded` | `error` |
| `course_review_reply` | `reviews_rounded` | `ratingStar` |
| `course_review_submitted` | `star_rounded` | `ratingStar` |
| `qa_question` | `help_outline_rounded` | `ratingStar` |
| `forum_thread` | `chat_bubble_outline_rounded` | `ratingStar` |
| `forum_reported` | `flag_rounded` | `onSurfaceVariant` |
| `forum_moderated` | `gavel_rounded` | `onSurfaceVariant` |
| `module_published` | `play_circle_rounded` | `primary` |
| `module_assignment_submitted` | `assignment_rounded` | `primary` |
| `offer_responded` | `local_offer_rounded` | `primary` |
| `student_checked_in` | `how_to_reg_rounded` | `onSurfaceVariant` |
| `instructor_application` | `badge_rounded` | `onSurfaceVariant` |
| `instructor_approved` | `badge_rounded` | `onSurfaceVariant` |
| `payout_released` | `account_balance_wallet_rounded` | `success` |

### 6c. `unknown` — the 39th value

Not a wire value the server sends; the client's parse result for anything it
doesn't recognise. Icon `notifications_rounded`, tint `onSurfaceVariant`.

### 6d. The default label, when the server gives you none

`GET /notifications/filters` may supply labels. When it doesn't, the client
derives one from the wire value: **split on `_`, capitalise the first word only,
join with spaces.** So:

| Wire | Derived label |
|---|---|
| `certificate_issued` | `Certificate issued` |
| `transaction_completed` | `Transaction completed` |
| `module_announcement` | `Module announcement` |
| `qa_answer` | `Qa answer` |

Yes, `Qa answer` is what the algorithm produces — reproduce it rather than
special-casing, so labels match between the chip, the active-filter pill and the
row's type line. (Prefer the server's label when `/filters` returns one.)

For a type the client does **not** recognise, the row's type line instead shows
`rawType` with underscores replaced by spaces (e.g. `some future type`), and
falls back to the literal string **`Notification`** when `rawType` is empty.

---

## 7. Categories and `GET /notifications/filters`

### The four categories

`NotificationCategory` (`models/notification_type.dart`). These are the only
values `?category=` accepts; a server-suggested category outside this set is
**dropped from the UI** because the API would reject it.

| Wire | Label shown |
|---|---|
| `commerce` | `Commerce` |
| `content` | `Content` |
| `account` | `Account` |
| `review` | `Reviews` |

> Which types each category contains is **not known client-side** — it is a
> server-side bundle. This is a real constraint with a real consequence: the
> live SSE splice cannot evaluate a category filter locally (§14).
> **UNVERIFIED:** the exact type→category membership. Ask the backend to publish
> it (see §29).

### `GET /notifications/filters`

```http
GET /notifications/filters
Authorization: Bearer <token>
```

```jsonc
// The shape the app was written against
{
  "categories": ["commerce", "content", "account"],
  "types": ["enrollment", "announcement", "certificate_issued"]
}
```

**Advisory only.** It never hides anything from the list; it only saves the
client hardcoding the chip set. The parser
(`models/notification_filters.dart`) is deliberately loose because the
endpoint's exact shape isn't pinned down by the docs. Each array element may be:

- **a bare string** — `"enrollment"` ⇒ `{ wire: "enrollment", label: <derived> }`;
  an empty string is dropped;
- **an object** — the wire value is read from the first present of
  **`value`, `key`, `type`, `category`, `id`, `name`**; the label from the first
  present of **`label`, `title`, `name`**. A missing/empty wire value drops the
  entry; a missing/empty label falls back to the derived label (§6d).

Anything that is neither a string nor an object is dropped. A non-object
response body yields empty lists.

**Failure and empty handling.** If the call fails, or returns empty lists, the
UI substitutes a local fallback: **the four categories above, and no types.**
The fallback is what a filter sheet with no server help looks like — category
chips only. The call's failure is **never surfaced to the user** (no snackbar, no
error state) and never retried within a session.

Client-side sanitisation after parsing (`NotificationFilterBar`):

- a category whose wire value is not one of the four is **dropped**;
- a type whose wire value parses to `unknown` is **dropped** (the chip would
  filter on a value the client can't match against arrivals).

If both lists end up empty, the **Filters button is not rendered at all** — only
the All/Unread/Read segmented control shows.

---

## 8. The `target` object and the target-type vocabulary

### The object

```jsonc
"target": { "type": "module", "id": 55, "courseId": 12 }   // or null
```

Parsed by `NotificationTarget.fromJson` (`models/notification_target.dart`):

| Key | Type | Required | Notes |
|---|---|---|---|
| `type` | string | **yes** | Missing or empty ⇒ the whole target parses to `null`. |
| `id` | number | mostly | Accepts a JSON number **or** a decimal string (FCM sends strings). |
| `courseId` | number | conditionally | Same numeric tolerance. Only `course` targets legitimately lack it. |

A non-object (or a `type`-less object) yields `null`, i.e. "no destination".

> **`target: null` must mean "no destination".** The backend contract requires
> `null` or an omitted field — **not** an empty object, and **not** a `target`
> with a `type` but no usable ids. And: **ids are positive integers. `0` is
> treated as a real id and will 404 on the destination screen.** Never use `0`
> as "absent"; omit the field.

### The nine target types (+ `unknown`)

| Wire | Means | Needs course context? |
|---|---|---|
| `course` | A course | no — its own `id` *is* the course |
| `module` | A live-class module | **yes** |
| `lesson` | A lesson | **yes** |
| `assignment` | An assignment | **yes** |
| `transaction` | An order / payment | no (`courseId` is always null here) |
| `certificate` | A certificate | optional |
| `qa_question` | A Q&A question | **yes** |
| `forum_thread` | A forum thread | no |
| `profile` | The caller's own profile | no — and needs **no id** |
| `unknown` | Anything this build doesn't recognise | — |

`needsCourseContext` is the set `{ module, lesson, assignment, qa_question }`.
Those screens **do not exist on their own** — the lesson player, the module
player and the assignment tabs all live inside the course shell — so without a
`courseId` there is nowhere to navigate, however well-formed the target is.
This is the #1 real-world failure and the exact bug that made announcement taps
do nothing.

### `isResolvable`

```
isResolvable == (type != unknown) && (id != null || type == profile)
```

"The server named a screen kind this build knows, and gave it an addressable
id." It is **not** the same as "the tap will go somewhere" — a
`{type: lesson, id: 301}` with no `courseId` is `isResolvable == true` but
unreachable. The question the UI actually asks is `canOpen` (§9).

### Backend self-check predicate

Reproduce this assertion server-side for every row returned (from
`docs/notifications_backend_contract.md` §6):

```
target == null
  OR (target.type == 'profile')
  OR (target.type == 'course'        AND target.id != null)
  OR (target.type == 'transaction'   AND target.id != null)
  OR (target.type == 'forum_thread'  AND target.id != null)
  OR (target.type == 'certificate')                     -- courseId optional
  OR (target.type IN ('module','assignment','lesson','qa_question')
        AND target.courseId != null)                    -- id also set for module
```

### Per-type contract — what `target.id` must contain

"REQUIRED" = the tap dead-ends without it. "unused today" = send it anyway; it
becomes load-bearing the day the dedicated screen ships, with no backend change.

| `type` | `target.type` | `target.id` must be | `target.courseId` |
|---|---|---|---|
| `welcome` | `profile` | not needed | — |
| `enrollment` | `course` | **course id — REQUIRED** | = `id` |
| `transaction_initiated` | `transaction` | **transaction id — REQUIRED** | null |
| `transaction_completed` | `course` | **course id — REQUIRED** | = `id` |
| `refund_approved` | `transaction` | **transaction id — REQUIRED** | null |
| `refund_rejected` | `transaction` | **transaction id — REQUIRED** | null |
| `course_published` / `course_unpublished` | `course` | **course id — REQUIRED** | = `id` |
| `course_completed` | `course` | **course id — REQUIRED** | = `id` |
| `certificate_issued` | `certificate` | certificate id (unused today) | course id when tied to one course, else null |
| `quiz_passed` | `course` | **course id — REQUIRED (not the quiz id)** | = `id` |
| `announcement` | `course` | **course id — REQUIRED (not the announcement id)** | = `id` |
| `promotion` (course-scoped) | `course` | **course id — REQUIRED** | = `id` |
| `promotion` (broadcast) | — | send `target: null` | — |
| `review` (manual admin send) | `course` | **course id — REQUIRED** | = `id` |
| `qa_answer` | `qa_question` | question id (unused today) | **course id — REQUIRED** |
| `module_assignment` | `assignment` | assignment id (unused today) | **course id — REQUIRED** |
| `module_note` | `module` | **module id** (preselects the class) | **course id — REQUIRED** |
| `module_resource` | `module` | **module id** | **course id — REQUIRED** |
| `module_announcement` | `module` | **module id** | **course id — REQUIRED** |
| `module_query` | `module` | **module id** | **course id — REQUIRED** |
| `forum_reply` | `forum_thread` | **thread id — REQUIRED** | course id (fallback if the thread is ever unroutable) |
| `class_reminder` | `course` | **course id — REQUIRED** | = `id` |
| `class_cancelled` | `module` | **module id** | **course id — REQUIRED** |

**Wrong id semantics is its own failure mode.** For a `module` target, `id` is
the **module id** — never the note/resource/announcement id that triggered the
notification. The client passes it as `?moduleId=` to preselect the live class;
a non-module id silently falls back to the first playable class (it "works", but
lands on the wrong class). Same family of mistake as sending the quiz id on
`quiz_passed`. **The target vocabulary names the destination screen's record,
not the triggering row.**

### Invariants across transports

The same `target` must be present, with identical semantics, on **all three read
transports**: each row of `GET /notifications`, `GET /notifications/:id`, and
the SSE `event: notification` payload. A stream row without `target` renders
with no destination until the next reconcile. For push, the equivalent fields
are `targetType` / `targetId` / `courseId` in the `data` block (§17).

`PATCH /notifications/:id/read` returning the raw row **without** `target` is
fine — the client never routes on that response.

---

## 9. Deep links — the complete target→route resolution table

One module owns this decision: `NotificationDeepLink`
(`presentation/notification_deep_link.dart`). It switches on **`target.type`
alone**, with exactly one type-driven exception (§10).

**Never re-derive a destination from `type` + `relatedId`.** The mapping is not
guessable and already drifted once server-side before being fixed centrally. The
proof cases:

- `quiz_passed` carries a **quiz** id in `relatedId`, and there is no quiz
  screen — its target is the **course**. Deriving from `type` + `relatedId` would
  open "course 555" where 555 is a quiz id.
- `transaction_completed` targets the **course**, while `transaction_initiated`
  targets the **transaction**. Same word in the type name, opposite targets.
- `announcement`'s `target.id` is the **course** id, not the announcement id.
- `class_reminder` targets the **course** even though the message reads like "a
  class" — reminders are scoped to the recurring schedule, not one session.
- `promotion` sometimes has no target at all and sometimes targets a course —
  entirely down to how the admin composed the broadcast.

### The resolution table

`_resolve(target, {type, relatedId})`. `id` = `target.id`,
`courseId` = `target.courseId`. "`go`" means *replace/switch to a shell branch*;
"`push`" means stack a route on top.

| `target.type` | Condition | Destination (route name) | Path | Query | Nav |
|---|---|---|---|---|---|
| `course` | `id ?? courseId` present | `course-detail` | `/courses/:id` | — | push |
| `course` | both absent | **nothing** (falls through to the list) | — | — | — |
| `module` | `courseId` present | `learn` | `/courses/:courseId/learn` | `moduleId=<id>` when `id != null` | push |
| `module` | `courseId` **absent** | **nothing** | — | — | — |
| `assignment` | `courseId` present | `learn` | `/courses/:courseId/learn` | — | push |
| `assignment` | `courseId` absent | **nothing** | — | — | — |
| `lesson` | `courseId` present | `learn` | `/courses/:courseId/learn` | — | push |
| `lesson` | `courseId` absent | **nothing** | — | — | — |
| `forum_thread` | `id` present | `forum-thread` | `/forum/threads/:id` | — | push |
| `forum_thread` | `id` absent, `courseId` present | `course-detail` | `/courses/:courseId` | — | push |
| `forum_thread` | both absent | **nothing** | — | — | — |
| `profile` | always (needs no id) | `profile` | `/profile` | — | **`go`** |
| `qa_question` | `courseId` present | `course-detail` | `/courses/:courseId` | — | push |
| `qa_question` | `courseId` absent | **nothing** | — | — | — |
| `certificate` | `courseId` present | `course-detail` | `/courses/:courseId` | — | push |
| `certificate` | `courseId` absent | `my-learning` | `/my-learning` | — | **`go`** |
| `transaction` | `id` present | `transaction-detail` | `/transactions/:id` | — | push |
| `transaction` | `id` absent, `courseId` present | `course-detail` | `/courses/:courseId` | — | push |
| `transaction` | both absent | **nothing** | — | — | — |
| `unknown` | `courseId` present | `course-detail` | `/courses/:courseId` | — | push |
| `unknown` | `courseId` absent | **nothing** | — | — | — |

Two design rules encoded there:

1. **A target that names a course always reaches at least the course.** Rather
   than dead-ending, anything with `courseId` degrades to course detail — the
   place where every one of these things is actually readable. Only a target with
   no course context at all resolves to nothing.
2. **`profile` and `my-learning` are shell branches, so they are `go`, not
   `push`.** Pushing one would stack a second copy of the whole tab shell on top
   of itself. On the web: navigate (replace the view), don't stack a modal route.

Why `qa_question`, `certificate`, `assignment` and `lesson` degrade: there is
**no Q&A thread screen, no certificate viewer, and no standalone lesson route**
in this build. A `lesson` target also carries no section id, which the lesson
route needs. Give them real routes as those screens ship; nothing else changes.

### `canOpen` — the chevron must never lie

```
canOpen(target) == (_resolve(target) != null)
```

The chevron on a list row is drawn from `canOpen`, and the tap routes through
the same `_resolve`. **If those two ever disagree, the user gets a chevron that
promises a screen and a tap that does nothing — which is exactly how
announcements broke.** Call one function for both.

Note `canOpen` is asked about the **target alone** (no `type`, no `relatedId`),
so a `transaction_completed` row's chevron reflects the *course* resolution
while the tap applies the override. Both are non-null, so the chevron is still
honest.

### `describe` — the plain-English verdict (the debug inspector)

`describe(target, {type, relatedId})` returns one of:

| Condition | Text |
|---|---|
| `target == null` | `No target — the server sent neither ``target`` nor ``deepLink``, so this notification has no destination. Tapping it only marks it read.` |
| resolvable | `Opens "<route-name>" {param: value, …}.` (params omitted when empty) |
| `target.type == unknown` | `Target type "<rawType>" is one this app build has no screen for, and it carries no courseId to fall back to.` |
| needs course context, no `courseId` | `Cannot open: a "<rawType>" target needs a courseId. Those screens only exist inside a course, so there is nowhere to navigate. The API should append "?courseId=" to this deep link.` |
| anything else unresolvable | `Cannot open: no screen exists for a "<rawType>" target and there is no courseId to fall back to.` |

This exists because "the tap did nothing" is otherwise unanswerable without
reading logs, and the answer is nearly always one missing field. In the mobile
app it is reached by **long-pressing a row in a debug build**, which opens a
dialog titled **"Notification payload"** with a monospace, selectable dump and
**Copy** / **Close** buttons — phrased so it can be pasted straight to whoever
owns the API. The dump is:

```
id:         1042
type:       class_reminder
relatedId:  88
deepLink:   linkingdreams://module/88?courseId=12

target.type:     module
target.id:       88
target.courseId: 12

Chevron shown: true

Opens "learn" {courseId: 12, moduleId: 88}.
```

(A `null` target prints `target:     — (absent)` instead of the three
`target.*` lines. Absent scalars print `— (absent)`.) **Build this on the web,
dev-only.** It is the cheapest possible bug report for a subsystem whose
failures are all one missing backend field.

### Every entry point returns a boolean

`open(row)`, `openPush(data)`, `openUrl(url)` and `openTarget(target)` all
return **whether they actually navigated**. `false` means *the caller falls back
to the notification list*. Keep that contract: it is what makes the push-tap
fallback correct.

Navigation goes through the **router directly, not through a component's
context**, so the same call works from a list tap *and* from a push tap that
arrives before any notification screen is mounted — including the tap that
launched the app from a terminated state.

---

## 10. The `transaction_completed` override, the candidate id, and `?courseId=`

This is the single place the client overrides the server's target, and the only
type-driven rule in the whole resolver. Understand it before touching it.

**The problem.** `transaction_completed`'s contract target is the **course**
(`{type: "course", id: <course id>, courseId: <course id>}`). But "your payment
went through" is a *receipt*, and the receipt screen — which links on to the
course anyway — is where a student looks for it. So the override fires. It is
checked **before** the target switch, which keeps that switch a pure
target→screen table.

**The complication: the order id is not in the payload.** `relatedId` is
documented as "meaning depends on type, display only", and for this type it has
been **observed carrying the course id** (`relatedId: 72` alongside
`target(course, id: 72, courseId: 72)`). So it is never trusted blindly as an
order id.

### The rule

Applies only when `type == transaction_completed` **and**
`target.type == course`. Let `course = target.courseId ?? target.id`; if that is
null, the override does not apply and the target switch runs normally.

| Payload | Destination | Path | Query | Why |
|---|---|---|---|---|
| `relatedId` absent, **or** `relatedId == course` | `transaction-for-course` | `/transactions/course/:courseId` | — | Indistinguishable from the course id, so it cannot be used as an order id. Route by course and let the screen find the order. |
| `relatedId` present and `!= course` | `transaction-detail` | `/transactions/:relatedId` | **`courseId=<course>`** | It can only be the order id — so use it, and pass the course along as the cross-check that catches it being something else entirely. |
| Push (its `data` block carries **no** `relatedId`) | `transaction-for-course` | `/transactions/course/:courseId` | — | Same lookup path. |

Either way **the destination exists before the tap**, so navigation stays
synchronous and the destination screen owns the loading and error states.

### What the destination screen does with `?courseId=`

(Provenance: `lib/feature/wallet/cubit/transaction_detail_cubit.dart`. Full
behaviour in `05-enrollment-payments-transactions-refunds.md`; the notification
half is here because the resolver is what creates the ambiguity.)

`load({transactionId, courseId})` treats `transactionId` as a **candidate**:

1. If `transactionId` is given, `GET /transactions/:id`.
2. Accept it **only if it belongs to `courseId`** — the match passes when the
   fetched order's `courseId` is null or equals the expected one. Otherwise it is
   rejected as "belongs to course X, not Y".
3. If there is no `courseId` to recover with, show the failure —
   `Payment not found.` when the fetch itself produced nothing.
4. Otherwise recover: **one server-filtered call** for the course's own order
   (the by-course endpoint), not a full transactions dump sifted client-side.
5. If that finds nothing, show the failure with the friendlier copy
   `No payment found for this course. It may have been removed.` — and the
   screen offers a **"View course"** button, which is where the old mapping went.
   **So this can degrade, but never dead-end.**

`refresh()` repeats whatever the screen was *addressed* with — a by-course
screen repeats the course lookup rather than silently switching to a by-id fetch
the caller never asked for.

**Untouched by the override:** `transaction_initiated`, `refund_approved` and
`refund_rejected`. They already arrive as `transaction` targets and route
straight through the switch. `enrollment` on the identical course-target shape
stays on the course. The override looks at exactly one `type`.

### The pinned test matrix — mirror these cases

From `test/notification_deep_link_test.dart`. Reproduce them as your own tests;
they are the regression net for this whole section.

| # | Input | Expected |
|---|---|---|
| 1 | `linking_dreams://module/88?courseId=12` | type `module`, id `88`, courseId `12`, resolvable |
| 2 | `linking_dreams://course/12` | type `course`, id `12`, **courseId null** |
| 3 | `linkingdreams://module/88?courseId=12` **and** the underscored spelling | both parse identically |
| 4 | `linking_dreams://qa_question/201?courseId=12` | type `qa_question` (underscored target types round-trip) |
| 5 | `linking_dreams://forum_thread/77?courseId=12` | type `forum_thread` |
| 6 | `linking_dreams://profile` | type `profile`, id **null**, **resolvable** |
| 7 | `linking_dreams://podcast/5` | type `unknown`, rawType `podcast`, **not** resolvable |
| 8 | `https://example.com/course/12`, `''`, `null` | all `null` |
| 9 | FCM block `{targetType: "module", targetId: "88", courseId: "12", deepLink: …}` | type `module`, id `88`, courseId `12` (strings parsed) |
| 10 | FCM block `{notificationId: "9", deepLink: "linking_dreams://certificate/9"}` | falls back to the URL → type `certificate`, id `9` |
| 11 | FCM block `{notificationId: "3", type: "welcome"}` | **null** target — the tap opens the list |
| 12 | Row `quiz_passed`, `relatedId: 555`, `target {course, 12, 12}` | target wins: course `12`. Deriving from type+relatedId would have opened "course 555" |
| 13 | Row `transaction_completed` `target {course,12,12}` vs. `transaction_initiated` `target {transaction,55}` | course vs. transaction — opposite targets, same word in the type |
| 14 | Row with **only** a `deepLink`, no `target` | `target == null`, `hasTarget == false`, `deepLink` **kept verbatim** for the inspector |
| 15 | Row with neither | `target == null`, `deepLink == null`, `hasTarget == false` ⇒ open the list |
| 16 | Row `type: "some_future_type"`, `target {course, 12}` | type `unknown`, rawType preserved, `hasTarget == true` |
| 17 | `copyWith(isRead: true)` on a row with a target | target survives the flip |
| 18 | `canOpen({lesson, id:301, courseId:12})` | **true** |
| 19 | `canOpen({lesson, id:301})`, `canOpen({assignment, id:14})` | **false** — no course context |
| 20 | `canOpen({<any of qa_question, transaction, module, podcast>, id:5, courseId:12})` | **true** for all four — a course is always reachable |
| 21 | `canOpen({profile})`, `canOpen({certificate, id:9})` | both **true** |
| 22 | `canOpen({transaction, id:55})` / `describe(...)` | true / contains `transaction-detail` |
| 23 | `canOpen({transaction})` (no id), `canOpen(null)` | **false** |
| 24 | `transaction_completed`, `relatedId: 72`, `target {course,72,72}` | resolves to `transaction-for-course` with `72` |
| 25 | `transaction_completed`, `relatedId: 55`, `target {course,12,12}` | resolves to `transaction-detail` with `55` **and** `12` |
| 26 | The same target asked **without** `type`/`relatedId` | plain `course-detail` — the override needs the type |
| 27 | `transaction_initiated` `relatedId:55` `target{transaction,55}` | `transaction-detail` (override untouched) |
| 28 | `enrollment` `relatedId:12` `target{course,12,12}` | `course-detail` (override untouched) |
| 29 | `promotion` with `target {course,12,12}` vs. `promotion` with no target | openable vs. not openable — both shapes legitimate |

---

## 11. `linkingdreams://` URLs — parsing, both schemes, and the web equivalent

### Two accepted spellings

```
scheme  (canonical)       linkingdreams
schemes (accepted)        ["linkingdreams", "linking_dreams"]
URL format               {scheme}://{targetType}/{targetId}?courseId={n}
```

Both are accepted because the docs have spelled it both ways across revisions
and the payment-return flow originally registered the underscored one. The
canonical spelling is the one **without** the underscore.

> **Why the underscore was dropped, and why the parser can't use a URL library.**
> RFC 3986 allows only letters, digits, `+`, `-` and `.` in a scheme. The
> underscore makes `linking_dreams://…` an **invalid URI**, so a standard URL
> parser returns null for every link minted that way. It is also why App Store
> Connect rejects an iOS upload claiming it: *"URL schemes need to begin with an
> alphabetic character, and be comprised of alphanumeric characters, the period,
> the hyphen or the plus sign only (RFC1738)."* Both platforms are lenient
> enough at *runtime*, which is why it worked as an app link right up until
> upload.

### The parsing algorithm (reproduce exactly)

`NotificationTarget.tryParseDeepLink(url)`:

1. `null` or blank after trimming ⇒ `null`.
2. Lowercase-compare the start against each accepted scheme and **strip the
   prefix by hand** — `"<scheme>://"` (remove `scheme.length + 3` chars) or
   `"<scheme>:"` (remove `scheme.length + 1`). Stop at the first match. This
   hand-stripping is what makes both spellings work regardless of what a URL
   library thinks.
3. Parse the **remainder** as a relative reference. Unparseable ⇒ `null`.
4. If the remainder **still carries a scheme**, it belongs to some other app ⇒
   `null`. (This is what rejects `https://example.com/course/12`.)
5. The target type is `uri.host` when non-empty, else the **first path
   segment** (removed from the list). Empty ⇒ `null`. A host only survives when
   the value arrived scheme-relative, e.g. `//module/88`.
6. `id` = `int.tryParse(<next path segment>)`, or `null` when there is none.
7. `courseId` = the `courseId` query parameter, numeric-coerced.

### Native registration (mobile only — context for the web)

- **iOS** claims `linkingdreams` **only** (`CFBundleURLTypes` in
  `ios/Runner/Info.plist`); the underscored spelling cannot be registered at all.
- **Android** claims **both** (`android:scheme="linkingdreams"` and
  `android:scheme="linking_dreams"` `VIEW` intent filters), since it is lenient
  about underscores and links already minted with one must still route.
- A dedicated test asserts every scheme in `Info.plist` matches
  `^[A-Za-z][A-Za-z0-9.+-]*$`, that iOS claims the canonical one, that Android's
  manifest claims both, and that the parser handles both — so the App Store
  rejection fails in seconds instead of after an archive upload.
- **Push taps do not use the URL scheme at all.** FCM hands the `data` block
  straight to the app, which is why in-app deep linking works with no
  URL-scheme plugin. The registration only matters for a `linkingdreams://` URL
  opened from *outside* the app (a link in an email, a link on the website). No
  payment flow produces such a URL: the manual bank-QR checkout has no gateway
  and no redirect at all.
- Reading an externally-opened custom-scheme URL *inside* Flutter would need an
  extra plugin, because the framework forwards only the path and query and the
  target type sits in the authority. `openUrl` is written and ready but is
  **never called by the shipped app**.

### On the web there is no custom scheme — there are URLs

A browser has no `linkingdreams://`. The web build's equivalents are ordinary
routes, and the mapping is mechanical:

| Deep link | Web URL |
|---|---|
| `linkingdreams://course/12` | `/courses/12` |
| `linkingdreams://module/88?courseId=12` | `/courses/12/learn?moduleId=88` |
| `linkingdreams://lesson/301?courseId=12` | `/courses/12/learn` |
| `linkingdreams://assignment/14?courseId=12` | `/courses/12/learn` |
| `linkingdreams://transaction/55` | `/transactions/55` |
| `linkingdreams://forum_thread/77` | `/forum/threads/77` |
| `linkingdreams://profile` | `/profile` |
| `linkingdreams://qa_question/201?courseId=12` | `/courses/12` |
| `linkingdreams://certificate/9` (no courseId) | `/my-learning` |

**Still implement the parser.** A web push notification's `data.deepLink` and an
email link will both carry the scheme form, and it is the documented fallback
when `targetType`/`targetId` are absent. Parse it, then translate to a web URL
through the table above. Do not build a second routing table — one function
takes a `{type, id, courseId}` and returns a web URL, and both the SSE/REST
`target` and the parsed `deepLink` feed into it.

---

## 12. `GET /notifications/:id`

```http
GET /notifications/1042
Authorization: Bearer <token>
```

Returns **one notification in the identical user shape** (§5). `404` when the
notification is not the caller's.

**Never called by the shipped app.** Its natural caller would be a push tap
(the payload carries `notificationId`), but the app reconciles the whole list
instead and routes by target — because a single fetch would tell it nothing the
list doesn't, and the list has to be refreshed anyway. Documented here because a
website has a use the app doesn't: a shareable/bookmarkable
`/notifications/1042` detail page, and a cheap way to rehydrate one row after a
service-worker push. **UNVERIFIED live** — no observed response is recorded in
the repo. If you build on it, verify it returns `target` and `deepLink` (the
contract says it must).

---

## 13. Read state — unread count, mark one, mark all

### `GET /notifications/unread`

```http
GET /notifications/unread
```

```json
{ "unreadCount": 3 }
```

Parsed as `json['unreadCount']` coerced to int, **defaulting to `0`** when the
key or the whole object is missing. A failure is swallowed — the badge simply
keeps its previous value, with no error surfaced.

**Why it is a separate call.** The badge counts **all** unread notifications
across the account, not just the ones on the loaded pages. Counting
`items.where(!isRead)` would undercount the moment there is more than one page.
Keep the count in its own state field, fetched independently.

Called after **every** successful or failed list refresh, and nowhere else.

### `PATCH /notifications/:id/read`

```http
PATCH /notifications/1042/read
Authorization: Bearer <token>
```

Returns the **updated notification row** — but note: the **raw** row, *without*
`target`/`deepLink`. The client parses it and then throws the result away; it
only confirms the optimistic flip, so the in-memory row keeps the target it
already had. **Do not replace your row object with this response** or you will
blank the destination and the chevron.

Optimistic flow (`NotificationCubit.markAsRead(id)`):

1. Find the row. **No-op if it isn't in the loaded list, or is already read.**
2. Emit immediately: that row `isRead: true`, and
   `unreadCount = (previous - 1).clamp(0, previous)` — clamped so a stale count
   can never go negative.
3. `PATCH`.
4. On success: nothing further.
5. On failure: **restore both** the previous `items` list and the previous
   `unreadCount`. **No message is shown** — a single failed mark-read is not
   worth a snackbar.

### `PATCH /notifications/read-all`

```http
PATCH /notifications/read-all
Authorization: Bearer <token>
```

```json
{ "success": true }
```

(The client parses nothing out of the body.) Clears the badge for the **whole
account**, not just the loaded pages.

Optimistic flow (`markAllAsRead()`):

1. **No-op** when not authenticated, when a mark-all is already in flight
   (`isMarkingAll`), or when `unreadCount == 0`.
2. Emit: `isMarkingAll: true`, every loaded row `isRead: true`,
   `unreadCount: 0`. The "Mark all read" button disables itself while
   `isMarkingAll`.
3. On success: clear `isMarkingAll`. **Then, if the active filter is "Unread
   only", re-fetch page 1** — that list is empty by definition now, and the
   screen must show its empty state instead of stale rows.
4. On failure: clear `isMarkingAll`, restore the previous `items` **and**
   `unreadCount`, and surface the one-shot message
   **"Couldn't mark everything as read"** as an error snackbar.

### Interactions that mark a row read

| Interaction | Effect |
|---|---|
| **Tap a row** | Marks it read **and** follows its target. A row with no destination just marks itself read — the user is already looking at the list it would fall back to. |
| **Swipe right-to-left** on an unread row | Marks it read **in place**. The row is never removed. |
| **"Mark all read"** in the app bar | `PATCH /read-all`, shown only while `unreadCount > 0`. |

> The swipe gesture uses a dismissible whose confirm always returns "no" — it
> exists purely for the drag affordance, because *removing* the row would hide a
> notification the user still wants to see. Read rows get no swipe affordance at
> all.

---

## 14. `GET /notifications/stream` — SSE frame format, events, backoff, merge, de-dup

```http
GET /notifications/stream
Authorization: Bearer <token>
Accept: text/event-stream
Cache-Control: no-cache
```

Scoped to the signed-in caller. Held open for the whole session.

Client request options (`NotificationStreamServiceImpl`):

- response read as a **raw byte stream**, not JSON;
- `Accept: text/event-stream`;
- `Cache-Control: no-cache` — a buffering proxy would defeat the entire point of
  an event stream;
- **`receiveTimeout` disabled (set to zero)**. The app-wide 3-minute receive
  timeout would kill an SSE socket that is *idle by design* between heartbeats.
  This override is for this one request only.
- A `null` body is treated as a connection failure (`empty SSE body`).

### The two event names

| `event:` | `data:` | Handling |
|---|---|---|
| `notification` | one notification in the **user shape** (§5) | Parsed and surfaced to the store — badge bumps, list splices. |
| `heartbeat` | **empty**, every **25 s** | **Swallowed.** It exists only to hold the socket open. |

Dispatch rule, precisely: a frame is processed **only** when
`event == "notification"` **and** `data` is non-empty. Everything else — any
other event name, an empty payload — is dropped silently. The payload must
decode to a JSON **object**; anything else is dropped. A decode error is logged
(`Dropping malformed SSE frame: …`) and the stream **continues** — one bad frame
never kills the connection.

### The frame parser (reproduce exactly)

The client decodes UTF-8, splits on lines, and:

- **a blank line terminates a frame** — dispatch whatever was collected, then
  clear both the event name and the data buffer;
- **a line starting with `:` is a comment** — ignored (some servers use them as
  keep-alives);
- **a line with no colon is ignored**;
- otherwise split at the **first** colon: the part before is the field name, the
  part after is the value, and **exactly one leading space in the value is
  stripped** (that space is SSE framing, not data);
- only two fields are honoured: **`event`** (sets the frame's event name) and
  **`data`** (appended to a list). Multiple `data:` lines in one frame are
  **joined with `\n`**, per the SSE spec.
- **`id:` and `retry:` are not read.** The client never sends `Last-Event-ID`
  and cannot resume by id. Recovery is reconcile-only (below).

A wire example:

```
event: heartbeat
data:

event: notification
data: {"id":1043,"type":"module_note","relatedId":91,"message":"New note in Intro to Algebra","imageUrl":null,"isRead":false,"createdAt":"2026-08-16T09:12:04.000Z","target":{"type":"module","id":88,"courseId":12},"deepLink":"linkingdreams://module/88?courseId=12"}

```

### Connection lifecycle and backoff

```
backoff = [1s, 2s, 5s, 10s, 30s]   // index = attempt, clamped at the last entry
```

- `connect()` is **idempotent**: a second call while connected (or while a
  connect is in flight) is a no-op. Safe to call from a render path.
- On a successful connect, the attempt counter **resets to 0**.
- A stream that **ends** (`onDone`) or **errors** schedules a reconnect at
  `backoff[attempt]`, then increments the attempt. So: 1s, 2s, 5s, 10s, 30s,
  30s, 30s, …
- Before reconnecting, the previous connection is torn down (cancel + unsubscribe).
- A **cancellation** caused by the client calling `disconnect()` is not a dropped
  connection and schedules nothing.
- `disconnect()` stops wanting a stream, cancels the pending retry timer and
  tears down. No reconnect will be scheduled afterwards, even for an in-flight
  failure.
- Two separate booleans, and the distinction matters: **"we want a stream"**
  (between `connect()` and `disconnect()`) vs. **"we currently have one"**
  (`isConnected`). Only the former gates reconnects; only the latter answers
  "did SSE already deliver this push?" (§17).

### `onResubscribe` — the reconcile trigger

**The stream is in-process per server instance. It is best-effort live delivery
and never a guarantee.** Whatever arrived while the socket was down exists
*only* in the list endpoint.

So a second signal fires **once per successful *re*connect — never on the first
connect**, which the caller has already paired with a fresh load. Its single
subscriber calls `reconcile()` ⇒ re-fetch page 1 with the current filter + the
unread count. Implement the "first connect is not a resubscribe" latch; without
it every cold start does a redundant double fetch.

### How stream events merge into the fetched page

`NotificationCubit._onStreamNotification(n)`:

1. **Always** compute the new badge: `unreadCount + 1` when `!n.isRead`,
   unchanged otherwise. The notification exists whether or not the current
   filter happens to show it.
2. **Splice into the list only when all three hold:**
   - the list status is `success` (i.e. a page is actually loaded);
   - **no loaded row already has this `id`** — the de-duplication;
   - the arrival **matches the active filter** (below).
3. If any fails, emit the badge bump **only**.
4. Otherwise prepend the row — **newest first**, matching the server's order.

> Mid-load, the in-flight page is about to replace the whole list *and* would
> already include this notification, so splicing would double it up. That is why
> step 2 requires `success`.

**Local filter matching** (`_matchesQuery`) mirrors the server's filtering so the
stream can never inject a row the user filtered out:

| Filter | Rule |
|---|---|
| `isRead` set | drop when `n.isRead != query.isRead` |
| `types` non-empty | drop when `!types.contains(n.type)` |
| `category` set | **always drop** |

That last one is deliberate and needs a comment in your code so nobody "fixes"
it: **`category` is a server-side bundle of types and the client has no
mapping**, so it cannot be evaluated locally. A filtered-by-category list simply
picks the arrival up on its next reconcile. The badge still bumps immediately.

### De-duplication, in all three places

1. **SSE splice** — skip when an id is already in `items` (above).
2. **`loadMore`** — the appended page is filtered against the set of already-seen
   ids, guarding against a duplicate slipping in from an SSE arrival that landed
   between the request and its response.
3. **Refresh** — replaces `items` wholesale, so duplicates cannot survive it.

### Payload visibility

Dio never logs a body for this request (it is a raw byte stream), so the SSE
dispatch point is the **only** place an SSE payload can be observed. In debug
builds each arrival is dumped verbatim under the tag `NOTIFY-RAW`, together with
a one-line routing summary. Do the same on the web (a dev-only console group) —
when a tap goes nowhere, "what arrived" and "what was done with it" are the only
two questions, and this answers the first.

---

## 15. `GET` / `PATCH /notifications/preferences`

### GET

```http
GET /notifications/preferences
```

```json
{
  "pushEnabled": true,
  "courseUpdates": true,
  "transactionUpdates": true,
  "qaUpdates": true
}
```

**Every field defaults to `true`.** A user who has never opened the settings
screen has all channels enabled, so **an absent key means `true`, not `false`**.
Reproduce that in your parser (`json['key'] as bool? ?? true`), and make the
same the initial value of your store — the settings screen's skeleton state
already holds all-on defaults.

### PATCH

```http
PATCH /notifications/preferences
Content-Type: application/json

{ "qaUpdates": false }
```

Takes **any subset** of the four booleans and leaves the rest alone. Returns the
**full, authoritative object** after the merge.

> **Send only the switch that moved.** Sending the whole object would clobber a
> switch another device just changed. The client serialises only fields that were
> explicitly set — the patch object omits every `null`.

The response echo is **trusted over the optimistic copy** — it is the full
merged truth. Apply it.

### The four switches

| Wire key | UI label | UI subtitle | Default | What it gates |
|---|---|---|---|---|
| `pushEnabled` | **Push notifications** | "The master switch. Turn this off and nothing is pushed to this account on any device." | `true` | **All push**, whatever the others say |
| `courseUpdates` | **Course updates** | "Announcements, publishing changes and certificates" | `true` | `announcement`, `course_published`, `course_unpublished`, `certificate_issued` |
| `transactionUpdates` | **Payments & refunds** | "Checkout, payment confirmations and refund decisions" | `true` | `transaction_initiated`, `transaction_completed`, `refund_approved`, `refund_rejected` |
| `qaUpdates` | **Q&A and forum replies** | "Answers to your questions and replies to your forum posts" | `true` | `qa_answer`, `forum_reply` |

### How preferences gate push — the full rule

1. `pushEnabled: false` ⇒ **no push at all**.
2. Otherwise, a notification whose type falls under a category switch is pushed
   **only when that switch is on**.
3. A type covered by **no** switch is **always** pushed while `pushEnabled` is
   on. The documented list is: `welcome`, `enrollment`, `course_completed`,
   `quiz_passed`, the **whole `module_*` family** (`module_assignment`,
   `module_note`, `module_resource`, `module_announcement`, `module_query`),
   `class_reminder` and `class_cancelled`. The server treats them as one-off or
   account-critical rather than an opt-out content stream. `review` is covered
   by no switch either, and the settings screen's own closing copy says review
   activity is always pushed — so it belongs in the same bucket. **`promotion`
   is covered by no switch and is named in no list**; whether an admin
   promotional broadcast honours `pushEnabled` alone, or is exempt from
   preferences entirely, is **UNVERIFIED** (see §30).

**These gate push only.** A "muted" notification is still stored, still arrives
on the SSE stream, and still shows in the in-app list. The settings screen's
copy says so explicitly, in two places (§23), because a user turning something
off must not think they are losing it.

Mirroring the server's gating table client-side is what lets the settings screen
tell the user *which* notifications a switch actually silences. Three tests pin
it: `qaUpdates` covers exactly `{qa_answer, forum_reply}`; **no** switch
contains `class_reminder` or `class_cancelled`; and every gated type is one a
student can actually receive.

---

## 16. Device tokens — `POST` / `DELETE /notifications/device-tokens`

### Register

```http
POST /notifications/device-tokens
Content-Type: application/json

{ "token": "fmXk…the-FCM-registration-token", "platform": "android" }
```

| Field | Type | Values |
|---|---|---|
| `token` | string | the FCM registration token |
| `platform` | string | **`"ios"` \| `"android"` \| `"web"`** — the only three the API accepts |

**It upserts**, so re-sending the same token is safe and a rotated token needs
nothing more than the same POST.

`platform` is chosen by `DevicePlatform.current`: web when running on the web,
`ios` on iOS, `android` on Android, and **`web` for anything else** (macOS,
Windows, Linux, tests) — because `web` is the only other value the API takes.
**So the value a web client sends is `"web"`, and that is verified in the code,
not assumed** (`models/device_platform.dart`), and matches
`docs/student_api.md` §10.

A failure is **logged and swallowed**: a device with no registered token simply
gets no push, while the list, the SSE feed and the badge all keep working. Never
surface it.

### Unregister

```http
DELETE /notifications/device-tokens/fmXk…
```

```json
{ "success": true }
```

The token goes **in the path, percent-encoded** (FCM tokens can contain `:` and
other path-hostile characters). Only deletes a token owned by the caller.

> **Unregistering is itself session-protected.** It must go out **while the
> bearer token is still valid** — i.e. *before* the sign-out request. Do it after
> and it 401s, and the device keeps receiving the previous account's push. This
> is the one ordering constraint in the whole subsystem, and the app enforces it
> explicitly: sign-out calls the notification session teardown first, with a
> **5-second budget** and a `try/catch` around it, so a hang or a throw can never
> be the reason a sign-out stalls or half-completes. (An earlier version awaited
> it unguarded; a throw there abandoned the rest of the sign-out and left the
> user signed in with push already torn down.)

---

## 17. Push (FCM) — token lifecycle, three delivery states, the resume retry

Firebase project **`course-fisher-2f8f2`**, sender id **`881310562687`**. Push
is only ever a **nudge**: the server persists every notification regardless, so
the list endpoint stays the source of truth. **Nothing in the client builds an
in-memory feed out of push payloads** — every push signal ends in a reconcile.

### The push message shape

The server sends an FCM `notification` block plus a `data` block:

| Part | Content |
|---|---|
| `notification.title` | always the literal **"Course Fisher"** |
| `notification.body` | the notification's `message` |
| `data` | the routing info — **every value a string** (an FCM constraint) |

```jsonc
{
  "notificationId": "1042",   // always — the persisted row's id
  "type": "class_reminder",   // always — the notification type
  "targetType": "module",     // = target.type      — OMIT ENTIRELY when target is null
  "targetId": "88",           // = target.id        — omit when absent
  "courseId": "12",           // = target.courseId  — omit when absent
  "deepLink": "linkingdreams://module/88?courseId=12"   // optional; fallback only
}
```

Rules:

- **Ids are parsed, not cast** — a number here would be the anomaly, not the
  norm.
- The client **prefers `targetType`/`targetId`/`courseId`** and only parses
  `deepLink` when `targetType` is absent or empty. So if the explicit fields are
  right, `deepLink` can be anything or missing.
- If you rely on `deepLink` alone, **mint the non-underscored
  `linkingdreams://`** in the format `scheme://{targetType}/{targetId}?courseId={n}`.
- **A push with no destination must omit all four fields.** Never send empty
  strings. The client then opens the notification list.
- **A push carries no `relatedId`.** That is why a `transaction_completed` push
  always resolves by course (§10).
- `notificationId` is read from `data.notificationId`, falling back to
  `data.id`.

### Token lifecycle

| Step | What happens |
|---|---|
| **Init** | Initialise Firebase (skipped if already initialised). Ask for notification permission. |
| **Permission denied** | Return **no token** and log it. Everything else keeps working. |
| **Get token** | Request the registration token. On iOS the FCM token is minted only once APNs has handed over its own, which can lag slightly behind the permission grant — the call waits, but returns **null if APNs never answers** (e.g. a simulator). |
| **Register** | `POST /notifications/device-tokens` with the token + platform. Skipped when not authenticated, when the token is empty, or when it is **already the registered one** (so a refresh can't cause a redundant POST). |
| **Rotation** | A token-refresh stream is subscribed at session start; each new value goes through the same register call. It can fire **at any time, not just at login**. |
| **Sign-out (explicit)** | `DELETE /notifications/device-tokens/:token` **first** (live session needed), then delete the token at the FCM end too — so a shared device stops receiving the previous account's push even if the API call failed. |
| **Session died elsewhere (a 401)** | The bearer token is already gone, so the DELETE would 401. **Skip it** and delete the FCM token locally instead, so the device goes quiet until the next sign-in registers a fresh one. |
| **App shutdown** | Tear the session down but **do not** delete the FCM token — dropping it on close would silently disable push for the next launch. |

The two teardown flags are deliberately independent: *unregister server-side*
needs a live session; *delete the FCM token* must stay off when the app is
merely shutting down.

### The null-token retry on resume — and why

If a device produces **no** token (permission denied, or iOS before APNs
answered), it stays unreachable **for the entire run** — because FCM never
rotates a token it never issued, so the refresh stream will never rescue it.

So: **on every app resume, if no token is currently registered, re-run the
initialise + get-token + register sequence.** Resume is precisely the moment the
situation can have changed — it is when the user comes back from granting
notifications in system Settings, and on iOS it covers APNs having since
answered. The initialise call is idempotent (its stream subscriptions sit behind
an internal guard), so this re-runs only the permission check and the token
fetch, and never double-subscribes.

The web analogue is exact: **re-attempt token acquisition when the page regains
visibility or focus, if you do not have one.** A user who dismissed the browser
permission prompt and later allowed notifications in site settings is the same
scenario.

### The three delivery states

| State | Delivery | Client behaviour |
|---|---|---|
| **Foreground** | a message-received stream fires | **Only acted on when the SSE stream is down** — otherwise SSE already delivered the same notification and acting would double-count. When SSE is down it triggers a reconcile, as a safety net for the badge. |
| **Background, tapped** | a message-opened stream fires | Reconcile, then route from the `data` block (below). |
| **Terminated, tapped** | an "initial message" is available once | Same handling, but see the cold-start ordering problem below. |

On iOS the client explicitly asks for foreground presentation (alert + badge +
sound), because the default suppresses the banner while the app is foregrounded:
the message-received handler fires and the UI updates but the user sees nothing.
Android ignores that call — there the FCM SDK never posts a tray notification
for a foreground message, and showing one would need a local-notifications
plugin (which this app does not ship; **the in-app SSE feed covers the case, and
that is a product decision rather than an oversight**).

### The cold-start ordering problem, and the fix

On a cold start the "what launched the app" lookup can resolve **before** the
component that listens for push taps is mounted. A broadcast stream drops
anything emitted before its first subscriber, so that tap would vanish.

The fix: **park it.** The store holds the pending tap in a field; the listener
drains it on mount (`takePendingPushOpen()`, which returns it once and then
null) and receives later taps live. The drain is deferred to after the first
frame, because on a cold start the router is still settling its redirect and
navigating into that races the auth guard.

The pending tap is also **cleared on session teardown**, so a tap that never got
routed can never fire against the next account.

### Routing a tapped push

1. Log the whole `data` block verbatim (a renamed field, or an id that arrived
   as something other than a string, shows up here and nowhere else).
2. Build a target from `targetType`/`targetId`/`courseId`, else by parsing
   `deepLink`.
3. **No target** ⇒ open the notification list — **unless the list is already the
   current location**, in which case do nothing.
4. Otherwise resolve and navigate, passing the notification `type` (from
   `data.type`) and `relatedId` (parsed from `data.relatedId` if present — in
   practice absent) so the `transaction_completed` override can apply.
5. **A reconcile is fired before the navigation** either way, so the list is
   up to date by the time the user lands on it.

### The background handler registration requirement (mobile-specific, instructive)

The handler for a push that arrives while the app is **backgrounded or killed**
must be a **top-level function**, registered **before the app is run** — in the
app's entry point, on the path to `runApp`, not lazily inside the push service.

Why: the framework spawns a **separate isolate** for such a push, with none of
the app's state, and that isolate **re-runs the entry point** — it finds the
registration only if the registration sits on that path. Registering it lazily
(from a service that only runs once a signed-in user reaches the tab shell) means
**a fresh install that has never signed in has no background entry point at
all**.

The handler itself does nothing functional — the server already persisted the
notification and FCM renders the tray entry itself; the app reconciles against
the list when it next opens. It only prints the payload in debug builds, using
the raw print primitive rather than the app logger, because that isolate never
ran DI and the logger would silently no-op.

**The web parallel is exact and you will hit it:** a `firebase-messaging-sw.js`
service worker must exist at the origin root and be registered independently of
your app bundle, because the browser runs it with none of your app's state. See
§28.

### iOS/Android native setup (context, not web work)

Recorded here because it explains the failure signatures, and because the same
three-link chain has a web analogue.

- **iOS needs three links, all of them, or the device receives nothing while
  Android keeps working** (which is exactly why it went unnoticed for the
  project's life): the `aps-environment` entitlement (without it iOS refuses the
  APNs registration — "no valid aps-environment entitlement string found for
  application" — the token comes back null and the device never has an FCM token
  to register); the **Push Notifications** capability on the App ID; and an
  **APNs auth key uploaded to the Firebase console**.
- One APNs auth key serves both sandbox and production; upload it to **both**
  console rows. Which environment a device lands in is decided by the **build**,
  not the key — a development-signed build gets a sandbox token, a
  distribution-signed archive a production one. Uploading the one key to both
  rows makes the classic "works in Xcode, dead in TestFlight" failure impossible.
- **Android presentation** declares all three FCM meta-data keys, each with a
  matching resource, because a key without its resource is worse than neither:
  a notification channel created at **high importance** (so class reminders
  surface as heads-up banners; importance is fixed at creation, so raising it
  later needs a *new* channel id); a **white-on-transparent** status-bar icon
  (Android 5+ ignores an icon's RGB and re-tints its alpha, so a full-colour
  launcher icon — or no icon at all, which falls back to exactly that — renders
  as a featureless white square); and a notification colour mirroring the brand
  pink `#E91E64`.
- Without the channel pair FCM auto-creates a fallback channel at default
  importance: still delivered, but never a banner, and filed under
  "Miscellaneous". **Notifications are not dropped** — that common claim is
  wrong, but only because the fallback exists.

---

## 18. `NotificationCubit` — the app-wide state machine

Provenance: `cubit/notification_cubit.dart`, `cubit/notification_state.dart`.

### State

| Field | Type | Initial | Meaning |
|---|---|---|---|
| `status` | `initial` \| `loading` \| `success` \| `failure` | `initial` | list status |
| `items` | `NotificationModel[]` | `[]` | the loaded pages, newest first |
| `unreadCount` | int | `0` | **all** unread, not just loaded — drives the badge |
| `query` | `NotificationQuery` | all-null (no filter) | the filter the loaded pages were fetched with |
| `filters` | `NotificationFilters?` | `null` | chip options from `/filters`; null until loaded |
| `page` | int | `1` | last successfully loaded page |
| `hasNextPage` | bool | `false` | from `hasMore` |
| `isLoadingMore` | bool | `false` | a next-page request is in flight |
| `isMarkingAll` | bool | `false` | a mark-all is in flight |
| `failure` | `Failure?` | `null` | the list failure, for the error view |
| `feedback` | `String?` | `null` | one-shot user-facing message |
| `feedbackId` | int | `0` | monotonic counter gating the message |

Derived: `hasUnread` ⇒ `unreadCount > 0`.
`filterOptions` ⇒ the server's filters when present **and non-empty**, else the
four-category local fallback.

**The `feedbackId` pattern** (used identically by the preferences store, and by
several other stores in this app): a transient message must be shown **exactly
once**, not re-shown on every unrelated rebuild. So the message rides in state
alongside a counter that increments only when a *new* message is set, and the UI
listens for *a change in the counter*, not for a non-null message. On the web
this is the same as a toast queue keyed by an incrementing id — do not just
render `if (state.feedback)`.

Note that the ordinary state-copy helper **preserves `feedback`/`feedbackId`
unchanged**; only the explicit "with feedback" helper bumps them. That is what
keeps an unrelated emit from re-firing the last toast.

### Session lifecycle

```
ensureLoaded()        // once per signed-in session; no-op for guests and on repeat calls
  ├─ stream.connect()
  ├─ subscribe: stream arrivals        → splice + badge
  ├─ subscribe: stream re-subscribes   → reconcile()
  ├─ (fire & forget) load filter chips
  ├─ (fire & forget) register for push
  └─ await refresh()                   // page 1 + unread count
```

`ensureLoaded()` is guarded by a `_sessionStarted` flag **and** the auth state,
so it is safe to call from a render path — the app calls it from the navigation
shell's build, which re-runs on every router refresh.

**Teardown** unwinds, in order: clear the session flag; **clear any pending
push tap**; cancel all five subscriptions (stream arrivals, re-subscribes, token
refresh, foreground messages, opened messages); disconnect the stream;
optionally `DELETE` the device token; optionally delete the FCM token. Then the
state is reset to its initial value.

Three ways a session ends:

| Trigger | Server token unregistered? | FCM token deleted? | State reset? |
|---|---|---|---|
| Explicit sign-out (`reset()`) | **yes** (bearer still valid) | **yes** | yes |
| Auth flipped to signed-out elsewhere (a 401) | **no** (would 401) | **yes** | yes |
| Store closed / app shutting down | no | **no** (would disable next launch) | n/a |

**On app resume** (with a live session): reconnect the stream (idempotent),
reconcile, and retry push registration if no token is registered. A session can
expire while the app is backgrounded and the SSE socket can die with the radio,
so reconciling on every return to the front is not optional. **The web analogue
is the `visibilitychange` → visible transition**, plus `online`.

### Loading transitions

| Call | Guards | Emits before | Emits after (success) | Emits after (failure) |
|---|---|---|---|---|
| `refresh()` | authenticated | `loading` **only when status isn't already `success`** (so a pull-to-refresh doesn't blank the list) | `success`, `items = page.items`, `page`, `hasNextPage`, `isLoadingMore: false` | `failure` + the `Failure`, `isLoadingMore: false` |
| then `refreshUnreadCount()` | authenticated | — | `unreadCount` | **nothing** (silent) |
| `reconcile()` | — | — | identical to `refresh()` | identical |
| `loadMore()` | authenticated, **not** already loading more, `hasNextPage`, status == `success` | `isLoadingMore: true` | items appended **de-duplicated by id**, new `page`, new `hasNextPage`, `isLoadingMore: false` | `isLoadingMore: false` + feedback **"Couldn't load more notifications"** (the list is kept) |
| `applyQuery(q)` | — | `query = q`, `loading`, **`items = []`**, `page = 1`, `hasNextPage = false` | via `refresh()` | via `refresh()` |
| `clearFilters()` | — | = `applyQuery(<empty query>)` | | |

Note `applyQuery` **clears the list before refetching**, so the switcher
cross-fades to the skeleton rather than showing rows from the previous filter.

`loadFilters()` runs once, fire-and-forget: success stores the chips, **failure
does nothing at all** — no state change, no message, no retry.

### The filter model

`NotificationQuery { bool? isRead, NotificationCategory? category, Set<NotificationType> types }`

| Member | Behaviour |
|---|---|
| `isDefault` | `isRead == null && category == null && types.isEmpty` — distinguishes "empty inbox" from "empty because of filters" |
| `unreadOnly` | `isRead == false` |
| `copyWith` | takes explicit `clearIsRead` / `clearCategory` flags, because passing `null` cannot express "clear it" |
| `toggleUnreadOnly()` | flips between `isRead: false` and cleared — **defined but never called** by the UI (the segmented control sets the value directly) |
| `toggleCategory(c)` | selecting the active category again clears it — a radio group you can also switch off. **Defined but never called** (the sheet implements the same rule inline) |
| `toggleType(t)` | add if absent, remove if present |

---

## 19. `NotificationPreferencesCubit` — state machine

Provenance: `cubit/notification_preferences_cubit.dart`.

| Field | Type | Initial |
|---|---|---|
| `status` | `initial` \| `loading` \| `success` \| `failure` | `initial` |
| `preferences` | the four booleans | **all `true`** |
| `isSaving` | bool | `false` |
| `failure` | `Failure?` | `null` |
| `feedback` / `feedbackId` | `String?` / int | `null` / `0` |

| Call | Flow |
|---|---|
| `load()` | emit `loading` → `GET` → `success` + preferences, or `failure` + the `Failure` |
| `setPushEnabled(v)` | optimistic `pushEnabled = v`, patch `{pushEnabled: v}` |
| `setCategory(key, v)` | optimistic that one key, patch **only that one key** |

The shared patch path:

1. Remember the previous preferences.
2. Emit the optimistic preferences + `isSaving: true`.
3. `PATCH`.
4. **Success** ⇒ take the **server's echo** (the full authoritative merged
   object) over the optimistic copy, `isSaving: false`.
5. **Failure** ⇒ restore the previous preferences, `isSaving: false`, and
   one-shot feedback **"Couldn't save your notification settings"** as an error
   snackbar.

`isSaving` does **not** disable the switches — the UI is optimistic and stays
interactive; the flag exists only to drive a saving hint. Two switches flipped in
quick succession cannot clobber each other, because each PATCH carries only its
own field.

This cubit is a **factory** (a new instance per screen mount), unlike the
app-wide notification cubit. On the web: local component/page state is fine for
preferences; the badge and list must be global.

---

## 20. The notifications list screen, top to bottom

Route `/notifications`. **Login-only** — a guest sees the gate (§24), not a 401.

Screen shell: pull-to-refresh calls `refresh()`; **the horizontal screen gutter
is dropped to zero** because rows run edge-to-edge like a standard inbox, and
each section pads itself instead.

### App bar

- Title: **"Notifications"**.
- **"Mark all read"** — a text button, brand pink, weight 700. Rendered **only
  while `unreadCount > 0`**; disabled while a mark-all is in flight. (It rebuilds
  only when `hasUnread` or `isMarkingAll` changes.)
- **⚙ settings icon** (`settings_outlined`), tooltip **"Notification
  settings"** → pushes `/profile/notifications`.

### Header block (padding: left 16, top 8, right 16, bottom 16)

**1. Unread summary** — one row:

- an 8×8 dot: brand **pink** when `unreadCount > 0`, else the muted outline
  colour;
- 8px gap;
- text in `bodyMedium` / muted foreground:
  - `unreadCount == 0` ⇒ **"You're all caught up"**
  - otherwise ⇒ **"{n} unread notification"** + **"s"** unless `n == 1`
    (so: "1 unread notification", "2 unread notifications").

**2.** 16px gap.

**3. Filter bar** (§21).

### Divider

Full-width, 1px, the outline-variant colour at **70% opacity**.

### Body — a keyed cross-fade

The body is wrapped in a cross-fading switcher (350 ms, ease-out-cubic in /
ease-in-cubic out, fading while sliding up from a 3.5% offset) keyed by a
**stable string per visual state** so it animates on a real state change and not
on every read or arrival:

| Key | Condition | Renders |
|---|---|---|
| `loading` | status `initial` or `loading` | the skeleton |
| `failure` | status `failure` | the full-screen error view + **"Try again"** → `refresh()` |
| `empty` | status `success`, `items` empty | one of two empty states |
| `content` | status `success`, items present | the list |

### The two empty states — a filtered empty list is not an empty inbox

One has an obvious fix; the other doesn't.

**Filtered** (`!query.isDefault`):

- icon `filter_alt_off_rounded`
- title **"Nothing matches these filters"**
- message **"Try a different category, or clear the filters to see everything."**
- action **"Clear filters"** → `clearFilters()`

**Genuinely empty** (`query.isDefault`):

- icon `notifications_none_rounded`
- title **"No notifications yet"**
- message **"Course announcements, payment updates and replies to your
  questions will land here."**
- action **"Browse courses"** → navigate to Home

### The list

**Flattened into one scroll container** with inline date-group bands, rather
than nested scrollables — paging and scroll position stay simple.

Construction, walking `items` in order (they are newest-first):

1. Compute the row's date group. **If it differs from the previous row's group,
   emit a group header.** Otherwise emit a **hairline divider** (1px,
   outline-variant at 60% opacity, **left indent 72px** = 16 + 44 + 16 − 4, so it
   starts past the medallion and reads as a separator rather than a full-width
   rule).
2. Emit the row.

Then, at the end:

- if `isLoadingMore` ⇒ a centred 22×22 spinner (stroke width 2) with 16px
  vertical padding;
- else if `!hasNextPage` **and `items.length > 6`** ⇒ centred muted text
  **"That's everything"** with 24px vertical padding. (The length test stops a
  three-row inbox from being told it has reached the end of something.)

Bottom padding: 16px + the safe-area inset. Scroll physics always scrollable, so
pull-to-refresh answers a drag even when the content is short.

### Date groups — calendar days, not elapsed hours

| Group | Label | Rule (`daysAgo` = today's date − the row's date, in whole days) |
|---|---|---|
| today | **Today** | `daysAgo <= 0` |
| yesterday | **Yesterday** | `daysAgo == 1` |
| thisWeek | **This week** | `daysAgo < 7` |
| earlier | **Earlier** | otherwise |

Computed by truncating both timestamps to midnight **local time** — something
posted at 11pm last night must read "Yesterday" at 1am, not "Today". A naive
elapsed-hours calculation gets that wrong.

**Group header band:** full width, surface-container-low background, padding
16px horizontal / **7px** vertical (`spacingSm - 1`), text **UPPERCASED**,
`labelSmall`, muted colour, weight 700, letter-spacing **0.6**. It is a tinted
strip rather than floating text precisely because it has to separate two runs of
edge-to-edge rows.

### The row

**A standard inbox row, not a card.** Cards-per-row put a box around every entry
and made a long list read as twenty competing objects.

Layout: full-bleed, padding 16px horizontal / **14px** vertical
(`spacingMd - 2`), top-aligned:

| Slot | Spec |
|---|---|
| **Leading, 44×44** | the notification's own `imageUrl` as a **circular, cover-fitted** thumbnail when present; otherwise a **circular medallion** filled with the type's tint at **12% alpha**, carrying the type icon at size 21 in the full tint |
| gap | 12px (`spacingMd - 4`) |
| **Message** | `notification.message`, `bodyMedium`, on-surface, line-height 1.35, **weight 600 when unread / 400 when read**. Not truncated — it wraps. |
| gap | 5px (`spacingXs + 1`) |
| **Meta line** | unread ⇒ a 7×7 pink dot + 6px gap; then the **type label** in the type's tint, weight 600, `labelSmall`, single line, ellipsised; then **` · {age}`** in muted `labelSmall` |
| **Chevron** | `chevron_right_rounded`, size 20, muted, offset 2px down, preceded by an 8px gap — **only when `canOpen(target)`** |

**Unread is carried by three quiet signals at once** — a **4% brand-pink
background wash**, the heavier message weight, and the dot beside the timestamp
— so a run of unread rows is obvious while scrolling without shouting. 4% is
chosen to group the run without fighting the pink accents inside the row.

**The age label** (`notificationAge`):

| Elapsed | Rendered |
|---|---|
| < 1 minute | **`now`** |
| < 60 minutes | **`{n}m`** |
| < 24 hours | **`{n}h`** |
| < 7 days | **`{n}d`** |
| otherwise | **`MMM dd`** — e.g. `Aug 16` (month abbreviation, zero-padded day) |

**The type label**: the known type's derived label (§6d); for an unknown type,
`rawType` with underscores replaced by spaces; for an empty `rawType`, the
literal **"Notification"**. Never blank.

### Interactions on the row

| Gesture | Effect |
|---|---|
| **Tap** | `markAsRead(id)` **and** `open(notification)` — always in that order, so a row with no destination still gets marked read |
| **Swipe right-to-left** (unread rows only) | `markAsRead(id)`; the row **stays** in the list |
| **Long-press** (dev builds only) | the payload inspector dialog (§9) |

The swipe reveals a background: brand pink at **12% alpha**, right-aligned, 24px
horizontal padding, a `done_all_rounded` icon at size 19 and the label **"Mark
read"** in pink, weight 700.

### Pagination

Driven by scroll position, not by a button: when
`maxScrollExtent - pixels <= 320` **logical pixels**, call `loadMore()`. The
call is itself guarded, so firing it on every scroll frame is harmless. On the
web, an `IntersectionObserver` sentinel placed ~320px above the bottom is the
direct equivalent; keep the guards.

### The skeleton

**8 rows**, non-scrollable, mirroring the real row exactly so nothing shifts
when data lands: a 44×44 circle (radius 22), a 12px gap, then three shimmer
bars — full width at height 12, a second at height 12 whose width **alternates
0.78 / 0.52 by row index** (so the block reads as text rather than a grid), and a
110×9 bar for the meta line. Vertical rhythm 8 / 8+2 px. Separated by the same
1px, 72px-indented dividers, with the same bottom padding as the real list.

### One-shot feedback

The screen listens for a change in `feedbackId` and shows the message as an
**error** snackbar. Two messages can appear here:
**"Couldn't load more notifications"** and
**"Couldn't mark everything as read"**.

### On-open reconcile

**Opening the screen reconciles against the server** (after the first frame) —
it is the moment the list matters most, so anything the live channels missed
shows up. Pull-to-refresh does the same on demand.

---

## 21. The filter bar and the filter sheet

Split by how often each control is used.

### The bar

**Row 1:**

- **Read state** — an always-visible segmented control, expanded to fill:
  **All / Unread / Read**. Selected background is brand pink with on-primary
  text; unselected is surface with muted text and a 1.2px outline-variant
  border; compact density; **no selected check mark** (it would shove the labels
  sideways on every tap).

  The three states map to the query as **All ⇒ `isRead` omitted; Unread ⇒
  `isRead=false`; Read ⇒ `isRead=true`**. (Internally the segments are indexed
  0/1/2 and mapped back, because `null` cannot be a selected segment value —
  a detail worth knowing if you port the control literally.)

- **Filters button** — 8px to its right, and **rendered only when there is at
  least one usable category or type** (§7). A pill: height 38, fully rounded,
  1.2px border; `tune_rounded` icon at 17. **Active** (≥1 sheet filter on) ⇒
  pink fill, on-primary icon, and the **count** beside the icon in weight 700.
  Inactive ⇒ surface fill, on-surface icon, no number. Accessible label:
  **"Filters"** / **"Filters, {n} applied"**.

  The count is `(category ? 1 : 0) + types.length`. **Read state is not
  counted** — the segmented control already shows it.

**Row 2 (only when the count > 0):** 16px below, a wrapping row of **active
filter chips**, 8px spacing both ways:

- one chip per active filter: the category first (labelled with the server's
  label when it supplied one, else the built-in label), then one per selected
  type;
- each is in the **removable** form — pink fill, on-primary text, a trailing
  `close_rounded` ✕ at 15, and **the whole chip removes the filter when tapped**;
- when **more than one** filter is active, a trailing **"Clear all"** text
  button (pink, weight 700) that clears the category **and** all types — but
  **not** the read state.

So a filtered list always says *why* it is short, and each reason can be undone
in one tap.

### The chip

One chip component serves both the active-filter row and the sheet.
Deliberately restrained — a hairline outline when off, a solid pink fill with a
**leading `check_rounded` at 16** when on. (The Home category pills use a
gradient and a glow, which reads well for six wide pills in a scrolling row but
turns into noise in a wrap of twenty type filters.)

Specs: **fixed height 34**, fully rounded (radius 100), 1.2px border, 180 ms
ease-out transition, `labelMedium` text at weight 700 when selected / 500
otherwise. Horizontal padding: left 8 when selected-and-not-removable (to make
room for the check) else 14; right 8 when removable (for the ✕) else 14.

> **The fixed height is load-bearing.** A chip inside a wrap layout gets no
> height from its parent, so without it the rows come out ragged.

### The sheet

Opened from the Filters button. A bottom sheet titled **"Filters"** — the shell
supplies the drag handle, the centred title, 24px horizontal padding, the bottom
safe-area inset and the scroll container, so the content adds **none** of those
itself (each would otherwise be applied twice).

Contents, in order:

1. **Category** section — rendered only when there is ≥1 usable category.
   Header row: **"Category"** (titleSmall, weight 700) left, hint **"Pick one"**
   (labelSmall, muted, right-aligned, ellipsised) right. Then a wrap of chips,
   8px spacing. **Single-select, and tapping the selected one clears it** — a
   radio group you can also switch off.
2. 24px gap, then the **Type** section — rendered only when there is ≥1 usable
   type. Header **"Type"** with the hint **"Pick any"** when none are selected,
   or **"{n} selected"**. Then a wrap of chips. **Multi-select**, toggle each.
3. 24px gap, then the footer row:
   - **"Clear all"** — outlined, min height 48, flex 1, **disabled when nothing
     is selected**; clears the sheet's local selection **without closing**;
   - 16px gap;
   - **"Show results"** — filled, min height 48, **flex 2**, on-surface
     background with surface-coloured text (the app's "primary dark" action
     style). Closes the sheet returning the new query.

**The sheet holds local state and only commits on "Show results".** Dismissing
it without applying returns nothing and changes no filter. The committed query
preserves the read-state filter untouched, replaces the category (clearing it
when none is selected) and replaces the type set wholesale.

The two hints carry the interaction model: **one category, any number of
types.** Without them a wrap of identical chips gives no clue that the two
groups behave differently.

Applying a query calls `applyQuery` ⇒ clear the list, show the skeleton, refetch
page 1.

---

## 22. The bell and its badge

- **Hidden entirely for guests** — they have no notifications to count.
- Renders a circular icon button on a surface-container-low background;
  `notifications_rounded` (filled) when there are unread, `notifications_none_rounded`
  otherwise.
- The badge sits at top −4, right −6 of the icon: a pill (radius 100), brand
  pink fill, on-primary text at **font size 10**, weight 800, line height 1.3,
  padding 5px horizontal / 1px vertical, **min width 18**, and a **1.5px border
  in the surface colour** so it stays legible against the glyph it overlaps.
- Shown only when `unreadCount > 0`. **Counts above 99 render as `99+`** so the
  badge cannot outgrow the bell.
- Accessible label: **"Notifications"** / **"Notifications, {n} unread"**.
- Tapping pushes `/notifications`.
- **It rebuilds only on an actual change in the count** — an SSE arrival bumps
  the badge and nothing else re-renders.
- It reads the notification and auth stores **directly, not from an ancestor
  provider**, so it can be dropped into any header without the host having to
  wire anything. Both are app-wide singletons anyway. Do the same on the web:
  the bell is a self-sufficient component.

**Where the count comes from:** `GET /notifications/unread` (`unreadCount`),
refreshed after every list load, plus live adjustments — `+1` per unread SSE
arrival, `−1` per optimistic mark-read (clamped at 0), `0` on mark-all — each
rolled back with its request on failure. It is never derived from `items`.

---

## 23. The notification settings screen

Route `/profile/notifications`. App bar title **"Notifications"**.

Body states: skeleton while `initial`/`loading`; the full-screen error view with
**"Try again"** → `load()` on failure; otherwise the form.

**Skeleton:** three non-scrollable shimmer blocks of heights **68, 72, 220**,
separated by 24px, with 8px top padding — mirroring the info strip, the master
card and the category card.

**The form**, top to bottom (bottom padding 32):

1. 8px gap.
2. **Info strip** — surface-container-low, 16px padding, `radius` (4) corners,
   an `info_outline_rounded` icon at 22 in brand pink, 16px gap, then
   `bodySmall` at line-height 1.4:
   **"These only control push alerts. Everything still appears in your
   notifications list."**
3. 24px gap.
4. **Master card** with a single row:
   - icon `notifications_active_rounded`
   - title **"Push notifications"**
   - subtitle **"The master switch. Turn this off and nothing is pushed to this
     account on any device."**
   - the `pushEnabled` switch.
5. 24px gap, then the section label **"WHAT TO PUSH"** — uppercase,
   `labelSmall`, muted, weight 700, letter-spacing 0.6, 8px left padding, 8px
   below.
6. **Category card**, three rows in this exact order:

   | Icon | Title | Subtitle |
   |---|---|---|
   | `campaign_rounded` | **Course updates** | Announcements, publishing changes and certificates |
   | `receipt_long_rounded` | **Payments & refunds** | Checkout, payment confirmations and refund decisions |
   | `forum_rounded` | **Q&A and forum replies** | Answers to your questions and replies to your forum posts |

   **All three are disabled (and drawn at 50% opacity, with a muted icon tint)
   while `pushEnabled` is off** — they are meaningless then — but they **keep
   their stored values**, so turning push back on restores exactly what the user
   chose. Never zero them out.

7. 24px gap, then a closing note in `bodySmall`, muted, line-height 1.4, 8px
   horizontal padding:
   **"Sign-in alerts, enrolment confirmations and review activity are always
   pushed while push is on — they're one-off and account-critical rather than a
   recurring stream."**

**Card chrome:** surface-container-lowest background, `radius + 4` (8) corners, a
1px outline-variant border at 60% opacity, and between rows a 1px divider at 50%
opacity **indented 60px** (past the icon tile).

**Row chrome:** 8px horizontal / 10px vertical padding; a 38×38 rounded tile
(`radius - 2` = 2) filled with the tint at 12% alpha carrying a size-20 icon;
16px gap; title in `labelLarge` weight 600; 2px gap; subtitle in `bodySmall`
muted at line-height 1.35; 8px gap; then the platform-adaptive switch.

Failed saves surface as the error snackbar **"Couldn't save your notification
settings"**, and the switch snaps back.

---

## 24. Permissions and gating matrix

| Surface / action | Session required | Enrolment required | Guest sees | Signed-out (non-guest) sees |
|---|---|---|---|---|
| `/notifications` (route) | **no** (route is open) | no | the **sign-in gate** | redirected to `/login` by the guard |
| The list itself, `GET /notifications` | **yes** | no | never issued | never issued |
| The bell | **yes** | no | **nothing at all** (not rendered) | nothing |
| Mark read / mark all | **yes** | no | — | — |
| Filters (`GET /notifications/filters`) | **yes** | no | — | — |
| `/profile/notifications` + preferences | **yes** | no | (reachable route; the `GET` would 401 — **UNVERIFIED** whether the screen gates, see §30) | redirected to `/login` |
| SSE stream | **yes** | no | never opened | never opened |
| Device-token register/unregister | **yes** | no | never issued | never issued |
| Push delivery | **yes**, plus a registered device token, plus `pushEnabled` and the relevant category switch | no | no push | no push |

**The exact guest gate copy** on `/notifications` (app bar "Notifications",
body an empty-state panel):

- icon `notifications_none_rounded`
- title **"Stay in the loop"**
- message **"Log in to get course announcements, payment updates and Q&A
  replies."**
- action **"Log in"** — which **replaces** the current view rather than stacking
  the login screen on top, so the post-login redirect can cleanly move the user
  into the app instead of leaving login stranded above it.

Notification *content* is never enrolment-gated — but a notification's
**destination** may be. A `module`/`lesson`/`assignment` target opens the course
player, which requires enrolment (see `06-classroom-learn-modules-quizzes.md`);
a `transaction` target opens an order that must belong to the caller, or the
screen shows its error state. A student can only receive notifications about
things they are party to, so this is theoretical — but the destination screens
must still gate themselves rather than trusting the referrer.

---

## 25. Design tokens used by these surfaces

Reproduce these as tokens, not literals.

| Token | Value | Used for |
|---|---|---|
| `spacingXs` | 4 | small gaps |
| `spacingSm` | 8 | chip/pill spacing, wrap spacing, row padding |
| `spacingMd` | 16 | the standard gutter and rhythm |
| `spacingLg` | 24 | section gaps, sheet sections, end-of-list padding |
| `spacingXl` | 32 | form bottom padding |
| `radius` | **4** | interactive surfaces (the info strip; cards use `radius + 4` = 8; icon tiles `radius - 2` = 2) |
| `radiusImage` | 0 | media corners (the row thumbnail is clipped to a circle instead) |
| primary | **#E91E64** | brand pink: unread wash/dot, badge, chips, links, most type tints |
| success (light) | **#006C45** | `transaction_completed`, `refund_approved`, `payout_released` |
| error | theme error red | `refund_rejected`, `class_cancelled`, `course_rejected`; error snackbars |
| `ratingStar` | **#E59819** | social activity tints (Q&A, forum, reviews) |
| `ratingText` | **#B4690E** | pending-money and class-alarm tints |
| `onSurfaceVariant` | muted grey | meta text, account-chatter tints, dividers |

Measured values that are not tokens (list them in your CSS as named constants):

| Value | Meaning |
|---|---|
| **44** | leading medallion / thumbnail size |
| **72** = 16 + 44 + 16 − 4 | intra-group divider left indent |
| **34** | chip height |
| **38** | Filters button height, settings icon tile |
| **18** min-width, **10px** font | badge |
| **99** | badge cap ⇒ `99+` |
| **320** | load-more scroll threshold, in logical px |
| **8** | skeleton row count |
| **6** | minimum item count before "That's everything" shows |
| **0.04 / 0.12 / 0.6 / 0.7** | alpha values: unread wash / icon-tint fill and swipe background / intra-group divider and card borders / header divider |
| **350 ms** | state cross-fade; **180 ms** chip transition |

---

## 26. Copy index — every user-visible string

Ship these verbatim. Nepali/English localisation is out of scope for this app
(the strings are hardcoded English).

### List screen

| String | Where |
|---|---|
| `Notifications` | app bar title (and the settings screen's title) |
| `Mark all read` | app bar action, only while unread > 0 |
| `Notification settings` | ⚙ tooltip |
| `You're all caught up` | unread summary, count 0 |
| `{n} unread notification` / `{n} unread notifications` | unread summary (singular only at 1) |
| `All` / `Unread` / `Read` | read-state segments |
| `Filters` | Filters button accessible label, and the sheet title |
| `Filters, {n} applied` | Filters button accessible label when active |
| `Clear all` | active-filter row (>1 filter), and the sheet footer |
| `TODAY` / `YESTERDAY` / `THIS WEEK` / `EARLIER` | date-group bands (uppercased from Today / Yesterday / This week / Earlier) |
| `now` / `{n}m` / `{n}h` / `{n}d` / `MMM dd` | row age |
| `Notification` | row type label when the raw type is empty |
| `Mark read` | swipe background |
| `That's everything` | end of list, when >6 items and no next page |
| `Try again` | error view retry |
| `Couldn't load more notifications` | error snackbar |
| `Couldn't mark everything as read` | error snackbar |

### Empty and gate states

| String | Where |
|---|---|
| `Nothing matches these filters` | filtered-empty title |
| `Try a different category, or clear the filters to see everything.` | filtered-empty message |
| `Clear filters` | filtered-empty action |
| `No notifications yet` | empty-inbox title |
| `Course announcements, payment updates and replies to your questions will land here.` | empty-inbox message |
| `Browse courses` | empty-inbox action |
| `Stay in the loop` | guest gate title |
| `Log in to get course announcements, payment updates and Q&A replies.` | guest gate message |
| `Log in` | guest gate action |

### Filter sheet

| String | Where |
|---|---|
| `Category` | section label |
| `Pick one` | category hint |
| `Type` | section label |
| `Pick any` / `{n} selected` | type hint |
| `Show results` | apply button |

### Settings screen

| String | Where |
|---|---|
| `These only control push alerts. Everything still appears in your notifications list.` | info strip |
| `Push notifications` | master switch title |
| `The master switch. Turn this off and nothing is pushed to this account on any device.` | master switch subtitle |
| `WHAT TO PUSH` | section label |
| `Course updates` / `Announcements, publishing changes and certificates` | switch 1 |
| `Payments & refunds` / `Checkout, payment confirmations and refund decisions` | switch 2 |
| `Q&A and forum replies` / `Answers to your questions and replies to your forum posts` | switch 3 |
| `Sign-in alerts, enrolment confirmations and review activity are always pushed while push is on — they're one-off and account-critical rather than a recurring stream.` | closing note |
| `Couldn't save your notification settings` | error snackbar |

### Profile menu row

| String | Where |
|---|---|
| `Notifications` / `Choose what gets pushed to this device` | Profile → Settings row |

### Push

| String | Where |
|---|---|
| `Course Fisher` | the push notification title, always (the body is the notification's `message`) |

---

## 27. Traps checklist — do not "fix" these

Each of these looks wrong and is right. Every one is either load-bearing or was
a real shipped bug.

1. **Route on `target`, never on `type` + `relatedId`.** The mapping is not
   guessable (`quiz_passed` → a course; `transaction_completed` → a course while
   `transaction_initiated` → a transaction) and it already drifted once
   server-side. A second copy in the client is exactly what the server-computed
   `target` exists to prevent.
2. **Ignore `deepLink` for in-app rows.** It exists for the *push* consumer.
   The parser deliberately does **not** fall back to it when `target` is absent —
   a missing `target` means "no destination", full stop. Parsing it would
   re-create the second routing source the contract forbids. Keep the field for
   the inspector.
3. **Ignore `targetType` and `targetCourseId`.** They are raw DB columns, null
   for everything but `class_cancelled`.
4. **`PATCH /:id/read` returns the row *without* `target`/`deepLink`.** Never
   replace your in-memory row with it — flip `isRead` on the row you have.
5. **An absent preference key means `true`.** Defaulting to `false` silently
   mutes a user who never opened the settings screen.
6. **PATCH only the switch that moved.** Sending all four clobbers a switch
   another device just changed.
7. **Keep the category switches' stored values when the master switch is off.**
   Grey them out; don't zero them.
8. **The badge comes from `GET /notifications/unread`, not from the loaded
   rows.** Counting `items` undercounts past page one.
9. **Infer "there may be more" from a full page** when neither `hasMore` nor
   `hasNextPage` is sent. Defaulting to `false` caps the list at page one.
10. **A category filter makes the SSE splice skip the list** (the badge still
    bumps). The client has no type→category mapping; the arrival lands on the
    next reconcile. This is correct, not a missing feature.
11. **Disable the receive timeout on the SSE request only.** An SSE socket is
    idle by design between 25-second heartbeats; the 3-minute app-wide timeout
    would kill it.
12. **`onResubscribe` must not fire on the *first* connect.** The caller has
    already paired that with a fresh load; firing it doubles every cold start's
    fetch.
13. **Swallow `heartbeat` frames and any frame with empty data.** Don't try to
    render them.
14. **A malformed SSE frame is logged and skipped — the stream continues.** One
    bad payload must not drop the connection.
15. **A malformed `createdAt` falls back to "now"; the row still renders.** One
    bad timestamp must not sink a page.
16. **An unknown `type` renders with a generic icon; it does not throw and does
    not affect routing.**
17. **`canOpen` and the tap must call the *same* resolver.** A chevron that
    promises a screen the tap won't deliver is exactly how announcements broke.
18. **A target with a `courseId` always degrades to the course** rather than
    dead-ending — including an *unknown* target type. Only a target with no
    course context at all resolves to nothing.
19. **`profile` and `my-learning` are switched to, not stacked.** They are shell
    branches.
20. **`transaction_completed` is the only type-driven override**, and its
    `relatedId` is only trusted when it **differs** from the course id. It has
    been observed repeating the course id.
21. **Pass `?courseId=` along with a candidate order id** so the destination
    screen can reject a mismatch and recover the right order.
22. **`DELETE /device-tokens/:token` must go out before sign-out**, bounded and
    guarded, and must be **skipped** when the session died on its own (it would
    401 — delete the token locally instead).
23. **Don't delete the push token on app shutdown.** It disables push for the
    next launch.
24. **A foreground push is only acted on when the live stream is down.**
    Otherwise it double-counts what SSE already delivered.
25. **Re-attempt token acquisition on resume when you have none.** A device
    that never produced a token stays unreachable for the whole session
    otherwise — the refresh signal never fires for a token that was never issued.
26. **Park the launch tap.** On a cold start it can resolve before the listener
    mounts, and a broadcast stream drops it.
27. **Register the background push handler at the entry point, before the app
    runs** (web: a root-scoped service worker, registered independently of the
    bundle). Lazy registration means a fresh install that never signed in has no
    background handler at all.
28. **`/notifications/filters` failing is silent.** Fall back to the four
    built-in categories; show nothing to the user.
29. **A device-token registration failure is silent.** No push, everything else
    works.
30. **Drop server-suggested filter values the client can't map** — an
    unrecognised category would be rejected by the API, and an unrecognised type
    can't be matched against arrivals.
31. **Hide the Filters button entirely when there are no usable chips.**
32. **Don't count the read-state filter in the Filters badge.** The segmented
    control already shows it.
33. **Mark-all, when the filter is "Unread only", must refetch** — that list is
    empty by definition afterwards.
34. **`applyQuery` clears the list before refetching**, so the skeleton shows
    instead of the previous filter's rows.
35. **The swipe never removes the row.** It only marks it read.
36. **Distinguish "empty because filtered" from "empty inbox".** Two different
    states, two different copy sets, two different actions.
37. **Group by calendar day, not elapsed hours.** 11pm yesterday reads
    "Yesterday" at 1am.
38. **Use a fixed chip height.** A wrap gives its children no height and the
    rows come out ragged.
39. **The filter sheet adds no scroll container, no horizontal padding and no
    bottom inset** — its host already supplies all three.
40. **Show "That's everything" only past 6 items.** A three-row inbox shouldn't
    be told it reached the end.
41. **Gate one-shot messages on an incrementing id**, not on "the message is
    non-null", or every unrelated re-render re-fires the last toast.
42. **Mint `linkingdreams://` without the underscore.** RFC 3986/1738 forbids
    `_` in a scheme; a standard URL parser returns null for the legacy spelling
    and App Store Connect rejects the upload. Accept both when parsing.
43. **Ids are positive integers; `0` is not "absent".** It routes and then 404s.
    Omit the field instead.
44. **`target: null` — not `{}`, and not a `type` with no ids.**

---

## 28. The web build — what a browser can and cannot do here

Everything in §§4–16 is plain HTTPS+JSON and works unchanged in a browser. The
two live channels are where the platforms diverge. Read this section before
estimating.

### 28.1 SSE works in a browser — but `EventSource` cannot send the bearer token

This is the single hard blocker in the chapter, and it is easy to miss until
integration.

The app authenticates the stream exactly like every other request: the same
interceptor puts `Authorization: Bearer <token>` on `GET /notifications/stream`.
**The browser's built-in `EventSource` API cannot set request headers** (it
accepts only `withCredentials`). So one of these three must be true, and the
backend has to confirm which:

| Option | How | Status |
|---|---|---|
| **A. `fetch` + `ReadableStream`** — recommended | `fetch('/notifications/stream', { headers: { Authorization: 'Bearer …', Accept: 'text/event-stream', 'Cache-Control': 'no-cache' } })`, then read `res.body` through a `TextDecoderStream` and parse SSE frames yourself | **Works today with no backend change.** It is also *exactly* what the Flutter app does — it reads a raw byte stream and parses the frames by hand (§14), so the frame parser is a direct port. Costs you the built-in auto-reconnect, which you must implement anyway (below). |
| **B. Cookie session** — `EventSource(url, { withCredentials: true })` | Requires the backend to accept a **session cookie** on `/notifications/stream`, the cookie to be set for the API origin, `SameSite`/CORS configured for cross-origin credentialed requests, and `Access-Control-Allow-Credentials: true` with a non-wildcard `Access-Control-Allow-Origin` | **UNVERIFIED.** Better Auth can issue cookies, and the web login flow may well get one — but nothing in this repo proves the notifications stream accepts cookie auth. **Ask the backend.** |
| **C. `?token=` query parameter** | `EventSource('/notifications/stream?token=…')` | **UNVERIFIED and not recommended.** There is no evidence the backend supports it, and a token in a URL lands in access logs, referrers and browser history. Do not assume it. |

Take **Option A** if the browser talks to `api.coursefisher.com` directly. It
needs no backend change, gives you header auth, and lets you reproduce the app's
exact reconnect semantics.

> **If you are following the engineering plan, there is a fourth and better
> option.** `90-WEB-BUILD-SPEC.md` (The Web Build Spec) §6.1 adds **Option D — a
> same-origin pass-through route**: your own server holds the token in an
> `HttpOnly` cookie, opens the upstream stream with the `Authorization` header,
> and pipes it to the browser. The browser then uses plain `EventSource` against
> your origin, needs no header, and gets the platform's framing and reconnection
> for free. **That is the recommended answer whenever the build has a server
> side** (which §3 of that chapter assumes), and it also removes the CORS
> prerequisite below. §28.2's reconnect rules still apply either way — with
> Option D you are in the `EventSource` case described at the end of that
> section, so you must detect reconnects yourself to fire the reconcile.

**CORS is a prerequisite either way.** The website will live on a different
origin from `https://api.coursefisher.com`, so the API must return
`Access-Control-Allow-Origin` for the site's origin and allow the
`Authorization`, `Accept` and `Cache-Control` request headers on
`/notifications/stream` (and on every other notification route).
**UNVERIFIED** — no CORS configuration is visible from the app.

**Buffering.** Send `Cache-Control: no-cache` and make sure no CDN or reverse
proxy in front of the site buffers `text/event-stream`. A buffering proxy turns a
live feed into a batch delivery and the symptom is "SSE works locally, not in
production". Nginx needs `proxy_buffering off;` for this path.

### 28.2 Reconnect, backoff and recovery on the web

With Option A you own the loop. Reproduce §14 exactly:

- backoff **1s, 2s, 5s, 10s, 30s**, then 30s forever; reset to the start on a
  successful connect;
- an aborted read caused by *your own* teardown is not a drop — schedule nothing;
- fire a **"resubscribed"** signal on every reconnect **except the first**, and
  have it re-fetch page 1 + the unread count;
- additionally reconnect + reconcile on `visibilitychange` → visible and on
  `online`. These are the browser's equivalents of app resume, and a laptop
  waking from sleep is the common case.
- **There is no `Last-Event-ID` resume.** The server sends no `id:` field, so
  reconnecting cannot replay what was missed. Reconcile is the only recovery —
  which is precisely why the resubscribe signal exists. Do not skip it.

If you use `EventSource` (Option B), it auto-reconnects with its own schedule,
which means you must detect reconnects yourself (via `onopen` after an `onerror`)
to fire the reconcile. Do not let a silent auto-reconnect happen without a
reconcile — a socket that dropped for 90 seconds has a gap in it and nothing
will ever fill that gap.

### 28.3 FCM web push — what it needs, and what does not exist yet

The in-app SSE feed covers a browser tab that is **open**. Push is what reaches
a user whose tab is **closed** — the equivalent of the mobile background case,
and the thing that makes "your manual payment was approved" arrive at all.

Everything on the API side already supports it: `platform: "web"` is one of the
three accepted values (§16, verified in the code), and the same FCM project
sends to any token registered under it.

What the web build needs that **does not exist in this repo**:

| Requirement | Status |
|---|---|
| A **Web app registered in the Firebase console** for project `course-fisher-2f8f2` | **Does not exist.** The generated Firebase options file **throws `UnsupportedError` for web** — only Android and iOS apps are configured. A new Web app must be created, yielding its own `apiKey`, `appId`, `authDomain`, `projectId` and `messagingSenderId`. The sender id is **`881310562687`** and the project id **`course-fisher-2f8f2`**. |
| A **VAPID key pair** (Web Push certificate) | **Does not exist.** Generate it in Firebase console → Project settings → Cloud Messaging → Web configuration, and pass the public key to `getToken({ vapidKey })`. Without it web token acquisition fails. |
| A **service worker at the origin root** — `/firebase-messaging-sw.js` | Must be written and served from the site root (its scope must cover the whole site). This is the direct analogue of the mobile background handler: the browser runs it with **none of your app's state**, exactly like the separate isolate. It must initialise Firebase itself with the same web config. |
| **HTTPS** | Service workers and Web Push require a secure context (`localhost` excepted). |
| **Permission prompt** | `Notification.requestPermission()`. Ask it **contextually**, not on first paint — a browser that gets a cold prompt is very likely to be denied permanently, and unlike mobile there is no OS settings round-trip the user is likely to make. |
| **Safari / iOS Safari** | Web Push requires macOS 13+ Safari 16.4+, and on iOS **only for a site added to the Home Screen** as a PWA (iOS 16.4+). Plan for a substantial share of users who can never receive web push, and make the in-app feed the primary channel accordingly. |

Behaviour mapping:

| Mobile state | Web equivalent | Notes |
|---|---|---|
| Foreground message | `onMessage` in the page | **Only act on it when your SSE stream is down** — same rule, same reason. The browser shows no notification for a foreground message; if you want one, call `ServiceWorkerRegistration.showNotification` yourself. |
| Background tap | service worker `notificationclick` → `clients.openWindow(url)` or focus an existing client and post it a message | Translate `data.targetType`/`targetId`/`courseId` (or `data.deepLink`) into a **web URL** via the table in §11. |
| Terminated tap | same `notificationclick` path | The "park the launch tap" problem reappears as *the SPA may not have booted when the click arrives*. Encode the destination **in the opened URL**, which sidesteps it entirely — this is one place the web is simpler than mobile. |
| Null-token retry on resume | Retry token acquisition on `visibilitychange` → visible (and after the permission state changes) when you don't have one | Same reasoning: a user who allowed notifications in site settings after dismissing the prompt. |
| Token rotation | `onTokenRefresh` has no direct web equivalent — **re-read the token on each app start** and POST it if it differs from the last one you registered | Web tokens can be invalidated by the browser (cleared site data, changed permission). Also delete the token and `DELETE` it server-side on sign-out. |

**The `platform` value a web client sends is `"web"`.** That is not a guess: the
platform enum has exactly three values — `ios`, `android`, `web` — and the
"anything else" branch already resolves to `web`, with `docs/student_api.md`
documenting the same three. **What the backend must confirm** is that its FCM
send path actually targets web tokens (a web registration token is a different
shape and the v1 API treats it the same, but nothing in this repo proves the
backend's sender does), and that it doesn't filter recipients by platform.

### 28.4 What the web can do better than the app

Small, cheap additions that the mobile shape made awkward:

- **A permalink per notification** — `/notifications/1042` backed by the
  never-called `GET /notifications/:id` (§12). Useful for support ("open this
  exact notification") and for a service-worker click that wants to rehydrate
  one row.
- **Filter state in the URL** — `?isRead=false&category=commerce&type=announcement&type=enrollment`.
  The query model maps one-to-one onto a query string, so a filtered list becomes
  shareable and survives a reload. Read it on mount into the store.
- **The favicon / tab title as a badge** — mirror `unreadCount` into
  `document.title` (`(3) Notifications · Course Fisher`) and, where supported,
  `navigator.setAppBadge(unreadCount)`. A closed-tab user gets the count without
  push.
- **A dropdown preview from the bell** — the first ~5 rows plus "See all",
  served from the same store, no extra request. The app pushes a full screen
  because that is what phones do.
- **Keyboard affordances** — `j`/`k` to move, `Enter` to open, `e` to mark read,
  `Shift+E` for mark-all. The swipe gesture has no web equivalent; an on-hover
  "Mark read" button on the row is the substitute.
- **Web-checkout relevance:** after a manual bank-QR proof upload, the student is
  waiting on a human. The SSE stream is what turns that wait into a live
  experience — a `transaction_completed` arrival is the moment to re-read
  `myEnrollmentStatus` on `GET /courses/:id/preview` and flip the course to
  owned. Do **not** poll the preview endpoint on a timer if the stream is up;
  reconcile on the stream event, and fall back to polling only while the stream
  is down. See `05-enrollment-payments-transactions-refunds.md`.

### 28.5 What the web must not do

- **Don't invent a gateway redirect route.** The website ships manual bank-QR
  checkout only; no notification type maps to a gateway return.
- **Don't build the admin notification routes** (`POST /notifications`,
  `/notifications/broadcast`, `PATCH`/`DELETE :id`).
- **Don't register a `linkingdreams://` protocol handler.** Map targets to web
  URLs (§11).
- **Don't store the bearer token where a service worker's `fetch` can leak it.**
  The service worker needs no API access — it only renders the notification the
  push carries and opens a URL on click.
- **Don't treat push as the source of truth.** It is a nudge. The list endpoint
  is authoritative; every live signal ends in a reconcile.

---

## 29. Backend gaps

Things the web build will want that the backend does not do today. Each is
phrased so it can be handed over as-is.

1. **Publish the `category` → `type` membership.** The client cannot evaluate a
   category filter locally, which is why a category-filtered list drops live SSE
   arrivals until its next reconcile (§14). Exposing the mapping — on
   `GET /notifications/filters`, e.g.
   `{ "categories": [{ "value": "commerce", "label": "Commerce", "types": ["transaction_initiated", …] }] }` —
   removes the only correctness hole in the live-merge logic. The parser already
   accepts objects with `value` + `label`, so adding a `types` array breaks
   nothing.
2. **Send the order id on `transaction_completed`.** The client currently opens
   the payment receipt by *course* and the screen looks the order up — a round
   trip, and it can pick the wrong order when a course has been paid for more
   than once. Either shape closes it, with **no client release required**:
   `"target": { "type": "transaction", "id": 4821, "courseId": 72 }` (preferred),
   or simply `"relatedId": 4821` carrying the **order** id rather than a copy of
   the course id.
3. **Confirm how `/notifications/stream` authenticates for a browser** —
   specifically whether it accepts a session **cookie** (`withCredentials`), and
   whether a bearer header on a `fetch`-based read is fine (it should be; it is
   what the app does). See §28.1.
4. **Confirm CORS** for the site's origin on every `/notifications/*` route,
   including the `Authorization`, `Accept` and `Cache-Control` request headers
   and the streaming response.
5. **Confirm the FCM sender targets web tokens** and doesn't filter recipients
   by `platform`. Also confirm there is no per-user device-token cap that a
   browser (one token per browser per profile, easily several per user) would
   blow through.
6. **Add `id:` fields to SSE frames** so a reconnect can send `Last-Event-ID`
   and replay the gap. Today the only recovery is a full page re-fetch. Optional,
   but it would remove a request per reconnect on a flaky connection.
7. **Document (or add) `GET /notifications/filters`.** It is in
   `docs/notifications_mobile.md` and the client calls it, but it is **absent
   from `docs/student_api.md`'s endpoint table**. Confirm it exists in
   production and pin its response shape.
8. **Document `?category=`.** Same situation: the client sends it and
   `docs/notifications_mobile.md` documents it, but `docs/student_api.md` lists
   only `type` and `isRead`. Confirm it is implemented and that it *intersects*
   with `type` rather than replacing it.
9. **Confirm `GET /notifications/:id` returns `target` and `deepLink`.** The
   contract says it must; nothing in this repo has observed it, because the app
   never calls it. A web permalink page would be the first real consumer.
10. **Consider a `total` on `GET /notifications`.** The envelope has `hasMore`
    but no count, so a web UI cannot show "1–20 of 137" or a page-number control.
    Infinite scroll works without it; conventional pagination does not.
11. **Fix or confirm the per-type `target` payloads.** The three failure modes
    that actually bite, in priority order: (a) **`courseId` missing on a
    course-nested target** (`module`, `assignment`, `lesson`, `qa_question`) — the
    tap opens nothing; this is the exact bug already observed with announcements;
    (b) **`target.id` missing on `transaction` / `forum_thread` / `course`
    targets** — the id *is* the route parameter; (c) **wrong id semantics** — a
    `module` target's `id` must be the module id, never the note/resource/
    announcement id.
12. **Give `qa_question` and `certificate` real destinations** as those screens
    ship. Today they degrade to the course (and `certificate` without a course
    degrades to My Learning).

---

## 30. UNVERIFIED items

Everything here is stated as unknown rather than guessed. Resolve each before or
during integration.

1. **Whether `/notifications/stream` accepts cookie auth** (and therefore
   whether `EventSource` with `withCredentials` works at all). §28.1.
2. **Whether a `?token=` query parameter is accepted on the stream.** No
   evidence; assume not.
3. **CORS configuration** on the API for a browser origin — response headers and
   allowed request headers, on the streaming route in particular.
4. **The exact `category` → `type` membership** for `commerce`, `content`,
   `account`, `review`. Not derivable from the client.
5. **Whether `GET /notifications/filters` exists in production**, and its exact
   response shape. The client's parser is deliberately loose because the docs
   never pinned it down, and it is absent from `docs/student_api.md`.
6. **Whether `?category=` is implemented**, and that it intersects with `type`.
   Documented in one doc, absent from the other.
7. **The response of `GET /notifications/:id`** — never called by the app, never
   observed.
8. **Whether the SSE heartbeat is exactly 25 s** in production. The client
   doesn't depend on the interval (it has no read timeout), but a web reverse
   proxy's idle timeout might.
9. **Whether the server ever sends `id:` or `retry:` SSE fields.** The client
   ignores both; unknown whether they are present.
10. **Whether any notification type other than `class_cancelled` ever populates
    the raw `targetType`/`targetCourseId` columns.** The docs say no; the client
    ignores them regardless.
11. **Whether the FCM backend can send to web registration tokens**, and whether
    it filters by `platform`.
12. **Whether there is a per-user device-token limit**, and its eviction policy.
    A browser generates a token per browser profile.
13. **Whether `/profile/notifications` gates guests.** The route has no
    redirect guard and the settings screen has no login gate of its own — a guest
    reaching it would get a 401-driven error view rather than the sign-in panel.
    In practice the Profile tab is where it is reached from, and that tab gates
    itself. Worth handling explicitly on the web: render the same
    **"Stay in the loop"** gate.
14. **Whether iOS suppresses foreground push banners despite the presentation
    options being set.** Recorded in the repo as untested on a real device.
15. **The exact `Failure` → title/message rendering** for each error class on
    these screens. The error view shows the failure's own icon, title and
    `displayMessage`; the per-class strings live in
    `01-architecture-and-api-foundation.md`.
16. **Whether `promotion` broadcasts really do arrive with `target: null`** in
    production, as documented. The client handles both shapes.
17. **Whether `promotion` push honours the preference switches at all.** It
    falls under no category switch, and unlike the other uncovered types it is
    not named in the "always pushed" list either. A promotional broadcast that
    ignores `pushEnabled` would be a compliance problem on the web (and in some
    app stores), so get this answered explicitly rather than inferred.
