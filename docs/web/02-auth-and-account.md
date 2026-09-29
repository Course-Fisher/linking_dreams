# Auth, Session & Account

## Scope

Everything about identity in Course Fisher: every authentication endpoint and its
exact request/response body, the two OTP flows (sign-up email verification and
password reset), Google and Apple native sign-in and what a website must do
instead, the `AuthUser` / `AuthSession` / `StudentModel` data models, the session
lifecycle from cold start to expiry, the router's redirect guard and the precise
set of paths it lets through unauthenticated, guest mode and the copy of every
login gate, the profile screen and its `GET`/`PATCH /students/me` surface,
learning preferences, account deletion, the first-launch onboarding tour, and the
validation rule behind every field on every form.

This chapter is derived entirely from the Flutter app's source (`lib/feature/auth/`,
`lib/feature/profile/`, `lib/feature/onboarding/`, `lib/config/router/`,
`lib/core/network/`) and its tests. File paths appear only as provenance. Anything
the repo does not answer is marked **UNVERIFIED**.

Siblings most often needed alongside this chapter:
`01-architecture-and-api-foundation.md` (Architecture & API Foundation),
`03-catalog-home-explore-search.md` (Catalog),
`04-course-detail-and-curriculum.md` (Course Detail),
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments),
`06-classroom-learn-modules-quizzes.md` (The Classroom),
`09-notifications.md` (Notifications),
`11-design-system-and-components.md` (Design System),
`12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation),
`90-WEB-BUILD-SPEC.md` (Web Build Spec).

## Contents

1. Wire basics — base URL, headers, token capture
2. Endpoint inventory — defined vs. actually called
3. Endpoint reference — requests and responses
4. Data models — `AuthUser`, `AuthSession`, `StudentModel`
5. Session storage and caches
6. Session lifecycle state machine
7. The router redirect guard
8. Guest mode and login gates
9. Screen specs — the auth flow
10. Social sign-in: Google and Apple (and the web equivalents)
11. Profile
12. Learning preferences
13. Account deletion
14. Onboarding tour
15. Validation rules — every field, every form
16. Error codes and user-facing copy
17. Backend gaps and UNVERIFIED items
18. Rules the web build must obey

---

## 1. Wire basics — base URL, headers, token capture

| Thing | Value |
|---|---|
| Production base URL | `https://api.coursefisher.com` |
| Dev base URL | `http://localhost:3000` |
| Auth mount point | `/api/auth/*` (Better Auth) |
| Everything else | rooted at the host (`/students/me`, `/courses`, …) |
| Content type | `application/json` (except documented multipart uploads) |
| Connect timeout | 3 minutes |
| Receive timeout | 3 minutes |
| Auth scheme | `Authorization: Bearer <session-token>` |
| Error languages | Nepali (`ne`) and English (`en`) via the backend's i18n plugin. The app never sends a locale header, so responses come back in the server default. **UNVERIFIED**: the header name the backend reads for locale. |

Provenance: `lib/config/env/app_config.dart`, `lib/core/network/api_endpoints.dart`,
`docs/student_api.md` §1.

### The bearer token arrives two ways, and the header wins

Better Auth returns the session token in **both**:

1. a `set-auth-token` **response header**, on any auth response that mints or
   rotates a session, and
2. the response **body** as `"token": "<opaque-string>"`.

The mobile client captures the header in a Dio interceptor that runs on *every*
response, not just auth ones, and persists it before the response is handed to
the caller. The body copy is only used as a fallback when no header was present.

**Why the header wins:** Better Auth's bearer plugin can send a *signed* variant
in the header that the raw body token would clobber. The rule the app follows and
the web build must copy:

```
tokenBefore = storage.read()
response    = POST <auth endpoint>
tokenAfter  = storage.read()          // the interceptor may already have written
if tokenAfter != tokenBefore:         // header was captured — authoritative
    keep it, ignore response.body.token
else if response.body.token is a non-empty string:
    storage.write(response.body.token)
else:
    write nothing (this is normal for sign-up, which mints no session)
```

