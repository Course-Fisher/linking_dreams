# Enrolment, Payments, Transactions, Refunds — and Web Checkout

## Scope

This document specifies everything about money in Course Fisher: how a student
gets access to a course (free or paid), every payment method the mobile app
implements end to end, the order (`transaction`) record and its whole lifecycle,
invoices and payment-proof images, the refund request flow and its exact policy
rules, and the precise money-formatting rules. It is written for an implementer
building the **website**, which — unlike the iOS app — is allowed to sell. Every
endpoint path, query parameter, JSON key (including accepted aliases), enum wire
spelling, validation rule, timeout, poll count, and user-visible string below is
transcribed from the Flutter app's source and from `docs/payment_api.md` /
`docs/payment_api_2.md` / `docs/student_api.md`. Where the repo does not answer
something it is marked **UNVERIFIED** and repeated in the backend-questions
section. File paths appear only in parentheses, as provenance; you never need to
open them.

Base URL: `https://api.coursefisher.com` (dev `http://localhost:3000`). All
amounts are Nepali rupees, rendered `Rs.`.

## Contents

1. The three-record model — enrolments, transactions, payments
2. Endpoint inventory
3. Auth, conventions, and error shapes
4. `POST /enrollments/intent` — the single entry point to checkout
5. Access tiers, and what `mode` actually buys
6. Payment method A — eSewa
7. Payment method B — manual / bank-QR
8. Payment method C — Khalti
9. Installment bundles, and the checkout sheet
10. Idempotency, 409 recovery, and resuming an interrupted checkout
11. Transactions — list, detail, and the by-course addressing variant
12. Invoices, receipts, bills and proof images
13. Refunds
14. Money formatting
15. Enrolments — history, detail, status changes
16. The purchase gate — `inAppPurchasesAvailable`
17. Permissions and gating matrix
18. Notifications that land on a payment
19. Payments on the website — design guidance
20. Compliance note
21. Backend gaps and open questions

---

## 1. The three-record model — enrolments, transactions, payments

Money is modelled as **three separate records**, because a course can be free
(no purchase at all), a purchase can fail (no access), and one order can be paid
across several attempts (`docs/payment_api.md`):

```
enrollments      "this student has access to this course"     ← the thing you care about
   ▲
transactions     "an order was placed for X, for amount Y"     ← provider-agnostic, one per purchase
   ▲
payments         "attempt #N to pay that order via <provider>" ← one row per try
```

Consequences the web build must respect:

- **`POST /enrollments/intent` creates the order *and* the first payment
  attempt** in one call. It is always the first call.
- **`POST /payments/:provider/initiate` creates another payment attempt for the
  *same* order.** It does not create an order, so it is useless as a first call
  — it exists only for retries and for resuming an abandoned order.
- **`GET /payments/:provider/status/:providerRef` is the authoritative,
  idempotent verification.** The backend re-checks with the gateway
  server-to-server. Access is never granted by trusting a browser redirect.
- **A free course or a free tier produces an `enrollment` with no
  `transaction` and no `payment` at all.**

There is no "cart". One intent call buys one thing: a whole course, a set of
sections, or one installment bundle.

---

## 2. Endpoint inventory

"App" = the Flutter client actually calls it today. "Doc only" = it appears in
`docs/student_api.md` but nothing in the app calls it. Provenance for the app
column: `lib/core/network/api_endpoints.dart` plus the wallet services.

### Checkout

| Method | Path | App | Notes |
|---|---|:---:|---|
| `POST` | `/enrollments/intent` | ✅ | Always first. Free short-circuit or paid order + first attempt. |
| `POST` | `/payments/:provider/initiate` | ✅ | **Retry / resume only.** Body `{ "transactionId": <int> }`. |
| `GET` | `/payments/:provider/status/:providerRef` | ✅ | Authoritative, idempotent. Poll this. |
| `GET` | `/payments/:provider/success` | ❌ never | The **gateway's** browser-redirect return URL. Anonymous by design. |
| `GET` | `/payments/:provider/failure` | ❌ never | Same. |
| `GET` | `/settings/payment-qr` | ✅ | The one platform-wide manual-payment QR image. Auth only, no special permission. |
| `POST` | `/transactions/:id/payment-proof` | ✅ | `multipart/form-data`: `file` + `phoneNumber`. |

### Orders

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/transactions` | ✅ | Query `status`, `courseId`. **The app calls `/transactions`; `docs/student_api.md` documents `/transactions/my`.** See §21. |
| `GET` | `/transactions/:id` | ✅ | 404 if not the caller's. |
| `GET` | `/transactions/:id/invoice` | Doc only | `application/pdf` download. Never called by the app. |
| `POST` | `/transactions/:id/receipt` | Doc only | `multipart/form-data`, single `file`. Rate limited **5 requests / minute**. Never called — the app uses `payment-proof` instead. |
| `GET` | `/transactions/:id/receipt` | Doc only | Returns `{ "url": "…", "expiresAt": 1751520000 }` (unix seconds). Never called. |

### Refunds

| Method | Path | App | Notes |
|---|---|:---:|---|
| `POST` | `/refunds` | ✅ | `{ transactionId, reason }`, `reason` ≥ 3 chars. |
| `GET` | `/refunds` | ✅ | Query `status`, `page`, `limit` (app sends `limit: 100`). **Not in `docs/student_api.md`.** |
| `GET` | `/refunds/:id` | Wired, no caller | `RefundService.fetchRefund` exists; no UI reaches it. **Not in `docs/student_api.md`.** |

### Enrolments

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/enrollments/history` | ✅ | "My Learning". Paginated; app sends `page` (1) and `limit` (20). |
| `GET` | `/enrollments/course/:courseId` | ❌ | Documented as returning the enrolment or `null` (not 404). The app instead reads `myEnrollmentStatus` off `GET /courses/:id/preview`. |
| `GET` | `/enrollments/:id` | Wired, no caller | Path constant exists; nothing calls it. |
| `PATCH` | `/enrollments/:id` | ❌ | `{ "status": "cancelled" }` self-service cancel. Never called. |

### Supporting reads checkout depends on

| Method | Path | App | Notes |
|---|---|:---:|---|
| `GET` | `/courses/:id/preview` | ✅ | Course detail payload; carries `myEnrollmentStatus` — the app's **sole** source of truth for "have I bought this". |
| `GET` | `/courses/:id/modules/bundles` | ✅ | Installment bundles, caller-scoped ownership. |
| `GET` | `/courses/:id/modules` | ✅ | Cohort modules, each with `isUnlocked`; includes `type: "payment"` paywall slot cards. |

### Provider tokens

`:provider` is a URL segment, and the three values that appear in the repo are:

| Token | What it is | Where it is used |
|---|---|---|
| `esewa_sdk` | eSewa **Mobile SDK** product. Default in `PaymentService` on every method. | Mobile only. Its own transaction namespace. |
| `esewa` | eSewa **ePay v2 hosted web form**. Documented in `docs/payment_api.md` as "default; only value today" for web. | Web. |
| `manual` | Manual / bank-QR. Passed as `provider: 'manual'` to `intent`; there is no `/payments/manual/*` leg. | Both. |

**Never mix `esewa` and `esewa_sdk` refs.** They are different eSewa products
with separate transaction namespaces; a ref minted by one verified against the
other fails a real payment (`lib/feature/wallet/services/payment_service.dart`).

---

## 3. Auth, conventions, and error shapes

**Auth.** Better Auth, mounted at `/api/auth/*`. Every endpoint in this document
requires `Authorization: Bearer <session-token>` **except** the two gateway
callbacks (`/payments/:provider/success` and `/failure`), which are anonymous
because the gateway's redirect carries no login. `GET /courses/:id/preview` is
optional-auth: a token personalises it (that is where `myEnrollmentStatus` comes
from), and without one the field comes back null.

**Pagination envelope.** List endpoints take `page` (default `1`, min `1`) and
`limit` (default `10`, **max `100`**) and return:

```json
{ "data": [ /* items */ ], "page": 1, "limit": 10, "hasMore": true }
```

The app's list parser accepts either that envelope or a bare JSON array, and
yields `[]` for anything else (`lib/core/network/json_list_parser.dart`) — so a
response shaped unexpectedly renders as "empty", never as an error. Build the
web client the same way.

**Single-object envelopes.** Detail responses are parsed tolerantly too: the
order parser accepts a flat row or `{ "data": {…} }`; the proof-upload parser
accepts a flat row or `{ "transaction": {…} }`; the refund parser accepts a flat
row, `{ "data": {…} }`, or `{ "refund": {…} }`; the `initiate` parser accepts
`{ "payment": {…} }` or a flat body. Mirror this leniency — it is load-bearing,
because the backend is inconsistent about wrapping.

**Error body.**

```json
{ "statusCode": 404, "message": "Course not found", "error": "Not Found" }
```

The app extracts the user-facing message from `message`, else `error`, else
`detail`, and falls back to `Request failed (<status>).`
(`lib/core/network/failure_mapper.dart`). Status mapping used throughout:

| Status | Domain failure | Default user message when the body has none |
|---|---|---|
| `400` / other 4xx / 5xx | server failure, `statusCode` preserved | `Request failed (<code>).` |
| `401` | unauthorized | `Your session has expired. Please sign in again.` |
| `403` **with** a `code` field | server failure (code preserved, so callers can branch) | body's `message` |
| `403` **without** `code` | unauthorized | `Your session has expired. Please sign in again.` |
| `404` | not found | `We couldn't find what you were looking for.` |
| `422` | validation, `errors` map keyed by field | `Please correct the highlighted fields.` |
| connect/send/receive timeout | timeout | `The request timed out. Please try again.` |
| connection error | network | `No internet connection. Please check your network.` |

`409` therefore arrives as a **server failure with `statusCode: 409`**, which is
exactly what the checkout 409-recovery branch tests for (§10).

Validation errors are normalised from `{ "errors": { "reason": ["…"] } }` **or**
`{ "errors": { "reason": "…" } }` into `Map<field, List<String>>`, and the form
shows `errors[field].first` under the field.

**Timeouts.** Connect and receive timeouts are both **3 minutes**
(`lib/config/env/app_config.dart`). Request bodies are validated strictly
server-side: unknown fields are rejected.

**Request bodies are strict**: `docs/student_api.md` states unknown fields are
rejected, so do not send extra keys speculatively.

---

## 4. `POST /enrollments/intent` — the single entry point to checkout

This is the only way a student gains access to anything, free or paid.

### Request

```jsonc
POST /enrollments/intent
Content-Type: application/json
Authorization: Bearer <token>

{
  "courseId": 42,          // required, int
  "mode": "full",          // "full" (default) | "free" — OMITTED when sectionIds or bundleIds is sent
  "sectionIds": [3, 4],    // optional — section-only (partial) purchase
  "bundleIds": [7],        // optional — installment-bundle purchase
  "couponCode": "WELCOME10", // optional — paid purchases only
  "provider": "esewa_sdk",  // required by the app; "esewa" on web, "manual" for QR
  "image": "https://…",     // documented, optional — payment-proof image URL. App never sends it.
  "remarks": "Paid via eSewa" // documented, optional. App never sends it.
}
```

The app's body builder is mutually exclusive by construction
(`lib/feature/wallet/services/payment_service_impl.dart`):

```
if sectionIds is non-empty   → send "sectionIds",  omit "mode"
else if bundleIds non-empty  → send "bundleIds",   omit "mode"
else                         → send "mode" (default "full")
plus "couponCode" only when non-empty, plus "provider" always
```

Note what the app never actually sends in practice: **no call site passes
`sectionIds`, and no call site passes `mode: "free"`.** The parameters exist on
the service and are wired through, but every live path is either `mode: "full"`
(the default) or `bundleIds: [<one id>]`.

### Response — the free short-circuit

A wholly-free course (`isFree: true` on the course), or a paid course joined
with `mode: "free"`, returns immediately with **no `payment` object**:

```jsonc
// wholly-free course
{
  "enrollment": {
    "id": 512,
    "accessType": "full",
    "status": "active",
    "courseId": 42,
    "progress": { "totalModules": 11, "completedModules": 0, "progressPercent": 0,
                  "unlockedModules": 11, "hasLockedModules": false },
    "pricePaid": "0.00",
    "enrolledAt": "2026-09-01T04:10:00.000Z",
    "completedAt": null
  },
  "status": "completed",
  "isFree": true
}
```

```jsonc
// free tier on a paid course (mode: "free")
{ "enrollment": { "accessType": "free", "status": "active", "…": "…" },
  "status": "active", "isFree": true }
```

`status` is `"completed"` for a wholly-free course and `"active"` for a
free-tier join.

### Response — the paid path

