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
| REST calls | `feature/notification/services/notification_service_impl.dart` |
| SSE feed + reconnect | `feature/notification/services/notification_stream_service.dart` |
| FCM wrapper (permission, token, taps) | `feature/notification/services/push_service.dart` |
| App-wide state (badge, list, paging, session) | `feature/notification/cubit/notification_cubit.dart` |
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
`"Linking Dreams"`) and `body` (the notification's `message`). There is no
routing data, so a tap just refreshes the list + unread count and opens the
notifications screen (`_PushTapListener` in `feature/navigation`).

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
      "id": 1287,
      "type": "certificate_issued",
      "relatedId": 42,          // id of the related entity; may be null
      "message": "You earned a certificate for Flutter Basics 🎉",
      "imageUrl": null,          // optional thumbnail
      "isRead": false,
      "createdAt": "2026-07-24T08:15:00.000Z"
    }
  ],
  "meta": { "page": 1, "limit": 10, "hasNextPage": true }
}
```

`GET notifications/:id` — a single notification (same shape). `404` if it isn't
the caller's.

An unrecognised `type` parses to `NotificationType.unknown` rather than
throwing, so a type the server adds after a build ships still renders — it just
gets a generic icon and no deep link.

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
switch is on. Types **not** covered by any switch (welcome, enrollment,
instructor status, reviews) are always pushed while `pushEnabled` is on — they're
account-critical one-offs, not a recurring stream. Preferences affect **push
only**: the notification is still stored and appears in the list and SSE stream
regardless.

| Preference | Gates these types |
|---|---|
| `courseUpdates` | `announcement`, `course_published`, `course_unpublished`, `certificate_issued` |
| `transactionUpdates` | `transaction_initiated`, `transaction_completed`, `refund_requested`, `refund_approved`, `refund_rejected` |
| `qaUpdates` | `qa_question`, `qa_answer` |

That table is mirrored in `NotificationPreferenceKey` so the settings screen can
tell the user which notifications each switch actually silences.

---

## 6. Notification types a student sees

Grouped by the `category` bundle (full set in `NotificationType`):

- **commerce** — `enrollment`, `transaction_initiated`, `transaction_completed`,
  `refund_requested`, `refund_approved`, `refund_rejected`
- **content** — `announcement`, `review`, `course_completed`,
  `certificate_issued`, `quiz_passed`, `qa_question`, `qa_answer`,
  `module_published`, `module_assignment`, `module_note`, `module_resource`,
  `module_announcement`, `module_query`
- **account** — `welcome`, `instructor_approved`

`relatedId` + `type` drive deep-linking: `certificate_issued` → `relatedId` is
the course id, `transaction_completed` → the transaction id. The app only
deep-links course-shaped types today (see `NotificationVisuals.isDeepLinkable`)
— there's no transaction or Q&A-thread screen to land on yet, so those
notifications just mark themselves read.

---

## Typical mobile flow

1. **On login:** `NotificationCubit.ensureLoaded()` (from the navigation shell)
   registers the FCM token, opens the SSE stream, and fetches the unread count
   and first page.
2. **While foregrounded:** `event: notification` from the stream is applied to
   the list and badge live.
3. **While backgrounded/closed:** FCM push; on tap, the app opens, reconciles
   and shows the notifications screen.
4. **On the notifications screen:** filter chips, infinite scroll, tap to mark
   read (and deep-link where possible), "Mark all read" in the app bar.
5. **In settings:** Profile → Notifications reads/patches the preferences.
6. **On logout / token rotation:** `DELETE notifications/device-tokens/:token`.

---

## Native setup

Firebase (`course-fisher-2f8f2`) is wired for both platforms:

- **Android** — `google-services.json`, the FlutterFire Gradle plugin, the
  `POST_NOTIFICATIONS` runtime permission (API 33+) and the
  `FLUTTER_NOTIFICATION_CLICK` intent filter that routes taps back into Dart.
- **iOS** — `GoogleService-Info.plist` and the `remote-notification` background
  mode. The visible alert additionally needs the **Push Notifications**
  capability on the Runner target and an APNs key uploaded to the Firebase
  console; both are Xcode/console steps, not repo changes.