Pinned by `test/change_password_test.dart` ("adopts the rotated token from the
set-auth-token header", "falls back to the body token when no header is sent").

**Web note.** A browser client can let the backend's `Set-Cookie` session carry
this instead, but only if the API and the site are same-site or CORS is configured
with `credentials: 'include'` plus `Access-Control-Allow-Credentials`. If the web
build keeps the bearer model, it must read `set-auth-token` from the response,
which requires the server to send `Access-Control-Expose-Headers: set-auth-token`
— otherwise `fetch` cannot see it and the web app will silently fall back to the
body token. **UNVERIFIED**: whether the backend currently exposes that header for
cross-origin requests, and whether it sets a session cookie at all.

### A 401 means the session is dead — a 403 does not

The interceptor tears the session down on a 401, and only when all three hold:

* status is exactly **401** (never 403),
* the request actually **carried** an `Authorization` header (an anonymous request
  that 401s says nothing about the stored session), and
* the path is **not** a credential endpoint.

Credential endpoints — where a 401 is an answer about the *submitted credentials*,
not about the stored session — are matched by substring:

```
path contains '/api/auth/sign-in'
path contains '/api/auth/sign-up'
path contains '/api/auth/email-otp'
path contains '/api/auth/forget-password'
path contains '/api/auth/reset-password'
```

Signing the user out on those would be nonsense (they are not signed in) and would
wipe the token of whoever *is*.

403 is deliberately excluded: a 403 means the token was accepted and the *user*
lacks permission for that particular resource (a paid course, an instructor route).
Signing out on 403 logs a perfectly valid session out for browsing to a page it
isn't entitled to.

A coded 403 is preserved as a `ServerFailure` with its `code` so callers can
branch (this is how `EMAIL_NOT_VERIFIED` reaches the login screen); an uncoded 403
collapses to a generic unauthorized failure.

Provenance: `lib/core/network/api_interceptor.dart`,
`lib/core/network/failure_mapper.dart`.

### Error envelope and status mapping

The backend's error body:

```json
{
  "statusCode": 404,
  "message": "Course not found",
  "error": "Not Found"
}
```

Better Auth adds a `code` on many 4xx responses:

```json
{ "code": "INVALID_PASSWORD", "message": "Invalid password" }
```

The client maps a response to a failure type as follows. The message is taken from
`message`, else `error`, else `detail`, else the literal `"Request failed (<status>)."`

| Status | Failure type | Default display message when the body carries none |
|---|---|---|
| 401 | unauthorized | `Your session has expired. Please sign in again.` |
| 403 **with** `code` | server (code preserved) | the body message |
| 403 **without** `code` | unauthorized | `Your session has expired. Please sign in again.` |
| 404 | notFound | `We couldn't find what you were looking for.` |
| 422 | validation (field errors extracted from `errors`) | `Please correct the highlighted fields.` |
| anything else | server (`statusCode`, `message`, `code`) | the body message |
| no response — socket/DNS | network | `No internet connection. Please check your network.` |
| no response — timeout | timeout | `The request timed out. Please try again.` |
| bad TLS certificate | network | `Invalid server certificate.` |
| request cancelled | cancelled | `Request cancelled.` |
| parse/unknown | unknown | `Something went wrong. Please try again.` |

Field errors are normalised from either shape:
`{"errors": {"email": ["is invalid"]}}` or `{"errors": {"email": "is invalid"}}`.

"Retryable" (the app shows a Retry button) is true for network, timeout, unknown,
and any server failure with `statusCode >= 500`. It is **false** for 4xx, 401/403,
404, validation and cancellation.

Provenance: `lib/core/error/failure.dart`, `lib/core/network/failure_mapper.dart`.

---

## 2. Endpoint inventory — defined vs. actually called

Every auth path the app knows about. "Wired" means a service method exists; "Called"
means a screen or cubit actually reaches it in the shipped app.

| Method | Path | Wired | Called | Purpose |
|---|---|:-:|:-:|---|
| `POST` | `/api/auth/sign-up/email` | ✅ | ✅ | Register. Returns **no session**; emails a 6-digit OTP. |
| `POST` | `/api/auth/sign-in/email` | ✅ | ✅ | Email + password sign-in. |
| `POST` | `/api/auth/sign-in/social` | ✅ | ✅ | Native Google / Apple identity-token exchange. |
| `POST` | `/api/auth/sign-out` | ✅ | ✅ | Revoke this session (best-effort, 5s budget). |
| `GET` | `/api/auth/get-session` | ✅ | ✅ | Who is this token? Also the liveness probe. |
| `POST` | `/api/auth/change-password` | ✅ | ✅ | Signed-in password change; revokes all other sessions. |
| `POST` | `/api/auth/email-otp/send-verification-otp` | ✅ | ✅ | Send/resend the sign-up verification code. |
| `POST` | `/api/auth/email-otp/verify-email` | ✅ | ✅ | Redeem the sign-up code **and** receive a session. |
| `POST` | `/api/auth/email-otp/request-password-reset` | ✅ | ✅ | Step 1 of password reset — email a code. |
| `POST` | `/api/auth/email-otp/reset-password` | ✅ | ✅ | Step 2 — verify code + set new password in one call. |
| `POST` | `/api/auth/forget-password` | ✅ | ❌ | Link-based reset (web dashboard). `ForgotPasswordCubit` exists and is registered in DI but **no screen constructs it** — the app's Forgot-password screen navigates straight to the OTP screen instead. |
| `POST` | `/api/auth/reset-password` | path constant only | ❌ | The link-based completion step. No service method, no caller. |
| `POST` | `/api/auth/send-verification-email` | ✅ | ❌ | `AuthService.sendVerificationEmail(email)` exists and posts `{"email": "..."}`; nothing in the UI calls it. The OTP resend path is used instead. |
| `GET` | `/students/me` | ✅ | ✅ | The student profile. |
| `PATCH` | `/students/me` | ✅ | ✅ | Update `phoneNumber` and/or `bio` — **nothing else**. |
| `GET` | `/students/me/preferences` | ✅ | ✅ | Preferred category ids. |
| `PUT` | `/students/me/preferences` | ✅ | ✅ | Replace preferred category ids. |
| `DELETE` | `/students/me` | — | — | **Does not exist.** See §13. |

Also referenced by the wider app but documented elsewhere:
`/api/auth/*` is public; **every other endpoint requires a bearer token unless
explicitly marked public** (`docs/student_api.md`). A missing or invalid token
returns 401.

**A website should implement the two `forget-password` / `reset-password` link
endpoints as a first-class flow** — they are the natural web equivalent of the
mobile OTP dance, and the backend already exposes them. Keep the OTP flow too if
you want parity with the app's copy and behaviour, but the link flow is strictly
better on a device with a mail client one tab away. Both are specified in §3.

Provenance: `lib/core/network/api_endpoints.dart`,
`lib/feature/auth/services/auth_service.dart`,
`lib/feature/auth/services/auth_service_impl.dart`,
`lib/core/di/service_locator.dart`.

---

## 3. Endpoint reference — requests and responses

Request bodies below are exactly what the app sends: keys in this order, optional
keys **omitted entirely** when null or empty (never sent as `null` or `""` — the
API validates strictly and rejects unknown/empty fields).

### 3.1 `POST /api/auth/sign-up/email`

Public. Creates the account. **Does not sign the user in.**

Request:

```json
{
  "name": "Asha Sharma",
  "email": "student@example.com",
  "password": "hunter2hunter2",
  "accountType": "student",
  "phoneNumber": "+9779800000000",
  "bio": "Aspiring developer"
}
```

* `name` — trimmed before sending. Required.
* `email` — trimmed. Required.
* `password` — sent verbatim (never trimmed). Required.
* `accountType` — **always the literal `"student"`**, hardcoded by the client. Passing
  `"instructor"` on this endpoint auto-creates an instructor organization, which a
  student app/site must never do.
* `phoneNumber` — optional; omitted if null or empty.
* `bio` — optional; omitted if null or empty. *The mobile sign-up form has no bio
  field, so the app never sends it — the request model supports it.*

Response (200):

```json
{
  "token": null,
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": false,
    "image": null,
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": null
  }
}
```

The client parses this with the same `AuthSession` parser as sign-in, and the null
token is expected and fine: the token write is a no-op for a null/empty token.
Email verification is **mandatory**, so the app immediately routes to the OTP
screen, which sends the code.

Failure cases the app surfaces as a snackbar (`state.failure.displayMessage`):
duplicate email (**UNVERIFIED** status and code — likely 400/409 with a Better Auth
`code`), weak/short password (`PASSWORD_TOO_SHORT`), malformed email.

### 3.2 `POST /api/auth/sign-in/email`

Public.

Request:

```json
{
  "email": "student@example.com",
  "password": "hunter2hunter2",
  "rememberMe": true
}
```

`email` is trimmed; `password` is not. `rememberMe` defaults to `true` in the
request model and the login screen's "Keep me signed in" checkbox starts **checked**.

Response (200):

```json
{
  "token": "eyJ0eXAi….opaque-session-token",
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": "https://cdn.coursefisher.com/avatars/ck9x1a2b3c4d.png",
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": "Learning Flutter"
  }
}
```

Also sends `set-auth-token: <token>` as a response header.

Failure cases:

| Condition | Status / body | What the client does |
|---|---|---|
| Wrong password / unknown email | 401 (credential endpoint, so **no** session teardown) | snackbar with the server message |
| Email not verified | **403** with `"code": "EMAIL_NOT_VERIFIED"` | shows `Please verify your email to continue.`, waits 1 second, then pushes the OTP screen with `purpose = signup` and the typed email — which sends a fresh code |
| Rate limited | 429 | snackbar with the server message |

The `EMAIL_NOT_VERIFIED` branch is the only place the login screen navigates; every
other success is handled by the router's redirect (see §7). The login cubit never
navigates on success.

### 3.3 `POST /api/auth/sign-in/social`

Public. The native identity-token exchange. **The nesting is the single easiest
thing to get wrong in this entire document.**

Request — Google:

```json
{"provider":"google","idToken":{"token":"header.payload.signature"}}
```

Request — Apple:

```json
{"provider":"apple","idToken":{"token":"header.payload.signature"}}
```

The full request model also supports, though nothing currently sends them:

* `idToken.accessToken` — added inside the `idToken` object when an access token is
  available.
* `callbackURL` — a top-level key, for the browser-redirect OAuth flow.

Serialisation rules, exactly:

* `provider` is always present.
* `idToken` is present **only** when a token exists, and always as an **object**
  `{"token": "<jwt>"}`, never a bare string.
* `nonce` is **never** sent (see §10.2).
* With no token, the `idToken` key vanishes entirely and the body is just
  `{"provider":"google"}`.

**Why a bare string silently fails.** Better Auth reads the credential from
`idToken.token`. Given `"idToken": "<jwt>"` it finds no credential, decides this is
a browser OAuth start, and answers **200** with a redirect payload:

```json
{
  "url": "https://accounts.google.com/o/oauth2/auth?client_id=...",
  "redirect": true
}
```

That is a 200 with no error, which is how this bug survives code review. The
client's session parser **rejects it** rather than fake a session — if it parsed,
the router would send a signed-out user to Home. Pinned by
`test/google_sign_in_test.dart` and `test/apple_sign_in_test.dart`.

Successful response: identical shape to `sign-in/email` (token + user), with the
`set-auth-token` header.

### 3.4 `GET /api/auth/get-session`

Session-protected. Answers "who is this token?".

Response (200) when the session is alive:

```json
{
  "session": {
    "id": "sess_9f2c",
    "userId": "ck9x1a2b3c4d",
    "expiresAt": "2026-10-28T09:14:00.000Z"
  },
  "user": {
    "id": "ck9x1a2b3c4d",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": null,
    "accountType": "student",
    "phoneNumber": null,
    "bio": null
  }
}
```

The client only reads `user`; the `session` object is ignored entirely (its exact
fields are **UNVERIFIED** — the shape above is illustrative).

**The trap.** When the bearer token maps to no session, Better Auth answers
**200 with a null/empty body** — it does **not** 401 here. So an empty 200 is the
*only* signal that a stored token is dead. The client therefore treats
"`json` is not an object, or `json.user` is null" as a **401-equivalent** and
tears the session down. Treating it as a generic parse error instead leaves the
user in a signed-in shell backed by a token the server has already forgotten,
permanently.

Provenance: `AuthServiceImpl.currentUser`; pinned by `test/change_password_test.dart`
("reports sessionEnded when the probe finds no session", which stubs `get-session`
as `{}`).

### 3.5 `POST /api/auth/sign-out`

Session-protected. Body: **none**. Response body: ignored.

The app treats this as **best effort**:

* It is given a **5-second** budget. On timeout the app logs
  `sign-out revoke timed out after 5s — continuing with the local wipe` and moves
  on. The request is **not cancelled** — it may still land and revoke the session;
  the client just stops waiting.
* The native Google session is dropped next (also 5-second budget, errors
  swallowed). Without this the SDK silently reuses the last account and the picker
  never reappears.
* **All local storage is wiped regardless of what failed** (`clearAll()`, a
  full `deleteAll` of the secure namespace).

So a user is always fully signed out locally even when the network call fails.

### 3.6 `POST /api/auth/change-password`

Session-protected. The app always asks for other sessions to be revoked — a
password change is the one moment where kicking every other device off is the point.

Request (exactly this, pinned by test "sends exactly the documented body"):

```json
{
  "currentPassword": "hunter2hunter2",
  "newPassword": "correct-horse-battery",
  "revokeOtherSessions": true
}
```

Response (200):

```json
{ "token": "new-opaque-session-token", "user": { "...": "..." } }
```

**The trap.** Better Auth implements `revokeOtherSessions` by dropping **all** of
the user's sessions — *including the caller's* — and minting a fresh one. On mobile
there is no cookie jar to absorb that: if the replacement token does not reach
storage, the session dies silently and the next request 401s the user out of a
password change that actually succeeded. A browser with a session cookie is mostly
insulated, but a web client using the bearer model has exactly the same problem.

The resolution algorithm, in order:

1. Read the stored token before the call (`tokenBefore`).
2. POST. If it fails, **return the failure and leave the stored token untouched**.
3. Read the stored token again. If it **changed**, the interceptor captured a
   `set-auth-token` header → outcome `sessionKept`. Log:
   `change-password: session rotated via set-auth-token header`.
4. Else if the response body carries a non-empty `token` → write it → outcome
   `sessionKept`. Log: `change-password: session rotated via body`.
5. Else if `revokeOtherSessions` was **false** → nothing was revoked, the arriving
   token is still the session → `sessionKept`.
6. Else **probe `GET /api/auth/get-session`**. Log:
   `change-password: no replacement token — probing get-session`.
   * Probe comes back unauthorized (including the empty-200 case) → outcome
     `sessionEnded`. Log: `change-password: this session was revoked too`.
   * Probe still resolves a user → `sessionKept` (the token is demonstrably alive,
     so the user must **not** be pushed back to login).

All six branches are pinned in `test/change_password_test.dart`.

Rejections — 400 with a `code` (older builds send only a message, so the client
matches both, case-insensitively, against `"<code> <message>"` uppercased):

| Signal contains | Copy shown | Attached to field |
|---|---|---|
| `INVALID_PASSWORD` / `INVALID PASSWORD` / `INCORRECT PASSWORD` | `That current password is incorrect.` | Current password |
| `CREDENTIAL_ACCOUNT_NOT_FOUND` / `DOES NOT HAVE A PASSWORD` | `This account signs in with Google, so there's no password to change.` | — (form-level) |
| `PASSWORD_TOO_SHORT` | `That password is too short. Please choose a longer one.` | New password |
| `PASSWORD_TOO_LONG` | `That password is too long. Please choose a shorter one.` | New password |
| anything else | the failure's `displayMessage` | — |

Note the Google-only copy names Google specifically even though Apple accounts hit
the same server condition. An Apple-only account changing its password would see
copy about Google. A web build should generalise this to *"This account signs in
with Google or Apple, so there's no password to change."*

### 3.7 `POST /api/auth/email-otp/send-verification-otp`

Public. Sends (or resends) the sign-up verification code.

Request:

```json
{ "email": "student@example.com", "type": "email-verification" }
```

`type` is the Better Auth OTP kind and defaults to the literal
`"email-verification"` in the request model; the app never overrides it.

Response: `{ "success": true }` — the client ignores the body entirely and only
cares that it was not an error.

Rate limit: **3 requests per 60 seconds** per the endpoint's own throttle
(`api_endpoints.dart` comment). The client additionally enforces its own
30-second cooldown (§9.4), so it cannot trip this in normal use. A 429 surfaces as
a snackbar with the server message.

### 3.8 `POST /api/auth/email-otp/verify-email`

Public. Verifies the sign-up code **and returns a session** — this is what actually
signs a new account in.

Request:

```json
{ "email": "student@example.com", "otp": "419273" }
```

Response (200): identical shape to `sign-in/email` (token + user), plus the
`set-auth-token` header. No separate `get-session` call is needed.

Rejections (400) carry a `code`, mapped to copy:

| `code` | Copy |
|---|---|
| `INVALID_OTP` | `Incorrect code. Please try again.` |
| `OTP_EXPIRED` | `Code expired. Request a new one.` |
| `TOO_MANY_ATTEMPTS` | `Too many attempts. Request a new code.` |
| anything else | the failure's `displayMessage` |

### 3.9 `POST /api/auth/email-otp/request-password-reset`

Public. Step 1 of the password reset.

Request:

```json
{ "email": "student@example.com" }
```

Response: `{ "success": true }` — **always**, whether or not the email is
registered. This is deliberate account-enumeration protection, and it means the UI
can never tell the user "no such account". The app's copy reflects that: it says a
code *was sent* and moves on.

### 3.10 `POST /api/auth/email-otp/reset-password`

Public. Step 2 — verifies the code and sets the new password **in one call**. There
is no standalone "verify this reset code" endpoint, which is why the OTP screen for
this purpose carries the code forward instead of redeeming it (§9.4).

Request:

```json
{
  "email": "student@example.com",
  "otp": "419273",
  "password": "correct-horse-battery"
}
```

Response: success envelope; the client ignores the body. **It does not return a
session** — the app immediately calls `POST /api/auth/sign-in/email` with the new
password to establish one (§9.5).

Rejections: 400 with `INVALID_OTP` / `OTP_EXPIRED` / `TOO_MANY_ATTEMPTS`, mapped to
the same copy as §3.8.

### 3.11 `POST /api/auth/forget-password` — wired, never called

Public. Link-based reset, used by the web dashboard.

Request:

```json
{ "email": "student@example.com", "redirectTo": "https://dashboard.coursefisher.com/reset" }
```

`redirectTo` is optional and omitted when null. The app's
`ForgotPasswordCubit.submit(email)` trims the email and sends `{ "email": … }` with
no `redirectTo`, but **no screen ever constructs that cubit** — the Forgot-password
screen navigates straight to the OTP screen. The cubit is nonetheless registered in
DI, so this is dead-but-maintained code.

Response: **UNVERIFIED** (the client parses nothing).

### 3.12 `POST /api/auth/reset-password` — path constant only

Public. The completion step of the link flow. Only a path constant exists in the
app; there is no service method, no request model and no caller. Request/response
shape is **UNVERIFIED** — consult Better Auth's own docs, which specify
`{ "newPassword": "...", "token": "<from the emailed link>" }`.

### 3.13 `POST /api/auth/send-verification-email` — wired, never called

Session-protected or public (**UNVERIFIED**). Request as the app would send it:

```json
{ "email": "student@example.com" }
```

Response: ignored. No caller.

### 3.14 `GET /students/me`

Session-protected.

Response (200) — the documented shape:

```json
{
  "id": "ck9x1a2b3c4d",
  "name": "Asha Sharma",
  "email": "student@example.com",
  "phoneNumber": "+9779800000000",
  "bio": "Learning Flutter",
  "accountType": "student",
  "image": "https://cdn.coursefisher.com/avatars/ck9x1a2b3c4d.png"
}
```

The client's parser is **defensive about wrapping**: if the body has a
`user` object it parses that; else if it has a `student` object it parses that;
else it parses the body itself. Field names beyond
`name`/`email`/`phoneNumber`/`bio` are not fully specified by the backend docs, so
`id` is coerced with `toString()` (it may arrive as a number) and the avatar is read
from `image` **or** `avatarUrl`.

### 3.15 `PATCH /students/me`

Session-protected. **This is the entire mutable surface of a student profile.**

Request — the app sends only the keys it has values for:

```json
{ "phoneNumber": "+9779800000000", "bio": "Learning Flutter" }
```

Constraints from `docs/student_api.md`: `phoneNumber` ≤ 32 characters, `bio` ≤ 1000
characters. Both optional.

Response: the updated student, same shape as `GET /students/me`. The client replaces
its cached profile with the response wholesale.

**`name`, `email` and `image` cannot be changed.** There is no avatar upload
endpoint anywhere in the student API. See §11.3 and §17.

### 3.16 `GET /students/me/preferences`

Session-protected. Returns the student's preferred category ids.

The client accepts **four** shapes, because the backend's is not pinned:

```json
[1, 4, 7]
```
```json
{ "categoryIds": [1, 4, 7] }
```
```json
{ "data": [1, 4, 7] }
```
```json
[ { "id": 1 }, { "id": 4 } ]
```

Parsing: take the list (bare array, or the array under `categoryIds`, or the array
under `data`, else empty), map each element to `element.id` if it is an object else
the element itself, keep only `int` values. Anything non-integer is silently
dropped.

**UNVERIFIED**: which of the four the backend actually returns.

### 3.17 `PUT /students/me/preferences`

Session-protected. **Replaces** the set (not a merge).

Request:

```json
{ "categoryIds": [1, 4, 7] }
```

The array must be **non-empty** per `docs/student_api.md`. The app enforces this
client-side: saving an empty selection skips the request entirely and just leaves
the screen (§12).

Response: parsed with the same four-shape tolerance as the GET, and the result
replaces the in-memory preference list.

---

## 4. Data models — `AuthUser`, `AuthSession`, `StudentModel`

### 4.1 `AuthUser` — the signed-in student as Better Auth describes them

Parsed from the `user` object on sign-in / sign-up / verify-email /
`get-session` responses.

| Field | JSON key | Type | Null? | Default when absent | Notes |
|---|---|---|---|---|---|
| `id` | `id` | string | no | `""` | Coerced with `toString()` — may arrive as a number. **An empty id is the tell that the response described no user at all.** |
| `email` | `email` | string | no | `""` | |
| `name` | `name` | string | no | `""` | |
| `emailVerified` | `emailVerified` | bool | no | `false` | Read but never gated on client-side; the *server* enforces verification via `EMAIL_NOT_VERIFIED` on sign-in. |
| `image` | `image` | string | yes | `null` | Avatar URL. |
| `accountType` | `accountType` | string | yes | `null` | `"student"` in practice. |
| `phoneNumber` | `phoneNumber` | string | yes | `null` | |
| `bio` | `bio` | string | yes | `null` | |

**No aliases.** Every key is exact; there is no tolerant fallback on this model.
`fromJson` never throws — missing fields default as above — which is exactly why an
empty `id` is used as the sentinel for "this body had no user in it".

`copyWith` can change only `name`, `image`, `phoneNumber`, `bio`, `emailVerified`;
`id`, `email` and `accountType` are carried through unchanged.

`toJson` is an exact mirror of `fromJson` (all eight keys, nulls included) so a
resolved user can be cached verbatim and rehydrated next launch.

### 4.2 `AuthSession`

| Field | JSON key | Type | Null? |
|---|---|---|---|
| `token` | `token` | string | **yes** — sign-up legitimately returns null |
| `user` | `user`, else `data.user`, else **the whole body** | `AuthUser` | no |

Parsing, in order:

1. **If `json.redirect == true` OR `json.url` is a string → throw a parse error**
   with the message `The server started a browser OAuth redirect instead of
   returning a session.` This is the token-less-social-sign-in case (§3.3) and it
   must never parse into a session.
2. Find the user object: `json["user"]`, else `json["data"]["user"]`, else fall back
   to treating the whole body as the user.
3. Parse it as `AuthUser`. **If `user.id` is empty → throw** with the message
   `The response contained no user.`
4. Return `{ token: json["token"], user }`.

Both throws are pinned in `test/google_sign_in_test.dart`.

### 4.3 `StudentModel` — the profile

| Field | JSON keys accepted | Type | Null? | Default |
|---|---|---|---|---|
| `id` | `id` | string | no | `""` (coerced with `toString()`) |
| `name` | `name` | string | no | `""` |
| `email` | `email` | string | no | `""` |
| `phoneNumber` | `phoneNumber` | string | yes | `null` |
| `bio` | `bio` | string | yes | `null` |
| `accountType` | `accountType` | string | yes | `null` |
| `avatarUrl` | **`image`, else `avatarUrl`** | string | yes | `null` |

Wrapper tolerance: the parser first looks for a `user` object, then a `student`
object, then uses the body directly.

Derived:

* `initials` — split `name` on whitespace, drop empties, take the **first two**
  parts, uppercase each part's first character, join. `"Asha Sharma"` → `"AS"`.
  Empty name → the literal `"?"`.
* `StudentModel.fromAuthUser(user)` — maps `id`, `name`, `email`, `phoneNumber`,
  `bio`, `accountType`, and `avatarUrl` ← `user.image`. This is how the profile
  header paints instantly (§11.1).

`copyWith` accepts only `phoneNumber` and `bio` — everything else is immutable,
mirroring the `PATCH` surface.

---

## 5. Session storage and caches

Two separate stores, answering two different questions at two different speeds.

### 5.1 Token storage — "is this device signed in?"

Key: `session_token`, in the platform secure store (iOS Keychain / Android
Keystore-backed encrypted prefs).

Behaviours the web build must reproduce in spirit:

* **Single-flight reads.** At cold start, the bootstrap and the session refresh both
  ask for the token in the same instant. Each spawning its own read is how a
  signed-in user briefly looked signed out at launch — one caller got a transient
  null while another got the token. All concurrent readers share one in-flight read;
  once loaded, reads are synchronous from memory.
* **3-second read timeout, one retry, 150 ms apart.** A wedged platform channel
  *blocks* rather than throwing, so only a deadline can rescue it. After two failed
  attempts the read resolves as "no token" — recoverable, in a way that never
  leaving the splash screen is not.
* **An empty string on disk reads as `null`.**
* **A write that lands mid-read wins.** If a `write()`/`clear()` completed while a
  read was in flight, the fresher value is kept rather than clobbered by the disk
  snapshot.
* **Writes verify.** After writing, the value is read back and a mismatch is logged
  loudly (`Token write did NOT persist!`).
* **Clears never throw.** Both `clear()` (this key) and `clearAll()` (the whole
  namespace) drop the in-memory copy *first*, then delete with a 3-second deadline
  and swallow any failure. An unguarded failure used to escape `signOut()` /
  `onSessionExpired()` and abort the rest of the sign-out — leaving the cubit signed
  out while the token stayed on disk for the next launch to find. A token that
  survives on disk is reconciled at next launch by `get-session`.

Web equivalent: a session cookie set by the API is strictly better than
`localStorage` (XSS-exfiltratable) or `sessionStorage` (lost per tab). If the bearer
model is kept, keep the token in memory plus a `httpOnly`-impossible fallback and
accept the XSS exposure knowingly. The single-flight and "empty reads as null" rules
still apply.

### 5.2 User cache — "who is it?"

Key: `session_user`, same secure store, holding the JSON of `AuthUser.toJson()`
(all eight keys). Mirrored in memory so repeated reads on the launch path don't pay
a platform round-trip.

Why it exists: the token is a local read, the profile is a network round-trip that
can fail or hang. Caching the profile lets the app enter the signed-in UI
immediately — with a real name and avatar — and reconcile with the server
afterwards, instead of blocking the splash on a request that may never land.

* Read timeout: **3 seconds**, same reason as the token. A wedged read would
  otherwise strand the app in the pre-resolution state forever.
* A corrupt or unreadable cache is treated as "no cached user" — never a launch
  failure. `get-session` repopulates it.
* Written on **every** successful session resolve; cleared on sign-out and on a
  server-confirmed dead session.
* Writes are best-effort: the in-memory copy still serves the session if the disk
  write fails.

Only non-sensitive display fields live here, but it uses the same encrypted store as
the token so nothing about the user sits in plaintext on disk.

Web equivalent: `localStorage` under a versioned key is fine for this — it is
display data the user already sees. It must be cleared on sign-out.

### 5.3 The onboarding flag

Key: `onboarding_completed`, value the literal string `"true"`. Deliberately in its
**own Android preferences file** so the token store's `clearAll()` (a full
`deleteAll`, fired on explicit sign-out) never wipes it — a returning, signed-out
student must not be dragged back through the tour. On iOS the keychain is app-wide,
so a full sign-out there *does* re-show the tour; that is accepted as a deliberate
"start fresh" action.

