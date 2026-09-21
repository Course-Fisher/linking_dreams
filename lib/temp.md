# Feature API guide

Complete API reference for the client feedback items, one section per item.
Each says whether the endpoint already existed or is new. All routes below
require a signed-in session (⁠ Authorization: Bearer <token> ⁠) unless marked
public.

---

## 1. Authentication & Account Management

*Change password — already works.*

⁠ POST /api/auth/change-password ⁠
⁠ jsonc
{ "currentPassword": "...", "newPassword": "...", "revokeOtherSessions": true }
 ⁠

*Forgot password (while logged out) — already works*, two flows:

•⁠  ⁠Reset link: ⁠ POST /api/auth/forget-password ⁠ with ⁠ { "email": "...", "redirectTo": "..." } ⁠
  sends an email with a link; the app completes it with
  ⁠ POST /api/auth/reset-password ⁠ — ⁠ { "newPassword": "...", "token": "..." } ⁠
  (token comes from the link).
•⁠  ⁠OTP code: ⁠ POST /api/auth/forget-password/email-otp ⁠ with ⁠ { "email": "..." } ⁠
  sends a 6-digit code; verify with
  ⁠ POST /api/auth/email-otp/reset-password ⁠ —
  ⁠ { "email": "...", "otp": "...", "password": "..." } ⁠.

*Change email — new.* Previously disabled; now enabled as a two-step OTP
flow, same UX as forgot-password's OTP option — no email link to tap.

Step 1 — request the change, OTP is sent to the *new* address:

⁠ POST /api/auth/email-otp/request-email-change ⁠
⁠ jsonc
{ "newEmail": "new@example.com" }
 ⁠

Step 2 — verify the code to actually change the email:

⁠ POST /api/auth/email-otp/change-email ⁠
⁠ jsonc
{ "newEmail": "new@example.com", "otp": "123456" }
 ⁠
Requires an active session (the user must be logged in as their current
account). Until step 2 succeeds, ⁠ GET /api/auth/get-session ⁠ still reports
the old email — nothing changes on step 1 alone.

---

## 2. Notifications — push, real-time feed, deep-linking

There are *two delivery channels*, and the app should use both:

•⁠  ⁠*Push (FCM)* — delivered while the app is backgrounded or closed.
  Requires the device to register its FCM token.
•⁠  ⁠*SSE stream* — a live in-app feed for updating the bell/badge in real
  time while the app is open.

The server persists every notification regardless of channel, so the list
endpoint is always the source of truth — push and SSE are just nudges.

### 2a. Register the device for push (FCM)

On login (and whenever FCM issues a new token), send the token to the server.
Re-registering the same token is safe — it upserts.

⁠ POST notifications/device-tokens ⁠
⁠ jsonc
{
  "token": "fmXk…the-FCM-registration-token",
  "platform": "android"   // "ios" | "android" | "web"
}
 ⁠

On logout (or when FCM rotates/invalidates the token), unregister it:

⁠ DELETE notifications/device-tokens/:token ⁠ — pass the FCM token in the path.
Only deletes a token owned by the caller. Returns ⁠ { "success": true } ⁠.

Push is only sent when the user's ⁠ pushEnabled ⁠ preference is on *and* the
notification's category preference (if any — see §2f) is on. A user with no
registered device tokens simply gets no push; the notification is still
stored and shown in the list.

### 2b. Push payload — new ⁠ data ⁠ block for deep-linking

