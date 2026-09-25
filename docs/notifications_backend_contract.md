# Notifications — Backend Payload Contract (Mobile)

Audience: **backend team**. This is the exact payload the student mobile app
routes on, derived from the app's actual resolver
(`lib/feature/notification/presentation/notification_deep_link.dart`), not from
memory of the docs. Every requirement below is load-bearing: if a MUST is
violated the tap either dead-ends at the notification list or lands on the
wrong screen. Nothing here asks for new backend *features* — only that the
already-specified fields are actually populated.

## 1. Where the fields must appear

The same `target` object must be present on **all three read transports**:

| Transport | Field | Notes |
|---|---|---|
| `GET /notifications` (each row of `data[]`) | `target` | The list is the app's source of truth |
| `GET /notifications/:id` | `target` | |
| SSE `event: notification` payload | `target` | Live arrivals are spliced straight into the list — a stream row without `target` renders with no destination until the next reconcile |
| FCM push `data` block | `targetType`, `targetId`, `courseId` (+ `notificationId`, `type`, `deepLink`) | See §4 — **all values strings** |

`PATCH /notifications/:id/read` returning the raw row **without** `target` is
fine — mobile never routes on that response. No change needed there.

The app ignores `deepLink` for in-app rows and ignores the raw
`targetType`/`targetCourseId` DB columns entirely. Routing input is `target`
(REST/SSE) and `targetType`/`targetId`/`courseId` (push). Everything else is
display-only.

## 2. The `target` object

```jsonc
"target": { "type": "module", "id": 55, "courseId": 12 }   // or null
```

- `type` — string, one of the vocabulary in §3.
- `id` — **JSON number** (the app tolerates a numeric string, but numbers are
  the contract).
- `courseId` — JSON number, or omitted/null when there is genuinely no course
  context.
- A notification with no destination must send `target: null` (or omit it) —
  **not** an empty object, and not a `target` with `type` but no usable ids.

## 3. Per-type requirements — the actual contract

Legend: **id** / **courseId** columns state what mobile *consumes*.
"REQUIRED" = tap dead-ends without it. "unused today" = send it anyway; it
becomes load-bearing the day the dedicated screen ships, with no backend change.

| `type` | `target.type` | `target.id` must be | `target.courseId` |
|---|---|---|---|
| `welcome` | `profile` | not needed | — |
| `enrollment` | `course` | **course id — REQUIRED** | = id |
| `transaction_initiated` | `transaction` | **transaction id — REQUIRED** | null |
| `transaction_completed` | `course` (see below) | **course id — REQUIRED** | = id |
| `refund_approved` | `transaction` | **transaction id — REQUIRED** | null |
| `refund_rejected` | `transaction` | **transaction id — REQUIRED** | null |
| `course_published` / `course_unpublished` | `course` | **course id — REQUIRED** | = id |
| `course_completed` | `course` | **course id — REQUIRED** | = id |
| `certificate_issued` | `certificate` | certificate id (unused today) | course id when tied to one course, else null |
| `quiz_passed` | `course` | **course id — REQUIRED** (not the quiz id!) | = id |
| `announcement` | `course` | **course id — REQUIRED** (not the announcement id) | = id |
| `promotion` (course-scoped) | `course` | **course id — REQUIRED** | = id |
| `promotion` (broadcast) | — | send `target: null` | — |
| `review` (manual admin send) | `course` | **course id — REQUIRED** | = id |
| `qa_answer` | `qa_question` | question id (unused today) | **course id — REQUIRED** |
| `module_assignment` | `assignment` | assignment id (unused today) | **course id — REQUIRED** |
| `module_note` | `module` | **module id** (preselects the class) | **course id — REQUIRED** |
| `module_resource` | `module` | **module id** | **course id — REQUIRED** |
| `module_announcement` | `module` | **module id** | **course id — REQUIRED** |
| `module_query` | `module` | **module id** | **course id — REQUIRED** |
| `forum_reply` | `forum_thread` | **thread id — REQUIRED** | course id (fallback if thread ever unroutable) |
| `class_reminder` | `course` | **course id — REQUIRED** | = id |
| `class_cancelled` | `module` | **module id** | **course id — REQUIRED** |

### One request: `transaction_completed` should name the order

Mobile now opens the **payment receipt** for `transaction_completed`, not the
course — "your payment went through" is a receipt, and the receipt screen links
on to the course anyway. The payload doesn't carry the order id, so the app
resolves it: it looks up `GET /transactions/my` and picks the course's latest
settled order. That works, but it costs a round trip and can pick the wrong
order when a course has been paid for more than once.

Sending the order would remove both problems. Either shape is accepted, no
mobile release required:

```jsonc
"target": { "type": "transaction", "id": 4821, "courseId": 72 }  // preferred
"relatedId": 4821                                                // or just this
```