3-second read timeout; **any** failure or timeout resolves as "not completed",
because the router holds the splash until this flag is known and the worst case
(re-showing the tour) beats never launching.

Web equivalent: `localStorage['onboarding_completed'] === 'true'`. Sign-out must
**not** clear it.

---

## 6. Session lifecycle state machine

### 6.1 The two orthogonal axes

The app deliberately keeps *whether we are signed in* and *whether we last managed
to reach the server* as **separate** facts. Collapsing them is what makes an offline
launch look like a sign-out.

**`AuthStatus`** — who the user is:

| Value | Meaning |
|---|---|
| `unknown` | Pre-bootstrap. The router shows a splash. **Never reappears once resolved.** |
| `authenticated` | Signed in. |
| `unauthenticated` | Signed out, and not browsing as a guest. |
| `guest` | "Skipped login" — browsing the app without an account. Login is optional. |

**`SessionSync`** — how the in-memory user relates to the server:

| Value | Meaning |
|---|---|
| `idle` | No refresh attempted (signed out, or guest). |
| `refreshing` | A `get-session` call is in flight. |
| `stale` | The user came from cache or a previous fetch, and the most recent refresh failed for a reason that does **not** imply a dead session (offline, timeout, 5xx). **The user stays signed in.** The UI may show a subtle "offline data" affordance. |
| `fresh` | The user was confirmed by the server on the last refresh. |

Derived flags the UI reads:

* `isResolved` = `status != unknown`
* `isAuthenticated` = `status == authenticated`
* `isGuest` = `status == guest`
* `isStale` = `isAuthenticated && sync == stale` — for an offline banner, **never**
  for gating access
* `isAwaitingProfile` = `isAuthenticated && user == null` — show skeletons, not an
  empty state, since a user *is* on the way

`copyWith` has an explicit `clearUser` flag, because `user ?? this.user` alone can
never clear the user — which silently leaks the previous account's name into a
signed-out state.

### 6.2 Cold start (`bootstrap`)

Kicked off from dependency setup, before the first frame, and **not awaited**.

```
bootstrap():
  try:
    token = tokenStorage.read()
    log "Launch: stored token = NULL | <n> chars"
    if token is null or empty:
      log "Launch: no token, skipping get-session"
      userCache.clear()
      emit { status: unauthenticated, user: null, sync: idle }
      return
    cachedUser = userCache.read()
    emit { status: authenticated, user: cachedUser, sync: refreshing }   # may be null
    refreshSession()
  catch e:
    log "Bootstrap failed, resolving as signed out: <e>"
    emit { status: unauthenticated, user: null, sync: idle }
    try: userCache.clear(); authService.clearSession()
    catch: log "Bootstrap cleanup failed"
```

**Resolving as signed out must mean signed out *everywhere*.** Emitting alone left
the token on disk, and the router used to read that token to decide who may be in
the app — so the app let the user in while every login-gated screen showed its
signed-out gate, and the login screen itself bounced back to Home. The router no
longer trusts the token over the session state, but the two must not drift apart in
the first place.

Note the app enters the signed-in UI with `sync: refreshing` and a possibly-null
user. That is the whole point: the shell paints immediately.

### 6.3 `refreshSession`

**Single-flight**: concurrent callers await the same future. The root widget's
`initState` calls `refreshSession()` at launch, which *joins* the request bootstrap
already started rather than racing it.

```
refreshSession():
  token = tokenStorage.read()
  if token is null or empty:
    log "No stored token — skipping get-session"
    if status != guest:
      sessionGeneration++
      emit { status: unauthenticated, user: null, sync: idle }
      userCache.clear()
    return

  if sync != refreshing: emit(sync = refreshing)
  generation = sessionGeneration
  result = GET /api/auth/get-session
  log "get-session -> SUCCESS | FAILURE <type>"

  if generation != sessionGeneration:
    log "Discarding get-session: session changed"
    return                                    # a sign-out/guest switch raced us

  switch result:
    Success(user):        userCache.write(user)
                          emit { status: authenticated, user, sync: fresh }
    Failure(unauthorized): onSessionExpired()
    Failure(other):       log "Session refresh failed, keeping current status: <type>"
                          emit(sync = stale)   # STAY SIGNED IN
```

The generation counter is the guard against a stale response overwriting a newer
decision: `signOut`, `onSessionExpired` and `continueAsGuest` each increment it, so
an in-flight `get-session` that lands afterwards is discarded.

**There is no resume-time refresh.** A comment in the root widget describes one, but
no lifecycle listener is constructed there — `refreshSession()` runs once, in
`initState`. (The notifications cubit *does* have an `AppLifecycleListener`, for
push-token retry; that is a different concern.) A web build in a long-lived tab
should refresh on `visibilitychange` → visible, or on a focus event, which is the
browser's equivalent of resume.

### 6.4 The other transitions

| Call | Trigger | Effect |
|---|---|---|
| `onAuthenticated(user)` | email sign-in, social sign-in, verify-email, password-reset auto-sign-in | `userCache.write(user)`; emit `{ authenticated, user, refreshing }`; then `refreshSession()` |
| `onSessionExpired()` | a 401 on any session-protected endpoint, an empty-200 `get-session`, or a change-password that revoked this device | **No-op if already `unauthenticated`.** Else: generation++; emit `{ unauthenticated, user: null, idle }`; `userCache.clear()`; `authService.clearSession()` — which drops the native Google session and deletes the token **without** POSTing sign-out (the token is already rejected, so posting it just fails) |
| `continueAsGuest()` | the login screen's "Skip" pill | generation++; emit `{ guest, user: null, idle }`. **Synchronous** — no I/O, nothing persisted. |
| `signOut()` | the Profile → Log out dialog | generation++; `authService.signOut()` (§3.5); `userCache.clear()`; emit `{ unauthenticated, user: null, idle }` |

**Guest mode is not persisted.** Relaunching the app after choosing Skip returns the
user to `unauthenticated`, which means the router sends them to `/login` again (the
onboarding flag is already set, so they do not see the tour). A web build faces the
same choice; if it persists guest mode, note that this is a deliberate *divergence*
from the app.

### 6.5 Sign-out, in full

The Profile screen's teardown, in this exact order, because the order matters:

1. **Unregister this device's push token first**, with a **5-second** budget. It is a
   session-protected request, so it has to go out while the bearer token is still
   valid — otherwise the device keeps receiving the previous account's push. Both
   bounded *and* wrapped in try/catch: this used to be an unprotected await, so a
   throw here (or a request inheriting the 3-minute HTTP timeout) abandoned the rest
   of the sign-out entirely, leaving the user signed in with push already torn down.
   On timeout it logs `Push unregister timed out — continuing the sign-out`.
2. `AuthCubit.signOut()` — revoke server-side, wipe all local storage, flip state.
3. Reset the singleton caches so the next account starts clean: the profile cubit,
   the wishlist cubit, and the **Home** cubit (because `recommended` is
   personalised).

The router's guard then sees the signed-out state and routes to `/login`
automatically; the sign-out path never navigates itself.

Web equivalent: same order. Unregister the push subscription (if any) before
dropping the session, then clear the token, then clear every personalised cache
(profile, wishlist, home/recommendations, notifications).

---

## 7. The router redirect guard

The app uses a single, centralised redirect. Every route in the app passes through
it, and it re-runs whenever any of three sources change: the session state, the
onboarding gate, or the preferences-prompt gate.

### 7.1 Inputs

```
location              the path being navigated to
onboardingLoaded      has the persisted onboarding flag been read yet?
onboardingCompleted   has the tour been finished/skipped?
isGuest               session status == guest
isAuthenticated       session status == authenticated
sessionResolved       session status != unknown
hasToken              a non-empty token exists on disk
preferencesPending    the one-time post-sign-up preferences prompt is owed
```

The token read is the only asynchronous step, and **any failure is treated as "no
token"**: if it threw, the redirect would complete with an error and the router
would sit on a blank splash with nothing to explain it. It logs
`Redirect token read FAILED: <e>`.

### 7.2 The decision, in order