Push messages are sent as an FCM ⁠ notification ⁠ with ⁠ title ⁠ (always
⁠ "Linking Dreams" ⁠) and ⁠ body ⁠ (the notification's ⁠ message ⁠), plus a ⁠ data ⁠
payload for deep-linking on tap:

⁠ jsonc
{
  "notification": { "title": "Linking Dreams", "body": "Payment approved" },
  "data": {
    "notificationId": "812",
    "type": "transaction_completed",
    "targetType": "course",
    "targetId": "42",
    "courseId": "42",
    "deepLink": "linkingdreams://course/42"
  }
}
 ⁠

Prefer ⁠ data.deepLink ⁠ on tap — it works even if the app was killed and FCM
handed you a bare data message. ⁠ targetType ⁠/⁠ targetId ⁠/⁠ courseId ⁠ are there
if you'd rather construct the route yourself. See §2e for the full
⁠ target.type ⁠ → screen mapping.

### 2c. Live stream (SSE) — in-app real-time feed

⁠ GET notifications/stream ⁠ — a Server-Sent Events stream scoped to the
caller. Keep it open while the app is foregrounded to update the badge live.

•⁠  ⁠⁠ event: notification ⁠ — ⁠ data ⁠ is one notification in the list shape
  (§2d). Push it onto the in-memory list and bump the unread badge.
•⁠  ⁠⁠ event: heartbeat ⁠ — sent every 25s with empty ⁠ data ⁠; ignore it. If the
  stream drops, reconnect and re-fetch the list to catch anything missed.

The stream is best-effort live delivery, not a guarantee — always reconcile
against ⁠ GET notifications ⁠ on reconnect and app resume.

### 2d. List notifications

⁠ GET notifications ⁠ — the caller's own notifications, newest first,
paginated.

| Query param | Type | Notes |
|---|---|---|
| ⁠ page ⁠ | number | 1-based, default ⁠ 1 ⁠ |
| ⁠ limit ⁠ | number | page size, default ⁠ 10 ⁠ |
| ⁠ isRead ⁠ | boolean | ⁠ true ⁠ / ⁠ false ⁠ to filter read state; omit for all |
| ⁠ type ⁠ | string (repeatable) | Filter by one or more types. Repeat the param: ⁠ ?type=enrollment&type=announcement ⁠ |
| ⁠ category ⁠ | string | A named bundle of types: ⁠ commerce ⁠, ⁠ content ⁠, ⁠ account ⁠, ⁠ review ⁠. Intersects with ⁠ type ⁠ when both are given |

⁠ jsonc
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
      "target": { "type": "certificate", "id": 42, "courseId": null },
      "deepLink": "linkingdreams://certificate/42",
      "createdAt": "2026-07-24T08:15:00.000Z"
    }
  ],
  "meta": { "page": 1, "limit": 10, "hasNextPage": true }
}
 ⁠

⁠ GET notifications/:id ⁠ — a single notification (same shape). ⁠ 404 ⁠ if it
isn't the caller's.

⁠ GET notifications/filters ⁠ — returns the categories and types worth
offering a student in a filter UI (advisory only; it never hides
notifications from the list).

### 2e. Deep-linking: ⁠ target ⁠ and ⁠ deepLink ⁠ — new

Every notification — in the list, on ⁠ GET :id ⁠, and on the SSE stream —
carries a ⁠ target ⁠ object and a convenience ⁠ deepLink ⁠ string alongside
⁠ relatedId ⁠, so a tap always has somewhere to go without the app having to
special-case each ⁠ type ⁠.

⁠ target ⁠ is ⁠ null ⁠ when a notification has nothing to navigate to (fall back
to opening the notification list). Otherwise:

| ⁠ target.type ⁠ | Screen |
|---|---|
| ⁠ course ⁠ | Course detail / "enter course" |
| ⁠ module ⁠ | Live class detail |
| ⁠ lesson ⁠ | Lesson player |
| ⁠ transaction ⁠ | Payment/transaction detail |
| ⁠ enrollment ⁠ | My courses |
| ⁠ certificate ⁠ | Certificate viewer |
| ⁠ assignment ⁠ | Assignment detail |
| ⁠ forum_thread ⁠ | Forum thread |
| ⁠ qa_question ⁠ | Q&A thread |
| ⁠ chat ⁠ | Course chat |
| ⁠ profile ⁠ | Account/profile |

⁠ target.courseId ⁠ is set whenever the target is nested inside a course (a
module, lesson, assignment, …), so the app can open the course shell first —
equal to ⁠ target.id ⁠ itself when ⁠ target.type ⁠ is ⁠ "course" ⁠.

### 2f. Unread count, marking read, preferences