```jsonc
{
  "transaction": {
    "id": 3300,
    "status": "pending",
    "courseId": 42,
    "course": { "id": 42, "title": "Flutter From Scratch" },
    "amount": "1125.00",
    "originalAmount": "1500.00",
    "discountAmount": "375.00",
    "createdAt": "2026-09-07T09:14:22.000Z"
  },
  "payment": {                       // ABSENT on the free path, and absent for provider "manual"
    "kind": "sdk",
    "provider": "esewa_sdk",
    "config": {
      "environment": "test",
      "clientId": "JB0BBQ4aD0Uq…",
      "secretId": "BhwIWQQADhIY…",
      "productId": "ESEWA_SDK-3300-9f3ac1b2",
      "productName": "Flutter From Scratch",
      "productPrice": "1125"
    }
  },
  "status": "pending",
  "isFree": false
}
```

### Field table — `EnrollmentIntentResult`

Provenance: `lib/feature/wallet/models/enrollment_intent_result.dart`.

| Field | Type | Nullable | Default when absent | Meaning / what the UI does |
|---|---|:---:|---|---|
| `status` | string | yes | `""` | `"completed"` (free course) / `"active"` (free tier) / `"pending"` (paid). Informational — branching is on `payment`/`isFree`, not this. |
| `isFree` | bool | yes | `false` | True on both free paths. **This is the branch the manual flow uses**, because manual responses never carry `payment`. |
| `enrollment` | object | yes | `null` | Present on the free path. Parsed only when it is a JSON object. |
| `transaction` | object | yes | `null` | The order. Present on the paid path (all providers). |
| `payment` | object | yes | `null` | Gateway config. **Present for eSewa, absent for `manual`.** |

Two derived branch rules, and they are **not** the same test:

- `requiresPayment == (payment != null)` — the eSewa branch. Used by
  `CheckoutCubit`: no `payment` → already enrolled, done.
- `isFree` — the manual branch. Used by `ManualCheckoutCubit`, because a paid
  manual order legitimately has no `payment` object, so `requiresPayment` would
  wrongly read as "free" for it.

### Errors

| Code | Meaning |
|---|---|
| `409` | A pending transaction already exists for this course, **or** the caller already has full access, **or** a matching free-tier row exists. The body carries **no `transactionId`** — see §10. |
| `404` | Course not found or unpublished. |
| `400` | `couponCode` or `sectionIds` sent with `mode: "free"` or on a wholly-free course. |

### What the app does with each outcome

`CheckoutCubit.startCheckout(courseId, {productName, couponCode, bundleIds})`
(`lib/feature/wallet/cubit/checkout_cubit.dart`):

1. Guard: returns immediately if `state.isBusy`.
2. Emit `processing`.
3. Call intent with `provider` defaulted to `esewa_sdk`. Note it **does not
   forward `productName`** to the request — the parameter is accepted and
   unused; the product name comes back from the server inside `payment.config`.
4. On success: `requiresPayment == false` → emit `enrolled`; otherwise stash
   `transaction.id` and open the gateway.
5. On failure: 409 → try the recovery path (§10); anything else → emit
   `failure` carrying the `Failure`.

`ManualCheckoutCubit.startCheckout(courseId, {couponCode, bundleIds})`
(`lib/feature/wallet/cubit/manual_checkout_cubit.dart`):

1. Guard on `isBusy`; emit `processing`.
2. Call intent with `provider: 'manual'`.
3. `isFree` → emit `enrolled`.
4. `transaction == null` (and not free) → emit `failure` with the literal
   message **"Could not start manual checkout. Please try again."**
5. Otherwise → load the order's current state + the QR, then emit
   `awaitingProof`.

---

## 5. Access tiers, and what `mode` actually buys

Access is granted **only** while the enrolment's status is `active` or
`completed`. `cancelled` and `refunded` grant nothing
(`docs/payment_api_2.md`, `docs/student_api.md` §6).

| Tier | How you get it | Lesson content | Resources / assignments | Backing record |
|---|---|---|---|---|
| **Anonymous** (no token) | — | preview only, via `GET /courses/:id` | none — `401` (those routes require auth) | none |
| **Signed in, not enrolled** | log in | preview + any `isFree` section | free sections' resources only; everything else `403` | none |
| **Free tier** | `mode: "free"` on a paid course | free sections + `isFreePreview` lessons | free sections' resources | `enrollments` row, `accessType: "free"` |
| **Partial** | `sectionIds: [...]` | the purchased sections' lessons | those sections' resources | `sectionEnrollments` rows + a `partial` membership row |
| **Full** | `mode: "full"`, or a wholly-free course | the whole course | all course + section resources | `enrollments` row, `accessType: "full"` |

Two server-side checks drive gating:

- **`hasFullCourseAccess`** — a whole-course enrolment with
  `accessType: "full"`. **Free tier does not satisfy this.**
- **`hasSectionAccess`** — the section is `isFree`, **or** the caller has
  full-course access, **or** they bought that section.

### `mode: "free"` is not a shortcut to full access

This is the single most important thing to carry over to the web build. A **paid**
course joined with `mode: "free"` grants **free-tier** access only: free
sections and preview lessons, and nothing else. Course-level quizzes,
non-free resources, completion, and certificates all require **full** access.
So a locked section reached from a free-tier enrolment leads straight back to a
purchase — the free join does not remove the paywall, it just moves where the
student meets it. Only a **wholly free (Rs. 0)** course grants full access
without a payment.

A free-tier member **can** upgrade: sending a full or partial purchase for the
same course is allowed and, on approval, **upgrades the same enrolment row** to
`accessType: "full"`.

### The app's own read of "have I bought this"

The app never calls `GET /enrollments/course/:courseId`. It reads
`myEnrollmentStatus` off the course preview payload
(`lib/feature/home/models/course_model.dart`):

| Wire value(s) | Enum | App behaviour |
|---|---|---|
| `"active"` | `active` | Purchased. Content unlocks; CTA becomes "Go to course". |
| `"payment_pending"`, `"paymentPending"` | `paymentPending` | An order exists but is unconfirmed. **Do not unlock.** CTA "Check payment status". |
| `"pending_verification"`, `"pendingVerification"` | `pendingVerification` | A manual proof is with an admin. **Do not unlock.** CTA "Payment under review". |
| anything else, including `null` | `none` | Not bought. Guests always land here. |

Both camelCase and snake_case spellings are accepted; anything unrecognised
degrades to `none` rather than throwing. Derived flags:
`hasPurchased = active`; `isPaymentPending = !hasPurchased && paymentPending`;
`isPendingVerification = !hasPurchased && pendingVerification`.

---

## 6. Payment method A — eSewa

eSewa exists in two forms, and they are separate products.

> **eSewa is currently switched OFF in the app's UI.** The gateway row is
> commented out of the checkout sheet's method list, and manual/QR is the only
> offered method (`lib/feature/wallet/presentation/widgets/payment_method_sheet.dart`).
> Everything behind it — `CheckoutCubit`, `EsewaService`, the SDK dependency,
> the `_PaymentMethod.esewa` branch — is untouched and reachable by
> uncommenting one row. The state machine below is live code and fully tested
> (`test/checkout_cubit_test.dart`); it is just not currently reachable by tap.

### 6a. eSewa Mobile SDK (`provider: "esewa_sdk"`) — what mobile does

Flow (`lib/feature/wallet/cubit/checkout_cubit.dart`):

```
startCheckout
  → POST /enrollments/intent { courseId, mode|bundleIds, couponCode?, provider: "esewa_sdk" }
  → no `payment`            → status = enrolled                    [free path, done]
  → `payment` present       → stash transaction.id, open native sheet
                            → status = awaitingGateway
  SDK fires onSuccess | onFailure | onCancel  — ALL THREE call confirmPayment()
  → confirmPayment: poll GET /payments/esewa_sdk/status/:providerRef
       accessGranted: true            → status = unlocked
       payment.status == "failed"     → status = paymentFailed  → offer Retry
       still pending after 4 attempts → status = paymentPending → offer "Check again"
  retryPayment
  → POST /payments/esewa_sdk/initiate { transactionId }   [NEVER re-intent]
  → new providerRef, open sheet again → awaitingGateway
```

#### `payment` object — `EsewaSdkPayment`

Provenance: `lib/feature/wallet/models/esewa_sdk_payment.dart`. The SDK fields
live under `config`; a **flattened** body (fields at the top level) is tolerated.

| Field | Path | Type | Default when absent | Notes |
|---|---|---|---|---|
| `provider` | top level | string | `"esewa_sdk"` | The `:provider` segment for status and retry. |
| `environment` | `config` | string | `"test"` | `"test"` or `"live"` — **selects the SDK environment, server-driven, not derived from the build flavour.** Compared case-insensitively against `"live"`; anything else means test. |
| `clientId` | `config` | string | `""` | |
| `secretId` | `config` | string | `""` | |
| `productId` | `config` | string | `""` | **This attempt's `providerRef`** — the value the status poll looks the payment up by. Changes on every retry. |
| `productName` | `config` | string | `""` | Label shown on the eSewa sheet. |
| `productPrice` | `config` | string **or** number, kept as an exact string | `""` | The final payable amount (list price minus coupon), computed **server-side**. |

**The backend owns every value here.** Credentials, environment, the final
`productPrice` and the `productId` all come from the server. Feed them to the
gateway **verbatim** — rounding, reformatting or recomputing the price makes the
server's amount verification fail on a real payment
(`lib/feature/wallet/services/esewa_service.dart`).

#### Status poll — `GET /payments/:provider/status/:providerRef`

```jsonc
GET /payments/esewa_sdk/status/ESEWA_SDK-3300-9f3ac1b2

{
  "providerRef": "ESEWA_SDK-3300-9f3ac1b2",
  "payment": { "status": "completed", "providerTxnId": "000AWEO" },
  "transaction": { "id": 3300, "status": "completed" },
  "accessGranted": true
}
```

| Field | Path | Type | Nullable | Default | Meaning |
|---|---|---|:---:|---|---|
| `providerRef` | top | string | yes | `""` | Echo of the ref polled. |
| `paymentStatus` | `payment.status` | string | yes | `"pending"` | Live gateway result: `completed` / `pending` / `failed`. |
| `accessGranted` | top | bool | yes | `false` | **The only field that unlocks the course.** |
| `providerTxnId` | `payment.providerTxnId` | string | yes | `null` | eSewa's own reference. Logged; not shown to the student. |
| `transactionId` | `transaction.id` | int | yes | `null` | |
| `transactionStatus` | `transaction.status` | string | yes | `null` | Parsed but never read by any UI. |

Derived predicates: `isPending = !accessGranted && paymentStatus == "pending"`;
`isFailed = paymentStatus == "failed"`.

Error: `404` on an unknown `providerRef`.

#### Polling behaviour, exactly

`CheckoutCubit.confirmPayment()`:

- **4 attempts, 3 seconds apart** (`_pollAttempts = 4`,
  `_pollInterval = Duration(seconds: 3)`); the delay is skipped after the last
  attempt, so worst case is 4 requests spanning ~9 s of waiting.