```
onSplash      = location == '/'
onOnboarding  = location == '/onboarding'
onAuthFlow    = location ∈ authFlowPaths

1. if !onboardingLoaded:
       return onSplash ? stay : '/'

2. if location == '/webview' or location == '/video':
       return stay                       # reachable in EVERY auth state

3. if isGuest:
       return (onSplash or onOnboarding) ? '/home' : stay

4. signedIn = sessionResolved ? isAuthenticated : hasToken

5. if signedIn:
       if preferencesPending and location != '/profile/preferences':
           return '/profile/preferences?onboarding=true'
       return (onSplash or onOnboarding or onAuthFlow) ? '/home' : stay

6. if !onboardingCompleted:
       return onOnboarding ? stay : '/onboarding'

7. return onAuthFlow ? stay : '/login'
```

### 7.3 The exact unauthenticated path set

```
authFlowPaths = {
  '/login',
  '/signup',
  '/forgot-password',
  '/verify-otp',
  '/reset-password',
}
```

These are the only paths a signed-out non-guest may occupy. The OTP and
reset-password screens are in the set because they are the steps *before* the
session exists.

Two paths are allowed through in **every** auth state, checked before any auth
branch: `'/webview'` and `'/video'`. The in-app browser is opened from Login
("Become an instructor") by a signed-out user and from Profile by a signed-in one;
the video player must play free-preview lectures for guests.

`'/profile/change-password'` is deliberately **not** in `authFlowPaths`: it needs a
live session, and the guard must send the user to login the moment a password change
ends this device's session.

### 7.4 The two regressions encoded here — do not "simplify" them away

**Step 4 — trust the session state, not the token, once resolved.** While the
session is still resolving (`unknown`, i.e. the launch path) the stored token is the
only signal available, and using it is what keeps a returning user off a flash of
the login screen. The moment the session *has* resolved, it becomes the only signal
that counts.

Reading `hasToken` unconditionally caused a real bug: every screen gates its content
on the session state, while the guard gated *app access* on the token. Any drift
between the two — a token still on disk after a sign-out whose delete failed, or a
session rejected without the storage wipe landing — put the app in a state where
every tab showed the "Log in" gate but `/login` itself was an auth-flow path with
`hasToken` true, and so bounced straight back to `/home`. **Tapping Log in could
never reach the login screen.**

**Step 7 — "anywhere else" includes in-app screens.** A signed-out non-guest is
redirected to `/login` from *any* path outside the auth flow, not just from
splash/onboarding. That includes every screen they can be sitting on when the
session ends: the Profile tab they just logged out from, or whatever screen a 401
expired the session under. Returning "stay" there left the user parked inside the
tab shell in a signed-out state, staring at a login gate the guard was supposed to
have moved them past. Guests return at step 3, so this cannot strand someone who
deliberately chose to browse without an account.

### 7.5 Deep links and where a signed-out user lands

**There is no deep-link preservation.** A signed-out non-guest who opens any
non-auth-flow path is sent to `/login`, and after signing in the guard sends them to
`/home` — the originally requested location is **not** remembered and **not**
restored. The same is true of the preferences prompt: it hijacks every location
until it is cleared, then the user lands wherever the guard's step 5 puts them
(`/home` if they were on splash/onboarding/auth, otherwise they stay).

This is a genuine gap on mobile and a much more visible one on the web, where users
share and bookmark URLs. **A website should capture the requested path and restore
it after sign-in** (e.g. `/login?next=/courses/42`), validating `next` against an
allowlist of internal paths to avoid an open redirect. Note this as an intentional
improvement, not a behaviour copied from the app.

### 7.6 Navigation idioms that matter

* Login is entered with a **replace**, never a push. Pushing the login screen onto
  the shell leaves it stranded on top after sign-in — the guard swaps the underlying
  route to `/home` but cannot pop an imperatively-pushed page. Replacing the stack
  lets the redirect cleanly move login → home on success.
* The OTP and reset-password screens receive their arguments **out of band** (not in
  the URL), specifically so the email never appears in a URL. A route reached with
  the wrong argument type renders a "Not found" screen titled `Not found` with the
  body `Page not found`. A web build has no equivalent of out-of-band route state
  across a reload, so it must either keep the email in component state (and handle
  reload by bouncing to the start of the flow) or accept it as a query parameter and
  live with it appearing in history. **Do not** put the OTP itself in the URL.

---

## 8. Guest mode and login gates

### 8.1 What a guest can reach

Guest mode is entered from a small floating **"Skip"** pill in the top-right of the
login screen's hero (label `Skip` plus a forward arrow). It calls
`continueAsGuest()` and navigates to `/home`.

The guard (step 3) lets a guest go **anywhere** except splash and onboarding, both
of which bounce to `/home`. Access control then happens *inside* each screen, which
checks `isAuthenticated` and renders a gate instead of its content.

| Surface | Guest sees |
|---|---|
| Home (`/home`) | Full dashboard. The greeting falls back to `Welcome back` (no name) with the subtitle `What do you want to learn today?` and a person icon instead of an avatar. The notification bell renders **nothing**. |
| Explore, Search, Categories | Full content. |
| Course detail (`/courses/:id`) | Full content, including free previews. |
| Advertisement pages | Full content — ads are public. |
| Video player (`/video`) | Works — free-preview lectures must play for guests. |
| In-app browser (`/webview`) | Works. |
| My Learning (`/my-learning`) | Gate. |
| Wishlist (`/wishlist`) | Gate. |
| Profile (`/profile`) | Gate. |
| Notifications (`/notifications`) | Gate. |
| My Transactions (`/transactions`) | Gate. |
| Enrol / buy | Action prompt (below). |
| Save to wishlist (heart) | Action prompt (below). |

### 8.2 The full-screen gate

One shared component: a 96 px circular medallion with a pink gradient wash
(primary at 18 % → 6 % alpha) holding a 44 px icon in the brand pink, a centred
bold title, a centred grey message, and a filled **`Log in`** button. The body is
scrollable so it never overflows on a short viewport.

Exact copy per surface:

| Surface | Icon | Title | Message |
|---|---|---|---|
| Profile | person outline | `Your profile` | `Log in to manage your account, preferences and certificates.` |
| My Learning | school outline | `Start learning` | `Log in to enroll in courses and track your progress here.` |
| Wishlist | heart outline | `Save your favourites` | `Log in to add courses to your wishlist and pick up where you left off.` |
| Notifications | bell outline | `Stay in the loop` | `Log in to get course announcements, payment updates and Q&A replies.` |
| My Transactions | receipt outline | `Track your payments` | `Log in to see every order and its payment status.` |
| *(component default, unused)* | lock outline | `Sign in to continue` | — |

The Notifications and Transactions gates keep their screen's app bar (`Notifications`
/ `My Transactions`); the three tab gates render behind the bottom nav bar.

### 8.3 The action prompt

For login-only **actions** rather than whole screens: show a snackbar, hold it for
**1 second** so it can be read, then navigate to login (replace, not push).
Firing a snackbar and navigating in the same frame loses the snackbar behind the new
screen.

| Action | Message |
|---|---|
| Tapping "Enroll now" on a course | `Log in to enroll in this course` |
| Tapping the wishlist heart | `Log in to save courses` |
| *(helper default, unused)* | `Log in to continue` |

Snackbars app-wide: floating behaviour, 4-second default duration, the previous
snackbar is dismissed first, and error snackbars use the theme's error colour.

---

## 9. Screen specs — the auth flow

Route table for this domain:

| Screen | Path | Route arguments |
|---|---|---|
| Splash | `/` | — |
| Onboarding | `/onboarding` | — |
| Login | `/login` | — |
| Sign up | `/signup` | — |
| Forgot password | `/forgot-password` | — |
| OTP verification | `/verify-otp` | out-of-band: `{ email, purpose }` |
| Reset password | `/reset-password` | out-of-band: `{ email, otp }` |
| Change password | `/profile/change-password` | — (session required) |
| Profile | `/profile` | — |
| Edit profile | `/profile/edit` | — |
| Learning preferences | `/profile/preferences` | `?onboarding=true` for the one-time flow |

### 9.1 Splash (`/`)

Centred column: a 76×76 rounded square (22 px radius) in the brand pink with a soft
pink drop shadow, holding a white "play lesson" glyph; 24 px gap; the app name
**Course Fisher** in bold; 28 px gap; a 24 px pink circular spinner (2.4 px stroke).

It is only ever visible while the onboarding flag and the session are resolving. The
guard holds here until `onboardingLoaded`, so on a healthy launch it flashes for a
few frames. Worst case it is bounded by the storage deadlines: 3 s (+150 ms +3 s) for
the token and 3 s for the onboarding flag, with a 5-second hard ceiling on the
onboarding load.

### 9.2 Login (`/login`)

Layout: a full-bleed hero illustration at the top that paints **behind** the status
bar, with the form below it in a scroll view.

* Hero height animates (250 ms, ease-out) between
  `clamp(viewportHeight * 0.36, 200, 260)` when idle and
  `clamp(viewportHeight * 0.24, 188, 240)` when the keyboard is open. When the
  keyboard opens the *form* area shrinks and scrolls to the focused field; the hero
  stays put.
* Form gutter: 24 px each side. 24 px above the first field.
* The **Skip** pill is positioned over the hero at `topInset + 8` from the top and
  16 from the right: a translucent surface pill (72 % alpha) with a hairline border,
  `Skip` in bold plus a 16 px forward arrow.

Fields and controls, top to bottom:

1. **Email** — label `Email`, hint `student@example.com`, mail-outline prefix icon,
   email keyboard, "next" action.
2. 14 px gap.
3. **Password** — label `Password`, hint `Enter your password`, lock-outline prefix,
   obscured with a reveal toggle, "done" action; submitting from the keyboard
   submits the form.
4. 4 px gap.
5. A row: a 24×24 checkbox (**checked by default**), 10 px gap, the label
   `Keep me signed in`, then a right-aligned text button `Forgot?` → `/forgot-password`.
6. 16 px gap.
7. Primary button **`Log in`** — full width, 54 px tall, filled in **ink**
   (`onSurface`) rather than brand pink, with white-on-ink label. Shows a 22 px
   spinner while the *email/password* request is in flight — **not** while a social
   sign-in is in flight (that spinner belongs on the provider tile).
8. 12 px gap.
9. Outlined secondary button **`Become an instructor`** — full width, 52 px tall,
   with a "cast for education" icon. Opens
   `https://dashboard.coursefisher.com/signup` in the **system browser**, not an
   in-app WebView: signup ends in an email verification link and, for Google signup,
   a Play-Services consent screen — both of which leave or are refused inside a
   WebView, stranding the user on a dead page. On failure:
   `Couldn't open the signup page` (error snackbar).
10. 20 px gap.
11. A labelled hairline divider: `or continue with`.
12. The social row (§10.4). While **any** sign-in is in flight the row is
    pointer-inert; it additionally fades to 40 % opacity (150 ms) only when the
    *email* flow is the one running — when a provider is pending, its own tile spins
    and dimming would bury that spinner.
13. 16 px gap.
14. Footnote, centred and wrapping: `New to Course Fisher?` + text button
    `Create an account` → `/signup`.
15. 12 px gap.

Status bar is forced transparent with dark icons.

**Failure handling.** On a status change to failure with a non-null failure:

* if it was `EMAIL_NOT_VERIFIED` → `Please verify your email to continue.`, 1-second
  hold, then push `/verify-otp` with `{ email: <trimmed input>, purpose: signup }`
* otherwise → an error snackbar with the failure's display message

**Success is never handled here.** The login cubit hands the session to the session
owner and the router redirects.

**State machine (login cubit).**

```
idle
  ├─ signInWithEmail  → submitting (failure cleared, pendingProvider = null)
  │     ├─ Success    → success        (+ onAuthenticated(user) → router → /home)
  │     └─ Failure    → failure        (+ emailNeedsVerification = code == 'EMAIL_NOT_VERIFIED')
  └─ signInWithProvider(p)
        ├─ p ∉ {google, apple} → failure, message
        │     'Only Google and Apple sign-in are available right now.'
        │     (no request is made)
        └─ submitting (pendingProvider = p)
              ├─ Success           → success (+ onAuthenticated)
              ├─ Failure(cancelled)→ idle, failure cleared   # a dismissed sheet is not an error
              └─ Failure(other)    → failure
```

Both `emailNeedsVerification` and `pendingProvider` **reset unless explicitly
carried** on every state change — a request that ends, however it ends, is no longer
pending.

### 9.3 Sign up (`/signup`)

App bar: transparent, no elevation, a back arrow that pops.

Body, 24 px gutters, scrollable:

1. 4 px, then the **brand header**: a 52×52 pink rounded square (16 px radius) with
   a soft pink shadow and a white "play lesson" glyph; 14 px gap; the app name in
   bold with the tagline `Skills that move your career forward` beneath it in small
   grey text.
2. 28 px gap.
3. Headline `Create your student account` (bold, tight leading, −0.4 letter-spacing)
   with the subtitle
   `Join Course Fisher to enroll in courses, take quizzes and earn certificates.`
4. 24 px gap, then the form — fields separated by 16 px:
   * **Full name** — hint `Asha Sharma`, person-outline icon, name keyboard.
   * **Email** — hint `student@example.com`, mail-outline icon.
   * **Phone number (optional)** — hint `+9779800000000`, phone-outline icon, phone
     keyboard. *That literal "(optional)" is part of the label.*
   * **Password** — hint `At least 8 characters`, lock-outline icon, obscured.
   * **Confirm password** — hint `Re-enter your password`, lock-outline icon,
     obscured, "done" action submits.
5. 6 px gap, then a row: a 24×24 checkbox (**unchecked by default**), 10 px gap, and
   the text `I agree to the Terms of Service and Privacy Policy.` in small grey type
   with 1.4 line height. **This is plain text with no links** — a website must link
   both documents here.
