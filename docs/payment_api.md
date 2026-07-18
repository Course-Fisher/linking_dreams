# Checkout & Payments — Frontend Integration Guide

A task-focused guide for **client developers** (web + mobile) integrating course
enrollment and payment. If you're staring at `POST /enrollments/intent`,
`POST /payments/:provider/initiate`, and `GET /payments/:provider/success` and
wondering _why there are so many endpoints and which one to call_ — start here.

> For the data model, state machine, and server internals, see
> [`docs/enrollment.md`](../enrollment.md). This guide is only about **what the
> client calls**.

---

## TL;DR — the happy path is **two** calls

```
1.  POST /enrollments/intent          → start enrollment / checkout
2.  (paid only) submit the returned gateway form, then
    GET  /payments/:provider/status/:providerRef   → confirm & unlock
```

Everything else is either **not called by you** (the gateway calls it) or is a
**retry-only** call you reach for after a failure. You never call `initiate`
first, and you _never_ call `success`/`failure` at all.

---

## The one thing that removes the confusion: who calls what

There are 4 payment-flow endpoints, but they belong to **three different
callers**. Most of the confusion is trying to call all of them from the app.

| Endpoint                                       | Called by                                             | When                                         |     You call it?     |
| ---------------------------------------------- | ----------------------------------------------------- | -------------------------------------------- | :------------------: |
| `POST /enrollments/intent`                     | **Your frontend**                                     | User taps "Enroll / Buy"                     | ✅ **always, first** |
| `GET /payments/:provider/status/:providerRef`  | **Your frontend**                                     | After checkout, to confirm                   |      ✅ **yes**      |
| `POST /payments/:provider/initiate`            | **Your frontend**                                     | Only to **retry** a failed/abandoned payment |    ⚠️ retry only     |
| `GET /payments/:provider/success` · `/failure` | **The payment gateway** (eSewa), via browser redirect | Automatically, after the user pays           |     ❌ **never**     |

So in the normal flow **you call two endpoints**: `intent`, then `status`. The
`success`/`failure` URLs are handed to the _gateway_ inside the intent response
(as `success_url` / `failure_url`) — the gateway's servers hit them, not you.

---

## Why so many endpoints? (the mental model)

Enrollment is modelled as **three separate records**, because a course can be
free (no purchase), a purchase can fail (no access), and a payment can be
retried across attempts:

```
enrollments      "this student has access to this course"   (the thing you care about)
   ▲
transactions     "an order was placed for X, for amount Y"  (provider-agnostic)
   ▲
payments         "attempt #N to pay that order via eSewa"    (one row per try)
```

The endpoints map onto that split:

- `POST /enrollments/intent` creates the **order** (`transaction`) _and_ kicks off
  the **first payment attempt**, returning a signed gateway form. One call does both.
- `POST /payments/:provider/initiate` creates **another payment attempt** for the
  _same_ order — that's all it's for (retries). It does **not** create an order,
  so it's useless as a first call.
- `GET /payments/:provider/success|failure` are the URLs the **gateway** redirects
  the browser to after payment. The backend re-verifies with eSewa server-to-server
  there and grants access. They're anonymous (the gateway redirect carries no login).
- `GET /payments/:provider/status/:providerRef` is **your** way to confirm — an
  idempotent poll that runs the same authoritative verification. It exists for the
  case where you didn't see the redirect (WebView closed early, network blip).

**Access is never granted by trusting the browser.** Both `success` and `status`
independently re-check with eSewa's Status Check API before unlocking. That's the
whole reason the flow isn't "one endpoint."

---

## Happy path — paid course

```
 App / Browser                       Backend                         eSewa
   │                                    │                               │
   │ 1. POST /enrollments/intent        │                               │
   │    { courseId, mode:"full" }       │                               │
   │───────────────────────────────────▶️  creates transaction(pending)  │
   │                                    │  + payment(initiated),         │
   │  { transaction, payment, status:   │  signs the form               │
   │◀️───────────────────────────────────  "pending" }                   │
   │                                    │                               │
   │ 2. submit payment.fields ──────────┼──────────────────────────────▶️│  hosted
   │    to payment.url (WebView/redirect)│                              │  checkout
   │                                    │                               │
   │                                    │   3. gateway redirects to      │
   │                                    │◀️── success_url (?data=…) ──────│
   │                                    │   backend verifies s2s, grants │
   │                                    │   access, 302 → app deep link  │
   │  4. observe redirect/deep link     │                               │
   │                                    │                               │
   │ 5. GET /payments/esewa/status/:ref │                               │
   │───────────────────────────────────▶️  re-verifies s2s, then         │
   │◀️───────────────────────────────────  { accessGranted: true }       │
```