| Method | Path | Purpose |
|---|---|---|
| GET | ⁠ notifications/unread ⁠ | ⁠ { "unreadCount": 3 } ⁠ — for the bell badge |
| PATCH | ⁠ notifications/:id/read ⁠ | Mark one as read; returns the updated row |
| PATCH | ⁠ notifications/read-all ⁠ | Mark all as read → ⁠ { "success": true } ⁠ |
| GET | ⁠ notifications/preferences ⁠ | Per-user push preferences (below) |
| PATCH | ⁠ notifications/preferences ⁠ | Update any subset of preferences |

⁠ jsonc
// GET notifications/preferences — all default to true
{
  "pushEnabled": true,        // master switch — off = no push at all
  "courseUpdates": true,      // announcements, publish/unpublish, certificates
  "transactionUpdates": true, // payment + refund updates
  "qaUpdates": true           // Q&A questions/answers
}
 ⁠
⁠ jsonc
// PATCH notifications/preferences — send any subset, rest unchanged
{ "qaUpdates": false }
 ⁠

⁠ pushEnabled: false ⁠ blocks all push. Otherwise, a notification whose type
falls under a category switch is only pushed when that switch is on. Types
not covered by any switch (welcome, enrollment, instructor status, reviews)
are always pushed as long as ⁠ pushEnabled ⁠ is on. Preferences affect **push
only** — the notification is still stored and appears in the list and SSE
stream regardless.

| Preference | Gates these types |
|---|---|
| ⁠ courseUpdates ⁠ | ⁠ announcement ⁠, ⁠ course_published ⁠, ⁠ course_unpublished ⁠, ⁠ certificate_issued ⁠ |
| ⁠ transactionUpdates ⁠ | ⁠ transaction_initiated ⁠, ⁠ transaction_completed ⁠, ⁠ refund_requested ⁠, ⁠ refund_approved ⁠, ⁠ refund_rejected ⁠ |
| ⁠ qaUpdates ⁠ | ⁠ qa_question ⁠, ⁠ qa_answer ⁠ |

### 2g. Class reminders and cancellation — new, automatic

Two new notification types fire automatically; no endpoint to call for them.

•⁠  ⁠⁠ class_reminder ⁠ — fires ~1 hour before a course's daily class window
  (⁠ startHour ⁠, see §3) opens, and again right at start time. Target:
  the current live-class module.
•⁠  ⁠⁠ class_cancelled ⁠ — fires to every enrolled student when an instructor
  cancels that day's class. Target: the cancelled module. The cancelled
  module also carries a ⁠ cancellationReason ⁠ field
  (⁠ GET courses/:courseId/modules ⁠, see §5) — show it inline on the day-wise
  screen too, in case the student missed the push.

### Typical mobile flow

1.⁠ ⁠*On login:* register the FCM token (§2a), open the SSE stream (§2c),
   fetch ⁠ GET notifications/unread ⁠ for the badge and ⁠ GET notifications ⁠
   for the list.
2.⁠ ⁠*While foregrounded:* apply ⁠ event: notification ⁠ from the stream to
   the list and badge live.
3.⁠ ⁠*While backgrounded/closed:* rely on FCM push; on tap, use
   ⁠ data.deepLink ⁠ to navigate directly.
4.⁠ ⁠*On the notifications screen:* page through ⁠ GET notifications ⁠, mark
   items read as they're opened, offer "mark all read".
5.⁠ ⁠*In settings:* read/patch ⁠ notifications/preferences ⁠.
6.⁠ ⁠*On logout / token rotation:* ⁠ DELETE notifications/device-tokens/:token ⁠.

---

## 3. Live Class — links, timing, absence notice

*Class links — already exist*, just not being read by the app. Per module
(full contract in §5):

⁠ GET courses/:courseId/modules ⁠ / ⁠ GET courses/:courseId/modules/:id ⁠
⁠ jsonc
{
  "id": 88,
  "title": "Week 3 — State management",
  "type": "regular",
  "status": "scheduled",           // draft | scheduled | live | completed | cancelled
  "joinClassUrl": "https://meet.google.com/...",
  "recordedClassUrl": "https://...",   // set once the class has run
  "liveStartedAt": null,               // actual start, stamped when status -> "live"
  "liveEndedAt": null,
  "cancellationReason": null
}
 ⁠

*Class timing ("9:00 PM – 10:00 PM") — already exists*, on the course, not
the module (one recurring daily window for the whole course):