6. 18 px gap, then the primary button **`Create account`** (same ink-filled style,
   spinner while submitting).
7. 16 px gap, then the footnote `Already have an account? ` + `Log in`, which **pops**
   back.

**Submit** unfocuses, validates the form, then — separately — checks the terms
checkbox. An unchecked box shows the error snackbar
`Please accept the Terms to continue.` and makes no request. Note the ordering:
field validation runs first, so a form with both problems shows field errors and no
snackbar.

**Success routes onward, it does not sign in.** On success the screen pushes
`/verify-otp` with `{ email: <trimmed>, purpose: signup }`. On failure, an error
snackbar with the display message.

The screen sends `name`, `email`, `password`, `phoneNumber` — **never `bio`**, even
though the request model supports it.

### 9.4 OTP verification (`/verify-otp`)

One screen serving both flows, driven by a `purpose` of `signup` or `passwordReset`.
Digit count: **6**. Resend cooldown: **30 seconds**.

**What the arguments carry.** `{ email: String, purpose: signup | passwordReset }`.
The email is passed out of band so it never appears in a URL, and it is the value the
send/verify calls use — the screen has no email input.

**Copy by purpose:**

| | `signup` | `passwordReset` |
|---|---|---|
| Title | `Verify your email` | `Verify it's you` |
| Lead sentence | `Enter the 6-digit code we sent to confirm your account at` | `Enter the 6-digit code we just sent to` |
| Primary CTA | `Verify` | `Continue` |

The lead is rendered as rich text: the sentence in grey, then a space, then the
**email in bold ink**, then a literal `.` — so the user can sanity-check where the
code went.

Layout: transparent app bar with a back arrow; 24 px gutters; 4 px, brand header,
32 px, headline block, 28 px, the code field, 24 px, the CTA, 14 px, the resend row.

**The code field.** One real, visually-hidden input behind a row of six styled
boxes:

* The hidden input is the tap target (60 px tall, matching the boxes), carries the
  one-time-code autofill hint, is numeric-only, hard-capped at 6 characters, and is
  autofocused. It renders transparent text with no cursor and no border.
* The boxes are pure presentation and ignore pointer events, so every tap falls
  through to focus the input. Each box is 60 px tall, `Expanded` to share the width,
  10 px apart, with 4 px corners and a 150 ms ease-out animated container: 1.2 px `outlineVariant`
  border normally, 1.2 px pink-at-45 %-alpha when filled, **1.8 px solid pink plus a
  soft pink glow** (12 px blur, 4 px down) when active. Disabled boxes take a muted
  fill.
* The "active" box is the next slot to type, and only while the field has focus. It
  shows a 2×26 px pink caret that fades in and out on a **550 ms** loop.
* Digits render in bold `headlineSmall`.
* Because there is one real field, digits auto-advance, backspace goes back, and a
  pasted or autofilled code fans across all six boxes instantly — for free.

**Autofill matters.** The one-time-code hint is what lets iOS QuickType and Android
SMS autofill drop the code straight in. A website's equivalent is
`autocomplete="one-time-code"` on a single `inputmode="numeric"` input — the same
architecture (one real input, N presentational boxes) is the right web design too.

**Sending.**

```
sendInitialCode():            # called once when the screen opens
  if hasRequestedCode: no-op  # idempotent — a rebuild cannot duplicate the request
  _send()

resend():
  if isSending or resendSeconds > 0: no-op
  _send()

_send():
  emit { isSending: true, hasRequestedCode: true, failure: null }
  result = purpose == signup
      ? POST /api/auth/email-otp/send-verification-otp { email, type: 'email-verification' }
      : POST /api/auth/email-otp/request-password-reset { email }
  Success → emit { isSending: false }; startCooldown()
  Failure → emit { isSending: false, failure }      # NO cooldown, so retry is immediate
```

`startCooldown()` sets `resendSeconds = 30` and ticks it down once per second,
cancelling the timer at zero. Note that a **failed** send starts no cooldown, so the
user can retry at once.

**Submitting.**

* `signup` — `verify(code)`: ignored unless the code is exactly 6 digits and no
  verify is already in flight (so the auto-submit-on-complete cannot double-fire).
  It POSTs `email-otp/verify-email`. On success it **first** sets the
  preferences-prompt flag and **then** hands the session over — in that order, so
  the very first redirect already routes to the preferences onboarding and there is
  no flash of Home.
* `passwordReset` — **`verify` is never called**; there is no standalone verify
  endpoint. The screen pushes `/reset-password` with `{ email, otp: code }`, and the
  code is verified together with the new password.

**Auto-submit** fires on completion for `signup` only. Password-reset waits for an
explicit `Continue` tap so a mistyped code is not lost to an immediate navigation.

**The CTA** is enabled only when the field holds all 6 digits, and shows a spinner
while a verify is in flight.

**The resend row** is left-aligned and swaps between two states:

* cooldown running → grey text `Resend code in 30s` … `Resend code in 1s`
* cooldown elapsed → a compact, zero-padded text button `Resend code` in bold pink,
  disabled (greyed to 60 % alpha) during the brief in-flight send

**Failure handling.** Any non-null failure shows a snackbar with the OTP-specific
copy (§16) or the generic display message. Additionally, a failed **verify** clears
the code field and refocuses it for a clean retry; a failed **send** leaves whatever
the user has typed untouched.

### 9.5 Forgot password (`/forgot-password`)

The simplest screen here, and deliberately so: **it makes no network request at
all.** It collects the email and hands off to the OTP screen, which owns both send
and resend — one consistent send path for this flow and sign-up alike.

Layout: transparent app bar with back arrow; 24 px gutters; 4 px, brand header,
32 px, headline, 28 px, field, 24 px, CTA.

* Headline `Reset your password`, subtitle
  `Enter the email tied to your account and we'll send you a 6-digit verification code.`
* One field: label `Email`, hint `student@example.com`, mail-outline icon, email
  keyboard, "done" action submits.
* CTA `Send verification code` — full width, ink-filled. **No loading state**, since
  nothing is awaited.

Submit → unfocus → validate → push `/verify-otp` with
`{ email: <trimmed>, purpose: passwordReset }`.

Because `request-password-reset` always answers `{ success: true }`, the user is
taken to the code screen whether or not the address exists. That is correct
behaviour, not a bug to fix.

### 9.6 Reset password (`/reset-password`)

Arguments: `{ email, otp }` — the address from the forgot screen and the code the
user just typed. Both are submitted **with** the new password; the code is verified
here.

Layout: transparent app bar with back arrow; 24 px gutters; 4 px, brand header,
32 px, headline, 28 px, form, 24 px, CTA.

* Headline `Set a new password`, subtitle
  `Create a new password for your account. Make it at least 8 characters.`
* **New password** — hint `At least 8 characters`, lock-outline icon, obscured,
  "next".
* 16 px gap.
* **Confirm password** — hint `Re-enter your password`, lock-outline icon, obscured,
  "done" submits.
* CTA `Reset password` — ink-filled, spinner while submitting.

**Submit sequence.**

```
if already submitting: no-op
emit submitting, clear failure

reset = POST /api/auth/email-otp/reset-password { email, otp, password }
if reset failed:
    emit { failure }                      # and the listener decides what to say
    return

# the reset succeeded — now establish a session with the new password
signIn = POST /api/auth/sign-in/email { email, password, rememberMe: true }
Success → onAuthenticated(user); emit success            # router routes /home
Failure → emit { success, needsManualLogin: true }       # do NOT swallow the success
```

The auto-sign-in failing is rare but must not be reported as a failed reset. When
`needsManualLogin` is set the screen shows
`Password updated. Please log in with your new password.`, holds 1 second, and
replaces the stack with `/login`.

**Failure handling.** If the failure is a recognised OTP rejection, show that copy
as an error snackbar, hold 1 second, then **pop back to the OTP screen** so the user
can re-enter or resend the code. Anything else is a plain error snackbar and the user
stays on the reset screen.

### 9.7 Change password (`/profile/change-password`)

Session-required, reached from Profile → Account → Change password. App bar title
`Change password`. Content is a 16 px vertically-padded list inside the standard
screen wrapper (which supplies the horizontal gutters).

1. Explanatory paragraph, grey, 1.5 line height:
   `Enter your current password, then choose a new one. Changing it signs you out everywhere else.`
2. 24 px gap.
3. **Current password** — lock-outline icon, obscured, "next".
4. 16 px gap. **New password** — hint `At least 8 characters`, "lock reset" icon,
   obscured, "next".
5. 16 px gap. **Confirm new password** — hint `Re-enter your new password`,
   lock-outline icon, obscured, "done" submits.
6. 24 px gap. A filled button **`Update password`** with 16 px vertical padding,
   showing a 20 px white spinner while submitting.

**Server-side field errors.** A wrong current password is only knowable after the
round trip, so the screen keeps a map of server-rejected messages per field, merges
them into that field's validator, and **clears a field's server error as soon as the
field is edited** — a stale error must not outlive the value it was about. On a
failure with a field attached, the screen stores the message, re-runs validation so
it appears under the right field, **and** shows it as an error snackbar.

**The button stays disabled after success**, not just during submission: the screen
is on its way out (a pop, or a trip to login) and the old password no longer exists
to submit again.

**Success handling** splits on whether this device's session survived:

* survived → `Password changed. Other devices have been signed out.`, hold 1 second,
  then pop.
* ended → `Password changed. Please log in again with your new password.`, hold
  1 second, then tear the session down locally (which makes the guard route to
  `/login`). Tearing down here is deliberate: letting the next request 401 instead
  would show the user a broken screen first.

---

## 10. Social sign-in: Google and Apple (and the web equivalents)

### 10.1 The shared shape

Both providers do exactly one thing natively: mint an **identity token** for the
backend's audience. The app then exchanges it at `POST /api/auth/sign-in/social`
(§3.3) and never performs a browser OAuth redirect. Better Auth verifies the token
server-side and answers with a session.

```
1. native SDK → idToken (or null if the user dismissed the sheet)
2. if null → CancelledFailure  ('Google sign-in was cancelled.' / 'Apple sign-in was cancelled.')
3. POST /api/auth/sign-in/social  { provider, idToken: { token } }
4. any SDK throw → mapped to a readable failure; no session can escape
```

A cancelled result drops the login form back to **idle with no error message** —
a dismissed picker is not a failure worth shouting about.

### 10.2 Apple specifics

* **Scopes requested: `email` and `fullName`.** The name is requested even though the
  backend cannot currently accept one, because Apple releases `givenName` /
  `familyName` on the **first authorization only** and never again — a build that
  never asks can never be fixed retroactively for users who already signed in.
* **No nonce is sent, deliberately.** Apple embeds the SHA-256 of whatever nonce is
  passed, so echoing the raw value back fails verification every time; Better Auth
  only checks `nonce` when the request carries one. The token is still verified
  server-side against Apple's public keys and the app's bundle id. Pinned by
  `test/apple_sign_in_test.dart` ("sends no nonce").
* **The one-shot name is assembled, logged, and discarded.** The display name is the
  non-empty trimmed halves of `givenName` / `familyName` joined with a space, or
  `null` when Apple sent neither (which is every sign-in after the first, and also
  the case when the user hid their name and Apple sent empty strings). The app logs
  `Apple returned a one-time display name ("<name>") that the backend cannot
  currently accept.` and throws it away, because
  `/api/auth/sign-in/social` accepts only `provider` and `idToken`, and
  `PATCH /students/me` accepts only `phoneNumber` and `bio`. The user's display name
  therefore falls back to whatever the backend derives from the token — often a
  private `@privaterelay.appleid.com` address.
* **Platform gating.** Available on iOS and macOS only. Reaching the service on any
  other platform throws immediately with
  `Sign in with Apple is only available on iOS and macOS.` — a wiring mistake worth
  saying out loud rather than a flow to half-support. The tile is hidden off Apple
  platforms in the first place.
* **Availability check.** If the platform reports the flow unavailable:
  `Sign in with Apple is not available on this device. It needs iOS 13 or later with an Apple Account signed in.`
* **Error classification.** A `canceled` authorization code returns null (treated as
  a dismissal). Everything else keeps its real diagnosis:
  `Apple sign-in failed (<code>): <message>`, or for unclassifiable plugin errors
  `Apple sign-in failed: <error>`. A missing Sign-in-with-Apple capability on the
  provisioning profile lands here as `failed` / `unknown`.
* **Missing token.** If Apple returns no identity token:
  `Apple returned no identity token. Check that the Sign in with Apple capability is enabled for this bundle id in the Apple Developer portal and in Runner.entitlements.`
* **There is no Apple sign-out counterpart** to Google's — Apple's sheet keeps no
  reusable session.

**Native-token audience — the single most likely reason a correct build still cannot
sign in.** A *native* Apple token's `aud` claim is the **app bundle id**
(`com.coursefisher.app`), **not** the web Services ID. The backend's Better Auth
Apple provider must therefore set `appBundleIdentifier: 'com.coursefisher.app'`
alongside its web `clientId`. A backend configured only for the web client rejects
every mobile sign-in with `JWTClaimValidationFailed: unexpected "aud" claim value`.

Verified iOS project facts (re-check after any Xcode capability edit):

* `ios/Runner/Runner.entitlements` declares
  `com.apple.developer.applesignin = ["Default"]` and `aps-environment = development`.
* The bundle id is `com.coursefisher.app`.
* The capability must **also** be enabled on that App ID in the Apple Developer
  portal and the provisioning profile regenerated; the entitlement file alone does
  not grant it (without the portal half the sheet fails as
  `authorization-error/unknown`).

Apple Developer credentials recorded for the **backend's** Better Auth Apple
provider — a website needs the same three values:

