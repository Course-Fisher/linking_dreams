## 6. API reference (payments & enrollments)

Request/response shapes for the endpoints in §3/§5. All are session-guarded
(Better Auth cookie) **except** the two gateway callbacks, which are
`@AllowAnonymous()` (see §3.3). Amounts are decimal strings. Enums match the
schema in §1.

### `POST /enrollments/intent`

Create an enrollment intent. Branches free vs paid on the course/request (§3).

**Request**
```jsonc
{
  "courseId": 42,
  "mode": "full",            // "free" | "full" (default "full")
  "sectionIds": [7, 9],      // optional — section-only (partial) purchase
  "couponCode": "DASHAIN25", // optional — paid purchases only
  "provider": "esewa"        // optional payment gateway, default "esewa"
}
```

**Response — free / wholly-free course** `201`
```jsonc
{ "enrollment": { "id": 1010, "accessType": "full", "status": "active", "pricePaid": "0", "crn": 5 },
  "status": "completed", "isFree": true }
```

**Response — free-tier enroll on a paid course** `201`
```jsonc
{ "enrollment": { "id": 1011, "accessType": "free", "status": "active", "pricePaid": "0", "crn": 6 },
  "status": "active", "isFree": true }
```

**Response — paid purchase** `201` — includes the signed gateway request to submit
```jsonc
{
  "transaction": {
    "id": 3300, "courseId": 42, "amount": "1125.00",
    "originalAmount": "1500.00", "discountAmount": "375.00",
    "status": "pending", "createdAt": "2026-07-09T10:00:00.000Z"
  },
  "payment": {
    "provider": "esewa",
    "method": "POST",
    "url": "https://rc-epay.esewa.com.np/api/epay/main/v2/form",
    "fields": {
      "amount": "1125", "tax_amount": "0", "total_amount": "1125",
      "transaction_uuid": "ESEWA-3300-9f3ac1b2", "product_code": "EPAYTEST",
      "product_service_charge": "0", "product_delivery_charge": "0",
      "success_url": "https://api.example.com/payments/esewa/success",
      "failure_url": "https://api.example.com/payments/esewa/failure",
      "signed_field_names": "total_amount,transaction_uuid,product_code",
      "signature": "4Ov7pCI1zIOdwtV2BRMUNjz1upIlT/COTxfLhWvVurE="
    }
  },
  "status": "pending", "isFree": false
}
```

**Errors** — `409` pending transaction already exists / already has full access /
already free-tier enrolled · `404` course not found or unpublished · `400`
`couponCode`/`sectionIds` sent for a free-tier or wholly-free course.

### `POST /payments/:provider/initiate`

Start a **new** attempt for an existing `pending` transaction (retry after a
failed/abandoned payment). `:provider` ∈ `payment_provider` (`esewa`).

**Request** `{ "transactionId": 3300 }`

**Response** `201` — same `payment` object as above, with a freshly generated
`providerRef`/`transaction_uuid` and signature.

**Errors** — `400` unknown/unconfigured provider · `403` transaction not owned by
caller · `404` transaction not found · `409` transaction not `pending`.

### `GET /payments/:provider/success` · `GET /payments/:provider/failure`

Gateway browser redirects — **`@AllowAnonymous()`**, not called by the app
directly. eSewa appends `?data=<base64-json>`. The handler re-verifies with the
gateway's Status Check API (§3.3), grants access on success, then **`302`**
redirects to the app deep link:

```
Location: linkingdreams://payment?status=success&txn=3300   # or status=failure
```

### `GET /payments/:provider/status/:providerRef`

Authenticated, idempotent poll — re-runs the authoritative Status Check and
grants access if paid. Use on WebView close or after a callback timeout.

**Response** `200`
```jsonc
{
  "providerRef": "ESEWA-3300-9f3ac1b2",
  "payment": { "status": "completed", "providerTxnId": "000AWEO" },
  "transaction": { "id": 3300, "status": "completed" },
  "accessGranted": true
}
```
`status`/`accessGranted` reflect the live gateway result: `pending` +
`accessGranted:false` while unpaid, `failed` on cancel/failure. Errors — `404`
unknown `providerRef`.

### `GET /enrollments/course/:courseId`

Does the caller have an enrollment for this course? Returns `null` (not `404`)
when not enrolled.

**Response** `200` — `null`, or:
```jsonc
{ "id": 1010, "courseId": 42, "accessType": "full", "status": "active",
  "pricePaid": "1125.00", "enrolledAt": "2026-07-09T10:02:00.000Z", "completedAt": null }
```

### `GET /enrollments/history`

Paginated list of the caller's enrollments (query: `page`, `limit`).

**Response** `200`
```jsonc
{
  "data": [
    { "id": 1010, "status": "active", "accessType": "full", "pricePaid": "1125.00",
      "enrolledAt": "2026-07-09T10:02:00.000Z", "completedAt": null,
      "course": { "id": 42, "title": "…", "slug": "…", "thumbnail": "…" } }
  ],
  "meta": { "page": 1, "limit": 10, "hasNextPage": false }
}
```

### `PATCH /enrollments/:id`

Self-service status change. Students may only `cancel` their own `active`
enrollment (§3); admins may set any status.

**Request** `{ "status": "cancelled" }` → **Response** `200` the updated enrollment.
**Errors** — `403` not owner / non-cancel status as a student · `400` completing a
non-`full` enrollment · `404` not found.

### `POST /refunds`

Request a refund on a `completed` transaction; approval is staff-side (see the
`RefundsModule` docs). Body/flow are documented with the refund endpoints, not
here.