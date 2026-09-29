# Enrolment, Payments, Transactions, Refunds — and the Website's Manual-QR Checkout

## Scope

This chapter specifies everything about money in Course Fisher: how a student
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

### The scope decision — manual bank-QR only

> **The website ships manual bank-QR checkout. The eSewa gateway path is NOT in
> scope.** Confirmed by the product owner for this build.
>
> - **§7 is the checkout you build.** It gets the worked flow, the state machine,
>   the recovery paths, the copy and the acceptance criteria. It is also the only
>   method currently live in the mobile app.
> - **§8 is reference material, clearly out of scope.** eSewa (both products) and
>   Khalti live there with their contracts intact, because the app still contains
>   the eSewa code and the backend still supports it — the brief documents the
>   app truthfully. **Nothing in §8 is something to build.**
> - **Manual QR needs zero backend changes.** The site can take payment end to
>   end against the API exactly as it exists today. See §19.2.
> - **Manual QR does not inherit the gateway's constraints.** There is no
>   redirect, no hosted form, no signed fields, no `success_url` / `failure_url`,
>   no `providerRef` and no authoritative status poll in the manual flow. Where
>   the gateway's problems are discussed, they are confined to §8b and §21 and
>   explicitly marked as not blocking this build.
>
> Throughout, the distinction being enforced is **documented app behaviour** vs.
> **what the website builds**. Both are in here, and every section says which it
> is.

## Contents

1. The three-record model — enrolments, transactions, payments
2. Endpoint inventory — money
3. Auth, conventions, and error shapes
4. `POST /enrollments/intent` — the single entry point to checkout
5. Access tiers, and what `mode` actually buys
6. **The free short-circuit** — the branch that runs before any payment method
7. **Manual bank-QR checkout — the website's checkout** ← build this
8. Other payment providers — documented, **out of scope** (8a eSewa SDK ·
   8b eSewa ePay v2 · 8c Khalti)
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
19. **Taking payment on the website — the build guide**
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
  — it exists only for retries and for resuming an abandoned order. **It is an
  eSewa-only mechanism** (§8) and has no manual counterpart: a rejected manual
  order is retried with a fresh `intent`.
- **`GET /payments/:provider/status/:providerRef` is the authoritative,
  idempotent verification — for the gateway paths only.** The backend re-checks
  with the gateway server-to-server, and access is never granted by trusting a
  browser redirect. **A `manual` order has no `providerRef` and no
  `/payments/manual/*` leg at all**: its payment is settled by a staff decision,
  and the client observes that on the *course* (`myEnrollmentStatus`), never on
  the payment.
- **A free course or a free tier produces an `enrollment` with no
  `transaction` and no `payment` at all.**

There is no "cart". One intent call buys one thing: a whole course, a set of
sections, or one installment bundle.

---

## 2. Endpoint inventory — money

"App" = the Flutter client actually calls it today. "Doc only" = it appears in
`docs/student_api.md` but nothing in the app calls it. Provenance for the app
column: `lib/core/network/api_endpoints.dart` plus the wallet services.

### Checkout

"Web" = in scope for this build, i.e. part of the manual bank-QR checkout.

| Method | Path | App | Web | Notes |
|---|---|:---:|:---:|---|
| `POST` | `/enrollments/intent` | ✅ | ✅ | Always first. Free short-circuit or paid order + first attempt. The web sends `provider: "manual"`. |
| `GET` | `/settings/payment-qr` | ✅ | ✅ | The one platform-wide manual-payment QR image. Auth only, no special permission. |
| `POST` | `/transactions/:id/payment-proof` | ✅ | ✅ | `multipart/form-data`: `phoneNumber` + `file`. |
| `POST` | `/payments/:provider/initiate` | ✅ | ❌ **out of scope** | **eSewa retry / resume only.** Body `{ "transactionId": <int> }`. No manual equivalent exists. |
| `GET` | `/payments/:provider/status/:providerRef` | ✅ | ❌ **out of scope** | eSewa's authoritative, idempotent poll. A manual order has no `providerRef` to poll. |
| `GET` | `/payments/:provider/success` | ❌ never | ❌ never | The **gateway's** browser-redirect return URL. Anonymous by design. |
| `GET` | `/payments/:provider/failure` | ❌ never | ❌ never | Same. |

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

`provider` is both a required field on the `intent` body and a URL segment on the
`/payments/*` routes. Three values appear in the repo:

| Token | What it is | In scope for the website? |
|---|---|---|
| `manual` | Manual / bank-QR. Passed as `provider: 'manual'` to `intent`; there is **no `/payments/manual/*` leg** — the order plus the proof upload is the whole flow. | ✅ **Yes — the only value the website sends.** Verified against the app's live manual checkout. |
| `esewa_sdk` | eSewa **Mobile SDK** product. Default in `PaymentService` on every method. | ❌ No. Mobile only — a browser cannot drive a native SDK. Its own transaction namespace. |
| `esewa` | eSewa **ePay v2 hosted web form**. Documented in `docs/payment_api.md` as "default; only value today" for web. | ❌ No — phase two (§8b). The exact token is unconfirmed against the live server. |

**Never mix `esewa` and `esewa_sdk` refs.** They are different eSewa products
with separate transaction namespaces; a ref minted by one verified against the
other fails a real payment (`lib/feature/wallet/services/payment_service.dart`).

---

## 3. Auth, conventions, and error shapes

**Auth.** Better Auth, mounted at `/api/auth/*`. Every endpoint in this chapter
requires `Authorization: Bearer <session-token>` **except** the two gateway
callbacks (`/payments/:provider/success` and `/failure`), which are anonymous
because the gateway's redirect carries no login. Those two are the only anonymous
endpoints here, they belong to the out-of-scope eSewa path (§8b), and no client
ever calls them — **every call in the manual bank-QR checkout the website builds
is authenticated.** `GET /courses/:id/preview` is optional-auth: a token
personalises it (that is where `myEnrollmentStatus` comes from), and without one
the field comes back null.