If `relatedId` carries the **order** id (not a copy of the course id, which is
what it currently sends), mobile uses it directly and only verifies it against
`courseId`. Until then the lookup path stays — nothing breaks either way.

### The three failure modes that actually bite

1. **`courseId` missing on a course-nested target** (`module`, `assignment`,
   `lesson`, `qa_question`). Those screens only exist inside the course shell;
   without `courseId` the resolver returns null and the tap opens nothing.
   *This is the exact bug already observed with announcements under the old
   `lesson` mapping.* It is the #1 thing to verify.
2. **`target.id` missing on `transaction` / `forum_thread` / `course`
   targets.** The id *is* the route parameter — `/transactions/:id`,
   `/forum/threads/:id`, `/courses/:id`. No id → dead tap (transaction/thread
   with a `courseId` degrade to the course; a course target degrades to
   nothing).
3. **Wrong id semantics.** For a `module` target, `id` is the **module id** —
   never the note/resource/announcement id. Mobile passes it as `?moduleId=`
   to preselect the live class; a non-module id silently falls back to the
   first playable class (works, but lands on the wrong class). Same family of
   mistake as sending the quiz id on `quiz_passed` — the target vocabulary
   names the *screen's* record, not the triggering row.

## 4. FCM push `data` block

Must mirror the REST `target`, as **strings** (FCM constraint — the app parses,
it does not cast):

```jsonc
{
  "notificationId": "1042",   // always — the persisted row's id
  "type": "module_note",      // always — the notification type
  "targetType": "module",     // = target.type   — omit entirely when target is null
  "targetId": "55",           // = target.id     — omit when absent
  "courseId": "12",           // = target.courseId — omit when absent
  "deepLink": "linkingdreams://module/55?courseId=12"   // optional; fallback only
}
```

- The app prefers `targetType`/`targetId`/`courseId` and only parses
  `deepLink` when they're absent — so if the explicit fields are correct,
  `deepLink` can be anything or missing.
- If you rely on `deepLink` alone: **mint `linkingdreams://`** (no underscore),
  format `scheme://{targetType}/{targetId}?courseId={n}`. Mobile's parser still
  accepts the legacy `linking_dreams://`, but iOS can no longer *register* that
  spelling — App Store Connect rejects an upload whose URL scheme carries an
  underscore (RFC1738) — so an underscored link followed from outside the app
  (Safari, an email) will not open it on iOS.
- A push with **no** destination must omit all three target fields (and
  `deepLink`) — mobile then opens the notification list. Don't send empty
  strings.

## 5. Invariants (all types)

- `target` semantics identical across list, single-fetch, SSE and push for the
  same notification.
- For `type: "course"` targets, `courseId` equals `id` (mobile tolerates
  either being present, but send both per the mapping doc).
- New notification types added later MUST still carry a well-formed `target`
  from this vocabulary (or null). Mobile routes unknown *types* by their
  target untouched; an unknown `target.type` degrades to the course when
  `courseId` is present, else the list — so a new target vocabulary word ships
  degraded until a mobile release, but never crashes.
- Ids are positive integers. `0` is treated as a real id by the router and
  will 404 on the target screen — never use `0` as "absent"; omit the field.

## 6. Backend self-check

For each row the API returns, assert:

```
target == null
  OR (target.type == 'profile')
  OR (target.type == 'course'        AND target.id != null)
  OR (target.type == 'transaction'   AND target.id != null)
  OR (target.type == 'forum_thread'  AND target.id != null)
  OR (target.type == 'certificate')                     // courseId optional
  OR (target.type IN ('module','assignment','lesson','qa_question')
        AND target.courseId != null)                    // id also set for module
```

Anything failing that predicate will be visible in the mobile debug build the
moment it arrives: the list logger prints
`⚠️ <type> without courseId — unreachable…` (tag `NOTIFY-RAW`), and a tap logs
`NO NAVIGATION for NotificationTarget(...)` (tag `NOTIFY`). Long-pressing the
row in a debug build shows the same verdict on screen with a Copy button.

## 7. What mobile does with a correct payload (for reference)

| `target.type` | Screen |
|---|---|
| `course` | Course detail — **except** on a `transaction_completed` row, which opens the payment for that course (`/transactions/course/:courseId`) |
| `module` | Course player, opened on module `id` |
| `assignment`, `lesson` | Course player |
| `transaction` | Transaction detail (`/transactions/:id` — must exist for the caller, 404 otherwise) |
| `forum_thread` | Forum thread |
| `profile` | Profile tab |
| `qa_question` | Its course (until a Q&A thread screen ships) |
| `certificate` | Its course, or My Learning (until a certificate viewer ships) |

One backend-side corollary of the transaction screen: `GET /transactions/:id`
must return the order for the **notification's recipient** — if a
`transaction`-targeted notification can ever reference an order the student
cannot fetch, the tap lands on an error screen.
