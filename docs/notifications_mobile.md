# Notifications API — mobile app

Everything the Flutter app needs to receive, list and manage a student's
notifications. All routes live under the `notifications` prefix and require a
signed-in session (`Authorization: Bearer <token>`). Admin-only routes
(`POST /notifications`, `/notifications/broadcast`, `PATCH`/`DELETE :id`) are
out of scope here.

There are **two delivery channels**, and the app uses both:

- **Push (FCM)** — delivered by Firebase Cloud Messaging while the app is
  backgrounded or closed. Requires the device to register its FCM token.
- **SSE stream** — a live in-app feed (`GET notifications/stream`) that updates
  the bell/badge in real time while the app is open and foregrounded.

The server persists every notification regardless of channel, so **the list
endpoint is always the source of truth** — push and SSE are just nudges. Every
live signal in the app therefore ends in a reconcile against
`GET /notifications`, never in state assembled from a payload.

---

## Where it lives in `lib/`

| Concern | File |
|---|---|
| Endpoint paths | `core/network/api_endpoints.dart` |
| Models (type enum, page, filters, preferences, query) | `feature/notification/models/` |
| Deep-link target parsing | `feature/notification/models/notification_target.dart` |
| Deep-link → route mapping | `feature/notification/presentation/notification_deep_link.dart` |
| REST calls | `feature/notification/services/notification_service_impl.dart` |
| SSE feed + reconnect | `feature/notification/services/notification_stream_service.dart` |
| FCM wrapper (permission, token, taps) | `feature/notification/services/push_service.dart` |
| App-wide state (badge, list, paging, session) | `feature/notification/cubit/notification_cubit.dart` |
| Push-tap routing | `feature/navigation/.../main_navigation_screen.dart` (`_PushTapListener`) |
| Settings state | `feature/notification/cubit/notification_preferences_cubit.dart` |
| Screens + bell | `feature/notification/presentation/` |

`NotificationCubit` is a **singleton** (registered in `core/di/service_locator.dart`)
because the bell badge and the list must never disagree, and because the SSE
stream and the device token belong to the session, not to a screen.

---

## 1. Register the device for push (FCM)

On login (and whenever FCM issues a new token), send the token to the server so
it can target this device. Re-registering the same token is safe — it upserts.

`POST notifications/device-tokens`

```jsonc
{
  "token": "fmXk…the-FCM-registration-token",
  "platform": "android"   // "ios" | "android" | "web"
}
```

On logout (or when FCM rotates/invalidates the token), unregister it:

`DELETE notifications/device-tokens/:token` — the FCM token in the path. Only
deletes a token owned by the caller. Returns `{ "success": true }`.

> Unregistering is itself session-protected, so the app calls
> `NotificationCubit.reset()` **before** `AuthCubit.signOut()` — after sign-out
> the request would 401 and the device would keep receiving the old account's
> push.

Push is only sent when `pushEnabled` is on **and** the notification's category
preference (if any — see §5) is on. A user with no registered device tokens
simply gets no push; the notification is still stored and shown in the list.

### Handling a push payload