- Re-entrancy guard: returns immediately if `_providerRef` is null **or** the
  state is already `verifying`. It deliberately does **not** bail on the
  broader `isBusy`, because it is called *from* `awaitingGateway` — an earlier
  version did, and the eSewa success callback never reached the verify API, so
  the course never unlocked. That regression is pinned by
  `test/checkout_cubit_test.dart` ("success → confirmPayment verifies from
  awaitingGateway and unlocks").
- `accessGranted: true` → emit `unlocked`, stop.
- `isFailed` → emit `paymentFailed`, stop.
- Still pending → sleep and poll again. **Pending is never treated as a
  failure.**
- If the *poll request itself* keeps failing and the last attempt errors → emit
  `paymentPending` with `message` set to that failure's display message. The
  poll is idempotent, so inviting the student to check again is safe.
- All 4 attempts returned pending → emit `paymentPending` with the literal
  message **"Payment is still processing. Check again in a moment."**

#### Retry

`retryPayment()` requires a stashed `transactionId` and a non-busy state, emits
`processing`, and calls `POST /payments/esewa_sdk/initiate { transactionId }`.
**Never re-call `intent`** — the order is still `pending`, so intent would 409.
`initiate` returns a fresh `payment` object with a **new `productId`/
`providerRef`** and fresh signature.

`initiate` errors: `409` transaction is not `pending`; `403` transaction not
owned by the caller; `404` transaction not found; `400` unknown provider.

#### Mobile-specific wrinkle (not applicable to web, but explains the code)

The vendored `esewa_flutter_sdk` plugin is **unregistered for iOS** in this repo
(its `EsewaSDK.framework` needs a newer Xcode than the build machine has). The
service therefore fails fast on iOS with `onFailure("eSewa SDK is unavailable on
iOS in this build")` rather than letting an un-awaited `MissingPluginException`
land as an unhandled async error — which would have parked `CheckoutCubit` in
`awaitingGateway` forever with no callback ever firing.

There is also a debug-only bypass, `debugOpenEsewaBypassIntent()`, which opens
the native sheet with the test credentials baked into `AppConfig`
(`esewaClientId: "JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R"`,
`esewaSecretId: "BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ=="`, `productPrice: "10"`,
`productId: "debug-<millis>"`). It bypasses the order entirely, so the status
poll will not find a matching payment; it only proves the sheet launches. Its
call site is commented out. **Do not port this to the web.**

### 6b. eSewa ePay v2 hosted web form (`provider: "esewa"`) — what the web does

`docs/payment_api.md` documents the web shape. `intent` (and `initiate`) return
a **ready-to-submit form**, not an SDK config:

```jsonc
"payment": {
  "provider": "esewa",
  "method": "POST",
  "url": "https://rc-epay.esewa.com.np/api/epay/main/v2/form",
  "fields": {
    "amount": "1125",
    "total_amount": "1125",
    "transaction_uuid": "ESEWA-3300-9f3ac1b2",
    "product_code": "EPAYTEST",
    "success_url": "https://api.coursefisher.com/payments/esewa/success",
    "failure_url": "https://api.coursefisher.com/payments/esewa/failure",
    "signed_field_names": "total_amount,transaction_uuid,product_code",
    "signature": "…"
  }
}
```

Rules:

- **Do not build this form yourself.** Render `<form method="{method}"
  action="{url}">` with one hidden input per `fields` entry and submit it. The
  signature covers exactly the fields named in `signed_field_names`; changing
  any value invalidates it.
- **`payment.fields.transaction_uuid` is your `providerRef`** for the status
  poll. Save it. Also save `transaction.id` for retries.
- The `url` above is the **rc- (sandbox)** host, matching `product_code:
  "EPAYTEST"`. The production host/product code come from the server in the same
  fields — never hardcode either.

The return leg:

1. eSewa redirects the browser to `success_url` / `failure_url`.
2. **The backend** verifies server-to-server against eSewa's Status Check API,
   grants access, and then `302`s onward to the app deep link
   `course_fisher://payment?status=success&txn=3300` (or `status=failure`).
3. Your web return route reads the query parameters — and treats them **only as
   a signal to proceed**, never as proof of access.
4. Confirm with `GET /payments/esewa/status/:transaction_uuid`.

`GET /payments/:provider/success` and `/failure` are the **gateway's** URLs.
Your client must never call them.

### Common mistakes (from `docs/payment_api.md`, all still true)

- Calling `initiate` first. It only retries an existing order.
- Calling `success`/`failure` from the client.
- Unlocking on the redirect alone. The redirect can be spoofed or incomplete;
  the status check cannot.
- Re-calling `intent` to retry → `409`.
- Sending `couponCode`/`sectionIds` with `mode: "free"` or on a free course → `400`.

---

## 7. Payment method B — manual / bank-QR

The second checkout path, and **the only one currently live in the app**. The
student pays a platform QR code out of band, uploads a screenshot plus the phone
number they paid from, and an admin approves it. There is no gateway round trip,
no webhook, and **no authoritative status poll** — an admin decision is the only
thing that settles it.

### Flow

```
startCheckout
  → POST /enrollments/intent { courseId, mode|bundleIds, couponCode?, provider: "manual" }
  → isFree: true                    → status = enrolled                  [done]
  → no transaction (and not free)   → status = failure
                                      "Could not start manual checkout. Please try again."
  → transaction present             → _loadQrAndAwaitProof(transaction)
       GET /transactions/:id                (re-read: proof may already be in)
         isAwaitingReview            → status = awaitingProof, no QR fetched
                                       (the sheet shows "under review")
         otherwise:
       GET /settings/payment-qr
         success                     → status = awaitingProof (+ transaction + qr)
         failure                     → status = failure (+ transaction, + Failure)

submitProof(file, phoneNumber)
  → status = submittingProof
  → POST /transactions/:id/payment-proof   (multipart)
       success                       → status = submitted (+ updated transaction)
       failure                       → status = awaitingProof (+ Failure + message)
                                       — QR and order kept so the student can retry

409 on intent                        → same pending-order recovery as eSewa (§10),
                                       resuming the manual flow on the found order
```

### `GET /settings/payment-qr`

Auth only; no special permission.

```json
{ "paymentQrImageUrl": "https://res.cloudinary.com/…/platform-qr.png" }
```

| Field | Type | Default when absent |
|---|---|---|
| `paymentQrImageUrl` | string | `""` |

There is exactly **one platform-wide QR**, not one per course or per amount.
While it is loading, the sheet renders a square placeholder with a spinner
(aspect ratio 1:1); the image itself is drawn `contain` on a **white**
background with a hairline border, because a QR on a tinted surface can fail to
scan.

### `POST /transactions/:id/payment-proof`

`multipart/form-data`, exactly two parts
(`lib/feature/wallet/services/manual_payment_service_impl.dart`):

| Part | Type | Value |
|---|---|---|
| `phoneNumber` | text | The phone number the student paid from, trimmed. Free text; the client only checks it is non-empty. |
| `file` | file | The payment screenshot. Filename is the picked file's last path segment; content type is sniffed from the file extension. |

Response: the updated transaction, either flat or wrapped as
`{ "transaction": {…} }`. **The transaction stays `pending`** — submitted is not
approved. What changes is that `paymentProofUrl` becomes non-null, which is what
flips the derived `isAwaitingReview` flag.

Self-scoped to the caller's own transaction, and only while it is still
`pending`.

Client-side image constraints (`image_picker`): `maxWidth: 1600`,
`imageQuality: 85`. The picker offers **"Take photo"** (camera) and
**"Choose from gallery"**. The empty upload target reads
**"Camera or gallery · Image, max 10MB"** — note that 10 MB is **copy only**;
nothing in the client enforces it. **UNVERIFIED:** the server's actual accepted
MIME types and size limit.

### Manual checkout states — `ManualCheckoutStatus`

| State | Meaning | UI |
|---|---|---|
| `idle` | Nothing started. | — |
| `processing` | `intent` (or a 409 recovery lookup + QR fetch) in flight. | CTA spinner. Counts as busy. |
| `enrolled` | Free path completed. Defensive — manual is only offered for paid selections. | Refresh the course, show the success celebration. |
| `awaitingProof` | `transaction` is set and either `qr` is set (show the form) or the order already has proof (show "under review"). | Open the QR + upload sheet. |
| `submittingProof` | Upload in flight. | Button spinner, fields disabled. Counts as busy. |
| `submitted` | Proof accepted; order still `pending`. | Refresh the course (CTA picks up `payment_pending`), snackbar. |
| `failure` | An API call failed. | Error snackbar. |

`isBusy = processing || submittingProof`.

`copyWith` is deliberately **not** sticky for `failure` and `message`: both are
replaced (dropped to null) on every call, so a stale error never survives the
next transition. `reset()` returns the whole state to `idle` — it exists so the
flow starts clean when re-opened, though nothing currently calls it.

### The resumed-order subtlety

When a 409 recovery (or a re-open) lands on an order whose proof is **already**
submitted, the cubit emits `awaitingProof` — **not** `submitted` — and skips the
QR fetch. This is deliberate: `submitted` is reserved for a fresh submission in
*this* session, and the outer listener has a single "open the sheet" branch
keyed on `awaitingProof`. Emitting `submitted` there would either skip opening
the sheet or stack a second one. The sheet itself then decides which view to
render:

```
underReview = (status == submitted) || (transaction.isAwaitingReview ?? false)
```

### Exact manual-sheet copy

| Element | String |
|---|---|
| Title | `Pay via QR` |
| Blurb | `Scan the code below to pay, then upload your payment proof. An admin will review it shortly.` |
| Phone label | `Phone number used to pay` |
| Phone hint | `98XXXXXXXX` (numeric keyboard) |
| Screenshot label | `Payment screenshot` |
| Empty picker caption | `Camera or gallery · Image, max 10MB` |
| Picked-image overlay action | `Change photo` |
| Submit button | `Submit proof` |
| Error: no file | `Add a payment screenshot` (error snackbar) |
| Error: no phone | `Enter the phone number used to pay` (error snackbar) |
| Under-review title | `Payment under review` |
| Under-review body | `We've received your payment proof. An admin will review it shortly — check back on this course to see when it unlocks.` |
| Under-review button | `Got it` |
| Post-submit snackbar (on the course/learn screen) | `Payment proof submitted! An admin will review it shortly.` |

### How the student learns the outcome

There is **no poll and no push for manual approval** in the client. Approval
flips the course's own `myEnrollmentStatus` (`pending_verification` →
`active`), which the course-detail CTA reads on its next fetch. The student sees
it by re-opening or pull-to-refreshing the course. Tapping the CTA while
`pendingVerification` shows the snackbar **"Your payment is still under review.
We'll notify you once it's verified."** and does *not* re-fetch — there is
nothing new to learn from a gateway that does not exist.

Rejection sets the transaction to `failed` and puts the reason in
`adminRemarks`. That is **not terminal**: a fresh `intent` call starts a new
attempt.

---

## 8. Payment method C — Khalti

**Khalti is not implemented anywhere in this repository.** The project notebook
(`CLAUDE.md`) names "Nepali payments (eSewa / khalti)", but a full-text search
across `lib/`, `test/`, `docs/`, `pubspec.yaml` and the store metadata finds the
word **only** in that one notebook line. There is:

- no Khalti provider token (`:provider` has only `esewa_sdk`, `esewa`, `manual`),
- no Khalti SDK dependency,
- no Khalti service, model, cubit, or UI,
- no mention in any of the three API docs.

**UNVERIFIED — treat as a backend question (§21):** whether the backend has a
`khalti` provider at all, and if so its `payment` object shape (SDK config vs.
hosted form vs. e-wallet redirect), its `providerRef` semantics, and whether
`GET /payments/khalti/status/:providerRef` exists. Do not build a Khalti path
speculatively; the `:provider` URL segment means adding one later costs nothing
structurally.

---

## 9. Installment bundles, and the checkout sheet

### What a bundle is

An **installment bundle** is a group of the course's cohort modules sold
together at its own price — Course Fisher's way of letting a student pay a
cohort course off in stages rather than in one go. Bundles come from
`GET /courses/:id/modules/bundles`, and the response is **caller-scoped**: each
bundle states what *this* student already owns.

```jsonc
// GET /courses/42/modules/bundles
[
  {
    "id": 7,
    "courseId": 42,
    "title": "First month",
    "price": "0",
    "order": 0,
    "moduleIds": [101, 102, 103],
    "access": "bundle",
    "isUnlocked": true,
    "ownedModuleIds": [101, 102, 103],
    "pricePaid": "0",
    "purchasedAt": "2026-08-20T06:00:00.000Z",
    "createdAt": "2026-07-01T00:00:00.000Z",
    "updatedAt": "2026-07-01T00:00:00.000Z"
  },
  {
    "id": 8, "courseId": 42, "title": null, "price": "1500.00", "order": 1,
    "moduleIds": [104, 105], "access": null, "isUnlocked": false,
    "ownedModuleIds": [], "pricePaid": null, "purchasedAt": null
  }
]
```

| Field | Type | Default when absent | Notes |
|---|---|---|---|
| `id` | int | `0` | |
| `courseId` | int | `0` | |
| `title` | string | `null` | When null/blank the UI shows **`Installment {order + 1}`**. |
| `price` | string (decimal) | `"0"` | Parsed to a double; unparseable → `0.0`. |
| `order` | int | `0` | Display order, and how "the next payable installment" is chosen. |
| `moduleIds` | int[] | `[]` | Which classes this bundle unlocks. Non-int members coerce via `int.tryParse`, falling back to `0`. |
| `access` | string | `null` | `"bundle"` when bought as an installment, `"full"` when a whole-course purchase covers it. Null when not owned. |
| `isUnlocked` | bool | **`false`** | Absent means *not* owned — the safe default, since wrongly marking one owned would strand the student with no way to buy it. |
| `ownedModuleIds` | int[] | `[]` | Which of `moduleIds` the student actually holds. |
| `pricePaid` | string | `null` | May differ from `price` after a coupon or a price change. |
| `purchasedAt` | ISO 8601 | `null` | |
| `createdAt`, `updatedAt` | ISO 8601 | `null` | |