| Better Auth field | Value |
|---|---|
| `clientId` | `com.coursefisher.signin` — a **Services ID**, not the App ID |
| `clientSecret` | An ES256 JWT, **generated not downloaded**: `iss` = `K445353975`, `sub` = the Services ID, `aud` = `https://appleid.apple.com`, `kid` = `LG8K2L2VF8`, `exp` ≤ 6 months (use 180 days) |
| `appBundleIdentifier` | `com.coursefisher.app` (for the native app; a web-only backend still needs the Services ID above) |

Apple team: **K445353975** (ICODIFY TECHNOLOGY PRIVATE LIMITED). Creating any of
this needs Account Holder / Admin / App Manager; the Developer role cannot see Keys
at all. The `.p8` private key is **never** in the repo (`*.p8` is gitignored) —
password vault only. Apple deletes its copy on first download; revoking to get a new
one invalidates every existing session.

The Services ID is configured against primary App ID `com.coursefisher.app`, domain
`api.coursefisher.com`, return URL
`https://api.coursefisher.com/api/auth/callback/apple`.

**This last part is what a website changes.** In the mobile app none of that return
URL is on the path a user travels — the app sends a native identity token, so the
callback is never hit and Apple only requires the fields to save the form. **A web
build travels exactly that path**, so the domain and return URL must be correct and
registered, and the Services ID becomes load-bearing rather than ceremonial. If the
website is served from a different host than `api.coursefisher.com`, that host must
be added to the Services ID's domains and a matching return URL registered.

### 10.3 Google specifics

* **Two client ids are involved.** The `serverClientId` is a **web** OAuth client id
  and becomes the token's `aud`; it must equal the backend's Better Auth Google
  client id or the server rejects the token. Currently:
  `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com`.
  The iOS client id is `null` in config, so iOS/macOS fall back to the value in the
  platform plist; Android ignores it entirely.
* **The SDK must be initialised exactly once, and the initialisation awaited**,
  before any other call. The app caches the initialisation *future* (not a boolean)
  so concurrent callers await the same work instead of racing.
* **Unsupported platform:** `Google sign-in is not supported on this device.`
* **Cancellation is ambiguous on Android, and that ambiguity is handled.** Android's
  Credential Manager reports some *misconfigurations* with the same "canceled" code
  as a user dismissal. The app inspects the description (lowercased) and treats it as
  a misconfiguration if it contains `[28444]`, `developer console`,
  `account reauth failed`, or `[10]`. Those become:
  `Google sign-in is not set up for this build (<description>). The app's package name and signing SHA-1 must be registered as an Android OAuth client; see scripts/play_installed_signer.sh.`
  Anything else with a `canceled` code is a genuine dismissal → null. Pinned by
  `test/google_sign_in_test.dart`.
* **Other SDK errors** keep their diagnosis:
  `Google sign-in failed (<code>): <description or 'no detail'>`.
* **Signed in but no ID token** — in practice the server client id is not a valid
  *web* OAuth client in the same project as the app's mobile client:
  `Google returned no ID token. Check that the server client id is a web OAuth client in the same Google Cloud project as this app.`
* **`signOut()` exists and is called on every app sign-out.** Without it the SDK
  silently reuses the last account and a signed-out user never sees the picker again.
  It is best-effort — the app's own token is cleared either way, so a failure here
  must never keep the user signed in.

A known deployment hazard recorded in `store/play/BLOCKERS.md` §5: the committed
`google-services.json` has **zero `oauth_client` entries and no SHA-1 hashes**.
Android identifies the app by package name + signing SHA-1, and Play App Signing
re-signs the bundle with a key whose SHA-1 only appears in Play Console *after* the
first upload. All three SHA-1s (debug, upload keystore, Play App Signing) must be
registered in Firebase and `google-services.json` re-downloaded, or sign-in works
locally and fails for every real user.

### 10.4 The provider row

* Providers shown: **Google everywhere**, **Apple only on iOS/macOS** (where Apple's
  guidelines require it when other social sign-in is offered). Facebook is defined in
  the enum but commented out.
* Icon-only, centred, equally weighted, 14 px apart. At this size the brand marks
  alone read cleaner than logo + text and keep the row calm next to the primary CTA.
* Each tile: a 24×24 mark inside 16 px padding, tappable with a 28 px ink radius. The
  Google mark renders in full colour; the Apple mark is monochrome and adopts the
  current text colour.
* While a tile is loading it shows a 20 px spinner **inside the same 24×24 box**, so
  the row does not reflow mid-sign-in. The tile is not tappable while loading.
* Accessibility: each tile is a button labelled `Continue with Google` /
  `Continue with Apple`, changing to `Signing in with Google` / `Signing in with Apple`
  while loading.

### 10.5 What a **website** must do instead

Neither native path exists in a browser. The equivalents:

**Google — Google Identity Services.** Load GIS, render either the One Tap prompt or
the standard button, and receive a **JWT credential** in the callback. That credential
is an ID token with the web client id as its `aud` — which is exactly what the backend
already expects. So:

```js
// pseudo-code
google.accounts.id.initialize({
  client_id: '881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com',
  callback: ({ credential }) =>
    api.post('/api/auth/sign-in/social', {
      provider: 'google',
      idToken: { token: credential },   // SAME nesting as the app
    }),
});
```

The website's origin must be added to that OAuth client's **Authorized JavaScript
origins**. No client secret is involved, and the nesting rule from §3.3 applies
verbatim.

**Apple — Apple JS (Sign in with Apple for the Web).** This *does* use the Services
ID `com.coursefisher.signin` and *does* travel the redirect/popup path the app never
touches. Two shapes work:

* **Popup / JS response mode** — `AppleID.auth.signIn()` returns
  `{ authorization: { id_token, code, state }, user? }`. Post `id_token` as
  `idToken: { token: id_token }` to the same social endpoint. Note the **`aud` of a
  web token is the Services ID**, not the bundle id — so the backend must accept
  both audiences (its `clientId` covers the web one; `appBundleIdentifier` covers the
  native one).
* **Full redirect** — Apple `POST`s a form to the registered return URL
  (`https://api.coursefisher.com/api/auth/callback/apple`), and Better Auth's own
  callback handles it. This is the simplest path if the website can hand off to the
  API host.

Apple JS requirements a website must satisfy that the app did not: the site's domain
must be listed on the Services ID, a matching return URL registered, and the domain
verified with Apple's association file. **A nonce may and should be used on the web**
— the reason the app omits it (Apple hashes it and the native flow has nothing to
compare against) does not apply when the library manages the nonce round-trip.
**UNVERIFIED**: whether the backend's Better Auth configuration currently validates a
nonce on web tokens.

**The dropped name is fixable on the web.** Apple's web flow returns `user.name` on
first authorization in the same one-shot way — and a website can hold it in the
session while it asks the backend to accept it. The same backend change unblocks both
(see §17).

---

## 11. Profile

### 11.1 The profile screen (`/profile`)

Guest → the gate (§8.2). Signed in → the content below, in a pull-to-refresh
scrolling list. The refresh action re-runs the profile load.

Order, with 24 px between sections:

1. Screen title `Profile` in bold `headlineSmall`.
2. **The header card** — a full-bleed gradient hero: pink at the top-left easing to
   pink darkened by 20 % black at the bottom-right, 24 px padding, **16 px**
   corners (the app's 4 px base radius + 12), and a soft pink shadow (22 px blur,
   10 px down).
   * A 64×64 circular avatar with a 2 px white-at-60 % border on a white-at-22 %
     backing. The fallback — used for both "no image" and "image failed" — is the
     student's **initials** in bold white.
   * Name in bold white; the literal fallback `Your name` when the name is empty.
   * Email in small white-at-85 % text, **hidden entirely when empty**.
   * An account-type badge: a white-at-20 % pill with a white verified glyph and the
     account type capitalised (first letter uppercased, rest as-is).
     **Empty or null → the literal `Student`.**
   * The bio, in white-at-90 %, left-aligned — **only when non-empty**.
   * A full-width outlined **`Edit profile`** button (white outline at 60 %, white
     label, pencil icon) → `/profile/edit`.
3. **Two stat tiles**, side by side with a 16 px gap: `Saved` (the wishlist count,
   read live from the shared wishlist state) and `Interests` (the number of chosen
   preference ids). Each is a `surfaceContainerLow` card with a hairline border, a
   40×40 pink-at-12 % icon square, the value in bold, and the label in small grey.
4. **Account** section: Edit profile · Learning preferences · Change password ·
   Delete account.
5. **Teaching** section: Become an instructor.
6. **Activity** section: My Learning · Wishlist · My Transactions · Certificates.
7. **Settings** section: Notifications · Help & support · About.
8. **Session** section: Log out.
9. The version footer.

Every menu row: a tinted icon square, a title, an optional subtitle, and a trailing
chevron. A `destructive` row tints its icon with the error colour.

| Section | Title | Subtitle | Destination |
|---|---|---|---|
| Account | `Edit profile` | `Name, phone and bio` | `/profile/edit` |
| Account | `Learning preferences` | `Personalize your recommendations` | `/profile/preferences` |
| Account | `Change password` | `Signs you out on other devices` | `/profile/change-password` |
| Account | `Delete account` | `Permanently remove your account and data` | the deletion dialog (§13), destructive |
| Teaching | `Become an instructor` | `Create courses and start earning` | system browser → `https://dashboard.coursefisher.com/signup` |
| Activity | `My Learning` | — | `/my-learning` |
| Activity | `Wishlist` | — | `/wishlist` |
| Activity | `My Transactions` | `Orders and payment status` | `/transactions` |
| Activity | `Certificates` | — | snackbar `Certificates is coming soon` |
| Settings | `Notifications` | `Choose what gets pushed to this device` | `/profile/notifications` |
| Settings | `Help & support` | — | snackbar `Help & support is coming soon` |
| Settings | `About` | `Version <version>+<build>` | the platform About dialog |
| Session | `Log out` | — | the logout dialog, destructive, **no chevron** |

Note the `Edit profile` subtitle says "Name, phone and bio" but **name is
read-only** — the `PATCH` surface has no `name`. That subtitle is inaccurate; a web
build should say `Phone and bio` unless the backend gains a name field.

"Delete account" sits in **Account**, deliberately *not* in "Session" next to Log
out: the two read as neighbours there, and the whole point is that they are not.
Apple names "the app's account settings" as the expected home for it.

The version footer: a tappable centred block with a 44 px rounded app icon (white
backing, hairline border), the app name in bold, and `Version <version>+<build>` in
small grey with **tabular figures** so the digits do not jitter. Tapping it opens the
About dialog.

### 11.2 Profile load — why the header appears instantly

The header renders name, email, avatar, account type and bio, and the cached session
user already carries **every one of them**, restored from disk during launch before
any request goes out. So the profile paints from the session user first and treats
`GET /students/me` as a **refresh**, not a gate. The screen used to sit on a 232 px
shimmer for the length of two round trips while holding the answer the whole time.

```
ensureLoaded():  if status == initial → load()          # called on every screen entry
reset():         → initial state                        # called on sign-out

load():
  seed = session.user
  hasContent = state.profile != null or seed != null
  emit hasContent
    ? { status: success,
        profile: state.profile ?? StudentModel.fromAuthUser(seed),
        isSeeded: state.profile == null,
        isRefreshing: true }
    : { status: loading, isRefreshing: true }           # genuinely nothing to show

  fire GET /students/me            and GET /students/me/preferences  TOGETHER

  # preferences fold in whenever they arrive; a failure is non-fatal and silent
  preferences.then(r => if r.data != null: emit { preferences: r.data })

  # the header is released the moment the PROFILE lands — it doesn't render
  # preferences, so waiting on them was pure added latency
  profileResult:
    Success(p) → emit { success, profile: p, isSeeded: false, isRefreshing: false }
    Failure(f) → state.profile != null
                   ? emit { isRefreshing: false }        # keep what's on screen
                   : emit { failure, status: failure, isRefreshing: false }
```

Two state flags exist for the UI's benefit: `isRefreshing` (a network refresh is in
flight behind content already on screen — keep the header visible instead of
collapsing back to a shimmer) and `isSeeded` (the profile came from the cached
session user rather than the endpoint — real data, just possibly seconds stale).

**A refresh failing behind visible content must not replace it with an error.** The
seeded profile stays and the next pull-to-refresh tries again. All five behaviours
are pinned in `test/profile_header_load_test.dart`.

States rendered:

| State | UI |
|---|---|
| `initial` / `loading` | The header's **own** skeleton — the real gradient, padding and element sizes, with translucent white bars breathing between 45 % and 80 % opacity on a 1-second loop. A generic grey shimmer cannot do this: its surface tones are built for a light background and would fight the gradient. Only reached on a fresh install with an empty session cache. |
| `success` | The header card. |
| `failure` | A bordered `surfaceContainerLow` card: a 28 px circular avatar with a "person off" glyph, the title `Couldn't load your profile`, the centred grey line `Sign in to see your profile details.`, and an outlined **`Retry`** button with a refresh icon. |

State swaps cross-fade with a lift rather than cutting.

Note the failure copy says "Sign in to see your profile details" even though the user
*is* signed in (a signed-out user would have hit the gate instead). A web build
should say something truer, e.g. *"We couldn't reach your profile. Check your
connection and try again."*

### 11.3 Edit profile (`/profile/edit`)

App bar title `Edit profile`. A 16 px vertically-padded list:

1. When a profile is loaded, two **read-only** blocks — `Name` and `Email` — each a
   small bold grey label above a bordered `surfaceContainerLow` box holding the value
   in grey, or the literal **`—`** when the value is empty. Then a 24 px gap.
2. Label `Phone number` (bold), 8 px, a phone-keyboard text field with the hint
   `+9779800000000`, a phone-outline prefix icon, and **`maxLength: 32`** (which
   renders a character counter).