Steps **1** and **5** are your only API calls. Step 3 is the gateway → backend
leg you never touch. Step 5 is idempotent and safe to call even if step 3
already granted access — treat it as the source of truth and don't gate unlock
on seeing the redirect.

---

## Happy path — free course / free tier (no payment)

`POST /enrollments/intent` returns immediately with `status: "completed"` (wholly
free course) or `status: "active"` (free tier on a paid course). **There is no
payment object and no step 2–5** — just unlock the course.

```jsonc
// wholly free course
{ "enrollment": { "accessType": "full", "status": "active", … },
  "status": "completed", "isFree": true }
```

Branch on the response: if there's no `payment` field, you're done.

---

## Step-by-step for the client

### 1. Before showing the button

`GET /enrollments/course/:courseId` → returns the existing enrollment or `null`
(not `404`). Use it to decide "Enroll" vs "Go to course".

### 2. Start checkout

```http
POST /enrollments/intent
{ "courseId": 42, "mode": "full" }        // "full" (whole course) is the default
```

- **Whole course:** just `courseId` (+ optional `mode:"full"`).
- **Free tier:** `mode: "free"` (unlocks only free sections; no payment).
- **Section-only (partial):** `sectionIds: [7, 9]` — omit `mode`.
- **Coupon:** `couponCode: "…"` (paid purchases only).
- **Gateway:** `provider: "esewa"` (default; only value today).

If the response has **no `payment`** → free, unlock now. Otherwise keep going.

### 3. Send the user to the gateway

The `payment` object is a ready-to-submit form — don't build it yourself:

```jsonc
"payment": {
  "provider": "esewa",
  "method": "POST",
  "url": "https://rc-epay.esewa.com.np/api/epay/main/v2/form",
  "fields": { "amount": "1125", "total_amount": "1125",
              "transaction_uuid": "ESEWA-3300-9f3ac1b2", "product_code": "EPAYTEST",
              "success_url": "…/payments/esewa/success",
              "failure_url": "…/payments/esewa/failure",
              "signed_field_names": "total_amount,transaction_uuid,product_code",
              "signature": "…" }
}
```

- **Web:** build an HTML `<form method="POST" action="{url}">` with a hidden input
  per `fields` entry and submit it (redirects the browser to eSewa).
- **Mobile:** POST the same fields in a WebView.
- **Save `payment.fields.transaction_uuid`** — that's your **`providerRef`** for
  step 5. Also keep `transaction.id` for retries.

### 4. Detect the return

The gateway sends the user back to `success_url`/`failure_url`; the backend
verifies and then **302-redirects to the app deep link**:

```
course_fisher://payment?status=success&txn=3300     # or status=failure
```

- **Mobile:** watch the WebView for that deep link, read `status`, close the WebView.
- **Web:** the backend redirect lands on your return route; read the query params.

Treat this only as a **signal to proceed** — not as proof of access. Confirm in step 5.

### 5. Confirm and unlock

```http
GET /payments/esewa/status/ESEWA-3300-9f3ac1b2
```

```jsonc
{
	"providerRef": "ESEWA-3300-9f3ac1b2",
	"payment": { "status": "completed", "providerTxnId": "000AWEO" },
	"transaction": { "id": 3300, "status": "completed" },
	"accessGranted": true,
}
```

- `accessGranted: true` → unlock; re-fetch `GET /enrollments/course/:courseId`.
- `accessGranted: false` + `payment.status: "pending"` → still processing, poll again.
- `payment.status: "failed"` → payment failed; offer retry (step 6).

Call this on WebView-close and/or after a short timeout. It's **idempotent** — a
successful poll after the redirect already granted access is a harmless no-op.