Derived: `isOwned = isUnlocked || purchasedAt != null` (the date is the fallback
for a payload that records a purchase without restating access);
`isPartiallyOwned = !isOwned && ownedModuleIds is non-empty && shorter than
moduleIds` — still worth buying, so it stays selectable;
`covers(moduleId) = moduleIds.contains(moduleId)`.

### How a bundle purchase differs from a course purchase

Only in the intent body: `bundleIds: [<id>]` instead of `mode`. Everything
downstream — the order, the gateway or QR leg, the status poll, the refund
eligibility — is identical. The app always sends **exactly one** bundle id
(`bundleIds: [_selectedBundle!.id]`), even though the parameter is a list.
**UNVERIFIED:** whether the backend accepts several ids in one call.

### Why a free course can still surface a purchase path

This is the trap that matters. **Bundles are priced independently of the
course.** A course with `isFree: true`, or one whose `displayPrice` is 0, can
carry a Rs. 1500 installment — and the player opens the checkout sheet for
bundles without consulting the course price at all
(`lib/feature/learn/presentation/screens/learn_screen.dart`). So:

- The course-detail CTA advertises **"Enroll for free"** when
  `course.isFree || any bundle.priceValue == 0`, and the price column reads
  **"Free"** — but the sheet behind it still lists the paid installments one tap
  below.
- Conversely a paid course whose first installment is Rs. 0 also advertises
  "Free", and the sheet **opens on that free bundle**, so the sheet delivers
  exactly what the button promised.
- A locked class inside an otherwise-free course reaches the same paid sheet via
  "Unlock for Rs. X".

For the web build: never derive "this course cannot be bought" from the course
price. Check the bundles too.

### The checkout sheet — `PaymentMethodSheet`

Opened by the course-detail "Enroll now" CTA (with `allowFullCourse: true`) and
by the player's unlock paths (with `allowFullCourse: false`, because a student
already part-way in cannot re-buy the whole course; the player also passes
`displayPrice: 0`, which is only ever read by the Full-course card it is not
showing).

Inputs: `courseId`, `courseTitle`, `displayPrice`, `originalPrice?`,
`hasDiscount`, `discountPercent?`, `bundles` (default `[]`),
`allowFullCourse` (default `true`).

**Opening selection** (`initState`): the first **not-owned** bundle priced 0, if
any; else, when `allowFullCourse` is false, the first not-owned bundle of any
price; else the Full-course option. Opening on the free bundle is what makes the
"Enroll for free" CTA honest.

**Layout.** Two decisions, drawn as deliberately *different* patterns so they
never read as one long list of look-alike radios: plans are standalone cards
(what you buy), methods are one grouped hairline-divided list (how you pay). A
running total sits in a pinned footer above the CTA, so the amount is always in
view however far the plan list scrolls. Sheet max height is 90% of the viewport
minus the keyboard inset, floored at 280.

**Step 1 — plans** (rendered only when `bundles` is non-empty):

| Element | Copy |
|---|---|
| Heading | `Choose your plan` (`allowFullCourse`) / `Choose an installment` |
| Caption | `Unlock everything at once, or pay by installment.` / `Pick the installment that covers the classes you need.` |
| Full-course card title / subtitle | `Full course` / `All N installment(s) included` |
| Full-course badge | `Save Rs. X` — only when **no** bundle is owned and the bundles' prices sum to more than `displayPrice`. Suppressed once anything is owned, because comparing the full price against money already spent is not an honest saving. |
| Bundle card subtitle | `N module(s)` |
| Bundle badge | `Owned` / `Free trial` (price 0) / none |

An **owned** bundle stays on the list — that is how the student sees where their
access reaches — but stops behaving like an option: no tap, no radio, a tick, a
struck-through price and muted copy.

**Step 2 — payment** (heading `How you'll pay`, numbered `2` only when there
were plans to pick):

| Row | Title | Subtitle | State |
|---|---|---|---|
| eSewa | `Pay with eSewa` | `Instant — verified automatically` | **commented out** |
| Manual | `Manual transaction (pay via QR)` | `Scan, upload proof — an admin reviews it shortly` | live, and the default selection |

Plus a coupon field: label `Coupon code (optional)`, hint `e.g. WELCOME10`.

**Free selection** replaces the whole payment step (both the method list and the
coupon field would be dead controls) with a success-tinted notice:
`No payment needed` / `You'll be enrolled instantly` — or
`You'll be enrolled in {bundleTitle} instantly`.

**Everything owned** (only reachable from the player, where Full course is not
offered): `You already own every installment` /
`If a class is still locked, pull to refresh the course — access can take a
moment to land.` The CTA goes flat rather than starting a checkout for nothing.

**Footer:** `Total` on the left; struck original price then the bold total on the
right; a `{discountPercent}% off applied` pill underneath when a discount is
showing; CTA **`Start a free trial`** when the selection is free, else
**`Continue`**. Discount decorations apply to the Full-course selection only —
a bundle carries no discount fields.

**On Continue** (`_continue`): the sheet **pops first**, then dispatches. A
coupon typed before switching to a free option is dropped, not smuggled through
(`couponCode = null` when the field is empty *or* the selection is free).
`bundleIds` is `[selectedBundle.id]` for a bundle selection, `null` for Full
course. Then `CheckoutCubit.startCheckout` or
`ManualCheckoutCubit.startCheckout` per the selected method.

One motion detail worth copying: switching from a free plan to a paid one
**scrolls the freshly revealed payment step into view** after the 240 ms expand
animation (or immediately under reduce-motion), because a checkout that silently
grows a required step below the fold is how people end up distrusting the
Continue button.

### The `payment` module slot — a paywall inside the player

The cohort module feed (`GET /courses/:id/modules`) can contain a
`type: "payment"` card. It carries **no price of its own** — it says *that* the
way on costs money; the bundle ladder says *what*
(`lib/feature/learn/presentation/widgets/payment_slot_section.dart`).

The target is `nextPayableBundle`: the **lowest `order`** among bundles the
student does not own. Null once everything is paid for.

| Condition | Rendering |
|---|---|
| A payable bundle exists | The module's own pitch (video beats image), then a price panel — `{bundle.displayTitle}` / `Unlocks N class(es)` (or `Unlocks the next classes` when `moduleIds` is empty) / `Free` or `Rs. X` — then one button: **`Unlock for free`** (price 0) or **`Pay Rs. X`**, then the footnote **`Pay by QR. Your classes unlock as soon as the payment clears.`** (the eSewa-era wording `Pay with eSewa or by QR. …` is retained in a comment). |
| Nothing left to buy, some class still locked | `Payment received` / `Access can take a moment to land — pull to refresh if a class is still shut.` |
| Nothing left to buy, nothing locked | `You're all paid up` / `Every class in this course is yours.` |

The button is disabled while either checkout cubit is busy.

A locked class's hero card offers the same purchase when
`module.isLocked && canUnlock(module.id)` — i.e. a bundle covers it **and** the
student does not already own that bundle. An owned bundle over a still-locked
module means the backend has not caught up, and selling it twice is the one
thing not to do; the hero then shows `Locked for now` /
`This class unlocks when your enrollment is active.` instead. With a payable
bundle it shows `Locked for now` /
`{bundle.displayTitle} covers this class (N class(es)).` plus
**`Unlock for free`** / **`Unlock for Rs. X`**.

---

## 10. Idempotency, 409 recovery, and resuming an interrupted checkout

This is the single most easily-missed piece of the flow, and without it a
student who dropped off mid-payment is stuck re-tapping "Enroll" and getting
`409` forever.

### The problem

`POST /enrollments/intent` `409`s when a pending transaction already exists for
the course — and **the 409 body carries no `transactionId`**. Nor does
`GET /enrollments/course/:courseId` help: a *pending* payment has not created an
enrolment yet, so it still reads back `null`. Meanwhile the client may well have
lost `transaction.id`: the app was killed mid-payment, the student came back a
day later, or they are on a different device. In the mobile app this is
structural — both checkout cubits are registered as **factories** and provided
per-screen, so `_transactionId` and `_providerRef` die with the screen.

### The recovery

Both cubits implement the same three-step recovery
(`CheckoutCubit._handleIntentFailure` / `ManualCheckoutCubit._handleIntentFailure`):

```
intent fails
  → is it a server failure with statusCode == 409?
      no  → emit failure, done
      yes → GET /transactions?status=pending           (the app's path; docs say /transactions/my)
            find the FIRST row where courseId == <the course> AND status == "pending"
              found     → resume on it
                            eSewa : POST /payments/esewa_sdk/initiate { transactionId }
                            manual: GET /transactions/:id  then  GET /settings/payment-qr
              not found → emit the original 409 failure (its message comes from the API)
```

Matching is a **linear scan for the first match**, not a ranked pick — for a
pending order any match is as good as another.

**Not every 409 is recoverable this way.** `intent` also 409s when the caller
*already* has full access or a free-tier row. When the pending-transactions
lookup finds no match for the course, treat the 409 as "already enrolled":
surface the server's message and re-check the course's enrolment state
(`docs/payment_api.md` §7). The app does exactly this — it emits `failure` with
the API's own message, and the course screen's next fetch of
`myEnrollmentStatus` corrects the CTA.

Both behaviours are pinned by `test/checkout_cubit_test.dart`:

- *"intent 409 → recovers the pending order and resumes checkout"*: asserts
  exactly **1** intent call, **1** pending lookup, **1** `initiate` call, and
  that the state ends at `awaitingGateway` — i.e. it resumes via `initiate`, and
  specifically **not** by calling `intent` a second time.
- *"intent 409 with no matching pending order → surfaces the failure"*: 1 intent
  call, 1 pending lookup, state `failure`.

### Resuming a manual order whose proof is already in

`_loadQrAndAwaitProof` always re-reads `GET /transactions/:id` first, because the
row it was handed (from the intent response or the pending list) may be stale.
If the fresh copy has `isAwaitingReview` (pending **and** `paymentProofUrl` set)
it emits `awaitingProof` **without** fetching the QR, and the sheet shows "under
review" rather than re-asking for a screenshot the student already sent.

### Idempotency guarantees to rely on

| Call | Idempotent? | Notes |
|---|:---:|---|
| `GET /payments/:provider/status/:providerRef` | **Yes** | Safe to call repeatedly, and safe to call after the gateway redirect already granted access — a harmless no-op. Call it on WebView-close, on return-URL load, and after a short timeout. |
| `POST /payments/:provider/initiate` | No — creates a new attempt | Each call mints a new `providerRef`. Only valid while the order is `pending` (else `409`). |
| `POST /enrollments/intent` | No — `409`s on a second attempt | |
| `POST /transactions/:id/payment-proof` | Unspecified | Only valid while the order is `pending`. **UNVERIFIED:** whether a second upload replaces the first or errors. (`POST /transactions/:id/receipt`, the documented sibling, is rate-limited to 5/min, which hints replacement is allowed there.) |
| `POST /refunds` | No — one request per order | A duplicate is refused server-side; see §13. |

---

## 11. Transactions — list, detail, and the by-course addressing variant

### The model — `PaymentTransactionModel`

Provenance: `lib/feature/wallet/models/payment_transaction_model.dart`. Every
key below lists **all** accepted aliases; the parser tries them in the order
shown.

| Field | Accepted JSON keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int (accepts a numeric string) | `0` | |
| `status` | `status` | string | `"pending"` | See the status table below. |
| `courseId` | `courseId` / `course_id` / `course.id` | int (accepts a string) | `null` | |
| `courseTitle` | `courseTitle` / `course_title` / `course.title` | string | `null` | Embedded so list and detail can name the order without a second fetch. |
| `amount` | `amount` | string (any JSON value, stringified) | `null` | Decimal string, e.g. `"1125.00"`. **The amount actually paid.** |
| `originalAmount` | `originalAmount` / `original_amount` | string | `null` | Pre-discount price. |
| `discountAmount` | `discountAmount` / `discount_amount` | string | `null` | |
| `createdAt` | `createdAt` / `created_at` | ISO 8601 | `null` | **Treated as the payment date** for refund-window arithmetic. |
| `reviewedAt` | `reviewedAt` / `reviewed_at` | ISO 8601 | `null` | When staff last reviewed (approved/rejected a manual proof), or when an automatic payment settled. |
| `paymentProofUrl` | `paymentProofUrl` / `payment_proof_url` | string | `null` | Manual checkout only. **Signed and time-limited — re-fetch the transaction rather than caching the URL.** |
| `contactPhone` | `contactPhone` / `contact_phone` / `phoneNumber` / `phone_number` | string | `null` | The number the student said they paid from. Parsed but **not rendered** by any current screen. |
| `billImage` | `billImage` / `bill_image` | string | `null` | The student's screenshot — same artefact as `paymentProofUrl`, exposed separately for symmetry with `invoiceImage`. Signed/time-limited. |
| `invoiceImage` | `invoiceImage` / `invoice_image` | string | `null` | The invoice staff attach once a payment is approved. Signed/time-limited. |
| `remarks` | `remarks` | string | `null` | A general note on the order. |
| `adminRemarks` | `adminRemarks` / `admin_remarks` / `cancellationReason` / `cancellation_reason` | string | `null` | Manual checkout: the admin's reason when `status` is `failed` (rejected). |