3. 16 px gap. Label `Bio` (bold), 8 px, a 4-line text field with the hint
   `Tell us a little about yourself` and **`maxLength: 1000`**.
4. 24 px gap. A filled **`Save changes`** button with 16 px vertical padding; a 20 px
   white spinner while saving.

Both fields are pre-filled from the cached profile (`phoneNumber ?? ''`,
`bio ?? ''`).

Save: unfocus, set saving, `PATCH /students/me` with **both** values trimmed. On
success: snackbar `Profile updated`, then pop immediately. On failure: an error
snackbar with the failure's display message, and the screen stays.

**Note the trim-to-empty behaviour.** The screen always passes both values, so
clearing a field sends `""` — which the request builder *does* include (it only omits
`null`, not empty strings). Whether the backend accepts `""` as "clear this field" is
**UNVERIFIED**. A web build should either send `null` to clear or confirm the
semantics.

**There is no avatar upload.** No field, no endpoint. The avatar comes from whatever
`image` the backend has (from the social provider, typically) and the initials
fallback covers its absence everywhere. See §17.

There is **no client-side validation on this form at all** — no length check beyond
the input caps, no format check on the phone number.

---

## 12. Learning preferences

One screen, two modes, reached three ways:

| Entry | Mode | Exit |
|---|---|---|
| Profile → Learning preferences | edit | pops back |
| Home → the link `Edit occupation and interests` | edit | pops back |
| The router's one-time post-sign-up redirect (`/profile/preferences?onboarding=true`) | onboarding | clears the prompt gate and replaces the stack with `/home` |

Both modes render the **same** layout; they differ only in how they leave.

### 12.1 The one-time prompt gate

An in-session flag, **deliberately not persisted**.

* **Set** by the sign-up OTP verification, the instant the new account is
  authenticated — and *before* the session is handed over, so the very first redirect
  already routes here and there is no flash of Home.
* **Read** by the router's guard (step 5): while pending, every location other than
  `/profile/preferences` redirects to `/profile/preferences?onboarding=true`.
* **Cleared** by the preferences screen on every exit path — saving, "Save & exit",
  the back arrow, and the system back gesture.

Not persisting it is the whole design: it lives only for the session in which the
account was created, which is exactly "once, after sign-up". Logging in later never
re-triggers it, and preferences stay editable any time from Home and Profile.

### 12.2 Layout and behaviour

App bar: in onboarding mode, a back arrow wired to the *exit* action and a right-hand
text button **`Save & exit`** in bold pink. In edit mode, the default back button and
no action. In onboarding mode the **system back gesture also acts like "Save & exit"**
— neither discards anything, because nothing is saved until the CTA is pressed;
"Save & exit" is really "skip".

Body:

1. An info strip: a `surfaceContainerLow` box with 16 px padding and 4 px corners, a person-outline
   icon in the **rating orange**, 16 px gap, and the text
   `Answer a few questions to improve your content recommendations`. Shown in **both**
   modes, so the screen always matches the design.
2. 24 px gap.
3. The question, in the **serif** family at `headlineLarge` metrics, bold, 1.2 line
   height: **`What field are you learning for?`**
4. 24 px gap, then the expanding list of categories (below).
5. 16 px gap, then the CTA **`Start learning`** — a filled button in **ink**
   (`onSurface`), not brand pink, because the design it mirrors uses a near-black
   neutral here. 16 px vertical padding, a 20 px white spinner while saving,
   **disabled until the categories have loaded** and while saving.
6. 16 px bottom gap.

The category list loads `GET /categories` (the shared catalogue endpoint — see
`03-catalog-home-explore-search.md`, Catalog) and seeds the selection from the profile's current
preference ids.

| State | UI |
|---|---|
| loading | a centred circular progress indicator |
| failure | the full-screen error view with a **Retry** that reloads, preserving the current selection |
| success, no categories | centred grey text `No categories available.` |
| success | the rows below |

**Rows.** Only the first **6** are shown; if more exist, a left-aligned, zero-padded
text button **`Show more`** in `titleMedium` pink appears below and expands the list
permanently (there is no "show less"). Rows are 8 px apart.

Each row is a full-width tappable box: `surface` fill, **4 px** corners (the app's
base radius), a **1.2 px
`onSurface` border** (a uniform near-black hairline, selected or not — selection is
signalled only by the indicator), 16 px horizontal and 10 px vertical padding. Inside:
a 24×24 circle with a 2 px `onSurface` ring; when selected, a 12 px solid `onSurface`
dot scales in over 150 ms. Then a 16 px gap and the category title in `titleMedium`.

The indicator looks like a radio button but the selection is **multi-select** — the
API takes a `categoryIds` array. Tapping toggles.

### 12.3 Saving

```
selected = the toggled set, as a list
if selected.isEmpty:
    finish()                      # PUT requires a non-empty array — an empty save IS a skip
    return
saving = true
failure = PUT /students/me/preferences { categoryIds: selected }
saving = false
if failure == null:  snackbar 'Preferences saved';  finish()
else:                error snackbar with the display message;  stay on the screen
```

`finish()` = onboarding ? (clear the prompt gate; replace the stack with `/home`) :
pop.

The saved ids replace the in-memory preference list, which is what the Profile
screen's `Interests` stat counts and what the Home dashboard's recommendations are
personalised by.

### 12.4 What each preference key does

**There is exactly one preference key: `categoryIds`.** It is an array of integer
category ids and it has exactly one documented effect — it "drives course
recommendations" (`docs/student_api.md` §3). The app's only consumer beyond the
recommendation endpoint is the `Interests` count on the Profile screen.

Do not confuse this with **notification** preferences, which are a separate endpoint
family (`GET`/`PATCH /notifications/preferences`) documented in
`09-notifications.md` (Notifications). The Profile screen's "Notifications" row leads
there, not
here.

---

## 13. Account deletion

**There is no `DELETE /students/me`.** The student API exposes only `GET` and
`PATCH` on that path. Deletion genuinely happens on the web, and the app links out
to it.

### 13.1 The in-app dialog

Tapping Profile → Account → **Delete account** opens a confirmation dialog:

* Icon: a "delete forever" glyph in the **error** colour.
* Title: **`Delete your account?`**
* Body (exactly, including the blank line):

  ```
  This permanently removes your account and personal data, including your enrolments, progress and certificates. It cannot be undone.

  You'll finish on our website — we email you a confirmation link to prove it's really you.
  ```
* Primary button: **`Continue`**
* Secondary button: **`Cancel`**

A barrier tap counts as a cancel, like any other. The confirmation is not ceremony:
the tap leaves the app for a browser, and an unexplained hand-off to a page titled
"Delete my account" is alarming in a way that costs support tickets.

Only **after** the dialog has closed does the app open the URL, so the browser
hand-off never races the dismissal. If it fails to open:
`Couldn't open the deletion page` (error snackbar).

### 13.2 The URL, and why the deep page is mandatory

```
https://dashboard.coursefisher.com/delete-account
```

**It must stay this exact page, never the dashboard root.** Apple's guideline
5.1.1(v) requires the option to be *initiated inside the app* and, where the flow
finishes on the web, that the app link "directly to the page on your website where
they can complete the process" — not to a site root the reviewer then has to
navigate. Google additionally requires the same page to be reachable from a browser
without the app installed, which it is.

Pointing it at the root would still build, still open a real page, and still fail App
Review — which is why `test/delete_account_test.dart` pins the constant.

**A logout does not satisfy either store.** Wiping local storage leaves the account,
enrolments, posts and reviews all intact.

### 13.3 What the page does, and what the website must provide

The page asks for the account email and **mails a confirmation link**. That is a
stronger ownership check than a bearer token on an already-unlocked phone, which is
the other reason deletion is not performed in-app.

A **website** reproducing this app is the natural home for the real flow, so it
should own deletion end to end rather than link out to a second property. Whatever it
builds must keep the two store-facing properties intact: the page must remain
reachable at a stable, linkable URL (the app in the store links to
`https://dashboard.coursefisher.com/delete-account` and that link must not break),
and it must be usable without the app installed.

**UNVERIFIED**: the backend endpoint the deletion page itself calls, the contents of
the confirmation email, and what the page does after confirmation. If a
`DELETE /students/me` ever ships, the app's link-out should become a real in-app call
— the dialog copy already reads correctly for both.

---

## 14. Onboarding tour

Shown **once**, on first launch, before the app opens. Three swipeable pages
introducing the product to a new adult student.

### 14.1 When it is shown

The router holds on the splash until the persisted flag has been read, so a returning
user never sees a flash of the tour they already finished. Then (guard step 6): a
**signed-out non-guest** who has not completed onboarding is redirected to
`/onboarding` from anywhere. A guest or a signed-in user on `/onboarding` is
redirected to `/home`.

Because the flag lives in its own storage namespace on Android, a sign-out does not
reset it there. On iOS the app-wide keychain means a full sign-out *does* re-show the
tour.

Finishing (either way) marks the flag complete — which triggers the guard — **and**
navigates explicitly to `/login`, so the hand-off is immediate rather than waiting on
the redirect. The flag notifies listeners before it finishes persisting, for a snappy
transition.

### 14.2 The pages

| # | Illustration | Title (with its line break) | Body |
|---|---|---|---|
| 1 | `assets/onboarding/languages.svg` | `Speak the world’s` / `languages` | `From French to Mandarin, start any language with a path built around the way adults actually learn.` |
| 2 | `assets/onboarding/mentors.svg` | `Learn from` / `expert mentors` | `Structured courses and live classes led by qualified instructors — guidance at every step, not just a stack of videos.` |
| 3 | `assets/onboarding/progress.svg` | `Reach real,` / `certified fluency` | `Track your progress against recognised levels and earn certificates that show how far you’ve come.` |

Note the curly apostrophes (`world’s`, `you’ve`) and the em-dash in page 2 — these
are the literal strings.

### 14.3 Chrome and behaviour

* An ambient background wash fills the screen behind everything, its tint easing
  teal → pink → gold as the user swipes, so the whole screen feels like one
  breathing surface.
* Top bar: the brand mark on the left, a **`Skip`** text button on the right in grey
  bold. On the last page it fades to zero opacity (200 ms) and is disabled — the
  primary CTA already finishes the tour.
* The pages themselves are a horizontal pager; each page's illustration and copy
  stagger their own entrances.
* Bottom controls: a page indicator, 28 px, the primary CTA, 4 px, then a centred row
  `Already have an account?` + a text button **`Log in`** (which also finishes the
  tour).
* The CTA reads **`Next`** on pages 1–2 and **`Get Started`** on page 3. On the last
  page it sits inside a slow "breathing" pink glow (1600 ms, reversing) that invites
  the finishing tap.
* Haptics: a light selection tick on every settled page change; a firmer medium
  impact plus a **one-shot confetti burst** the first time the last page is reached,
  and a medium impact on the finishing tap.
* The chrome (top bar and bottom controls) does a one-shot 700 ms reveal on first
  build — the top bar easing down 14 px, the bottom controls easing up 22 px.
* **Reduce-motion is honoured**: the intro reveal jumps to its end state, the CTA
  glow stops, and neither the confetti nor its haptic fires.
* Status bar icons follow the theme's brightness.

### 14.4 Failure handling — the tour must never block launch

The router holds the splash until the flag is known, so the load must never leave it
unknown. Two things could strand it and both are handled, twice over (the store
swallows its own errors *and* enforces a 3-second read deadline; the gate wraps the
whole load in a 5-second timeout and its own try/catch):

* the read **throws** → fall back to "not completed"
* the read **never returns** (a wedged Android Keystore channel is a real failure
  mode) → the timeout resolves it the same way

Either way the app launches. The worst case is re-showing the tour.

---

## 15. Validation rules — every field, every form

Client-side only. The server validates independently and its rejections surface as
snackbars or field errors (§16).

### 15.1 Email

Every email field in the app uses the **same** rule, and it is deliberately loose:

```
email = value.trim()
if email.isEmpty                 → 'Enter your email'
if !email.contains('@')          → 'Enter a valid email'
otherwise                        → valid
```

**There is no regex.** `a@` passes. The server is the real validator. Used on: login,
sign-up, forgot-password.

### 15.2 Password

| Form | Field | Rules, in order |
|---|---|---|
| Login | Password | empty → `Enter your password`; `length < 8` → `Password must be at least 8 characters` |
| Sign up | Password | empty → `Create a password`; `length < 8` → `Password must be at least 8 characters` |
| Reset password | New password | empty → `Create a password`; `length < 8` → `Password must be at least 8 characters` |
| Change password | Current password | empty → `Enter your current password`; then any stored server error for this field |
| Change password | New password | empty → `Create a new password`; `length < 8` → `Password must be at least 8 characters`; equal to the current-password field → `Choose a password you haven't used here before`; then any stored server error for this field |

**Minimum length is 8 characters everywhere.** There is no maximum, no character-class
requirement, no strength meter, and passwords are never trimmed. `PASSWORD_TOO_LONG`
exists as a server code, so a maximum does exist server-side — its value is
**UNVERIFIED**.

### 15.3 Confirm-password fields

Sign up, reset password and change password each have one. All three use exact string
equality against the corresponding password field, with the single message
`Passwords do not match`. There is no empty-check — an empty confirm field fails the
equality check unless the password is also empty.

### 15.4 Name

Sign up only: `value.trim().isEmpty` → `Enter your name`. No length limit, no
character restriction. Trimmed before sending.

### 15.5 Phone number

| Form | Rules |
|---|---|
| Sign up | Optional — empty passes. `length > 32` → `Phone number is too long`. Measured on the **trimmed** value. **No format check at all.** |
| Edit profile | **No validator.** A hard input cap of 32 characters (`maxLength`), which renders a counter and prevents typing past it. |