### 6. Retry a failed / abandoned payment

The order (`transaction`) is still `pending`, so **don't call `intent` again** —
that would 409. Start a fresh attempt on the same transaction:

```http
POST /payments/esewa/initiate
{ "transactionId": 3300 }
```

Returns a **new** `payment` object (new `transaction_uuid`/`providerRef` + fresh
signature). Go back to step 3 with it.

### 7. Resume an interrupted checkout (recover a lost `transactionId`)

Step 6 assumes you still hold `transaction.id` from step 2. If you don't — the app
was closed mid-payment, or the user returns later / on another device — then
`POST /enrollments/intent` comes back **`409` "…pending enrollment request…"**, and
that body carries **no `transactionId`**. `GET /enrollments/course/:courseId` won't
help either: a _pending_ payment hasn't created an enrollment yet, so it still reads
back `null`. Recover the order from the transactions list, then resume:

```http
GET /transactions/my?status=pending
```

Match the row whose `courseId` is the course being enrolled, take its `id`, and
resume at step 6 (`POST /payments/esewa/initiate { transactionId }`). Without this,
a user who dropped off mid-payment is stuck re-tapping "Enroll" and getting `409`
forever.

> Not every `409` is recoverable this way — `intent` also `409`s when you _already_
> have full access or a free-tier row. If `/transactions/my?status=pending` has no
> match for the course, treat the `409` as "already enrolled" and re-check
> `GET /enrollments/course/:courseId`.

---

## Field cheat-sheet (where the poll inputs come from)

| You need                                         | Get it from                                                               |
| ------------------------------------------------ | ------------------------------------------------------------------------- |
| `:provider` in the URL                           | `payment.provider` (e.g. `"esewa"`)                                       |
| `:providerRef` in the URL                        | `payment.fields.transaction_uuid`                                         |
| `transactionId` for retry                        | `transaction.id`                                                          |
| `transactionId` when you lost it (after a `409`) | `GET /transactions/my?status=pending` → row with matching `courseId` (§7) |

---

## Common mistakes

- ❌ Calling `POST /payments/:provider/initiate` **first**. It only retries an
  existing order — start with `POST /enrollments/intent`.
- ❌ Calling `GET /payments/:provider/success` from the app. That's the **gateway's**
  redirect URL; your app only observes the deep-link bounce-back.
- ❌ Unlocking the course on the redirect alone. Always confirm via
  `GET /payments/:provider/status/:providerRef` (or wait for the enrollment to read
  back with access) — the redirect can be spoofed/incomplete; the status check can't.
- ❌ Re-calling `intent` to retry → **409** (a pending transaction already exists).
  Use `initiate` with the `transactionId` — and if you no longer have that id (app
  restart, new device), recover it via `GET /transactions/my?status=pending` (§7).
- ❌ Sending `couponCode` / `sectionIds` with `mode:"free"` or on a wholly-free
  course → **400**.

---

## Error quick-reference

| Call                                          | Code  | Meaning                                                            |
| --------------------------------------------- | ----- | ------------------------------------------------------------------ |
| `POST /enrollments/intent`                    | `409` | Pending transaction exists, or already has full access / free tier |
|                                               | `404` | Course not found or unpublished                                    |
|                                               | `400` | `couponCode`/`sectionIds` on a free-tier/free course               |
| `POST /payments/:provider/initiate`           | `409` | Transaction is not `pending`                                       |
|                                               | `403` | Transaction not owned by caller                                    |
|                                               | `404` | Transaction not found · `400` unknown provider                     |
| `GET /payments/:provider/status/:providerRef` | `404` | Unknown `providerRef`                                              |

All endpoints require the Better Auth session cookie **except** the two gateway
callbacks (`success`/`failure`), which are anonymous by design.

---

## After purchase

- `GET /enrollments/history` — the "My Learning" list (paginated).
- `PATCH /enrollments/:id` `{ "status": "cancelled" }` — self-service cancel of an
  `active` enrollment. Course _completion_ is driven by lesson progress, not set here.
- `POST /refunds` — request a refund on a `completed` transaction (staff-approved).

Full request/response bodies live in
[`docs/api/student.md` §6](./student.md#6-enrollments--payments).