`remarks` and `adminRemarks` are **separate API fields** and are rendered under
separate labels, so neither reads as the other's explanation.

### Status values, labels, icons and colour semantics

The wire value is a bare string; the app derives the presentation. Both the list
tile and the detail hero use the same mapping, and the same colour language as
the notification list — green for money that went through, red for
failed/rejected, amber for a wait.

| Wire `status` | Extra condition | Label | Colour | Icon |
|---|---|---|---|---|
| `completed` | — | `Completed` | success green (`#006C45` light / `#79FFBC` dark) | price-check |
| `failed` | — | `Failed` | theme `error` red | money-off |
| `pending` | `paymentProofUrl != null` | `Awaiting review` | amber `#B4690E` | hourglass |
| `pending` | no proof | `Pending` | amber `#B4690E` | hourglass |
| `refunded` | — | `Refunded` | success green | assignment-return |
| anything else | — | **the raw `status` string, verbatim** | muted `onSurfaceVariant` | receipt |

An unknown status **renders rather than crashing**, and is shown verbatim rather
than mapped to a guess. Note the ordering difference between the two surfaces:
the list tile checks `isAwaitingReview` **before** `isRefunded`, the detail hero
checks `isPending` before `isRefunded` — both reach the same answer because the
predicates are disjoint, but keep them disjoint if you add a status.

Derived predicates: `isPending = status == "pending"`;
`isCompleted = "completed"`; `isFailed = "failed"`;
`isRefunded = "refunded"` (terminal, and the only status the app never sets
itself); `isAwaitingReview = isPending && paymentProofUrl != null`.

### `GET /transactions` — the list

```
GET /transactions                 # the whole wallet, newest first after client sorting
GET /transactions?status=pending  # the recovery lookup
GET /transactions?courseId=42     # one course's orders
```

`status` ∈ `pending | completed | failed | refunded` (`docs/student_api.md`).
Null query values are **omitted from the URL**, not sent as empty.

Response: the standard `{ data, page, limit, hasMore }` envelope, or a bare
array.

```jsonc
{
  "data": [
    { "id": 70, "status": "completed", "courseId": 19,
      "course": { "id": 19, "title": "The Complete Full-Stack Web Development Bootcamp" },
      "amount": "0", "originalAmount": "1125.00", "discountAmount": "1125.00",
      "createdAt": "2026-08-16T05:23:00.000Z", "reviewedAt": "2026-08-16T05:23:00.000Z" }
  ],
  "page": 1, "limit": 10, "hasMore": false
}
```

> **Known limitation to fix on the web:** the app sends **no `page`/`limit`** on
> `/transactions`, so "My Transactions" only ever shows the server default of
> **10 rows** and there is no paging UI. The same applies to
> `?courseId=` lookups. Build the website with real pagination.

### `GET /transactions/:id` — the detail

404s if the order is not the caller's. Response is the transaction row, flat or
wrapped as `{ "data": {…} }` (the manual service additionally accepts
`{ "transaction": {…} }`).

### The by-course addressing variant

There is no `/transactions/course/:id` endpoint. "The order for this course" is
`GET /transactions?courseId=<id>` — server-filtered, rather than pulling every
transaction down and sifting client-side — followed by a **client-side pick**
when a course has several orders (a failed attempt followed by the one that went
through). The ranking (`PaymentServiceImpl._pickForCourse`) is:

1. **Status rank descending**: `completed` (2) beats `failed` (1) beats anything
   else, including `pending` (0). A settled order beats an in-flight one,
   because "your payment went through" is about money that moved.
2. Then **`createdAt` descending** when both rows have one.
3. Then **`id` descending**.

An empty result is a `notFound` failure with the message
**"No transaction found for this course."**

### Screen: My Transactions (`/transactions`)