⁠ GET courses/:id ⁠
⁠ jsonc
{ "startHour": "21:00:00", "endHour": "22:00:00" }
 ⁠

*Teacher absence notice — new.* When an instructor cancels a specific
class, the module's ⁠ status ⁠ becomes ⁠ "cancelled" ⁠ and ⁠ cancellationReason ⁠
is set:
⁠ jsonc
{ "status": "cancelled", "cancellationReason": "Teacher unwell — class moved to Friday" }
 ⁠
Show ⁠ cancellationReason ⁠ inline on the day-wise strip cell, in addition to
the ⁠ class_cancelled ⁠ push (§2g).

---

## 4. UI/UX & Layout Adjustments

*Chat — already real-time, not a UI gap.* The "requires a refresh"
complaint is almost certainly the app polling instead of subscribing:


GET courses/:courseId/chat/messages       // paginated history
POST courses/:courseId/chat/messages      // send (multipart, up to 10 files)
PATCH courses/:courseId/chat/messages/:id // edit (author only)
DELETE courses/:courseId/chat/messages/:id
GET courses/:courseId/chat/stream         // ← SSE, subscribe instead of polling
GET courses/:courseId/chat/unread
GET chat/unread                           // unread across every room the user is in


⁠ dart
final request = http.Request(
  'GET',
  Uri.parse('$baseUrl/courses/$courseId/chat/stream'),
)..headers['Authorization'] = 'Bearer $token';

final response = await client.send(request);
response.stream
    .transform(utf8.decoder)
    .transform(const LineSplitter())
    .listen((line) {
  if (line.startsWith('data:')) {
    final payload = jsonDecode(line.substring(5));
    // append to message list, bump unread badge
  }
});
 ⁠

One room per course cohort — everyone enrolled plus the instructor. There is
no 1:1/DM chat. Removing the "Course Content" section, moving Chat, and
restyling it like "Talk to Customer Care" are pure app-layout changes — no
API involved.

*Bill images — newly exposed.* The student who submitted a payment proof
can now read it back on their own transaction — previously the upload
endpoint accepted the image but the read paths never returned it to the
student.