One discrepancy to settle before wiring checkout, carried over from
`01-architecture-and-api-foundation.md` (Architecture & API Foundation): the
session token arrives in the `set-auth-token` response **header** (and body) on
sign-in and goes back as `Authorization: Bearer <token>`, while
`docs/payment_api.md` describes a session **cookie** instead. Both appear to be
supported server-side. Nothing in the repo suggests the payment endpoints differ
from the rest of the API — pick one mechanism for the whole client, and confirm
it rather than inferring it.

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
  "provider": "manual",     // REQUIRED. *** The website always sends "manual". ***
                            // The app's eSewa path sends "esewa_sdk" (§8a); "esewa"
                            // is the documented hosted-form token (§8b, out of scope).
  "image": "https://…",     // documented, optional — payment-proof image URL. App never sends it.
  "remarks": "Paid by bank transfer" // documented, optional. App never sends it.
}
```

**`provider` is required on every call, including a free course.** The app's
manual path sends `provider: 'manual'` unconditionally and lets the server decide
whether money is owed — so a free course reached through the manual checkout is
still a `provider: "manual"` request that comes back `isFree: true`. Do the same
on the web: one code path, one provider value, and the free short-circuit (§6) is
an outcome rather than a different request.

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

### Response — the paid path with `provider: "manual"` (what the website gets)

```jsonc
{
  "transaction": {
    "id": 3300,
    "status": "pending",
    "courseId": 42,
    "course": { "id": 42, "title": "Flutter From Scratch" },
    "amount": "1125.00",            // decimal STRINGS, never numbers
    "originalAmount": "1500.00",
    "discountAmount": "375.00",
    "createdAt": "2026-09-07T09:14:22.000Z"
  },
  "status": "pending",
  "isFree": false
}
// NO `payment` field. That is correct and expected for `manual` —
// `transaction.id` is everything the rest of the flow needs (§7).
```

### Response — the paid path with an eSewa provider (out of scope, §8)

Shown only so the shape is on the record; the website never requests it.

```jsonc
{
  "transaction": { "id": 3300, "status": "pending", "courseId": 42,
                   "course": { "id": 42, "title": "Flutter From Scratch" },
                   "amount": "1125.00", "originalAmount": "1500.00",
                   "discountAmount": "375.00",
                   "createdAt": "2026-09-07T09:14:22.000Z" },
  "payment": {                       // ABSENT on the free path, and ABSENT for provider "manual"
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
| `transaction` | object | yes | `null` | The order. Present on the paid path (all providers). **This is all the manual flow needs.** |
| `payment` | object | yes | `null` | Gateway config. **Present for eSewa, and ALWAYS absent for `manual`** — the website never reads this field. |

Two derived branch rules, and they are **not** the same test:

- **`isFree` — the manual branch, and the one the website uses.** A paid manual
  order legitimately has no `payment` object, so `requiresPayment` would wrongly
  read it as free and unlock a course nobody paid for.
- `requiresPayment == (payment != null)` — the eSewa branch (§8), correct only
  because eSewa always returns a `payment` object on its paid path.

See §6 for the branch table and what each outcome does.

### Errors

| Code | Meaning |
|---|---|
| `409` | A pending transaction already exists for this course, **or** the caller already has full access, **or** a matching free-tier row exists. The body carries **no `transactionId`** — see §10. |
| `404` | Course not found or unpublished. |
| `400` | `couponCode` or `sectionIds` sent with `mode: "free"` or on a wholly-free course. |

### What the app does with each outcome

**The manual path — what the website implements.**
`ManualCheckoutCubit.startCheckout(courseId, {couponCode, bundleIds})`
(`lib/feature/wallet/cubit/manual_checkout_cubit.dart`):

1. Guard on `isBusy`; emit `processing`.
2. Call intent with `provider: 'manual'`.
3. `isFree` → emit `enrolled` (§6).
4. `transaction == null` (and not free) → emit `failure` with the literal
   message **"Could not start manual checkout. Please try again."**
5. Otherwise → load the order's current state + the QR, then emit
   `awaitingProof`.
6. On a `409` → the pending-order recovery (§7.7 / §10), resuming the manual flow
   on the order it finds.

Full contract in §7.

**The eSewa path — documented app behaviour, not part of the web build.**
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

---

## 5. Access tiers, and what `mode` actually buys

Access is granted **only** while the enrolment's status is `active` or
`completed`. `cancelled` and `refunded` grant nothing
(`docs/payment_api_2.md`, `docs/student_api.md` §6).

| Tier | How you get it | Lesson content | Resources / assignments | Backing record |
|---|---|---|---|---|
| **Anonymous** (no token) | — | preview only, via **`GET /courses/:id/preview`** (optional-auth; plain `GET /courses/:id` is *not* the detail endpoint — see `04-course-detail-and-curriculum.md` (Course Detail) §2) | none — `401` (those routes require auth) | none |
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

## 6. The free short-circuit — the branch that runs before any payment method

Check this first, on every platform and on the website, because it is the one
outcome that needs no payment method at all, no QR, no order and no waiting.

`POST /enrollments/intent` answers a **wholly free course** (or a paid course
joined with `mode: "free"`) with `isFree: true`, an `enrollment` object, and
**no `payment` field**. The student is enrolled at that instant. There is
nothing to poll, nothing to upload, and no transaction record to show.

```
POST /enrollments/intent { courseId, mode: "full", provider: "manual" }
  → { enrollment: {...}, status: "completed", isFree: true }        // free course → DONE
  → { enrollment: {...}, status: "active",    isFree: true }        // mode:"free" join → DONE
  → { transaction: {...}, status: "pending",  isFree: false }       // paid → §7
```

The exact response shapes are in §4. What matters here is the branch rule, and
it is **`isFree`, not `payment`**:

| Branch test | Correct for | Why the other one breaks |
|---|---|---|
| `isFree == true` | **Manual bank-QR — use this one** | A paid *manual* order legitimately has no `payment` object, so `payment == null` would read it as free and unlock a course nobody paid for. |
| `payment != null` (`requiresPayment`) | The eSewa paths only (§8) | Correct only because eSewa always returns a `payment` object on the paid path. |

The mobile app has one cubit per branch and each uses the test that is right for
it: `CheckoutCubit` (eSewa) branches on `requiresPayment`, `ManualCheckoutCubit`
branches on `isFree`. **The website ships only the manual path, so the website
branches only on `isFree`.**

### What the UI does on the free outcome

The app emits its `enrolled` state, re-fetches the course, and shows the
success celebration — title `You're enrolled! 🎉`, body
`You now have full access to this course.`, CTA into the player. Build the same:
one confirmation, then re-read `GET /courses/:id/preview` so the owned state
comes from the server rather than from a local assumption.

### Two traps the free path sets

1. **`mode: "free"` on a *paid* course does not grant the course.** It creates a
   free-tier enrolment — free sections and preview lessons only — so the student
   hits the paywall a few taps later instead of at the CTA. See §5. Only a
   **wholly free (Rs. 0)** course grants full access without money.
2. **A free course can still contain a paid installment bundle**, and a paid
   course can have a Rs. 0 first installment. "This course is free" is not the
   same statement as "nothing in this course can be bought". See §9.

Because the free path never touches a payment provider, it is also the reason
the iOS app still works at all: `course.isFree` returns before the purchase gate
(§16), so a Rs. 0 enrolment succeeds on every platform.

---

## 7. Manual bank-QR checkout — the website's checkout

> **This is the checkout the website builds.** It is also the only method
> currently live in the mobile app: the eSewa row is commented out of the
> checkout sheet and manual is the default and only selectable method. The
> sections below are the complete contract — five HTTP calls in total, of which
> the client makes four.
>
> **It needs zero backend changes.** Every endpoint, field and status below
> exists and is exercised by the shipping app today. The website can take money
> end to end against the API exactly as it is.

The student pays a **platform-wide QR code** from their own banking or wallet
app, off-site, then uploads a screenshot and the phone number they paid from. A
staff member approves it in the admin dashboard, out of band. There is **no
gateway round trip, no redirect, no webhook, no signed form and no authoritative
status poll** — an admin decision is the only thing that settles a manual order.

### 7.1 The five steps

```
1. POST /enrollments/intent
     { courseId, mode: "full" | bundleIds: [id], couponCode?, provider: "manual" }
   → { transaction: { id, status: "pending", amount, … }, status: "pending", isFree: false }
   → NO `payment` field, ever. The transaction id is all you need.
   → isFree: true instead? You are on the free path (§6) — done, no QR.
   → 409? The student already has a pending order. Recover it (§7.7) — this is
     a main path, not an edge case.

2. GET /settings/payment-qr
   → { "paymentQrImageUrl": "https://…" }      one platform-wide QR, auth required

3. …the student pays from their own banking / wallet app, off-site…
   Nothing happens on your server during this step. There is no callback.

4. POST /transactions/:id/payment-proof        multipart/form-data
     phoneNumber: "98…"        (text)
     file:        <screenshot> (the image)
   → the updated transaction, STILL status "pending"
   → what changed is that `paymentProofUrl` is now set

5. …a staff member approves it in the admin dashboard, out of band…
   You observe it on the course, not on the order:
   GET /courses/:id/preview → myEnrollmentStatus flips
     "payment_pending" / "pending_verification"  →  "active"
   There is NO manual status endpoint to poll.
```

Only steps 1, 2, 4 and 5 are requests your client makes. Step 3 happens in the
student's banking app and step 5 happens in a browser you do not control.

### 7.2 `GET /settings/payment-qr`

Requires a session; no special permission beyond being signed in.

```json
{ "paymentQrImageUrl": "https://res.cloudinary.com/…/platform-qr.png" }
```

| Field | Type | Default when absent |
|---|---|---|
| `paymentQrImageUrl` | string | `""` (empty string, **not** null) |

- There is exactly **one platform-wide QR** — not one per course, not one per
  amount, not one per instructor. The amount is not encoded in it, which is
  precisely why the proof upload exists.
- **An empty string is a real, renderable state.** The parser defaults the field
  to `''` when the key is missing, so the client must handle a blank URL
  distinctly from "still loading". In the app, `qr == null` draws a 1:1 square
  placeholder with a spinner, while an empty-string URL falls through to the
  shared image widget's **error** panel — a checkout that has visibly failed to
  produce a code to scan.
  **Recommendation for the web:** treat a blank `paymentQrImageUrl` as an
  error state with its own copy ("We couldn't load the payment QR — please try
  again or contact support"), plus the order id so a support conversation has
  something to reference. Do not render an empty box next to a Submit button.
- Render the image **`contain` on a white background** with a hairline border,
  at a 1:1 aspect ratio. White is not decoration: a QR on a tinted surface can
  fail to scan.
  **Recommendation for the web:** also offer the QR as a direct link / download,
  because a desktop visitor is scanning your screen with the phone that holds
  their banking app, and some will want to open it on the phone instead.

### 7.3 `POST /transactions/:id/payment-proof`

`multipart/form-data`, exactly two parts:

| Part | Type | Value |
|---|---|---|
| `phoneNumber` | text | The phone number the student paid from, **trimmed**. Free text; the client only checks it is non-empty. |
| `file` | file | The payment screenshot. The app sends the picked file's last path segment as the filename and sniffs the content type from the extension. |

Response: the updated transaction — either a flat row or wrapped as
`{ "transaction": {…} }`. Accept both.

**The transaction stays `pending`.** Submitted is not approved. The only visible
change is that `paymentProofUrl` becomes non-null, which flips the derived
`isAwaitingReview` flag (`status == "pending" && paymentProofUrl != null`) and
turns the order's label from `Pending` into `Awaiting review` (§11).

Scope: self-scoped to the caller's own transaction, and only while it is still
`pending`.

Client-side constraints the app applies to the picked image: `maxWidth: 1600`,
`imageQuality: 85`, offered as **"Take photo"** or **"Choose from gallery"**. The
empty upload target reads **"Camera or gallery · Image, max 10MB"** — note that
10 MB is **copy only**; nothing in the client enforces it.
**UNVERIFIED:** the server's actual accepted MIME types and size limit (§21 #15).

**Recommendation for the web:** a real `<input type="file" accept="image/*">`
with client-side type and size checks before the request, a local preview of the
chosen file, and the server's `400` message surfaced verbatim when it refuses.
Validate conservatively (images only, ≤ 10 MB) until the real limits are
confirmed.

### 7.4 The state machine — `ManualCheckoutStatus`

This is the whole flow, and it is the state machine to build. Six states plus a
terminal free short-circuit.

```
                 ┌──────────────────────────────────────────────┐
                 │                                              │
  idle ──start──▶ processing ──┬─ isFree ─────────▶ enrolled    │ (free path, §6)
                               │
                               ├─ transaction ────▶ awaitingProof ──submit──▶ submittingProof
                               │   (+ QR loaded)        ▲                          │
                               │                        │                          ├─ ok ──▶ submitted
                               ├─ no transaction ─▶ failure                        │
                               │   and not free                                    └─ err ─┘
                               └─ any API error ──▶ failure         (back to awaitingProof,
                                                                     QR and order KEPT)
```

| State | Meaning | What the UI shows |
|---|---|---|
| `idle` | Nothing started. | — |
| `processing` | `intent` (or a 409-recovery lookup + QR fetch) is in flight. | CTA spinner. Counts as busy. |
| `enrolled` | The **free** short-circuit completed (§6). Defensive here — manual is only offered for paid selections. | Re-fetch the course; success celebration. |
| `awaitingProof` | `transaction` is set, and **either** the QR is loaded (show the pay-and-upload form) **or** the order already carries proof (show "under review"). | Open the QR + upload sheet / page. |
| `submittingProof` | The multipart upload is in flight. | Button spinner, fields disabled. Counts as busy. |
| `submitted` | Proof accepted **in this session**; order still `pending`. | Re-fetch the course, confirmation message. |
| `failure` | An API call failed. | Error message. |

`isBusy = processing || submittingProof`. Disable the CTA on both.

Three behaviours of the state object that are load-bearing:

1. **A failed upload returns to `awaitingProof`, not to `failure`** — carrying
   the same `transaction` and the same `qr`. The student retries without losing
   the QR or re-running `intent`. Build this: a dropped upload must not cost the
   order.
2. **`failure` and `message` are never sticky.** Both are replaced (dropped to
   null) on every transition, so a stale error cannot survive into the next
   state. Copy that — an error string that outlives its cause is how a working
   checkout looks broken.
3. **`submitted` is reserved for a fresh submission in this session.** A resumed
   order that *already* has proof emits `awaitingProof` instead (§7.5, §7.7), because
   the caller has exactly one "open the checkout surface" branch and it is keyed
   on `awaitingProof`. Emitting `submitted` there would either skip opening the
   surface or stack a second one.

### 7.5 The "under review" state

After step 4 — and on every later visit until staff act — the order is
`pending` with `paymentProofUrl` set. The surface that renders it is a different
view of the same state, chosen by:

```
underReview = (status == submitted) || (transaction.isAwaitingReview == true)
```

The app's copy, verbatim:

| Element | String |
|---|---|
| Under-review title | `Payment under review` |
| Under-review body | `We've received your payment proof. An admin will review it shortly — check back on this course to see when it unlocks.` |
| Under-review button | `Got it` |
| Post-submit message on the course / classroom | `Payment proof submitted! An admin will review it shortly.` |

And on the course page's own CTA, when `myEnrollmentStatus` is
`pending_verification`: button **"Payment under review"**, and tapping it shows
`Your payment is still under review. We'll notify you once it's verified.` and
**fires no request**. That is correct and deliberate — there is no manual status
endpoint, so a re-fetch teaches the student nothing.

### 7.6 The full manual-sheet copy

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
| Error: no file | `Add a payment screenshot` (error message) |
| Error: no phone | `Enter the phone number used to pay` (error message) |

Both validation errors are client-side and fire before any request.

### 7.7 `409` recovery — the main path, not an edge case

A returning student's `intent` call **`409`s**, and **the 409 body carries no
transaction id**. This is not rare: it happens to everyone who paid but has not
been approved yet, everyone who closed the tab mid-checkout, and everyone
arriving on a second device. The website has *more* ways to be interrupted than
the app, so treat this as a first-class path.

```
POST /enrollments/intent → 409
  → GET /transactions?status=pending
      find the FIRST row where courseId == <this course> AND status == "pending"
        found:
          → GET /transactions/:id                     (re-read; the list row may be stale)
              paymentProofUrl set  (isAwaitingReview) → show "under review"; SKIP the QR fetch
              no proof yet                            → GET /settings/payment-qr
                                                      → show the pay-and-upload form
        not found:
          → the 409 means "already enrolled" (or an existing free-tier row).
            Surface the server's own message and re-check the course
            (GET /courses/:id/preview) — the CTA will correct itself.
```

Both conditions on the match matter: `courseId` **and** `status == "pending"`.
The scan is a **first match**, not a ranked pick — for a pending order any match
is as good as another. The full mechanics, including what the app's tests pin,
are in §10.

**Recommendation for the web:** additionally check for a pending order **when
the course page loads**, so the CTA can read "Resume payment" instead of
"Enroll now" and then 409. The app does not do this — it discovers the pending
order only by 409ing — but the web can afford one extra request and it removes a
confusing dead end. `GET /transactions?courseId=<id>` answers it.

### 7.8 Rejection is not terminal

If staff reject the proof, the transaction becomes **`status: "failed"`** and the
reason arrives in **`adminRemarks`** (accepted aliases: `admin_remarks`,
`cancellationReason`, `cancellation_reason`).

- Show the reason. It is the only thing that tells the student what to fix —
  wrong amount, unreadable screenshot, a phone number that does not match the
  transfer.
- **Retry is a fresh `POST /enrollments/intent`**, not `initiate`. The failed
  order is settled, so a new order is correct and `intent` will not 409 on it.
  (`POST /payments/:provider/initiate` is an eSewa-only retry mechanism and has
  no manual counterpart — there is no `/payments/manual/*` leg at all.)
- `remarks` and `adminRemarks` are **separate fields** and must be rendered
  under separate labels, so a general note on the order never reads as the
  rejection reason.

### 7.9 Signed URLs — never cache, never persist

**`paymentProofUrl`, `billImage` and `invoiceImage` are signed and
time-limited.** Re-fetch the transaction on **every** view and render from that
response. A cached URL will `403` later, and a signed URL baked into a cached
page, an email or a shared link is both broken and a leak.

Treat **`contactPhone`** (aliases `contact_phone`, `phoneNumber`,
`phone_number`) the same way even though it is a value rather than a URL: it is
the number the student paid from, it arrives on the same transaction fetch, and
it is personal data with no business being cached, logged, or put in a URL.
Nothing in the app renders it today.

This rules out: storing the proof URL in client state that survives a reload,
putting it in a service-worker cache, embedding it in server-rendered HTML that
is cached, and passing it between routes as a parameter. The transaction fetch
is cheap; the URL is not yours to keep. See §12 for the viewer itself.

### 7.10 How the student learns the outcome

There is **no poll and no dedicated push for manual approval.** Approval flips
the *course's* `myEnrollmentStatus` (`pending_verification` → `active`), which
the course page reads on its next fetch.

| Signal | Available? | What to do with it |
|---|---|---|
| `myEnrollmentStatus` on `GET /courses/:id/preview` | ✅ The authoritative one | Re-read it on course-page mount, on window focus, and on pull-to-refresh / manual refresh. `active` unlocks. |
| `GET /transactions/:id` | ✅ | Shows the order settling (`pending` → `completed`, or `failed` + `adminRemarks`). Good for an order page; **not** the access decision. |
| A `transaction_completed` notification | ❓ UNVERIFIED for manual approvals | If the backend emits one, it is the moment to re-read the preview. See §21 #10 and the notifications chapter. |
| A manual status endpoint | ❌ Does not exist | Do not invent one. |
| A gateway webhook / redirect | ❌ Not applicable | There is no gateway in this flow. |

**Recommendation for the web:** hang the wait off the live notification stream
rather than a timer — when `transaction_completed` arrives, re-read
`GET /courses/:id/preview` and flip the course to owned. Poll the preview only
while the stream is down, and only on a slow interval. See
`09-notifications.md` (Notifications) §28 for the stream and the reconnect
rules.

**Recommendation for the web:** give the wait a real page, not a modal. A
student who closed a bottom sheet on mobile can re-open the course; a student
who closed a browser tab needs a URL to come back to. An order page at
`/orders/:id` (see `12-app-shell-navigation-and-global-behaviour.md`, App Shell
& Navigation, §29.7) showing the amount, the uploaded proof, the review status
and the reason on rejection is the natural home for it.

### 7.11 Where manual checkout is reached from

| Entry point | Selection passed |
|---|---|
| Course detail "Enroll now" CTA | Full course (`mode: "full"`), or a bundle if the student picks one in the sheet |
| The classroom's locked-class hero ("Unlock for Rs. X") | `bundleIds: [<the bundle covering that class>]` |
| The classroom's `payment` module slot card ("Pay Rs. X") | `bundleIds: [<the lowest-order unowned bundle>]` |
| A resumed `awaitingProof` order on either screen | The recovered order (§7.7) |

The plan-and-method sheet these go through, the installment ladder, and the
"a free course can still have a paid installment" trap are all in §9.

---

## 8. Other payment providers — documented, out of scope for the web build

> **Nothing in this section is part of the website build.** It is here because
> the mobile app contains the code, the backend supports it, and it is the
> obvious phase-two addition — so the record has to be accurate. **Do not build
> from this section.** The website's checkout is §7.
>
> Everything in §8a is **live mobile-app behaviour** (currently unreachable by
> tap, because the eSewa row is commented out of the checkout sheet). Everything
> in §8b is **documented backend capability** with no client in this repo.

### The provider tokens, and which one the website sends

| Token | What it is | In scope? |
|---|---|---|
| `manual` | Manual / bank-QR. No `/payments/manual/*` leg exists — the order plus the proof upload is the whole flow. | ✅ **This is what the website sends.** |
| `esewa_sdk` | eSewa **Mobile SDK** product. The app's default on every `PaymentService` method. | ❌ Mobile only. A browser cannot drive a native SDK. **Never send this from the web.** |
| `esewa` | eSewa **ePay v2 hosted web form**. Documented in `docs/payment_api.md` as the web default. | ❌ Phase two. |

**Never mix `esewa` and `esewa_sdk` refs.** They are different eSewa products
with separate transaction namespaces; a ref minted by one and verified against
the other fails a real payment.

### 8a. eSewa Mobile SDK (`provider: "esewa_sdk"`) — what the mobile app does

> **eSewa is currently switched OFF in the app's UI.** The gateway row is
> commented out of the checkout sheet's method list, leaving manual/QR as the
> only offered method. Everything behind it — `CheckoutCubit`, the eSewa
> service, the SDK dependency, the eSewa branch of the sheet — is untouched and
> reachable by uncommenting one row, and its state machine is fully unit-tested.
> It is live code that no tap currently reaches.

Flow:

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

#### `payment` object — the SDK config

The SDK fields live under `config`; a **flattened** body (fields at the top
level) is tolerated.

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
server's amount verification fail on a real payment.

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

**There is no manual equivalent of this endpoint.** A `manual` order has no
`providerRef` and no `/payments/manual/*` leg; do not try to poll one.

#### Polling behaviour, exactly

- **4 attempts, 3 seconds apart**; the delay is skipped after the last attempt,
  so worst case is 4 requests spanning ~9 s of waiting.
- Re-entrancy guard: returns immediately if the stashed `providerRef` is null
  **or** the state is already `verifying`. It deliberately does **not** bail on
  the broader `isBusy`, because it is called *from* `awaitingGateway` — an
  earlier version did, the eSewa success callback never reached the verify API,
  and the course never unlocked. That regression is pinned by a test.
- `accessGranted: true` → `unlocked`, stop.
- `isFailed` → `paymentFailed`, stop.
- Still pending → sleep and poll again. **Pending is never treated as a
  failure.**
- If the *poll request itself* keeps failing and the last attempt errors →
  `paymentPending` with that failure's display message. The poll is idempotent,
  so inviting the student to check again is safe.
- All 4 attempts pending → `paymentPending` with the literal message
  **"Payment is still processing. Check again in a moment."**

#### Retry

`retryPayment()` requires a stashed `transactionId` and a non-busy state, emits
`processing`, and calls `POST /payments/esewa_sdk/initiate { transactionId }`.
**Never re-call `intent`** — the order is still `pending`, so intent would 409.
`initiate` returns a fresh `payment` object with a **new `productId` /
`providerRef`** and a fresh signature.

`initiate` errors: `409` transaction is not `pending`; `403` transaction not
owned by the caller; `404` transaction not found; `400` unknown provider.

#### Mobile-specific wrinkle (explains the code; irrelevant to the web)

The vendored eSewa Flutter SDK is **unregistered for iOS** in this repo (its
framework needs a newer Xcode than the build machine has). The service therefore
fails fast on iOS with `onFailure("eSewa SDK is unavailable on iOS in this
build")` rather than letting an un-awaited `MissingPluginException` land as an
unhandled async error — which would have parked the checkout in
`awaitingGateway` forever with no callback ever firing.

There is also a debug-only bypass that opens the native sheet with test
credentials baked into the app config, bypassing the order entirely (so the
status poll finds no matching payment; it only proves the sheet launches). Its
call site is commented out. **Do not port this to the web.**

### 8b. eSewa ePay v2 hosted web form (`provider: "esewa"`) — the phase-two web path

> **Out of scope for this build.** Documented so that adding it later is a
> reading exercise rather than a discovery exercise. Nothing in the website
> depends on any of it, and **none of its constraints apply to §7** — manual QR
> has no redirect, no hosted form, no signed fields, no `success_url` /
> `failure_url`, and no `providerRef`.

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

Rules, if and when it is built:

- **Do not build the form yourself.** Render `<form method="{method}"
  action="{url}">` with one hidden input per `fields` entry and submit it. The
  signature covers exactly the fields named in `signed_field_names`; changing
  any value invalidates it.
- **`payment.fields.transaction_uuid` is the `providerRef`** for the status
  poll. Save it, and save `transaction.id` for retries.
- The `url` above is the **rc- (sandbox)** host, matching `product_code:
  "EPAYTEST"`. The production host and product code come from the server in the
  same fields — never hardcode either.
- The return leg: eSewa redirects the browser to `success_url` / `failure_url`;
  **the backend** verifies server-to-server against eSewa's Status Check API,
  grants access, then `302`s onward. The client reads the redirect's query
  string **only as a signal to proceed**, never as proof, and confirms with
  `GET /payments/esewa/status/:transaction_uuid`.
- `GET /payments/:provider/success` and `/failure` are the **gateway's** URLs.
  A client must never call them. They are the only endpoints in this chapter
  that are anonymous, because the gateway's redirect carries no login.
- **Never unlock on the redirect alone.** Both `success` and `status`
  independently re-verify with eSewa; `status` is idempotent and authoritative.

The sequence, for reference only:

```
browser                        a web app                  backend                     eSewa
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
  │  a return route ?status=…&txn=…  │                         │                         │
  │                                  │ GET /payments/esewa/status/:providerRef            │
  │                                  │────────────────────────▶│ re-verifies S2S         │
  │                                  │◀── {accessGranted:true} │                         │
  │  unlock + re-fetch the course    │                         │                         │
```

**The blocking unknown, if this is ever picked up** (and the reason it is not in
this build): `docs/payment_api.md` shows the backend `302`ing to the *mobile*
deep link `course_fisher://payment?status=success&txn=3300`. Whether that target
can be pointed at a web URL, whether it is configurable per request or per
client, and whether the exact `"esewa"` provider token is accepted, are all
**UNVERIFIED** (§21 #14). Resolve them with the backend **before** scheduling
phase two — not during it. **None of this blocks §7**, which is why the
website ships manual QR.

Common mistakes documented for the gateway path, all still true of it:

- Calling `initiate` first. It only ever retries an existing order.
- Calling `success`/`failure` from the client.
- Unlocking on the redirect alone.
- Re-calling `intent` to retry → `409`.
- Sending `couponCode`/`sectionIds` with `mode: "free"` or on a free course →
  `400`. (This one applies to **every** provider, manual included.)

### 8c. Khalti — not implemented anywhere

**Khalti is not implemented in this repository.** The project notebook names
"Nepali payments (eSewa / khalti)", but a full-text search across the app code,
tests, docs, dependency manifest and store metadata finds the word **only** in
that one notebook line. There is:

- no Khalti provider token (`:provider` has only `esewa_sdk`, `esewa`, `manual`),
- no Khalti SDK dependency,
- no Khalti service, model, state container, or UI,
- no mention in any of the three API docs.

**UNVERIFIED — a backend question (§21 #12):** whether the backend has a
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
downstream is identical: the order, the QR-and-proof leg, the 409 recovery, the
staff approval, and refund eligibility. The app always sends **exactly one** bundle id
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
| Manual | `Manual transaction (pay via QR)` | `Scan, upload proof — an admin reviews it shortly` | **live, and the default selection** |
| eSewa | `Pay with eSewa` | `Instant — verified automatically` | **commented out** — unreachable by tap (§8) |

Plus a coupon field: label `Coupon code (optional)`, hint `e.g. WELCOME10`.

**For the website there is one method, so there is no step 2 to pick.** With
manual QR as the only method, the "How you'll pay" list collapses to a single
statement of how it works rather than a radio group with one option — keep the
coupon field and the running total, and drop the method chooser. The plan step
(above) stays: the installment ladder is a real choice.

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

**For the manual bank-QR checkout this is a main path, not an edge case.** Every
student whose proof has not been approved yet is carrying a pending order, so
their second visit to the course `409`s by design. The web build must handle it
from day one; §7.7 states the manual version end to end and §19.5 adds the one
proactive check that keeps a student from meeting the 409 at all.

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

Both of the app's checkout cubits implement the same three-step recovery
(`ManualCheckoutCubit._handleIntentFailure` / `CheckoutCubit._handleIntentFailure`),
differing only in how they resume:

```
intent fails
  → is it a server failure with statusCode == 409?
      no  → emit failure, done
      yes → GET /transactions?status=pending           (the app's path; docs say /transactions/my)
            find the FIRST row where courseId == <the course> AND status == "pending"
              found     → resume on it
                            manual (IN SCOPE):
                              GET /transactions/:id
                                proof already set → "under review", no QR fetch
                                otherwise        → GET /settings/payment-qr → upload form
                            eSewa (out of scope, §8):
                              POST /payments/esewa_sdk/initiate { transactionId }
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

Both behaviours are pinned by `test/checkout_cubit_test.dart` (written against
the eSewa cubit, but the recovery logic it pins is shared):

- *"intent 409 → recovers the pending order and resumes checkout"*: asserts
  exactly **1** intent call, **1** pending lookup, **1** resume call, and that
  the flow resumes on the recovered order — specifically **not** by calling
  `intent` a second time.
- *"intent 409 with no matching pending order → surfaces the failure"*: 1 intent
  call, 1 pending lookup, state `failure`.

**The equivalent acceptance criteria for the web build**, stated without the
mobile vocabulary:

1. A `409` on `intent` produces **exactly one** pending-transactions lookup — not
   a retried `intent`.
2. A recovered order with no proof yet shows the QR and the upload form.
3. A recovered order **with** proof shows "under review" and **never fetches the
   QR**.
4. A `409` with no matching pending row shows the server's message and re-reads
   the course, ending on the correct CTA.
5. None of the four paths issues a second `POST /enrollments/intent`.

### Resuming a manual order whose proof is already in

`_loadQrAndAwaitProof` always re-reads `GET /transactions/:id` first, because the
row it was handed (from the intent response or the pending list) may be stale.
If the fresh copy has `isAwaitingReview` (pending **and** `paymentProofUrl` set)
it emits `awaitingProof` **without** fetching the QR, and the sheet shows "under
review" rather than re-asking for a screenshot the student already sent.

### Idempotency guarantees to rely on

| Call | Scope | Idempotent? | Notes |
|---|---|:---:|---|
| `GET /transactions`, `GET /transactions/:id`, `GET /settings/payment-qr`, `GET /courses/:id/preview` | ✅ web | **Yes** — plain reads | Safe to call on mount, on focus, on refresh. `GET /transactions/:id` is the **required** re-read before rendering any signed URL (§7.9). |
| `POST /enrollments/intent` | ✅ web | No — `409`s on a second attempt | Disable the control on first click; treat the 409 as the resume path, not an error. |
| `POST /transactions/:id/payment-proof` | ✅ web | Unspecified | Only valid while the order is `pending`. **UNVERIFIED:** whether a second upload replaces the first or errors (§21 #16). (`POST /transactions/:id/receipt`, the documented sibling, is rate-limited to 5/min, which hints replacement is allowed there.) Until it is answered, do not offer "replace my screenshot" after a successful upload. |
| `POST /refunds` | ✅ web | No — one request per order | A duplicate is refused server-side; see §13. |
| `GET /payments/:provider/status/:providerRef` | ❌ eSewa only (§8) | **Yes** | Safe to call repeatedly, and safe after a gateway redirect already granted access — a harmless no-op. **Has no manual counterpart; there is nothing for the website to poll.** |
| `POST /payments/:provider/initiate` | ❌ eSewa only (§8) | No — creates a new attempt | Each call mints a new `providerRef`. Only valid while the order is `pending` (else `409`). A rejected *manual* order is retried with a fresh `intent` (§7.8). |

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
| Checkout sheet / page | yes | no | never reached | — |
| Manual QR sheet / page | yes | an order must exist | never reached | — |
| `POST /enrollments/intent` | yes | — | `401` | — |
| `POST /payments/:provider/initiate` — **eSewa only, out of scope** | yes | must own the order (`403` otherwise) and it must be `pending` (`409`) | `401` | — |
| `GET /payments/:provider/status/:providerRef` — **eSewa only, out of scope** | yes | — | `401` | — |
| `GET /payments/:provider/success` · `/failure` — **the gateway's own URLs, never called by any client** | **no** — anonymous by design | — | n/a, gateway-only | — |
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
manual approvals — **UNVERIFIED**, §21 #10).

**What this means for the website's manual checkout.** The wait between a proof
upload and an approval is the one part of the flow with no request to make. The
notification stream is the right way to end it: when a `transaction_completed`
arrives, re-read `GET /courses/:id/preview` and flip the course to owned. If it
turns out the backend emits nothing for manual approvals, the fallbacks are
re-reading the preview on window focus and on an explicit refresh — not a fast
timer. **There is no gateway webhook and no payment-status endpoint in this
flow**, so no notification type maps to a gateway return, and none should be
invented. See `09-notifications.md` (Notifications) §28.

---

## 19. Taking payment on the website — the build guide

> **Everything above §19 is transcription: what the repo and the API do today.**
> **This section is design guidance** — what the website *should* do with it.
> Documented behaviour and recommendation are kept visually apart: guidance is
> introduced as **Recommendation** where it goes beyond the app. Items the repo
> cannot answer are marked UNVERIFIED and repeated in §21.

### 19.1 Why the website exists, and what it ships

The iOS app cannot sell. Guideline 3.1.1 names this app's exact mechanism — "Apps
may not use their own mechanisms to unlock content or functionality, such as
license keys, augmented reality markers, **QR codes**, …" — and the
person-to-person exception does not rescue a cohort class (§16). The website is
under no such rule. **Selling is the website's reason to exist**, so checkout is
not a secondary surface there; it is the primary one.

**Scope decision from the product owner: the website ships manual bank-QR
checkout. The eSewa gateway path is not in scope.** Build §7. Read §8 only to
know what phase two would involve.

### 19.2 Manual bank-QR needs zero backend changes

This is the headline for planning. Every endpoint the checkout touches exists,
is authenticated the same way as the rest of the API, and is exercised by the
shipping mobile app today:

| Call | Exists? | Verified by |
|---|:---:|---|
| `POST /enrollments/intent` with `provider: "manual"` | ✅ | The app's live manual checkout |
| `GET /settings/payment-qr` | ✅ | Same |
| `POST /transactions/:id/payment-proof` (multipart) | ✅ | Same |
| `GET /transactions?status=pending` / `?courseId=` | ✅ | Same (the 409 recovery) |
| `GET /transactions/:id` | ✅ | Same |
| `GET /courses/:id/preview` → `myEnrollmentStatus` | ✅ | Same (the access decision) |
| `POST /refunds`, `GET /refunds` | ✅ | Same |

Nothing on that list is new work for the backend team. The open questions in §21
are documentation and convenience asks — a `myRefund` field, real limits on the
upload, a notification on manual approval — **not blockers**. The one item that
*was* a blocker in an earlier draft, the gateway return-URL contract (§21 #14),
belongs to the out-of-scope eSewa path and blocks nothing here.

### 19.3 The checkout surface: a page, not a sheet

In the app, checkout is a bottom sheet on course detail. On the web that is the
wrong container, for one concrete reason: **the manual flow contains a wait that
outlives the session.** A student who has paid and uploaded proof is waiting on a
human, possibly overnight, possibly on another device. A sheet has no URL to come
back to.

**Recommendation:**

| Surface | Route | Contents |
|---|---|---|
| Checkout | `/checkout/:courseId` — session-required, `noindex` | Plan picker (§9), coupon field, the QR, the proof form. Linkable, reloadable, and safe to land on cold. |
| The order / wait | `/orders/:id` | Amount, placed/reviewed dates, the uploaded proof, the review status, `adminRemarks` on rejection, and the refund block (§13). This is the page the "under review" state lives on. |
| Order list | `/orders` (with `/transactions` 301-ing) | §11's list, **with real pagination** — see 19.7. |

See `12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation)
§29.7 for the route table these slot into, and `11-design-system-and-components.md`
(Design System) §7.6 for the proof/invoice viewer.

A reload of `/checkout/:courseId` must **not** blindly re-POST `intent`: check
for an existing pending order first (19.5). That single rule is what makes the
page safe to bookmark, refresh and share between the student's laptop and phone.

### 19.4 The flow, mapped onto web primitives

```
/checkout/42
  │
  ├─ on mount: GET /courses/42/preview        → already active? → /courses/42/learn
  │            GET /transactions?courseId=42  → a pending row?  → resume (19.5)
  │            GET /courses/42/modules/bundles → the plan ladder (§9)
  │
  ├─ [Continue] ──▶ POST /enrollments/intent { courseId:42, mode|bundleIds, couponCode?,
  │                                            provider:"manual" }
  │                   isFree:true  → enrolled, celebrate, go to the course      (§6)
  │                   transaction  → GET /settings/payment-qr → render step 2
  │                   409          → resume (19.5)
  │
  ├─ step 2: show the QR + "phone number used to pay" + a file input
  │            [Submit proof] ──▶ POST /transactions/:id/payment-proof (multipart)
  │                   ok  → /orders/:id in the "under review" state
  │                   err → stay on step 2, keep the QR and the order, show the error
  │
  └─ /orders/:id: "Payment under review" until staff act.
       reconcile on a transaction_completed notification, or on focus/refresh,
       by re-reading GET /courses/42/preview → myEnrollmentStatus == "active"
```

Concrete requirements:

1. **Branch on `isFree`, never on `payment`.** A paid manual order has no
   `payment` object; `payment == null` would unlock a course nobody paid for
   (§6).
2. **Nothing unlocks except `myEnrollmentStatus == "active"`** from
   `GET /courses/:id/preview`. Not a successful upload, not a `pending`
   transaction, not a local flag. The proof upload leaves the order `pending` by
   design.
3. **Disable the submit control while a request is in flight** (`isBusy`) and on
   first click. `intent` is not idempotent, and a double-submit produces a 409
   the user did not cause.
4. **A failed upload must not cost the order or the QR.** Return to step 2 with
   both intact (§7.4).
5. **Re-fetch the transaction on every view of the order page.** The proof URL is
   signed and time-limited (§7.9).
6. **Close the loop on the course.** After approval lands, re-read the preview so
   the CTA flips from the server's answer, not a local assumption.

### 19.5 Resuming — implement §10 verbatim, plus one extra check

The web has more ways to be interrupted than mobile: a closed tab, a second
device, a browser that lost the page. Resume is not optional.

```
On any POST /enrollments/intent that returns 409:
  GET /transactions?status=pending          (the app's path; docs say /transactions/my — §21 #1)
  first row with courseId == <course> && status == "pending"
    found → GET /transactions/:id
              paymentProofUrl set → show "under review" (skip the QR entirely)
              otherwise           → GET /settings/payment-qr, show the upload form
    none  → treat the 409 as "already enrolled": surface the server's message and
            re-read GET /courses/:id/preview
```

**Recommendation (the app does not do this):** run the pending-order check
**proactively on course-page and checkout-page load**, so the CTA reads "Resume
payment" or "Payment under review" instead of "Enroll now" followed by a 409.
`GET /transactions?courseId=<id>` answers it in one request, and it removes the
flow's only confusing dead end.

### 19.6 What the website must NOT build

| Do not build | Why |
|---|---|
| A gateway return route (`/checkout/return`, `/checkout/failed`) | Manual QR has no redirect. There is nothing to return from. |
| Anything reading `success_url` / `failure_url` / a `providerRef` | Those are eSewa-only fields, and eSewa is out of scope (§8b). |
| `GET /payments/:provider/status/:providerRef` polling | A manual order has no `providerRef` and no `/payments/manual/*` leg. Approval is observed on the **course**, not the payment. |
| `POST /payments/:provider/initiate` | eSewa retry only. A rejected manual order is retried with a **fresh `intent`** (§7.8). |
| Calls to `GET /payments/:provider/success` or `/failure` | The gateway's own redirect targets. No client ever calls them, in any scope. |
| `provider: "esewa_sdk"` from a browser | The mobile SDK product, with its own transaction namespace. |
| A "check payment status" button that hits an endpoint | There is no endpoint. Refresh the course preview instead — and label the control honestly ("Refresh"). |
| A timer polling the preview every few seconds | Reconcile on the notification stream; poll slowly, and only while the stream is down (§7.10). |

### 19.7 Receipts, invoices and the order page

- Show the **ledger** exactly as §11 specifies — order number, placed, reviewed,
  price, discount, paid amount — because that itemisation is what students
  already recognise from the app.
- Render the **uploaded proof** with the viewer described in §12: full width,
  `contain` (never `cover` — a bill is a document, and `cover` crops away the
  amounts and dates the student opened it to check), a zoomable full-screen view,
  and a download action pointing at the signed URL.
- **Recommendation:** offer the **invoice PDF** via
  `GET /transactions/:id/invoice` (`application/pdf`). The app never calls it;
  the web is the natural home for a printable receipt. Serve it as a download or
  new tab, not an inline `<img>`. **UNVERIFIED:** whether it exists for a
  `manual` order at all (§21 #20) — feature-detect and hide the button on a
  non-2xx rather than shipping a broken link.
- **Signed URLs expire.** `paymentProofUrl`, `billImage`, `invoiceImage` and the
  `GET …/receipt` URL (`{ url, expiresAt }`, unix **seconds**) are all
  time-limited. Re-fetch on each view; never bake one into a cached page, an
  email, or a shared link.
- **Real pagination.** The app sends no `page`/`limit` on `/transactions`, so it
  shows at most the server default of 10 orders. Send both and page properly.
- Email receipts are **UNVERIFIED** — nothing in the repo shows the backend
  sending one (§21 #19). If it does not, the order page is the receipt, so make
  it printable.

### 19.8 Web-specific details that mobile side-steps

- **Amounts are decimal strings** (`"1125.00"`), never numbers. Parse as a
  decimal string, render by §14's rules: `Rs. 1125` — no thousands separator, no
  decimals, `Free` for zero, and an unparseable value passed through rather than
  swallowed.
- **Never recompute the price.** The amount the server put on the transaction is
  the amount. A client-side total is a display of it, not a source for it.
- **Coupon handling matches the app's rule:** send `couponCode` only when it is
  non-empty *and* the selection is not free. Sending one with `mode: "free"` or
  on a wholly-free course is a `400`. There is no coupon-validation endpoint
  (§21 #22), so an invalid code surfaces only as whatever `intent` returns —
  show that message next to the field, not as a generic failure.
- **Bundles.** Offer them exactly as §9 describes: the plan ladder, `bundleIds:
  [id]` (one id — multi-id support is UNVERIFIED, §21 #13), an owned installment
  shown as owned and not for sale, and the "a free course can still have a paid
  installment" trap.
- **The file input is the riskiest control on the page.** Accept images, preview
  the choice, check size client-side, and surface the server's `400` verbatim.
  The app's "max 10MB" is copy with nothing behind it and the real limits are
  UNVERIFIED (§21 #15).
- **Multi-tab and multi-device.** Two tabs on the same course will produce one
  order and one 409. That is the resume path, not an error (19.5).
- **Guests.** Gate client-side: the CTA is visible to a guest and prompts login
  (`Log in to enroll in this course`), it never fires a request that will 401.
  After login, land the student back on the checkout page they wanted.
- **Do not re-use the app's `Check again` / `Retry` checkout toasts.** Those
  belong to the eSewa status poll and have no manual counterpart; see
  `12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation)
  §18.2.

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

### What blocks the build: nothing

**The manual bank-QR checkout needs zero backend changes.** Every endpoint it
touches ships today and is exercised by the live mobile app (§19.2). The items
below are worth asking for, but none of them is a gate on starting or finishing
the web checkout.

Read the list in three groups:

| Group | Items | Effect if never answered |
|---|---|---|
| **Confirm before you write the client** (cheap, do it in the kickoff call) | #1 `/transactions` vs `/transactions/my`, #2 `?courseId=`, #3 `payment-proof` vs `receipt`, #4 `/settings/payment-qr`, #5 `/refunds` reads | You would be coding against paths the app uses but the docs spell differently. Each is one question. |
| **Shapes the upload form's defences** | #15 real MIME/size limits, #16 whether a second upload replaces the first | Validate conservatively (images only, ≤ 10 MB) and do not offer "replace my screenshot". Ship either way. |
| **Nice to have / out of scope** | #6, #7–#14, #17–#22 | #6 is documentation hygiene. #14 and #18 belong to the eSewa gateway path (§8) and are irrelevant here. The rest cost an extra request or a slightly worse wait. |

### Path and contract discrepancies between the app and `docs/student_api.md`

| # | Issue | Detail |
|---|---|---|
| 1 | **`/transactions` vs `/transactions/my`** | The app calls `GET /transactions` with `status` and `courseId` query params. `docs/student_api.md` documents `GET /transactions/my`. The app's own endpoint file asserts `/transactions` "takes `status` and `courseId` as query parameters", implying it was verified live, but the doc was never updated. **Confirm which path the server serves, and document the other as an alias or remove it.** |
| 2 | **`?courseId=` on the transactions list is undocumented** | The app relies on it for by-course order lookup (the course-detail receipt button and every `transaction_completed` notification). `docs/student_api.md` lists only `status`. **Confirm it exists and is an exact match on the course.** |
| 3 | **`POST /transactions/:id/payment-proof` is undocumented** | The app's manual checkout depends on it entirely. The docs describe `POST /transactions/:id/receipt` instead (single `file` field, 5 req/min). These look like two different endpoints for overlapping jobs. **Which is canonical? Does `payment-proof` also take `phoneNumber`? Is it rate limited?** |
| 4 | **`GET /settings/payment-qr` is undocumented** | The only source of the manual-payment QR. **Confirm the path, the response key `paymentQrImageUrl`, and whether there will ever be more than one QR (per course? per amount?).** |
| 5 | **`GET /refunds` and `GET /refunds/:id` are undocumented** | `docs/student_api.md` lists only `POST /refunds`. The app reads the list (with `limit: 100`) to discover whether a request already exists. **Confirm both, their query params, and the response envelope.** |
| 6 | **`/payments/:provider/*` is absent from `docs/student_api.md`'s index** | `initiate`, `status`, `success`, `failure` appear only in `docs/payment_api.md`. Fold them into the student reference. Documentation hygiene only — all four are out of scope for the web build (§8). |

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

**None of these block the manual bank-QR build.** #15 and #16 shape how
defensive the upload form should be; the rest are either eSewa-only or
convenience. See §19.2.

| # | Unknown | Impact |
|---|---|---|
| 13 | **Whether `POST /enrollments/intent` accepts more than one id in `bundleIds`** | The app always sends exactly one. A web "buy two installments at once" flow depends on the answer. |
| 14 | **What the backend's redirect target is for a *web* eSewa return, and whether the `"esewa"` provider token is accepted** | `docs/payment_api.md` shows the backend `302`ing to the mobile deep link `course_fisher://payment?status=…&txn=…`. Can it be pointed at a web URL? Is the return URL configurable per request, per client, or fixed? **Out of scope for this build** — it belongs entirely to the eSewa gateway path (§8b) and blocks nothing in the manual checkout. It is, however, the **first thing to settle before scheduling phase two**, together with the exact provider token. |
| 15 | **The manual proof upload's real limits** | The app's copy says "Image, max 10MB" but nothing enforces it. Accepted MIME types, max size, and whether a PDF is allowed are all unknown. |
| 16 | **Whether a second `payment-proof` upload replaces the first or errors** | Determines whether the web can offer "replace my screenshot" before review. |
| 17 | **Whether `transactionStatus` (from the status poll) ever disagrees with `accessGranted`** | The app parses it and never reads it. If it can disagree, the web may want to surface it. |
| 18 | **What `payment.kind` can be besides `"sdk"`** | Seen only as `"sdk"` in the mobile config and implied `"form"`-shaped for web, but the web response's `payment` object in `docs/payment_api.md` carries no `kind` at all. |
| 19 | **Whether the backend emails a receipt or invoice** | Nothing in the repo indicates it does. |
| 20 | **Whether `GET /transactions/:id/invoice` exists for a `manual` order, or only for gateway payments** | The app never calls it, so this has never been exercised. |
| 21 | **The `contactPhone` field's intended use** | Parsed from four aliases on the transaction and rendered by nothing. Should the payment screen show "paid from 98…"? |
| 22 | **Coupon validation feedback** | There is no "validate this coupon" endpoint and no UI for a rejected coupon: an invalid code simply surfaces whatever `intent` returns. A `POST /coupons/validate` (or a `discountAmount` echo before payment) would let the web show the discount before committing. |