Reached from Profile → Activity → **"My Transactions"** (subtitle "Orders and
payment status"). Route name `transactions-list`, path `/transactions`.

State machine (`TransactionsListCubit`):

```
initial ──load()──> loading ──> success   (transactions, sorted newest-first client-side)
                            └─> failure   (Failure)
refresh() == load()   — pull-to-refresh and the error-state Retry both call it
```

Client sort `_byNewest`: `createdAt` descending when both present, else `id`
descending.

| State | Rendering |
|---|---|
| Guest (not authenticated) | Login gate: receipt icon, title **"Track your payments"**, message **"Log in to see every order and its payment status."**, action button **"Log in"** (which *replaces* the navigation stack so the post-login redirect lands cleanly). |
| `initial` / `loading` | Centred spinner. |
| `failure` | Full-screen error view with the failure's display message + **Retry**. |
| `success`, empty | Empty state: receipt icon, **"No transactions yet"**, **"Orders you place will show up here, along with their payment status."** |
| `success`, non-empty | Divided list of rows. |

Row anatomy: a 44×44 circular tinted icon badge; title = `courseTitle` trimmed,
or **`Order #<id>`** when there is no course title; subtitle = the parts
`#<id>` (only when a course title took the title slot), the local
`createdAt` formatted **`MMM dd, yyyy, hh:mm a`**, and the status label, joined
with **` · `**; trailing = `rupees(amount)` in bold, or a chevron when `amount`
is null. Tapping pushes `/transactions/<id>`, which **re-fetches the single
order fresh** rather than reusing the row.

### Screen: Payment detail (`/transactions/:id`, `/transactions/course/:courseId`)

App bar title **"Payment"**. Read-only in both senses: it is not a checkout
surface (retrying a failed payment goes back through the course's own enroll
flow and its 409 recovery), and it does not route on to the course either —
except in the error state, where opening the course is all that is left.

Two routes, one screen:

| Route | Path | Params |
|---|---|---|
| `transaction-detail` | `/transactions/:id` | `:id` required; `?courseId=` optional **cross-check** |
| `transaction-for-course` | `/transactions/course/:courseId` | `:courseId` required |

`transactions-list` is `/transactions` with zero extra segments, so it can never
collide with either.

#### Resolution algorithm — `TransactionDetailCubit.load({transactionId, courseId})`

At least one of the two is required. `transactionId` is treated as a
**candidate, not a certainty**, because a `transaction_completed` notification
names the *course*; only its `relatedId` *might* be the order. Pinned by
`test/transaction_detail_cubit_test.dart`.

```
emit loading (remembering transactionId + courseId)

if transactionId != null:
    GET /transactions/:id
    accept it iff  courseId == null
                || transaction.courseId == null      (can't contradict the hint → passes)
                || transaction.courseId == courseId
    accepted → success; done
    rejected/404 → remember the failure and fall through

if courseId == null:
    → failure, message = the remembered failure, else "Payment not found."

GET /transactions?courseId=<courseId>   (server-filtered, then ranked as above)
    a NotFoundFailure here is swallowed in favour of the friendlier copy below;
    any other failure is kept and surfaced verbatim
    no match → failure, message = the kept failure, else
               "No payment found for this course. It may have been removed."
    match    → success
```

On success the state carries the **resolved** id and
`courseId = transaction.courseId ?? courseId`.

`refresh()` repeats **how the screen was addressed**, not what it resolved to:
it re-calls `load` with the *originally requested* `transactionId` (null when
addressed by course) and the current `courseId`. So a course-addressed screen
re-runs the course lookup and is entitled to reach a new conclusion, rather than
silently switching to a by-id fetch the caller never asked for.

#### The refund lookup that follows

After the order is on screen, `_loadRefund` runs and **never fails the screen**:

- If the order is neither `completed` nor `refunded` there is nothing to look
  up: set `refundChecked = true` and stop. (`refunded` is included precisely
  because an order already paid back is when the request behind it is worth
  reading.)
- Otherwise `GET /refunds` (`limit: 100`) and pick the **newest** request whose
  `transactionId` matches — `createdAt` descending, else `id` descending.
- A lookup that errors leaves `refund` null and logs; the request card then
  shows, and the server refuses a duplicate with a message of its own.
- Either way `refundChecked` becomes true.

`refundChecked` exists so the refund block stays hidden until the lookup
finishes — otherwise the card renders "request one" and flips to "under review"
a beat later.

`applyRefund(refund)` folds a just-filed request in without a round trip (and
no-ops unless the state is `success`).

#### Body layout, top to bottom

1. **Status hero** — a tinted panel (7% fill, 20% border, radius `radius + 8`):
   56×56 circular icon, the status label **upper-cased** with letter-spacing
   0.6, and — when `amount` is non-null — `rupees(amount)` as the headline
   figure. The whole panel is tinted to the status colour, so the outcome is
   legible before a word is read.
2. **Course card** — only when `courseTitle` is non-blank. Label `Course` over
   the title (max 2 lines). Context only; not a link.
3. **Section `Payment details`** → a hairline-ruled ledger card, rows in receipt
   order:

| Row label | Value | Shown when |
|---|---|---|
| `Order` | `#<id>` | always |
| `Placed` | local `createdAt`, `MMM dd, yyyy, hh:mm a` | `createdAt != null` |
| `Reviewed` | local `reviewedAt`, same format | `reviewedAt != null` |
| `Price` | `rupees(originalAmount)` | `originalAmount != null` |
| `Discount` | `- ` + `rupees(discountAmount)` | `discountAmount` parses to > 0 |
| `Paid amount` | `rupees(amount)` — **bold** | `amount != null` |

4. **Section `Bills & proof`** — only when there is a proof **or** an invoice.
   Sub-labels `Your Payment Bill / Proof` (source:
   `paymentProofUrl ?? billImage`) and `Official Invoice` (`invoiceImage`), each
   rendered by the image preview described in §12, with a hairline divider
   between them when both exist.
5. **Section `Notes`** — only when `remarks` or `adminRemarks` is non-empty.
   Labels `Remarks` and `Admin remarks`.
6. **Section `Refund`** — only once `refundChecked`. See §13.

Bottom padding is `spacingXl * 3` (96) so the last card's actions clear the
floating customer-care button the app docks bottom-right.

#### Error state

Plain error view + Retry when no `courseId` is known. When one is,
the error view is joined by a full-width outlined **"View course"** button that
`pushReplacement`es to the course — without it, a payment notification that
outlives its order dead-ends on a Retry that will keep failing.

---

## 12. Invoices, receipts, bills and proof images

Four distinct things, easily conflated:

| Thing | Where it comes from | Who creates it |
|---|---|---|
| **Payment proof / bill** | `transaction.paymentProofUrl` (alias `billImage`) | The **student**, via `POST /transactions/:id/payment-proof`. Manual checkout only. |
| **Official invoice** | `transaction.invoiceImage` | **Staff**, attached once a payment is approved. |
| **Invoice PDF** | `GET /transactions/:id/invoice` → `application/pdf` | Server-generated. **Documented but never called by the app.** |
| **Receipt** | `POST /transactions/:id/receipt` (upload, 5 req/min) and `GET /transactions/:id/receipt` → `{ url, expiresAt }` | Documented, never called. The app uses `payment-proof` for the student's upload instead. |

**All image URLs on a transaction are signed and time-limited.** Re-fetch the
transaction on each view rather than caching the URL — a cached URL will 403
later.

The shared preview widget (`BillImagePreview`) renders each image at full width,
**180 px tall, `BoxFit.contain` on a neutral mat**, with a shimmer placeholder
while loading and a `Could not load image` panel on error. `contain` rather than
`cover` is deliberate: a bill is a document, and `cover` crops away exactly the
amounts and dates the student opened it to check. Two actions sit underneath:

- **`View`** — full-screen dialog with a pinch-zoomable viewer (also fired by
  tapping the image), so the amount and reference number on a screenshot are
  readable.
- **`Download`** — hands the signed URL to the OS / browser as an external
  launch. On failure it shows `Could not launch URL to download bill image`.

On the web, "Download" is a plain link to the signed URL; note the artefact may
be an image (proof/invoice image) or a PDF (`/invoice`), so honour the
content type rather than assuming an image.

---

## 13. Refunds

**The client can only ever *request*.** Approving, rejecting, and actually
moving the money are staff actions taken outside the app. There is deliberately
no approve/reject/cancel endpoint for students
(`lib/feature/wallet/services/refund_service.dart`).

### `POST /refunds`

```jsonc
POST /refunds
{ "transactionId": 128, "reason": "Enrolled by mistake" }
```

`reason` is **trimmed** before sending, and must be **≥ 3 characters** (the
API's own `minLength: 3`). Valid only against one of the caller's own
**`completed`** transactions.

Response: the created refund, flat or wrapped as `{ "data": {…} }` or
`{ "refund": {…} }`. If the echo omits the order, the client **backfills
`transactionId`** from the request — twice over, once in the service parser and
once in the cubit — because the screen needs to know which order the request
belongs to.

### `GET /refunds` and `GET /refunds/:id`

`GET /refunds?limit=100` (optionally `&status=pending|approved|rejected`, plus
`page`). `limit` is capped at 100 server-side; refund requests are rare enough
that one page is the whole history. Neither of these two endpoints appears in
`docs/student_api.md` — see §21.

There is **no server-side filter by transaction**, so "the request for this
order" is the list plus a client-side newest-match pick. That is safe either
way, since an order id belongs to exactly one student.

### The model — `RefundModel`

```jsonc
{
  "id": 12,
  "status": "approved",
  "transaction": { "id": 88 },
  "reason": "Enrolled by mistake",
  "amount": "1125.00",
  "adminRemarks": "Refunded to the paying account.",
  "createdAt": "2026-09-05T11:02:00.000Z",
  "reviewedAt": "2026-09-06T08:30:00.000Z"
}
```

| Field | Accepted JSON keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int (accepts string) | `0` | |
| `status` | `status` | string → enum | `unknown` | See the mapping below. |
| `transactionId` | `transactionId` / `transaction_id` / `transaction.id` | int | `null` | Nullable because some responses embed the order as an object, and a `POST` echo may omit it entirely. |
| `reason` | `reason` / `requestReason` | string | `null` | What the student typed. |
| `amount` | `amount` / `refundAmount` / `refund_amount` | string | `null` | Decimal string. |
| `adminRemarks` | `adminRemarks` / `admin_remarks` / `remarks` / `decisionReason` / `rejectionReason` | string | `null` | The reviewer's note. Present only after a decision, and only when staff wrote one. |
| `createdAt` | `createdAt` / `created_at` | ISO 8601 | `null` | |
| `reviewedAt` | `reviewedAt` / `reviewed_at` / `decidedAt` | ISO 8601 | `null` | |

#### Status parsing — deliberately generous

Matched after `trim().toLowerCase()`:

| Enum | Accepted wire values | Chip label |
|---|---|---|
| `pending` | `pending`, `requested`, `open` | **`Under review`** |
| `approved` | `approved`, `accepted`, `refunded`, `completed` | **`Approved`** |
| `rejected` | `rejected`, `declined`, `denied` | **`Rejected`** |
| `unknown` | anything else | **`Requested`** |

`isDecided = approved || rejected`.

**`isOpen = !isRejected`** — i.e. `pending`, `approved` **and `unknown`** all
count as open and block filing another request for the same order. A **rejected**
request does *not* block one: the student may appeal with a fuller explanation.
Treating `unknown` as open is the safer default — it avoids inviting a duplicate
the server will refuse. Pinned by `test/refund_policy_test.dart` ("a status this
build has never seen still renders").

### The refund policy

Provenance: `lib/feature/wallet/models/refund_policy.dart`, pinned exactly by
`test/refund_policy_test.dart`.

```
windowDays       = 7      // days from the payment date in which a refund may be requested
minReasonLength  = 3      // the API's own floor
maxReasonLength  = 500    // client-side guard against a wall of text no reviewer will read
```

The student-facing rule checklist, in this order:

1. `The payment for this order is completed`
2. `It's been 7 days or less since you paid`
3. `You haven't already requested a refund for this order`

Plus the note that is not a rule but is the thing students most need told, since
nothing is automatic:

> `Refunds aren't automatic. Our team reviews every request and will contact you
> on your registered phone or email. If it's approved, the amount goes back to
> the account you paid from.`

#### `RefundPolicy.evaluate({transaction, existing, now})` — exact order of checks

```
1. transaction.status != "completed"                     → blocked: notPaid
2. amount parses AND amount <= 0                         → blocked: nothingPaid
3. existing != null AND existing.isOpen                  → blocked: alreadyRequested
4. transaction.createdAt == null                         → ELIGIBLE, daysLeft = null
                                                            (no way to age it here; let the server rule)
5. elapsed = (now - createdAt).inDays
   elapsed >= 7                                          → blocked: windowClosed
   else                                                  → ELIGIBLE, daysLeft = 7 - elapsed
```

Notes that matter:

- Check 2 uses `amount <= 0` **only when the amount parses**. An unparseable or
  absent amount does not block.
- `elapsed` is **whole days** (`Duration.inDays`, truncating). Day 0–6 are
  eligible; day 7 exactly is closed. Pinned: paid 2 days ago → `daysLeft == 5`;
  paid 6 days ago → `daysLeft == 1` and `isClosingSoon`; paid exactly 7 days ago
  → `windowClosed`.
- `isClosingSoon = isEligible && daysLeft != null && daysLeft <= 1`.
- `now` is injectable purely so the arithmetic is testable without a clock.

#### Blocker messages, verbatim

| Blocker | Message |
|---|---|
| `notPaid` | `Only completed payments can be refunded. This order hasn't been paid.` |
| `nothingPaid` | `There's nothing to refund — this enrolment was free.` |
| `windowClosed` | `The 7-day refund window for this payment has closed. Contact support if you think this is a mistake.` |
| `alreadyRequested` | `You've already requested a refund for this order.` |
| eligible | `null` |

#### `RefundPolicy.validateReason(reason)`

Trims, then:

| Condition | Returned message |
|---|---|
| `length < 3` | `Tell us why in at least 3 characters.` |
| `length > 500` | `Please keep this under 500 characters.` |
| otherwise | `null` |

The server has the final say — a request that slips past this check is refused
there rather than here. What the client-side copy buys is an honest screen: the
student sees the rules and whether they are met *before* typing a reason.

### The refund block on the payment screen — `RefundSection`

One card that is either an offer **or** a status, never both.

**Visibility:** hidden entirely when there is no filed request **and** the order
is not `completed` — there is no refund conversation to have about money that
never moved. (Consequence worth knowing: a `refunded` order with no discoverable
request record shows nothing here.)

**Offer card** (`_RefundRequestCard`, shown when no request is filed). Note it
evaluates the policy **without** `existing`, which is consistent because it only
renders when nothing is filed.

| Element | Eligible | Not eligible |
|---|---|---|
| Heading | `Changed your mind about this course?` | `Refunds for this order` |
| Body | the review note (above) | same |
| Checklist | the 3 rules, **ticked** in success green | the same 3 rules, quiet unticked dots in muted grey — an ineligible order is not shown false reassurance |
| Aside | when `isClosingSoon`: amber, `Today is the last day to request a refund on this payment.` (`daysLeft == 0`) or `Only 1 day left to request a refund on this payment.` | muted lock-clock icon + the blocker message |
| Action | outlined **`Request a refund`** | none |

Shown rather than hidden when ineligible, because "why can't I ask for my money
back" becomes a support ticket if it goes unanswered.

**Status card** (`_RefundStatusCard`, shown when a request exists):

| Status | Tint | Icon | Blurb |
|---|---|---|---|
| `approved` | success green | price-check | `Your refund was approved. Our team will contact you and return the amount to the account you paid from.` |
| `rejected` | error red | money-off | `This request wasn't approved. Contact support if you'd like it looked at again.` |
| `pending` / `unknown` | amber | hourglass | `Your request is with our team. They'll review it and contact you on your registered phone or email.` |

Header: the status label (`Under review` / `Approved` / `Rejected` /
`Requested`) in the tint, and `Requested {MMM d, yyyy}` under it when
`createdAt` exists. Then, when non-blank: `Your reason` → `refund.reason`, and
`Response from our team` → `refund.adminRemarks` (only ever written by staff —
the student's own words are above it).

### The request sheet — `RefundRequestSheet`

Opened from the offer card; **resolves to the created `RefundModel`**, or `null`
when dismissed, so the payment screen can fold it straight in without a
re-fetch. Max height 90% of the viewport.

Form, in order:

1. Title **`Request a refund`** + close button (disabled while submitting).
2. Order line: `{courseTitle} · Order #{id} · {rupees(amount)}`, joined with
   ` · `, omitting parts that are absent.
3. **`Before you request`** + the same 3-rule checklist, ticked — restated here
   so nobody types a reason without having read them.
4. **`Why are you requesting a refund?`** + a 4-line text field, hint
   `Tell us what happened — the more detail, the faster this is reviewed.`,
   **hard-capped at 500 characters by an input formatter** (so the max-length
   error is unreachable by typing; it exists for a programmatic caller).
5. The review note in a brand-tinted info panel.
6. **`Submit request`** (shows a spinner while submitting).

State machine (`RefundRequestCubit`) — single-shot, registered as a factory, so
a second request needs a second sheet:

```
idle ──submit()──> [client-side validateReason]
                     invalid → failure, with a VALIDATION failure whose
                               errors = { "reason": [<message>] } and message = <message>
                     valid   → submitting ──> POST /refunds
                                                success → success (+ refund, transactionId backfilled)
                                                failure → failure (+ Failure)
clearFailure()  — called on every keystroke; resets to idle, but only from `failure`
```

Error routing is split on purpose:

- A failure that carries a `reason` field error (`state.reasonError`) renders
  **inline under the field**, in the error colour.
- Any other failure (network, 4xx/5xx) gets an **error snackbar** with the
  failure's display message. The listener fires only when
  `status == failure && reasonError == null`, so a too-short reason never
  produces both.

On success the sheet swaps to the closing view — **filed, not refunded**:

> Title **`Refund requested`**
> Body `Your request is with our team. They'll review it and contact you on your
> registered phone or email — you'll also get a notification here the moment
> there's a decision.`
> Button **`Done`** (pops with the refund)

The whole flow is pinned by `test/premium_smoke_test.dart` ("a fresh paid order
offers a refund, and filing one turns the card into its status", and "an order
past the refund window says why, with no way to request one").

### What the student sees for approved / rejected

Approval and rejection are staff actions, and the client finds out one of two
ways: a **`refund_approved`** / **`refund_rejected`** notification (whose target
is the order, so tapping it opens the payment screen), or by re-reading the
request. The status card then shows the approved/rejected blurb plus
`Response from our team`. **The money itself moves out of band** — approval does
not credit anything automatically; the copy is careful to say the team will
contact the student and return the amount to the account they paid from.

When staff have actually paid a refund out, the **transaction** status becomes
`refunded` (terminal, and the only order status the app never sets itself).

---

## 14. Money formatting

One function, used by every screen that shows an API amount
(`lib/feature/wallet/models/money_format.dart`):

```dart
String rupees(String? amount) {
  final value = double.tryParse(amount ?? '');
  if (value == null) return 'Rs. ${amount ?? '—'}';
  if (value == 0)    return 'Free';
  return 'Rs. ${value.toStringAsFixed(0)}';
}
```

| Input | Output | Why |
|---|---|---|
| `"1125.00"` | `Rs. 1125` | Whole rupees. |
| `"1125.60"` | `Rs. 1126` | `toStringAsFixed(0)` **rounds**, it does not truncate. |
| `"0"` / `"0.00"` | `Free` | A Rs. 0 order is a free enrolment, not a payment of nothing. |
| `null` | `Rs. —` | |
| `"abc"` | `Rs. abc` | An unparseable amount is **passed through rather than swallowed**, so a surprise from the server is visible instead of silent. |

Rules for the web build:

- **No thousands separators anywhere.** `Rs. 1125`, never `Rs. 1,125`. Confirmed
  across the ledger card, the status hero, the transactions list, the checkout
  footer, the plan cards and the paywall.
- **No decimals, ever** — amounts are rendered with zero fraction digits.
- **`Rs.` with the period, then a single space**, then the number. Never `NPR`,
  never `रू`, never a currency symbol.
- A negative-looking discount row is written as a **literal prefix**:
  `'- ' + rupees(discountAmount)` → `- Rs. 1125`. The minus is not part of the
  number.
- **`Free` replaces the whole string**, including the `Rs.` — so a zero total in
  the checkout footer reads `Free`, in the success colour.
- Prices that come from the *course* or a *bundle* (doubles, not API strings)
  are formatted directly as `'Rs. ${value.toStringAsFixed(0)}'` — same shape,
  and a Rs. 0 bundle in the paywall's price panel prints the bare word `Free`.

Dates, for completeness, use two formats:
`MMM dd, yyyy, hh:mm a` (e.g. `Aug 16, 2026, 05:23 AM`) for order timestamps,
and `yMMMd` (e.g. `Sep 5, 2026`) for "Requested …" on a refund. Both are
rendered from the **local** time zone (`.toLocal()`), from UTC ISO strings.

---

## 15. Enrolments — history, detail, status changes

### `GET /enrollments/history`

The "My Learning" list. The app sends `page` (default 1) and `limit` (default
20).

```jsonc
{
  "data": [
    {
      "id": 512,
      "accessType": "full",
      "status": "active",
      "courseId": 42,
      "course": { "id": 42, "title": "Flutter From Scratch", "slug": "flutter-from-scratch",
                  "thumbnail": "https://…", "teacher": { "id": "usr_abc", "name": "Ram Karki" } },
      "progress": { "totalModules": 11, "completedModules": 3, "progressPercent": 27.27,
                    "unlockedModules": 11, "hasLockedModules": false },
      "pricePaid": "1125.00",
      "enrolledAt": "2026-08-20T06:00:00.000Z",
      "completedAt": null
    }
  ],
  "page": 1, "limit": 20, "hasMore": false
}
```

| Field | Accepted keys | Type | Default | Notes |
|---|---|---|---|---|
| `id` | `id` | int | `0` | |
| `accessType` | `accessType` | `free` / `partial` / `full` / else `unknown` | `unknown` | |
| `status` | `status` | `active` / `completed` / `cancelled` / `refunded` / else `unknown` | `unknown` | Access only while `active` or `completed`. |
| `course` | `course` | object | `null` | A **trimmed** summary (id/title/slug/thumbnail/teacher), not a full course. Matched as a bare map, so a re-spread `Map<dynamic,dynamic>` still parses. |
| `courseId` | `courseId`, else `course.id` | int | `null` | Present even when `course` is not, so the player stays reachable. |
| `progress` | `progress` | object **or** bare number | `null` | An object parses as below; a bare number is read as a 0–1 fraction when ≤ 1, else a 0–100 percentage, clamped to 0–100, with module counts left unknown. |
| `pricePaid` | `pricePaid` | string | `null` | |
| `enrolledAt` | `enrolledAt`, else `createdAt` | ISO 8601 | `null` | `createdAt` is the older key. |
| `completedAt` | `completedAt` | ISO 8601 | `null` | |

`progress` object fields: `totalModules` (0), `completedModules` (0),
`progressPercent` (0, on a **0–100** scale), `unlockedModules` (0),
`hasLockedModules` (false — true when part of the curriculum is still gated,
i.e. a `partial` enrolment). Derived `fraction = (progressPercent / 100)` clamped
to 0–1.

Derived: `isCompleted = status == completed || progressFraction >= 1.0`;
`isActive = status == active && !isCompleted`.

### `GET /enrollments/:id`

Documented, and a path constant exists, but **nothing in the app calls it**. It
returns a single enrolment in the same shape — with the caveat that `progress`
there may still arrive as a bare number rather than an object, which is exactly
why the parser accepts both.

### `PATCH /enrollments/:id`

Documented, **never called**. `status` ∈
`active | completed | cancelled | refunded`. Students may only **cancel their own
`active` enrolment**; only a **full-access** enrolment can be marked
`completed`, and completion is normally driven by lesson progress rather than
set here.

### `GET /enrollments/course/:courseId`

Documented as "returns the existing enrolment or `null` (not `404`)", intended
for deciding "Enroll" vs "Go to course". **The app does not use it** — it reads
`myEnrollmentStatus` from the course preview instead, which also distinguishes
`payment_pending` and `pending_verification`, states a raw enrolment row cannot
express. The web build should prefer the same source for the same reason.

Also documented: completion and certificates are earned by **full-access**
students only. Free and section-only members track progress on their own lessons
but do not complete the course or receive a certificate until they buy full
access.

---

## 16. The purchase gate — `inAppPurchasesAvailable`

A single predicate guards every path that could take money
(`lib/core/utils/purchases.dart`):

```dart
bool get inAppPurchasesAvailable =>
    defaultTargetPlatform != TargetPlatform.iOS &&
    defaultTargetPlatform != TargetPlatform.macOS;

const String kPurchasesUnavailableMessage =
    "This course isn't available for enrolment in the app right now.";
```

So: **false on iOS and macOS, true everywhere else** (Android, and — per
`test/purchases_gate_test.dart` — any other platform, so that adding one never
accidentally disables purchasing everywhere).

It reads Flutter's `defaultTargetPlatform` rather than `dart:io`'s `Platform`
for two reasons: it does not throw on web, and tests can drive it with a
platform override, so the iOS behaviour is actually exercised on a Mac rather
than assumed.

### Why — the store rules, precisely

App Review **guideline 3.1.1** requires in-app purchase for anything that
unlocks content in the app, and names this app's exact mechanism:

> "Apps may not use their own mechanisms to unlock content or functionality,
> such as license keys, augmented reality markers, **QR codes**,
> cryptocurrencies and cryptocurrency wallets, etc."

The person-to-person exception, **3.1.3(d)**, does not rescue it: it covers
real-time services **between two individuals**, and states that "one-to-few and
one-to-many real-time services must use in-app purchase". Course Fisher's live
classes are **cohorts** — one instructor, many students.

macOS is included because a Mac App Store build is reviewed under the same
guideline.

### The intended state, and why the gate still exists

The intended state is that **every course and every bundle is priced Rs. 0**, so
the free path runs and no purchase UI is reached on any platform. That path
needed no changes: `course.isFree` returns before the gate, `intent` answers
`isFree: true`, and the student is enrolled. The gate exists because **pricing is
backend data** — one edit away from putting a QR flow back in front of a
reviewer. Data discipline holds until someone changes a price; the predicate
holds always.

### Every gated call site

Four, all confirmed in code (`store/play/BLOCKERS.md` lists the same four):

| File | What it opens | Gate behaviour |
|---|---|---|
| `course_detail_screen.dart` | `PaymentMethodSheet` from the "Enroll now" CTA | Shows `kPurchasesUnavailableMessage` as a plain snackbar and returns. **Reached only after the free-course early return**, so on iOS it fires only for a course that should have been priced Rs. 0 and wasn't. |
| `course_detail_screen.dart` | `ManualPaymentSheet` on a **resumed** manual order (`awaitingProof`) | Silently returns — **no message**. Belt and braces: a manual order resumed from a previous session would otherwise re-open the QR sheet at launch with no tap involved. |
| `learn_screen.dart` | `ManualPaymentSheet` on a resumed manual order | Same silent return, same reason. |
| `learn_screen.dart` | `PaymentMethodSheet` for installment bundles (`_openUnlockSheet`, reached from both the hero unlock button and the `payment` slot card) | Shows the message and returns. **This is the one that matters most**: the player opens the checkout sheet for bundles independently of the course price, so a free course with a priced installment still surfaces a purchase path on Android. |

The ordering inside the course-detail CTA is load-bearing
(`_BottomCta._onPressed`), and the gate sits fifth:

```
1. hasPurchased            → open the player
2. isPendingVerification   → snackbar "Your payment is still under review.
                              We'll notify you once it's verified."   (no re-fetch:
                              there is no gateway to poll, so refetching tells us nothing)
3. isPaymentPending        → CourseDetailCubit.retry() + snackbar
                              "Checking your payment status…"          (never a second
                              checkout — a fresh intent would 409 on the pending order)
4. !isLoggedIn             → promptLogin("Log in to enroll in this course")
5. course.isFree           → CheckoutCubit.startCheckout(courseId)     — the free path,
                              which runs on every platform, gate or not
6. !inAppPurchasesAvailable → snackbar kPurchasesUnavailableMessage; STOP
7. otherwise               → PaymentMethodSheet.show(...)
```

### The message's exact wording is itself a compliance constraint

`kPurchasesUnavailableMessage` deliberately **does not say "buy it on our
website"**. Guideline **3.1.3(a)** bars steering users to an external purchase
without the External Link Account Entitlement, and that steer is itself a
rejection. `test/purchases_gate_test.dart` asserts the string contains none of
`website`, `browser`, `online`, `coursefisher.com`, `http`, `dashboard` — and
separately that it still says *something*. If you touch this copy, keep both
properties.

### Left deliberately undone

The eSewa SDK is still a `pubspec.yaml` dependency and still registered in DI,
so it ships in the binary although nothing can reach it. Removing it means
deleting the service, changing `CheckoutCubit`'s constructor — the same cubit the
**free** path runs through — and updating its tests.

---

## 17. Permissions and gating matrix

| Surface / action | Session? | Enrolment / purchase? | Guest sees | Exact gate copy |
|---|:---:|---|---|---|
| Course detail (`/courses/:id/preview`) | optional | no | Everything except `myEnrollmentStatus` (comes back null → `none`) and the app-bar receipt button (hidden when not logged in). | — |
| "Enroll now" / "Enroll for free" CTA | **yes** | no | The button, enabled. Tapping it prompts login. | `Log in to enroll in this course` (snackbar with a "Log in" action that replaces the stack) |
| Checkout sheet | yes | no | never reached | — |
| Manual QR sheet | yes | an order must exist | never reached | — |
| `POST /enrollments/intent` | yes | — | `401` | — |
| `POST /payments/:provider/initiate` | yes | must own the order (`403` otherwise) and it must be `pending` (`409`) | `401` | — |
| `GET /payments/:provider/status/:providerRef` | yes | — | `401` | — |
| `GET /payments/:provider/success` · `/failure` | **no** — anonymous by design | — | n/a, gateway-only | — |
| `GET /settings/payment-qr` | yes | none beyond being signed in | `401` | — |
| `POST /transactions/:id/payment-proof` | yes | own order, still `pending` | `401` | — |
| My Transactions screen | **yes** | no | Login gate | title `Track your payments`, body `Log in to see every order and its payment status.`, action `Log in` |
| Payment detail screen | yes | own order (404 otherwise) | `401` / the screen's error state | `Payment not found.` / `No payment found for this course. It may have been removed.` |
| `POST /refunds` | yes | the transaction must be the caller's and **`completed`** | `401` | client pre-check messages in §13 |
| Course content (lessons, resources, quizzes) | yes | per the tier table in §5 | `401` without a token; `403` when signed in but not entitled | `You must be enrolled in this course to access its resources` |
| `POST /resources/:id/submissions` (assignments) | yes | **any** enrolment tier — free tier counts | `403` | `You must be enrolled in this course` |
| Writing a review | yes | enrolled | `403` | — |

---

## 18. Notifications that land on a payment

Four notification types concern money, and all four resolve to the payment
screen (`lib/feature/notification/presentation/notification_deep_link.dart`).
They are grouped in the preferences UI under **`transactionUpdates`**, labelled
`Payments & refunds` / `Checkout, payment confirmations and refund decisions`.

| Type (wire) | Target | Where it opens |
|---|---|---|
| `transaction_initiated` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `refund_approved` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `refund_rejected` | `{ type: "transaction", id: <order id> }` | `/transactions/<id>` |
| `transaction_completed` | **`{ type: "course", id: <course id>, courseId: <course id> }`** | see below |

`transaction_completed` is the awkward one: its contract target is the *course*,
not the order the student is being told about, and **the order id is not in the
payload**. `relatedId` is documented as "meaning depends on type, display only",
and has been observed carrying the *course* id (`relatedId: 72` alongside
`target(course, id: 72, courseId: 72)`). So:

- `relatedId` absent, or equal to the course id → indistinguishable from the
  course, so route to `/transactions/course/<courseId>` and let the screen find
  the order.
- `relatedId` present and **different** → it can only be the order id, so use it
  as `/transactions/<relatedId>?courseId=<courseId>`, passing the course along as
  the cross-check that catches it being something else entirely.

Either way the destination exists before the tap, so navigation stays
synchronous and the screen owns loading and error. If no order can be found the
screen offers the course — it can degrade, but not dead-end.

There is **no notification for a manual payment being approved** as such: the
student learns it from `myEnrollmentStatus` flipping to `active` on the next
course fetch (or from `transaction_completed`, if the backend emits one for
manual approvals — **UNVERIFIED**).

---

## 19. Payments on the website — design guidance

> **This section is design guidance for the web build, not a transcription of
> existing behaviour.** Everything above is what the repo does. Everything here
> is what the website *should* do, derived from that plus
> `docs/payment_api.md`'s web notes. Items the repo cannot answer are marked
> UNVERIFIED and repeated in §21.

### Why the website exists

The iOS app cannot sell: its mechanism (QR codes) is named outright by guideline
3.1.1, and the cohort-class exception does not apply (§16). The website is under
no such rule. **Selling is the website's reason to exist**, so checkout is not a
secondary surface there — it is the primary one.

### Which methods work in a browser

| Method | Browser-viable? | How |
|---|---|---|
| **eSewa ePay v2** (`provider: "esewa"`) | ✅ Yes — this is its native form factor | `intent` returns `{ method, url, fields }`; render a hidden `<form>` and submit it. Return via `success_url`/`failure_url` → backend verify → redirect to your return route → confirm with the status poll. |
| **eSewa Mobile SDK** (`provider: "esewa_sdk"`) | ❌ No | A native SDK. **Never request `esewa_sdk` from the web**, and never poll a web ref against `esewa_sdk` or vice versa — separate transaction namespaces. |
| **Manual / bank-QR** (`provider: "manual"`) | ✅ Yes, unchanged | `intent` → render the QR from `GET /settings/payment-qr` → collect a phone number + a file → `POST /transactions/:id/payment-proof` as multipart. Same admin-review wait. |
| **Khalti** | ❓ | Not implemented anywhere; see §8. UNVERIFIED. |

Recommended default on the web: **eSewa ePay v2**, with manual/QR as a clearly
labelled fallback ("Scan, upload proof — an admin reviews it shortly"). Note the
app currently has eSewa commented out and manual as the *only* method; that is a
mobile-side decision, not a backend constraint, and the web should not inherit
it.

### The redirect-return flow a browser needs

```
browser                        your web app                backend                     eSewa
  │  click Continue                  │                         │                         │
  │─────────────────────────────────▶│ POST /enrollments/intent│                         │
  │                                  │────────────────────────▶│ creates txn(pending)    │
  │                                  │◀────────────────────────│ + payment(initiated),   │
  │                                  │ {transaction, payment}  │   signs the form        │
  │  persist providerRef + txn id    │                         │                         │
  │  auto-submit hidden <form> ──────┼─────────────────────────┼────────────────────────▶│
  │                                  │                         │        hosted checkout  │
  │                                  │                         │◀── GET success_url ─────│
  │                                  │                         │ verifies S2S, grants,   │
  │                                  │                         │ 302 → return URL        │
  │◀─────────── 302 ─────────────────┼─────────────────────────│                         │
  │  /checkout/return?status=…&txn=… │                         │                         │
  │                                  │ GET /payments/esewa/status/:providerRef           │
  │                                  │────────────────────────▶│ re-verifies S2S         │
  │                                  │◀── {accessGranted:true} │                         │
  │  unlock + re-fetch the course    │                         │                         │
```

Concrete requirements:

1. **Two return routes**, e.g. `/checkout/return` and `/checkout/failed`. They
   read the query string only as a **signal to proceed**, never as proof.
   `docs/payment_api.md` says the backend `302`s to the *app* deep link
   `course_fisher://payment?status=success&txn=3300`. **UNVERIFIED:** whether the
   backend can be configured to redirect to a web URL instead, or whether the web
   client must supply its own return URL. Resolve this before building — it is
   the single highest-risk unknown in the web checkout.
2. **Verification is the server's job, on the server's terms.** The only thing
   that unlocks a course is `accessGranted: true` from
   `GET /payments/:provider/status/:providerRef`. Do not write access to your own
   session/state from the redirect params. Both `success` and `status`
   independently re-check with eSewa before unlocking — that is the whole reason
   the flow is not one endpoint.
3. **Poll on arrival, and keep polling briefly.** Mirror the app's numbers as a
   starting point: 4 attempts, 3 s apart, pending is never a failure, and after
   the budget expires park the page on a "still processing — check again" state
   with a manual re-poll button rather than declaring failure. A poll request
   that itself keeps erroring should also land on "check again", because the poll
   is idempotent.
4. **Persist `providerRef` and `transaction.id` somewhere that survives the
   redirect.** A tab that navigates away to eSewa and comes back has lost
   in-memory state. Server-side session is best; `sessionStorage` keyed by
   course id is the minimum. Do not rely on the query string carrying either.
5. **Close the loop on the course.** After `accessGranted`, re-fetch
   `GET /courses/:id/preview` (or `/enrollments/course/:courseId`) so the UI
   flips from "Enroll" to "Go to course" from the server's answer, not from a
   local assumption.

### How to resume an interrupted checkout on the web

Implement §10 verbatim. The web has *more* ways to be interrupted than mobile —
a closed tab, a different device, a browser that ate the redirect — so this is
not optional:

```
On any POST /enrollments/intent that returns 409:
  GET /transactions?status=pending            (or /transactions/my?status=pending — see §21)
  find the first row with courseId == <course> && status == "pending"
    found → POST /payments/esewa/initiate { transactionId }  → re-render the form
             (for manual: GET /transactions/:id, and if paymentProofUrl is set,
              show "under review" instead of the upload form)
    none  → treat the 409 as "already enrolled": surface the server's message and
            re-check the course's enrolment state
```

Additionally, on loading a course page, it is worth proactively checking for a
pending order for that course so the CTA can read "Resume payment" rather than
"Enroll now" and then 409. The mobile app does not do this (it discovers the
pending order only via the 409), but the web can afford the extra request and it
removes a confusing dead-end.

### Receipts on the web

- Show the **ledger** exactly as §11 specifies — order number, placed, reviewed,
  price, discount, paid amount — because that is the itemisation students
  already recognise from the app.
- Offer the **invoice PDF** via `GET /transactions/:id/invoice`
  (`application/pdf`). The app never calls it; the web is the natural home for
  a printable receipt. Serve it as a download/new-tab link, not an inline
  `<img>`.
- **Signed URLs expire.** `paymentProofUrl`, `billImage`, `invoiceImage` and the
  `GET …/receipt` URL (`{ url, expiresAt }`, unix seconds) are all
  time-limited. Re-fetch the transaction (or the receipt endpoint) on each view;
  never bake a signed URL into a cached page, an email, or a shared link.
- Email receipts are **UNVERIFIED** — nothing in the repo shows the backend
  sending one.

### Web-specific things to get right that mobile side-steps

- **Do not send `provider: "esewa_sdk"`.** It is the mobile product.
- **Re-check the price server-side.** The web can show a stale price after a
  backend change; the `payment.config.productPrice` / `fields.total_amount` the
  server mints is the only amount that will verify.
- **Coupon handling matches the app's rule:** send `couponCode` only when it is
  non-empty *and* the selection is not free; sending one with `mode: "free"` or
  on a wholly-free course is a `400`.
- **Bundles.** Offer them exactly as §9 describes, including the
  "a free course can still have a paid installment" trap, and including showing
  an owned installment as owned rather than for sale.
- **Multi-tab / double-submit.** `intent` is not idempotent. Disable the CTA on
  the first click and treat a 409 as the resume path, not an error.
- **Manual proof upload** needs a real file input with client-side type and size
  validation. The app's copy claims "Image, max 10MB" but enforces nothing;
  the server's real limits are UNVERIFIED (§21), so validate conservatively and
  surface the server's `400` message when it refuses.

---

## 20. Compliance note

The website may sell course access freely — Apple's guidelines bind apps
distributed through the App Store, not a merchant's own website. The **iOS app**
must not link to, advertise, or otherwise steer users toward that web checkout
without Apple's External Purchase Link entitlement: guideline 3.1.3(a) treats
the steer itself as the violation, which is why the app's own
`kPurchasesUnavailableMessage` says only "This course isn't available for
enrolment in the app right now." and its test asserts the string mentions no
website, browser, URL, or dashboard. Keep the two surfaces independent: the
website sells, the iOS app stays silent about it, and any future change to that
arrangement starts with obtaining the entitlement rather than with editing the
copy. (Google Play is unaffected by 3.1.1 but has its own Payments policy
requiring Play Billing for in-app digital purchases; that decision is still open
in `store/play/BLOCKERS.md`, and eSewa is already switched off in the app's UI,
leaving manual/QR as the only live method on Android.)

---

## 21. Backend gaps and open questions

### Path and contract discrepancies between the app and `docs/student_api.md`

| # | Issue | Detail |
|---|---|---|
| 1 | **`/transactions` vs `/transactions/my`** | The app calls `GET /transactions` with `status` and `courseId` query params. `docs/student_api.md` documents `GET /transactions/my`. The app's own endpoint file asserts `/transactions` "takes `status` and `courseId` as query parameters", implying it was verified live, but the doc was never updated. **Confirm which path the server serves, and document the other as an alias or remove it.** |
| 2 | **`?courseId=` on the transactions list is undocumented** | The app relies on it for by-course order lookup (the course-detail receipt button and every `transaction_completed` notification). `docs/student_api.md` lists only `status`. **Confirm it exists and is an exact match on the course.** |
| 3 | **`POST /transactions/:id/payment-proof` is undocumented** | The app's manual checkout depends on it entirely. The docs describe `POST /transactions/:id/receipt` instead (single `file` field, 5 req/min). These look like two different endpoints for overlapping jobs. **Which is canonical? Does `payment-proof` also take `phoneNumber`? Is it rate limited?** |
| 4 | **`GET /settings/payment-qr` is undocumented** | The only source of the manual-payment QR. **Confirm the path, the response key `paymentQrImageUrl`, and whether there will ever be more than one QR (per course? per amount?).** |
| 5 | **`GET /refunds` and `GET /refunds/:id` are undocumented** | `docs/student_api.md` lists only `POST /refunds`. The app reads the list (with `limit: 100`) to discover whether a request already exists. **Confirm both, their query params, and the response envelope.** |
| 6 | **`/payments/:provider/*` is absent from `docs/student_api.md`'s index** | `initiate`, `status`, `success`, `failure` appear only in `docs/payment_api.md`. Fold them into the student reference. |

### Missing fields and endpoints

| # | Ask | Why it matters |
|---|---|---|
| 7 | **A `myRefund` (or `refund`) field on the transaction** | Today the payment screen spends a whole extra request (`GET /refunds?limit=100`) on every completed order just to learn whether a refund was already filed, then filters client-side. One nullable field on the transaction removes the request and the filtering. |
| 8 | **A `transactionId` filter on `GET /refunds`** | Failing #7, `GET /refunds?transactionId=` would at least replace the fetch-all-and-scan. |
| 9 | **`transactionId` always echoed on `POST /refunds`** | The response may omit it, which is why the client backfills it in two places. |
| 10 | **A way to learn a manual payment's outcome without polling a course** | Manual approval has no status endpoint and (apparently) no dedicated notification. The student discovers it by re-opening the course. A `transaction_completed` on manual approval, or a light `GET /transactions/:id` push, would close this. |
| 11 | **Real pagination used on `/transactions`** | Client-side gap, not a backend one, but note it: the app sends no `page`/`limit`, so it shows at most the server default of 10 orders. The web must page properly. |
| 12 | **Khalti** | Named in the project notebook, implemented nowhere. Does a `khalti` provider exist? What is its `payment` object shape, its `providerRef`, and does `GET /payments/khalti/status/:ref` exist? |

### UNVERIFIED — things the repo simply does not answer

| # | Unknown | Impact |
|---|---|---|
| 13 | **Whether `POST /enrollments/intent` accepts more than one id in `bundleIds`** | The app always sends exactly one. A web "buy two installments at once" flow depends on the answer. |
| 14 | **What the backend's redirect target is for a *web* eSewa return** | `docs/payment_api.md` shows the backend `302`ing to the mobile deep link `course_fisher://payment?status=…&txn=…`. Can it be pointed at a web URL? Is the return URL configurable per request, per client, or fixed? **Highest-risk unknown for the web build.** |
| 15 | **The manual proof upload's real limits** | The app's copy says "Image, max 10MB" but nothing enforces it. Accepted MIME types, max size, and whether a PDF is allowed are all unknown. |
| 16 | **Whether a second `payment-proof` upload replaces the first or errors** | Determines whether the web can offer "replace my screenshot" before review. |
| 17 | **Whether `transactionStatus` (from the status poll) ever disagrees with `accessGranted`** | The app parses it and never reads it. If it can disagree, the web may want to surface it. |
| 18 | **What `payment.kind` can be besides `"sdk"`** | Seen only as `"sdk"` in the mobile config and implied `"form"`-shaped for web, but the web response's `payment` object in `docs/payment_api.md` carries no `kind` at all. |
| 19 | **Whether the backend emails a receipt or invoice** | Nothing in the repo indicates it does. |
| 20 | **Whether `GET /transactions/:id/invoice` exists for a `manual` order, or only for gateway payments** | The app never calls it, so this has never been exercised. |
| 21 | **The `contactPhone` field's intended use** | Parsed from four aliases on the transaction and rendered by nothing. Should the payment screen show "paid from 98…"? |
| 22 | **Coupon validation feedback** | There is no "validate this coupon" endpoint and no UI for a rejected coupon: an invalid code simply surfaces whatever `intent` returns. A `POST /coupons/validate` (or a `discountAmount` echo before payment) would let the web show the discount before committing. |