⁠ GET transactions ⁠ / ⁠ GET transactions/:id ⁠ (the caller's own transactions)
⁠ jsonc
{
  "id": 501,
  "status": "pending",
  "paymentProofUrl": "https://res.cloudinary.com/.../signed...",  // now returned
  "contactPhone": "+977...",                                       // now returned
  "billImage": "https://...",     // already returned
  "invoiceImage": "https://..."   // already returned, once staff attach one
}
 ⁠
⁠ systemImage ⁠ stays staff-only. *Image URLs are signed and time-limited* —
fetch fresh from the API on each view, don't cache them past the session.

Upload flow (unchanged): ⁠ POST transactions/:id/payment-proof ⁠, multipart
with ⁠ file ⁠ + ⁠ phoneNumber ⁠.

---

## 5. Module Types API — full reference

Everything about ⁠ course_modules ⁠ — reading them as a student, and
creating/updating/deleting/submitting-to them as staff.

•⁠  ⁠Student read: ⁠ GET courses/:courseId/modules ⁠ (student session, enrolled only)
•⁠  ⁠Staff manage: ⁠ courses/:courseId/manage-modules ⁠ (admin/instructor session)

### 5a. Module ⁠ type ⁠ — widened from 2 to 5 values

| ⁠ type ⁠ | Renders as | Meaning |
|---|---|---|
| ⁠ regular ⁠ | Numbered *circle*, e.g. ⁠ 01 ⁠ | An actual class — instructor-added |
| ⁠ offer ⁠ | Labelled *rectangle* — "Offer" | Admin-inserted promotional slot |
| ⁠ payment ⁠ | Labelled rectangle — "Payment" | Admin-inserted payment reminder slot |
| ⁠ notification ⁠ | Labelled rectangle — "Notification" | Admin-inserted notice slot |
| ⁠ ad ⁠ | Labelled rectangle — "Ad" | Admin-inserted advertisement slot |

Matches the client's ⁠ (01) --- (02) --- [Payment] --- (03) ⁠ sketch directly:
⁠ regular ⁠ → circle, the other four → rectangle, and only admins can create
the four rectangle types (instructors can only add ⁠ regular ⁠).

*Colours are computed client-side*, not sent by the API — derive them from
⁠ status ⁠ + this module's ⁠ isCompleted ⁠ (⁠ GET modules/:moduleId/progress ⁠):

| State | Circle fill | Text |
|---|---|---|
| Completed | ⁠ #16A34A ⁠ (success green) | white |
| Current (⁠ status: "live" ⁠, or the next unstarted ⁠ regular ⁠ module) | ⁠ #D22C83 ⁠ (brand pink) | white |
| Upcoming | grey (⁠ #D1D7DC ⁠ / ⁠ #6A6F73 ⁠ in dark mode) | — |

The rectangle badge for each type uses a soft-tint palette: offer →
amber/warning, payment → green/success, notification → blue/info, ad →
neutral grey.

### 5b. ⁠ offerData ⁠ — the shared payload for all four slot types

Not just for ⁠ offer ⁠ — ⁠ payment ⁠, ⁠ notification ⁠, and ⁠ ad ⁠ reuse the exact
same jsonb shape. Every field is optional; use whichever the type needs.

⁠ ts
interface IOfferData {
  ctaUrl?: string;        // link a "learn more" / "pay now" button opens
  image?: string;         // banner image URL
  layout?: "cta" | "choices" | "info";
  choices?: {              // only meaningful when layout === "choices"
    id: string;
    label: string;
    description?: string;
    couponId?: number;
  }[];
}
 ⁠

⁠ layout: "choices" ⁠ requires *at least 2* non-empty ⁠ choices ⁠ — enforce
this client-side before submit.

### 5c. Reading modules — student

⁠ GET courses/:courseId/modules ⁠ — every published module the student can see
in this course, in ⁠ order ⁠.

⁠ jsonc
[
  {
    "id": 88,
    "title": "Week 3 — State management",
    "description": "...",
    "type": "regular",
    "offerData": null,
    "status": "scheduled",          // draft | scheduled | live | completed | cancelled
    "isAdminCreated": false,
    "cancellationReason": null,
    "isUnlocked": true,             // false if not yet purchased — offerData is null when locked
    "hasResponded": undefined       // only present (true/false) when type === "offer"
  },
  {
    "id": 91,
    "title": "Second installment due",
    "description": null,
    "type": "payment",
    "offerData": { "ctaUrl": "https://pay.example.com/...", "layout": "cta" },
    "status": "live",
    "isAdminCreated": true,
    "cancellationReason": null,
    "isUnlocked": true,
    "hasResponded": undefined
  }
]
 ⁠

⁠ GET courses/:courseId/modules/:id ⁠ — a single module. Returns the same
fields as the list plus ⁠ joinClassUrl ⁠, ⁠ recordedClassUrl ⁠, ⁠ liveStartedAt ⁠,
⁠ liveEndedAt ⁠ for every type — those four are simply ⁠ null ⁠ on a
⁠ payment ⁠/⁠ notification ⁠/⁠ ad ⁠ module, since nothing ever sets them. Only
⁠ hasResponded ⁠ (⁠ true ⁠/⁠ false ⁠) is type-gated, present solely when
⁠ type === "offer" ⁠. ⁠ 403 ⁠ if the student isn't enrolled/hasn't purchased it;
⁠ 404 ⁠ if unpublished.

*Only ⁠ regular ⁠ and ⁠ offer ⁠ have a real detail screen worth navigating to.*
⁠ payment ⁠, ⁠ notification ⁠, and ⁠ ad ⁠ are non-interactive — on tap, show
⁠ offerData ⁠ inline (a sheet/dialog is enough) rather than opening a module
detail route; nothing in the detail response adds information the list
didn't already have for these three.

### 5d. Submitting a response — ⁠ offer ⁠ type only

⁠ payment ⁠/⁠ notification ⁠/⁠ ad ⁠ have no submission action — they're
display-only. Only ⁠ offer ⁠ supports a student picking a choice.

⁠ POST courses/:courseId/modules/:id/respond ⁠

⁠ jsonc
// Request — choiceId is optional (omit for an info-only offer with no choices)
{ "choiceId": "choice-2" }
 ⁠
⁠ jsonc
// Response — the saved response row
{
  "id": 14,
  "moduleId": 91,
  "courseId": 12,
  "studentId": "usr_...",
  "choiceId": "choice-2",
  "createdAt": "2026-08-10T12:00:00.000Z"
}
 ⁠

Idempotent — submitting again for the same module *updates* the student's
previous choice rather than erroring or creating a duplicate (one response
per student per module). Errors:

| Status | When |
|---|---|
| ⁠ 400 ⁠ | Module isn't ⁠ type: "offer" ⁠, or the offer isn't published yet |
| ⁠ 403 ⁠ | Student isn't enrolled in the course |
| ⁠ 404 ⁠ | Module doesn't exist |

### 5e. Creating a module — staff

Two endpoints, gated differently, because a plain live class and a slot are
different trust boundaries:

⁠ POST courses/:courseId/manage-modules ⁠ — creates a *⁠ regular ⁠* class.
Instructors and admins both allowed. ⁠ type ⁠ in the body is ignored — the
server always creates ⁠ regular ⁠ here.

⁠ POST courses/:courseId/manage-modules/offers ⁠ — creates any of the **four
slot types** (⁠ offer ⁠/⁠ payment ⁠/⁠ notification ⁠/⁠ ad ⁠). Admin-only in
practice. ⁠ type ⁠ in the body selects which of the four; defaults to
⁠ "offer" ⁠ if omitted or invalid.

⁠ jsonc
// POST .../manage-modules/offers
{
  "title": "Second installment due",
  "type": "payment",
  "offerData": { "ctaUrl": "https://pay.example.com/...", "layout": "cta" },
  "status": "draft",
  "isPublished": false
}
 ⁠
⁠ jsonc
// 201 response — full staff shape
{
  "id": 91,
  "courseId": 12,
  "bundleId": null,
  "title": "Second installment due",
  "description": null,
  "order": 4,
  "type": "payment",
  "offerData": { "ctaUrl": "https://pay.example.com/...", "layout": "cta" },
  "joinClassUrl": null,
  "recordedClassUrl": null,
  "liveStartedAt": null,
  "liveEndedAt": null,
  "isPublished": false,
  "status": "draft",
  "price": null,
  "cancellationReason": null,
  "cancelledAt": null,
  "createdAt": "2026-08-10T12:00:00.000Z",
  "updatedAt": "2026-08-10T12:00:00.000Z",
  "createdBy": "usr_...",
  "isAdminCreated": true
}
 ⁠

⁠ title ⁠ is required (max 255 chars); everything else is optional. ⁠ type ⁠ is
*immutable after creation* — there is no way to convert a ⁠ regular ⁠ class
into a slot or vice versa; delete and recreate instead.

### 5f. Updating a module — staff

⁠ PATCH courses/:courseId/manage-modules/:id ⁠ — updates title, description,
links, status, price, publish state. **⁠ type ⁠ and ⁠ offerData ⁠ in the body
are silently ignored here** — editing ⁠ offerData ⁠ for any of the four slot
types goes through the dedicated endpoint below instead.

Setting ⁠ status: "cancelled" ⁠ (teacher absence) requires ⁠ cancellationReason ⁠
in the same request:
⁠ jsonc
{ "status": "cancelled", "cancellationReason": "Teacher unwell — class moved to Friday" }
 ⁠
The server stamps ⁠ cancelledAt ⁠ itself and fires the ⁠ class_cancelled ⁠ push
(§2g) to every enrolled student. Moving status *away* from ⁠ "cancelled" ⁠
clears both ⁠ cancelledAt ⁠ and ⁠ cancellationReason ⁠ server-side.

⁠ PATCH courses/:courseId/manage-modules/:id/offers ⁠ — the *only* way to
edit ⁠ offerData ⁠, for any of the four slot types (not just ⁠ offer ⁠ despite
the route name).
⁠ jsonc
{ "offerData": { "ctaUrl": "https://new-link.example.com", "layout": "cta" } }
 ⁠
⁠ 400 ⁠ if the module's ⁠ type ⁠ is ⁠ "regular" ⁠ — there's no ⁠ offerData ⁠ to
update on an actual class.

### 5g. Deleting a module — staff

⁠ DELETE courses/:courseId/manage-modules/:id ⁠ — a ⁠ regular ⁠ class can be
deleted by any instructor or admin. **Any of the four slot types can only be
deleted by a platform admin** — ⁠ 403 ⁠ for an instructor even if they created
the course.

### 5h. Other staff endpoints (reference)

| Method | Path | Purpose |
|---|---|---|
| GET | ⁠ manage-modules ⁠ | Paginated list, staff shape, all types |
| GET | ⁠ manage-modules/matrix ⁠ | Students × modules access/payment/attendance grid |
| GET | ⁠ manage-modules/:id/responses ⁠ | All students' offer responses (⁠ offer ⁠ type only) |
| PATCH | ⁠ manage-modules/reorder ⁠ | Bulk reorder by ⁠ { orders: [{id, order}] } ⁠ |
| PATCH | ⁠ manage-modules/price-split ⁠ | Admin-only: allocate course price across modules |
| GET/PATCH | ⁠ manage-modules/bundles ⁠ | Price-split bundles (admin-only) |

---

## 6. App Performance & Content

*App performance — no backend gap identified.* A few things worth checking
on the app side before assuming the backend is slow:
•⁠  ⁠*Curriculum in one call*: ⁠ GET courses/:courseId/curriculum ⁠ returns the
  full enrolled section/lesson tree in a single response, built specifically
  so mobile doesn't need to fetch sections then lessons per section.
•⁠  ⁠*Chat pagination is cursor-based on message ⁠ id ⁠*, not ⁠ createdAt ⁠ — pass
  the last-seen ⁠ id ⁠ back as the cursor, don't re-fetch from the top.
•⁠  ⁠*List endpoints paginate* (⁠ page ⁠/⁠ limit ⁠) — pulling ⁠ limit=100+ ⁠ on
  every screen instead of paging is a common self-inflicted slowdown.

*Recommendations — already exists and works anonymously.* If it "isn't
working" in the app, diff the exact request below against what the app is
sending:

⁠ GET courses/recommended?limit=10 ⁠ — no auth required, but personalizes if a
session is present.
⁠ bash
curl "$API_URL/courses/recommended?limit=10"
curl "$API_URL/courses/recommended?limit=10" -H "Authorization: Bearer $TOKEN"
 ⁠
Returns the same course-card shape as the course list/detail endpoints.

---

## Summary — what's new vs. what to wire up

| Feedback item | Status |
|---|---|
| Change password | Already works |
| Forgot password | Already works |
| Change email | *New* — OTP flow, ⁠ POST /api/auth/email-otp/request-email-change ⁠ + ⁠ /change-email ⁠ |
| Class reminders (T-60 / at start) | *New* — automatic push, §2g |
| Teacher absence notice | *New* — ⁠ status: "cancelled" ⁠ + ⁠ cancellationReason ⁠ |
| Class links (join/recording) | Already exist — wire up ⁠ joinClassUrl ⁠ / ⁠ recordedClassUrl ⁠ |
| Notification tap doesn't redirect | *New* — ⁠ target ⁠ / ⁠ deepLink ⁠ on every notification + push |
| Chat not real-time | Already exists — switch from polling to ⁠ GET .../chat/stream ⁠ (SSE) |
| Class timings (9–10 PM) | Already exist — ⁠ courses.startHour ⁠ / ⁠ endHour ⁠ |
| Bill images not visible to student | *New* — ⁠ paymentProofUrl ⁠ / ⁠ contactPhone ⁠ now returned |
| App slow to load | No backend gap identified |
| Recommendations not working | Already exists — verify the exact request above |
| Day-wise labels (4 types) | *New* — ⁠ type ⁠ widened to 5 values, full contract in §5 |
| Day-wise circles/colours | Client-side render rule, §5a |
| Remove "Course Content", move Chat, restyle it | App layout only — no API involved |


instrcutor photo is not displayed in instructor detail screen
in home screen there are many huge vertical unnecessary gaps, remove that 