The hint everywhere is `+9779800000000` (Nepal). `docs/student_api.md` documents the
`PATCH` constraint as "≤ 32 chars". There is no country-code requirement, no digit
check, and no normalisation.

### 15.6 Bio

Edit profile only. No validator; a hard input cap of **1000** characters, matching
the documented `PATCH` constraint. Trimmed before sending.

### 15.7 OTP code

Exactly **6 digits**. Enforced three ways: a digits-only input filter, a
length-limiting filter at 6, and a `maxLength` of 6. Submission is refused unless
`code.length == 6`. There is no client-side format validation beyond that.

### 15.8 Terms checkbox

Sign up only. Must be checked. Unchecked → error snackbar
`Please accept the Terms to continue.` and no request. Checked by default: **no**.

### 15.9 Preferences

At least one category must be selected for a save to happen at all; an empty
selection is silently treated as a skip. No maximum.

---

## 16. Error codes and user-facing copy

### 16.1 Server codes the app branches on

| Code | Status | Where | Copy shown |
|---|---|---|---|
| `EMAIL_NOT_VERIFIED` | 403 | sign-in | `Please verify your email to continue.` then routes to the OTP screen |
| `INVALID_OTP` | 400 | verify-email, reset-password | `Incorrect code. Please try again.` |
| `OTP_EXPIRED` | 400 | verify-email, reset-password | `Code expired. Request a new one.` |
| `TOO_MANY_ATTEMPTS` | 400 | verify-email, reset-password | `Too many attempts. Request a new code.` |
| `INVALID_PASSWORD` *(also matched as plain text `INVALID PASSWORD` / `INCORRECT PASSWORD`)* | 400 | change-password | `That current password is incorrect.` — under the Current password field |
| `CREDENTIAL_ACCOUNT_NOT_FOUND` *(also `DOES NOT HAVE A PASSWORD`)* | 400 | change-password | `This account signs in with Google, so there's no password to change.` |
| `PASSWORD_TOO_SHORT` | 400 | change-password | `That password is too short. Please choose a longer one.` — under New password |
| `PASSWORD_TOO_LONG` | 400 | change-password | `That password is too long. Please choose a shorter one.` — under New password |

The change-password matcher is tolerant by design: it uppercases
`"<code> <message>"` and substring-matches, because older backend builds send only
the message.

Codes the backend may send that the app does **not** branch on — it shows the server's
message verbatim: duplicate-email on sign-up, rate limits (429), and everything else.

### 16.2 Client-generated messages

| Situation | Message |
|---|---|
| A provider other than Google/Apple is tapped | `Only Google and Apple sign-in are available right now.` |
| Google sign-in dismissed | `Google sign-in was cancelled.` (never displayed — the form drops silently to idle) |
| Apple sign-in dismissed | `Apple sign-in was cancelled.` (same) |
| Apple on a non-Apple platform | `Sign in with Apple is only available on iOS and macOS.` |
| Apple unavailable on device | `Sign in with Apple is not available on this device. It needs iOS 13 or later with an Apple Account signed in.` |
| Apple SDK error | `Apple sign-in failed (<code>): <message>` |
| Apple plugin error | `Apple sign-in failed: <error>` |
| Apple returned no token | `Apple returned no identity token. Check that the Sign in with Apple capability is enabled for this bundle id in the Apple Developer portal and in Runner.entitlements.` |
| Google unsupported | `Google sign-in is not supported on this device.` |
| Google OAuth client missing (Android) | `Google sign-in is not set up for this build (<description>). The app's package name and signing SHA-1 must be registered as an Android OAuth client; see scripts/play_installed_signer.sh.` |
| Google SDK error | `Google sign-in failed (<code>): <description or 'no detail'>` |
| Google returned no ID token | `Google returned no ID token. Check that the server client id is a web OAuth client in the same Google Cloud project as this app.` |
| Social sign-in answered with a redirect | `The server started a browser OAuth redirect instead of returning a session.` |
| A response described no user | `The response contained no user.` |
| `get-session` returned no session | `No active session.` (an unauthorized failure, so it tears the session down) |
| Sign-out timed out | `The sign-out request timed out.` (logged, not shown) |

### 16.3 Success and transitional copy

| Situation | Copy |
|---|---|
| Profile saved | `Profile updated` |
| Preferences saved | `Preferences saved` |
| Password changed, session survived | `Password changed. Other devices have been signed out.` |
| Password changed, session revoked | `Password changed. Please log in again with your new password.` |
| Reset done but auto-sign-in failed | `Password updated. Please log in with your new password.` |
| Logout dialog title | `Log out?` |
| Logout dialog body, idle | `You can sign back in anytime.` |
| Logout dialog body, in progress | `Signing you out of this device…` (note the ellipsis character) |
| Logout dialog actions | `Cancel` and `Log out` |
| Unimplemented menu rows | `Certificates is coming soon` / `Help & support is coming soon` |

### 16.4 The logout dialog's behaviour

Worth specifying precisely, because it is pinned by `test/logout_dialog_test.dart`
and because the naive implementation is visibly worse:

* **The work happens while the dialog is still on screen.** Signing out makes two
  network calls; dismissing first left the user tapping "Log out" and then staring at
  an unchanged Profile screen until the router finally moved.
* The moment "Log out" is tapped, the button becomes a **spinner** and the body copy
  changes to `Signing you out of this device…`.
* Both actions are disabled while it runs, **and the barrier tap and the system back
  gesture are blocked too** — mid-sign-out there is nothing to go back to.
* The disabled filled button keeps its **brand fill, dimmed to 70 %** rather than
  taking the default disabled grey, which reads as "broken" rather than "working".
* A second tap cannot start a second sign-out.
* The dialog **always closes**, even if the teardown throws. The error is logged, not
  rethrown (a tap handler has nowhere to throw to), and the local session is gone
  regardless — a dialog stranded over the login screen would be the worse failure.
* `Cancel` and `Log out` sit **side by side, as equal halves**, sized to the taller
  of the two so their tap targets match.

---

## 17. Backend gaps and UNVERIFIED items

### 17.1 Confirmed gaps the backend should close

**1. `POST /api/auth/sign-in/social` cannot accept a name.** Its body takes only
`provider` and `idToken`, and `PATCH /students/me` takes only `phoneNumber` and
`bio`. Apple releases the user's name on the **first authorization only**, so it is
available exactly once and there is nowhere to put it. The app requests the
`fullName` scope anyway (a build that never asks can never be fixed retroactively),
assembles the name, logs it, and **discards it**. The user's display name falls back
to whatever the backend derives from the token — often a private
`@privaterelay.appleid.com` address.

**Ask for either**: a `name` field accepted on `/api/auth/sign-in/social`, **or**
`name` added to `PATCH /students/me`. Either one closes this, and the value is
already in hand at the call site. The same fix serves the web build, where Apple JS
returns the name the same one-shot way.

**2. There is no `DELETE /students/me`.** Deletion runs entirely on the web
dashboard. See §13.

**3. There is no avatar upload.** `PATCH /students/me` accepts no image, and no
multipart upload endpoint exists in the student API. The avatar is whatever `image`
the backend holds. Every surface that shows one already has an initials fallback, so
this degrades gracefully — but a website that lets users edit their profile will look
incomplete without it.

**4. `name` and `email` are immutable.** The `PATCH` surface has no field for either.
The Profile menu's subtitle "Name, phone and bio" is therefore wrong.

**5. `POST /api/auth/change-password` with `revokeOtherSessions: true` may return no
replacement token.** The app compensates with a `get-session` probe (§3.6), which
costs an extra round trip on every password change that does not rotate. Ask the
backend to **always** return the replacement token in the body (or the
`set-auth-token` header) and the probe can go.

**6. `GET /api/auth/get-session` answers 200-with-an-empty-body for a dead token
instead of 401.** Every client must special-case this or leave users stranded in a
signed-in shell forever. A 401 would be correct and would delete a class of bug.

**7. `GET /students/me/preferences` has no pinned response shape.** The client
accepts four. Pin one.

### 17.2 UNVERIFIED — the repo does not answer these

* The exact status code and `code` for a **duplicate email** on sign-up.
* The `PASSWORD_TOO_LONG` threshold.
* The rate limits on `/api/auth/sign-in/email`, `/api/auth/email-otp/reset-password`
  and `/api/auth/email-otp/verify-email`. Only
  `send-verification-otp`'s **3 per 60 seconds** is recorded.
* The **OTP expiry window** — how long a 6-digit code is valid. The client never
  displays one, only reacts to `OTP_EXPIRED`.
* The **attempt limit** behind `TOO_MANY_ATTEMPTS`, and whether it resets on a resend.
* The full shape of the `session` object on `get-session` (the app ignores it), and
  **session/token lifetime** — including what `rememberMe: false` actually changes.
* Whether `rememberMe` is accepted on any endpoint other than `sign-in/email`.
* The request/response shape of `POST /api/auth/reset-password` (link flow) and of
  `POST /api/auth/forget-password`'s response.
* Whether `POST /api/auth/send-verification-email` requires a session.
* Whether the backend sets a **session cookie** and whether it sends
  `Access-Control-Expose-Headers: set-auth-token` for cross-origin requests — both
  decisive for how a website holds its session.
* Whether the backend's Better Auth Apple provider validates a **nonce** on web
  tokens.
* Whether `PATCH /students/me` treats `""` as "clear this field".
* Which of the four preference response shapes the backend actually returns.
* The locale header the i18n plugin reads for `ne` / `en` error messages.
* The backend endpoint the web deletion page calls, and what the confirmation email
  contains.
* Whether any endpoint returns 429 with a `Retry-After` header (the client never
  reads one).

---

## 18. Rules the web build must obey

A checklist of the non-obvious decisions above. Each one exists because the obvious
alternative broke something real.

1. **Nest the social credential.** `{"provider":"google","idToken":{"token":"<jwt>"}}`.
   A bare string token gets a **200** with a redirect payload, not an error.
2. **Reject a redirect payload.** If a session response has `redirect: true` or a
   `url` string, throw — never parse it into a session.
3. **Reject a user with an empty `id`.** It is the only signal that a body described
   no user.
4. **Treat `get-session` 200-with-no-user as a 401.** Tear the session down. Anything
   softer leaves a permanent zombie session.
5. **Prefer the `set-auth-token` header over the body token.** Detect the header
   capture by comparing the stored token before and after the request. (Cross-origin,
   this needs `Access-Control-Expose-Headers`.)
6. **After a password change, resolve the session in six steps** (§3.6), including the
   `get-session` probe. Never assume the change kept the session; never assume it
   ended it.
7. **Sign out locally no matter what the server says.** Wipe everything, with a
   5-second budget on the revoke call, and never cancel that call — it may still land.
8. **Unregister push before dropping the session**, bounded and guarded.
9. **Keep "signed in" and "last reached the server" as separate facts.** A failed
   refresh that is not a 401 must leave the user signed in and merely mark the data
   stale. An offline launch is not a sign-out.
10. **Single-flight the session refresh**, and guard it with a generation counter so a
    late response cannot overwrite a newer sign-out or guest switch.
11. **Trust the resolved session over any persisted token.** Use the token only while
    the session is still unresolved. Reading it unconditionally is what made "Log in"
    unreachable.
12. **Redirect a signed-out user to login from *every* non-auth path**, not just the
    entry points — including whatever screen a 401 just expired under.
13. **Let `/webview` and `/video` through in every auth state**, before any auth
    branch.
14. **Enter login by replacing the history entry, not pushing** — otherwise the login
    view strands itself on top after sign-in.
15. **Never put the email or the OTP in the URL.**
16. **Set the preferences-prompt flag *before* handing the session over**, so the first
    redirect already routes there and Home never flashes.
17. **Don't persist the preferences prompt.** It is "once, after sign-up", not "once
    ever".
18. **An empty preferences save is a skip**, not a `PUT` — the array must be non-empty.
19. **Keep the onboarding flag out of the sign-out wipe.** A returning signed-out user
    must not be dragged through the tour again.
20. **Paint the profile header from the cached session user and treat `GET /students/me`
    as a refresh.** A failed refresh behind visible content keeps the content.
21. **Release the profile header when the profile lands, not when preferences do.**
    They are independent requests; a preferences failure is silent and non-fatal.
22. **Never start a resend cooldown on a failed send.** The user needs to retry
    immediately.
23. **Auto-submit the OTP on completion for sign-up only.** Password reset waits for an
    explicit tap so a mistype is not lost to navigation.
24. **Use one real input with `autocomplete="one-time-code"` behind presentational
    boxes.** N separate inputs fight autofill and make caret/backspace handling
    brittle.
25. **Keep the deletion link pointed at `/delete-account`, never the dashboard root.**
    Both stores depend on it, and the wrong URL still builds and still opens a real
    page.
26. **Delay navigation behind a snackbar by ~1 second.** Firing a message and
    navigating in the same frame loses the message.
27. **A cancelled social sign-in is not an error.** Drop to idle silently.
28. **On Android, some Google "cancellations" are misconfigurations.** The web has no
    equivalent, but the lesson generalises: do not silently swallow an ambiguous
    cancel.
29. **Sign out on 401 only — never on 403.** A 403 means the session is fine and the
    resource is not theirs.
30. **Never sign out on a 401 from a credential endpoint** (`sign-in`, `sign-up`,
    `email-otp`, `forget-password`, `reset-password`) or from a request that carried no
    `Authorization` header.
31. **Do the sign-out work while the confirmation dialog is still up**, with the button
    as a spinner, and close it even if the teardown throws.
32. **Restore the requested path after sign-in.** This is the one place the website
    should *improve* on the app, which discards it — validate `next` against internal
    paths to avoid an open redirect.