Push messages are sent as an FCM `notification` with `title` (always
`"Course Fisher"`) and `body` (the notification's `message`), plus a `data`
block carrying the routing info. **Every `data` value is a string** — FCM
allows nothing else:

```jsonc
{
  "notificationId": "1042",
  "type": "class_reminder",
  "targetType": "module",
  "targetId": "88",
  "courseId": "12",                                    // only when there's course context
  "deepLink": "linkingdreams://module/88?courseId=12"
}
```

`targetType` / `targetId` / `deepLink` are omitted entirely when the
notification has no natural destination. On tap the app reads that block and
navigates (§7); with no destination it falls back to the notifications screen.
Handled for all three states in `_PushTapListener`: foreground and background
taps arrive on `NotificationCubit.onPushOpened`, and the tap that *launched* the
app is parked on the cubit (`takePendingPushOpen`) because `getInitialMessage()`
can resolve before the listener is mounted.

---

## 2. Live stream (SSE) — in-app real-time feed

`GET notifications/stream` — a Server-Sent Events stream scoped to the caller.
Held open while a session is active.

- `event: notification` — `data` is one notification in the *user shape*
  (see §3). Pushed onto the in-memory list, and the unread badge bumps.
- `event: heartbeat` — every 25s with empty `data`; ignored (it just keeps the
  connection alive).

The stream is in-process per server instance — best-effort live delivery, not a
guarantee. `NotificationStreamService` reconnects with backoff (1s → 30s) and
fires `onResubscribe` on every *re*connect so the cubit re-fetches the list and
picks up whatever was missed. The same reconcile runs on app resume.

> The app-wide receive timeout is disabled for this request only — an SSE
> connection is idle by design between heartbeats and would otherwise be killed.

---

## 3. List notifications

`GET notifications` — the caller's own notifications, newest first, paginated.

| Query param | Type | Notes |
|---|---|---|
| `page` | number | 1-based, default `1` |
| `limit` | number | page size, default `10` (the app sends `20`) |
| `isRead` | boolean | `true` / `false` to filter read state; omit for all |
| `type` | string (repeatable) | Repeat the param: `?type=enrollment&type=announcement` |
| `category` | string | A named bundle: `commerce`, `content`, `account`, `review`. Intersects with `type` when both are given |

The repeatable `type` param relies on Dio's default `ListFormat.multi`, which
encodes a `List` as `type=a&type=b` — see `NotificationQuery.toQueryParameters`.

```jsonc
// GET /notifications?page=1&limit=10
{
  "data": [
    {
      "id": 1042,
      "type": "class_reminder",
      "relatedId": 88,           // meaning depends on `type`; display/log only
      "message": "Your class \"Intro to Algebra\" starts in 60 minutes.",
      "imageUrl": null,          // optional thumbnail
      "isRead": false,
      "targetType": null,        // RAW column — almost always null, never route on it
      "targetCourseId": null,    // RAW column — ditto
      "createdAt": "2026-08-16T09:00:00.000Z",
      "target": { "type": "module", "id": 88, "courseId": 12 },   // COMPUTED
      "deepLink": "linkingdreams://module/88?courseId=12"        // COMPUTED
    }
  ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

Paging is **top-level** (`page` / `limit` / `hasMore`). `NotificationPage` also
still accepts the older `meta: { …, hasNextPage }` nesting, and infers "there's
more" from a full page if neither flag is sent — defaulting to `false` would
silently cap the list at page one.

`GET notifications/:id` — a single notification (same shape). `404` if it isn't
the caller's.

> `PATCH /:id/read` returns the **raw row**, without `target`/`deepLink`.
> `NotificationCubit` only uses it to confirm the optimistic flip, so the
> in-memory row keeps the target it already had.

An unrecognised `type` parses to `NotificationType.unknown` rather than
throwing, so a type the server adds after a build ships still renders — it just
gets a generic icon. Routing is unaffected either way, because the destination
comes from `target`, not from `type`.

### Filter menu

`GET notifications/filters` — the categories and types worth offering a student
in a filter UI. **Advisory only**: it never hides notifications from the list.
When it fails, the app falls back to the four locally-known categories.

---

## 4. Unread count & marking read

| Method | Path | Purpose |
|---|---|---|
| GET | `notifications/unread` | `{ "unreadCount": 3 }` — for the bell badge |
| PATCH | `notifications/:id/read` | Mark one as read; returns the updated row |
| PATCH | `notifications/read-all` | Mark all of the caller's as read → `{ "success": true }` |

Both marks are optimistic in the app and roll back on failure. The badge counts
*all* unread notifications, not just the loaded pages, which is why it's tracked
separately from the list.

---

## 5. Preferences

Per-user push preferences. All fields default to **on** until the user changes
them, so an absent key means `true`.

`GET notifications/preferences`

```jsonc
{
  "pushEnabled": true,        // master switch — off = no push at all
  "courseUpdates": true,      // announcements, publish/unpublish, certificates
  "transactionUpdates": true, // payment + refund updates
  "qaUpdates": true           // Q&A questions/answers
}
```

`PATCH notifications/preferences` — send any subset of the four booleans; the
rest are unchanged. The app patches only the switch that moved, so two rapid
toggles can't clobber each other.

```jsonc
// Turn off Q&A push, keep the rest
{ "qaUpdates": false }
```

**How preferences gate push:** `pushEnabled: false` blocks all push. Otherwise a
notification whose type falls under a category switch is only pushed when that
switch is on. Types **not** covered by any switch — `welcome`, `enrollment`,
`course_completed`, `quiz_passed`, the whole `module_*` family, `class_reminder`
and `class_cancelled` — are always pushed while `pushEnabled` is on: they're
account-critical or one-off, not a recurring stream. Preferences affect **push
only**: the notification is still stored and appears in the list and SSE stream
regardless.

| Preference | Gates these types |
|---|---|
| `courseUpdates` | `announcement`, `course_published`, `course_unpublished`, `certificate_issued` |
| `transactionUpdates` | `transaction_initiated`, `transaction_completed`, `refund_approved`, `refund_rejected` |
| `qaUpdates` | `qa_answer`, `forum_reply` |

That table is mirrored in `NotificationPreferenceKey` so the settings screen can
tell the user which notifications each switch actually silences.

---

## 6. Notification types a student sees

The DB enum has ~35 values, but most are instructor/admin-only. These are the
ones a **student** account actually receives (mirrored as
`NotificationType.studentFacing`), with the target the server resolves each to
— per the *Notification Types — Mobile Screen Mapping* doc revision:

| `type` | Fires when | `target.type` |
|---|---|---|
| `welcome` | Account created | `profile` |
| `enrollment` | Enrolled in a free course | `course` |
| `transaction_initiated` | Paid checkout started | `transaction` |
| `transaction_completed` | Payment confirmed or rejected | `course` |
| `refund_approved` / `refund_rejected` | Admin ruled on a refund | `transaction` |
| `course_published` / `course_unpublished` | An enrolled course changed state | `course` |
| `course_completed` | Finished all content | `course` |
| `certificate_issued` | Certificate auto-generated | `certificate` |
| `quiz_passed` | Scored at/above the pass mark | `course` |
| `announcement` | Instructor posted a course/lesson announcement | `course` (no announcement screen in the target vocabulary) |
| `promotion` | Admin promotional broadcast | `course` if scoped to one course, else **null** |
| `review` | Manual admin send only — no automatic trigger | `course` |
| `qa_answer` | Someone answered the student's question | `qa_question` |
| `module_assignment` | New assignment in a live-class module | `assignment` |
| `module_note` / `module_resource` / `module_announcement` | Instructor posted to a module | `module` |
| `module_query` | Staff replied to the student's module query | `module` |
| `forum_reply` | Someone replied to the student's thread/post | `forum_thread` |
| `class_reminder` | 60 min before / at start of an enrolled live class | `course` (reminders fire off the course's recurring `startHour`, not one module) |
| `class_cancelled` | A scheduled live class was cancelled | `module` (cancels one specific `course_modules` row) |

The rest (`refund_requested`, `course_rejected`, `course_review_*`,
`instructor_*`, `payout_released`, `student_checked_in`, `forum_thread`,
`forum_reported`, `forum_moderated`, `module_published`,
`module_assignment_submitted`, `offer_responded`) only ever go to instructors or
admins. They're still in `NotificationType` so a stray one renders with a proper
label rather than as "unknown" — and, like any unexpected type, routes purely by
its `target` (or falls back to the list).

---

## 7. Screen routing (in-app: `target` only — no deep linking)

Per the screen-mapping doc, **in-app rows are routed exclusively from the
`target` object** (`{ type, id, courseId }`) on `GET /notifications`,
`GET /notifications/:id` and the SSE event. The `deepLink` field is **ignored
for rows** — it exists for a different consumer (FCM push `data.deepLink`) and
is kept on `NotificationModel` only for the debug inspector. If `target` is
`null`, there is no destination: open the notification list, don't navigate.

**Never re-derive a screen from `type` + `relatedId`.** The mapping isn't
guessable and already drifted once server-side before being fixed centrally:

- `quiz_passed`'s `relatedId` is a *quiz* id, but there is no quiz screen — it
  resolves to `target.type: "course"`.
- `transaction_completed` targets the **course**, while `transaction_initiated`
  targets the transaction. (This is the one place the app overrides the server
  — see "The `transaction_completed` exception" below.)
- `announcement`'s `target.id` is the **course** id, not the announcement id.
- `class_reminder` targets the **course** even though the message reads like
  "a class" — reminders are scoped to the recurring schedule, not one session.
- `promotion` sometimes has no target at all and sometimes targets a course —
  depends entirely on how the admin composed that broadcast.
- The raw `targetType` / `targetCourseId` **columns** are null for everything
  except `class_cancelled`; the effective target comes from a server-side
  fallback table.

`NotificationDeepLink` (`presentation/notification_deep_link.dart`) is the only
place that turns a target into a route, and it switches on `target.type` alone.
It navigates through `AppRouter.router` rather than a `BuildContext`, so the
same call works from a list tap and from a push tap that arrives before any
notification screen is mounted. Each entry point returns `false` when there's
nothing to open, and the caller falls back to the list.

| `target.type` | Where it lands |
|---|---|
| `course` | Course detail (`target.id` is the course id; `courseId` always equals it) |
| `module` | Course player (`/courses/:courseId/learn?moduleId=`), opening that live class |
| `assignment`, `lesson` | Course player — assignments live in the module tabs, and a lesson target carries no section id. (`lesson` isn't currently produced by any student-facing type; handled for completeness) |
| `transaction` | **Transaction detail** (`/transactions/:id`) — `target.id` is the order id; `courseId` is always null here |
| `forum_thread` | Forum thread |
| `profile` | Profile tab (`go`, not `push` — it's a shell branch) |
| `qa_question` | Its course — no dedicated Q&A thread screen yet |
| `certificate` | Its course, or My Learning — no certificate viewer yet |
| unknown type / missing id | Its course when `courseId` is present, else the notification list |

### The `transaction_completed` exception

One notification type does not route by target alone: `transaction_completed`.
Its server target is the course, but the notification announces a payment, so
it opens the **payment receipt** (which itself links on to the course).

The order id isn't in the payload — `target.id` is the course id, and
`relatedId` has been observed repeating it (`relatedId: 72` next to
`target(course, id: 72, courseId: 72)`) — so it is never trusted blindly:

| Payload | Route | Why |
|---|---|---|
| `relatedId` absent, or equal to the course id | `/transactions/course/:courseId` | Indistinguishable from the course, so the screen looks the order up |
| `relatedId` different from the course id | `/transactions/:relatedId?courseId=…` | Can only be the order id; the course rides along as a cross-check |
| push (`data` carries no `relatedId`) | `/transactions/course/:courseId` | Same lookup path |

Resolution happens on the screen, not in the resolver, so the tap navigates
instantly and the wait is the screen's own loading state. `TransactionDetailCubit`
fetches the candidate, **rejects it if it belongs to a different course**, and
falls back to the course's latest settled order from `GET /transactions/my`. If
no order can be found the screen shows the error with a "View course" button —
degraded to where the old mapping went, never a dead end.

`transaction_initiated`, `refund_approved` and `refund_rejected` are untouched:
they already arrive as `transaction` targets and route straight through.

Give `qa_question`/`certificate` real routes as those screens ship; nothing
else changes.

### FCM push (`data.deepLink`) — the *other* consumer

Push payloads carry `targetType`/`targetId`/`courseId` plus a
`deepLink` URL; `NotificationTarget.fromPushData` prefers the explicit fields
and falls back to parsing the URL.

> **`Uri.parse` cannot read a legacy URL whole.** RFC 3986 forbids `_` in a
> scheme, so `Uri.tryParse` returns null for `linking_dreams://…`.
> `tryParseDeepLink` strips the prefix by hand — and accepts **both** spellings
> the docs have used (`linkingdreams://`, now canonical, and the legacy
> `linking_dreams://`). The same rule is why the underscored scheme can't be
> registered on iOS any more; see [Native setup](#native-setup).

---

## Typical mobile flow

1. **On login:** `NotificationCubit.ensureLoaded()` (from the navigation shell)
   registers the FCM token, opens the SSE stream, and fetches the unread count
   and first page.
2. **While foregrounded:** `event: notification` from the stream is applied to
   the list and badge live.
3. **While backgrounded/closed:** FCM push; on tap the app opens, reconciles,
   and follows `data.deepLink` to the course/module/thread — or the
   notifications screen when the push carries no destination.
4. **On the notifications screen:** filter chips, infinite scroll, tap to mark
   read and open the row's `target` (§7), "Mark all read" in the app bar.
5. **In settings:** Profile → Notifications reads/patches the preferences.
6. **On logout / token rotation:** `DELETE notifications/device-tokens/:token`.

---

## Native setup

Firebase (`course-fisher-2f8f2`) is wired for both platforms:

- **Android** — `google-services.json`, the FlutterFire Gradle plugin, the
  `POST_NOTIFICATIONS` runtime permission (API 33+), the
  `FLUTTER_NOTIFICATION_CLICK` intent filter that routes taps back into Dart,
  and a `VIEW` intent filter claiming `android:scheme="linkingdreams"` **and**
  the legacy `android:scheme="linking_dreams"`.
- **iOS** — `GoogleService-Info.plist`, the `remote-notification` background
  mode, and `CFBundleURLTypes` claiming the `linkingdreams` scheme. The visible
  alert additionally needs the **Push Notifications** capability on the Runner
  target and an APNs key uploaded to the Firebase console; both are
  Xcode/console steps, not repo changes.

> **The iOS scheme must not contain an underscore.** `linking_dreams` registers
> fine at runtime, but App Store Connect fails the upload during TestFlight
> processing: *"The following URL schemes found in your app are not in the
> correct format … schemes need to begin with an alphabetic character, and be
> comprised of alphanumeric characters, the period, the hyphen or the plus sign
> only (RFC1738)."* So iOS claims `linkingdreams` only. Android is lenient and
> keeps both claimed, and `NotificationTarget.schemes` parses both, so links
> already minted with the underscore still route — except when followed from
> outside the app on iOS, which the OS will no longer hand over.

The scheme registration is what lets the OS hand this app a `linkingdreams://`
URL opened from *outside* it (the payment gateway's return URL, a link in an
email). Push **taps don't use it** — FCM hands `data.deepLink` straight to Dart,
which is why in-app deep linking works without any URL-scheme plugin.

> Receiving an externally-opened `linkingdreams://` URL *inside Dart* would
> additionally need a plugin such as `app_links`: Flutter's built-in deep-link
> handling forwards only the path and query, and for a custom scheme the target
> type sits in the authority (`linkingdreams://module/88` → host `module`), so
> it would be dropped. `NotificationDeepLink.openUrl` is ready for that URL the
> moment such a plugin is added.
