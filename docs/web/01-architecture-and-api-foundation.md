# Architecture & API Foundation

## Scope

This chapter specifies the **transport layer** that every other chapter in
this brief sits on: the base URL and timeouts, how the bearer token is obtained
and stored and exactly when it is written and cleared, the shape of every
request and response envelope, the complete error taxonomy with the exact
user-facing string for each variant, the `Result` / cubit contract that all
feature state machines follow, the full dependency graph of services and state
containers, offline and retry behaviour, and a master index of **every**
endpoint the mobile app calls. It does not specify individual screens or
features — each sibling document in `docs/web/` does that for its own domain —
but every one of them assumes the rules below. Read this first, implement it
once, and every feature doc becomes a description of *which* endpoints to call
and *what* to draw.

Everything here is derived from the Flutter app's source (paths cited in
parentheses are provenance only; the behaviour is restated in full so this file
stands alone). Where the repository does not answer a question it is marked
`UNVERIFIED`.

## Contents

1. [Runtime configuration](#1-runtime-configuration)
2. [The HTTP client](#2-the-http-client)
3. [Auth transport](#3-auth-transport)
4. [Request & response envelope conventions](#4-request--response-envelope-conventions)
5. [The Failure taxonomy](#5-the-failure-taxonomy)
6. [Result&lt;T&gt; and consumption patterns](#6-resultt-and-consumption-patterns)
7. [Cubits, safeEmit, and the web equivalent](#7-cubits-safeemit-and-the-web-equivalent)
8. [Dependency-injection graph](#8-dependency-injection-graph)
9. [Connectivity, retries, caching and what the user sees](#9-connectivity-retries-caching-and-what-the-user-sees)
10. [Error reporting and logging](#10-error-reporting-and-logging)
11. [Master endpoint index](#11-master-endpoint-index)
12. [Backend gaps, traps and rules the web build must obey](#12-backend-gaps-traps-and-rules-the-web-build-must-obey)
13. [Open questions and UNVERIFIED items](#13-open-questions-and-unverified-items)

---

## 1. Runtime configuration

There is exactly one configuration object, initialised once at startup and read
through a static singleton (`lib/config/env/app_config.dart`). It is
**hard-coded** — there is no `.env`, no `--dart-define`, no build flavour. Every
value below is already committed to the repository; nothing is redacted here
because nothing is secret in the repo either.

| Field | Value | Notes |
|---|---|---|
| `baseUrl` | `https://api.coursefisher.com` | No trailing slash. All relative paths in this chapter are appended to it verbatim. |
| `connectTimeout` | `Duration(minutes: 3)` = **180 000 ms** | Time allowed to establish the TCP/TLS connection. |
| `receiveTimeout` | `Duration(minutes: 3)` = **180 000 ms** | Idle gap allowed between received bytes. |
| `sendTimeout` | **not set** (null) | No send timeout is enforced. A stalled upload hangs until the OS gives up. |
| `enableLogging` | `kDebugMode` (true in debug, false in release) | Gates both the HTTP logger and `AppLogger`. |
| `isProduction` | `kReleaseMode` | Currently read by nothing on the request path. |
| `googleServerClientId` | `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com` | Audience the Google ID token must be minted for. |
| `googleIosClientId` | `null` | iOS uses the plist-provided client id. |
| `esewaClientId` | `JB0BBQ4aD0UqIThFJwAKBgAXEUkEGQUBBAwdOgABHD4DChwUAB0R` | eSewa SDK **test** credential, mobile only. The web build needs no equivalent — it ships manual bank-QR checkout, which carries no client credentials at all. See `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §8a. |
| `esewaSecretId` | `BhwIWQQADhIYSxILExMcAgFXFhcOBwAKBgAXEQ==` | Same. |

Access rules in code, worth mirroring on the web so that "config not ready" is
never a crash:

- `AppConfig.init()` must be called before anything reads config. It is the
  **first** statement inside the app's bootstrap, before Firebase, before DI.
- `AppConfig.instance` asserts `_instance != null` with the message
  `AppConfig.init() must be called before use.`
- `AppConfig.maybeInstance` returns null instead of asserting. The logger uses
  this form deliberately (`AppConfig.maybeInstance?.enableLogging ?? false`) so
  that logging during very early startup or in tests is simply *off* rather
  than throwing.

### Dev URL

`docs/student_api.md` and `docs/payment_api_2.md` both document the development
host as **`http://localhost:3000`**. The app's `AppConfig` does **not** contain
it — there is only the production URL. A web build should take the base URL from
an environment variable defaulting to `https://api.coursefisher.com`, with
`http://localhost:3000` as the documented local value.

### Auth mount point

Auth is served by [Better Auth](https://www.better-auth.com/) mounted under
**`/api/auth/*`**. Everything else is rooted directly at the host (`/courses`,
`/students/me`, …) — there is **no `/api` prefix** on the non-auth API
(`lib/core/network/api_endpoints.dart`). This asymmetry is real and must be
reproduced exactly.

---

## 2. The HTTP client

One client instance wraps the whole API surface
(`lib/core/network/api_client.dart`). No feature ever talks to HTTP directly;
each feature has a *service* that calls this client and returns a
`Result<T>` (see §6).

### 2.1 Base request options

```
baseUrl:        https://api.coursefisher.com
connectTimeout: 180000 ms
receiveTimeout: 180000 ms
contentType:    application/json
responseType:   json
validateStatus: 200 ≤ status < 300   (library default — everything else throws)
listFormat:     multi                (library default — see §4.5)
```

`contentType: application/json` is the default for every request; when a body is
`FormData` (multipart upload) the library replaces it with
`multipart/form-data; boundary=…` automatically. The only multipart request in
the app is `POST /transactions/:id/payment-proof`.

### 2.2 Interceptor stack, in order

The order is load-bearing. Reproduce it.

| # | Interceptor | Present when | Responsibility |
|---|---|---|---|
| 1 | **Connectivity guard** | a connectivity service was supplied | Rejects the request *before it leaves the process* if the device is offline. |
| 2 | **Auth interceptor** | a token store was supplied | Attaches `Authorization: Bearer …`, captures `set-auth-token` from responses, detects a dead session on 401. |
| 3 | **Pretty HTTP logger** | `kDebugMode && enableLogging` | `requestHeader: true, requestBody: true, responseHeader: false, responseBody: true, error: true, compact: true, maxWidth: 120`. |
| 4 | **Debug-deck network recorder** | `kDebugMode && DebugTools.enabled` | In-app network inspector. Added last so it records the fully decorated request. Absent from release builds. |

Two consequences of the ordering that the web build must preserve:

- **An offline request never reaches the auth interceptor or the logger.** It is
  rejected at step 1, so no token is read and nothing is logged.
- **A rejection from an `onRequest` hook does not run the later interceptors'
  error hooks.** (The library's `handler.reject(error)` defaults
  `callFollowingErrorInterceptor` to `false`.) So an offline failure, or a
  failure of the token store itself, can never trigger the session-expiry
  teardown in step 2 — which is correct: being offline is not being signed out.

### 2.3 The five request methods

Every method takes a `parser` callback and returns `Result<T>`; none of them
throw.

| Method | Accepts | Notes |
|---|---|---|
| `get(path, {queryParameters, parser, cancelToken})` | query | |
| `post(path, {data, queryParameters, parser, cancelToken})` | body + query | |
| `put(path, {data, parser, cancelToken})` | body | **No query parameter support.** |
| `patch(path, {data, queryParameters, parser, cancelToken})` | body + query | |
| `delete(path, {data, parser, cancelToken})` | body | **No query parameter support.** A body on DELETE is supported but currently unused. |

The single execution path is:

```dart
try {
  final response = await send();
  return Result.success(parser(response.data));
} catch (e) {
  return Result.failure(mapErrorToFailure(e));
}
```

Three properties follow, all deliberate:

1. **The parser runs inside the `try`.** A parse error is therefore not an
   exception the caller has to handle — it becomes a `Failure` exactly like a
   500 would. On the web, wrap deserialisation inside the same try/catch as the
   fetch, never outside it.
2. **Anything at all can be thrown and it still becomes a `Failure`** — HTTP
   errors, JSON shape errors, programming errors.
3. **A parser may throw a `Failure` directly and it passes through untouched**
   (the mapper's first case is `Failure f => f`). This is how
   `GET /api/auth/get-session` turns a 200-with-no-user into an
   *unauthorized* failure rather than a generic one (§3.6).

### 2.4 Cancellation

Cancel tokens are plumbed through every method but are used in exactly one
place: the notifications SSE stream, which cancels its token on disconnect. No
screen cancels a request on unmount — the app instead relies on `safeEmit`
(§7). A web build has a better option (`AbortController`) and should use it, but
must still implement the unmount guard, because a cancel and an unmount are not
the same event.

### 2.5 Timeout summary

| Operation | Bound | Source |
|---|---|---|
| Connect | 180 s | `AppConfig.connectTimeout` |
| Receive (per idle gap) | 180 s | `AppConfig.receiveTimeout` |
| Send | none | not configured |
| SSE receive | **disabled** (`Duration.zero`) | the stream is idle by design between 25 s heartbeats; the app-wide receive timeout would kill it |
| Secure-storage token read | 3 s per attempt, 2 attempts, 150 ms apart | `SecureTokenStorage` |
| Secure-storage user-cache read | 3 s | `SecureAuthUserCache` |
| Secure-storage delete | 3 s | `SecureTokenStorage._delete` |
| Connectivity DNS probe | 2 s | `ConnectivityServiceImpl` |
| Sign-out server revoke | 5 s, then continue regardless | `AuthServiceImpl._revokeTimeout` |
| Native Google sign-out | 5 s, then continue regardless | same |

Three minutes is a very long connect timeout for a browser. It is what the app
ships, and it exists so a slow Nepali mobile connection is not cut off
mid-request. **NOTE (web-side design choice):** a web client should keep the
receive timeout generous but may lower the connect timeout — a browser tab shows
a spinner, and 180 s of spinner reads as a broken page. Whatever you pick, the
timeout must map to the same `timeout` failure variant so the copy stays
consistent.

---

## 3. Auth transport

### 3.1 The credential, and where it comes from

The session credential is an **opaque bearer token string** issued by Better
Auth. It is delivered **two ways on the same response**, and both must be
handled:

1. **The `set-auth-token` response header.** Any response from any endpoint may
   carry it. This is the authoritative copy.
2. **The response body's `token` field**, on the sign-in / sign-up /
   verify-email / change-password responses.

The app prefers the header and falls back to the body. The precise algorithm
(`ApiInterceptor.onResponse` plus `AuthServiceImpl._authenticate`) is:

```
1. read the currently stored token            → tokenBefore
2. send the auth request
3. (interceptor) if the response has a non-empty `set-auth-token` header:
       await store.write(header)
4. on success, read the stored token again    → tokenAfter
5. if tokenAfter != tokenBefore:
       the header was captured — it is authoritative; do nothing more
   else if body.token is non-empty:
       await store.write(body.token)
   else:
       log "No token in <path> body" and carry on
```

Step 5's third branch is *not* always an error: `POST /api/auth/sign-up/email`
legitimately returns `token: null` because email verification is mandatory and
the session is only minted by `POST /api/auth/email-otp/verify-email`.

### 3.2 Where the token is stored

On mobile: the platform keychain / keystore (`flutter_secure_storage`) under the
key **`session_token`**, mirrored in memory (`SecureTokenStorage`). The store
exposes four operations — `read()`, `write(token)`, `clear()`, `clearAll()` —
and has three hardening behaviours worth copying in spirit:

- **Single-flight reads.** At cold start the session bootstrap and the router
  guard both ask for the token in the same instant. Without de-duplication each
  spawned its own platform read, and concurrent first-reads are exactly where
  the plugin flakes: one caller got the token, another got a transient `null`,
  and a signed-in user briefly looked signed out.
- **One retry, 150 ms apart, 3 s deadline each.** A transient `null` here signs
  the user out, so it is worth a second look — but only one, so a genuinely
  broken store still resolves instead of holding the splash screen hostage. A
  missed deadline resolves as "no token", which is recoverable; never leaving
  the splash is not.
- **A stale read never clobbers a fresh write.** If a `write()` or `clear()`
  landed while a read was in flight, the read discards its disk snapshot and
  returns the newer in-memory value.
- **Writes are verified.** After writing, the value is read back and compared;
  a mismatch is logged as `Token write did NOT persist!`.
- **Deletes swallow their errors.** Both `clear()` and `clearAll()` are on the
  sign-out path, where the caller has already decided the session is over. An
  unguarded platform failure used to escape all the way out of sign-out,
  aborting the rest of it — and because the in-memory copy is dropped first,
  leaving the app signed out while the token stayed on disk for the next launch
  to find. It is swallowed instead: this session is genuinely signed out either
  way, and a token that survives on disk is reconciled at next launch by
  `get-session`.

`clear()` removes only `session_token`. `clearAll()` wipes the whole secure
namespace and is what the explicit sign-out path uses.

A second key, **`session_user`**, holds the last resolved profile as JSON
(`SecureAuthUserCache`, 3 s read deadline). Its purpose: the token answers *"is
this device signed in?"* (a local read) while `get-session` answers *"who is
it?"* (a network round-trip that can fail or hang). Caching the profile lets the
app enter the signed-in UI immediately with a real name and avatar and reconcile
afterwards, instead of blocking the splash on a request that may never land. A
corrupt or unreadable cache is treated as "no cached user", never as a launch
failure.

### 3.3 Why the token write is awaited

`ApiInterceptor.onResponse` is declared `async` on a `void` override
specifically so the write can be awaited before the response is handed on. The
comment in the code states the failure mode it prevents, and it is worth
restating because it is silent:

> `TokenStorage.write` sets its in-memory copy synchronously but persists
> asynchronously, so firing this off unawaited leaves every in-process request
> working off the cached value while the encrypted write races login
> navigation — and any error it throws lands in the zone unobserved. The result
> is a session that works perfectly until the process dies, then vanishes:
> signed in warm, signed out cold.

**Web equivalent:** if your token persistence is asynchronous (IndexedDB, a
server round-trip to set a cookie), you must `await` it before you navigate away
from the login screen. If it is synchronous (`document.cookie`,
`localStorage.setItem`) the hazard does not arise.

### 3.4 Attaching the token

On every outgoing request:

```
token = await store.read()
if (token != null && token.isNotEmpty)
    headers['Authorization'] = 'Bearer ' + token
```

There is **no** `Authorization` header when there is no token — the header is
omitted entirely rather than sent empty. This matters for the 401 rule in §3.5
and for the public endpoints in §11.

If the token store *throws* while reading, the request is rejected with a
generic transport error rather than being allowed to hang. This is pinned by a
regression test (`test/interceptor_failure_test.dart`): a token store that
always throws must produce a failed `Result` within 2 seconds, never a request
that never returns. The same test covers a connectivity probe that throws.

### 3.5 401 handling: credential endpoints vs session endpoints

A 401 means one of two completely different things depending on where it came
from, and conflating them signs innocent users out.

The app tears the session down **only** when all three of these hold
(`ApiInterceptor.onError`):

1. `status == 401` — **and not 403.** A 401 means the token itself was rejected
   ("we don't know who you are"), which is a dead session. A 403 means the token
   was accepted and the *user* lacks permission for that particular resource — a
   paid section, an instructor-only route. Signing out on 403 logs a perfectly
   valid session out for browsing to a page they simply are not entitled to.
2. The request **actually carried** an `Authorization` header. Only a token we
   sent can be rejected; an anonymous request that 401s says nothing about the
   stored session.
3. The path is **not a credential endpoint.**

**Credential endpoints** are those where a 401 is an answer about the
*submitted credentials* — wrong password, unverified email, bad OTP — not about
the stored session. Signing the user out on these would be nonsense (they are
not signed in) and would wipe the token of whoever *is*. The test is a
substring match on the request path:

| Matched substring | Covers |
|---|---|
| `/api/auth/sign-in` | `/api/auth/sign-in/email`, `/api/auth/sign-in/social` |
| `/api/auth/sign-up` | `/api/auth/sign-up/email` |
| `/api/auth/email-otp` | all four OTP routes (request-password-reset, reset-password, send-verification-otp, verify-email) |
| `/api/auth/forget-password` | link-based reset request |
| `/api/auth/reset-password` | link-based reset completion |

Paths **not** on that list, where a 401 therefore *does* end the session:

- `/api/auth/get-session` — though in practice it answers 200 with a null body
  instead (§3.6).
- `/api/auth/sign-out` — harmless, the session is ending anyway.
- `/api/auth/change-password` — a 401 here means the stored token is dead, which
  is correct to act on. (A *wrong current password* comes back as 400, not 401.)
- `/api/auth/send-verification-email` — **a trap.** This is called with no
  session in hand from the sign-up flow, so a 401 from it would sign out whoever
  is signed in. Verify the status the backend actually returns before relying on
  it; treat it as a credential endpoint on the web.
- every business endpoint (`/courses`, `/students/me`, `/wishlists`, …).

When the teardown fires it is **fire-and-forget**: the error still propagates to
the caller as an ordinary `unauthorized` failure, while the session teardown
happens alongside it. The caller does not wait for, or know about, the teardown.

The teardown itself (`AuthCubit.onSessionExpired`) does, in order:

1. Return immediately if already unauthenticated (idempotent).
2. Increment a **session generation** counter, so any `get-session` response
   still in flight from the old session is discarded when it lands.
3. Emit `status: unauthenticated, user: null, sync: idle`.
4. Clear the cached user (`session_user`).
5. Clear the token — **with no server call**, because the token is already
   rejected and POSTing sign-out with it would just fail. The native Google
   session is dropped too, otherwise the next sign-in silently reuses the
   account whose session just died.

The router then moves the user to `/login` (§3.9).

### 3.6 `GET /api/auth/get-session` returns 200 with a null body

This is the single most important transport quirk in the app. Better Auth
returns `{ session, user }` — **or HTTP 200 with a null/empty body** when the
bearer token maps to no session. It does **not** 401 here. An empty 200 is
therefore the *only* signal that a stored token is dead.

The parser handles it by throwing a `Failure` directly:

```dart
parser: (json) {
  if (json is! Map<String, dynamic> || json['user'] == null) {
    throw const Failure.unauthorized('No active session.');
  }
  return AuthUser.fromJson(json['user'] as Map<String, dynamic>);
}
```

It must be an **unauthorized** failure and not a generic one. A generic failure
is treated by the session cubit as a flaky-network blip, which leaves the user in
a signed-in shell backed by a token the server has already forgotten,
permanently.

### 3.7 When the token is written and cleared — the complete list

**Written:**

| Trigger | Source of value |
|---|---|
| Any response carrying a non-empty `set-auth-token` header | the header |
| `POST /api/auth/sign-in/email` success, if no header was captured | `body.token` |
| `POST /api/auth/sign-in/social` success (Google or Apple), if no header | `body.token` |
| `POST /api/auth/sign-up/email` success | usually nothing — `token` is `null` by design |
| `POST /api/auth/email-otp/verify-email` success | header or `body.token` |
| `POST /api/auth/change-password` success | header, else `body.token` |

**Cleared:**

| Trigger | Which clear | Server call? |
|---|---|---|
| Explicit sign-out | `clearAll()` (whole secure namespace) | yes — `POST /api/auth/sign-out`, 5 s budget, result ignored |
| A 401 on a non-credential endpoint with a token attached | `clear()` | no |
| `get-session` answering with no user | `clear()` | no |
| Session bootstrap throwing | `clear()` | no |
| `refreshSession()` finding the stored token empty while status is not `guest` | (nothing to clear; cached user is cleared) | no |

Sign-out ordering detail: the server revoke is attempted **first** with a 5 s
budget and its result is ignored; the request is *not* cancelled on timeout
because it may still land and revoke the session — the app just stops waiting.
Then the native Google session is dropped (also 5 s, errors swallowed), then all
local storage is wiped. The user ends up fully signed out even if every network
call failed.

### 3.8 The session state machine

The app-wide session is one singleton state container (`AuthCubit`,
`lib/feature/auth/cubit/`) holding three fields:

```
status : unknown | authenticated | unauthenticated | guest
user   : AuthUser?          (may be a cached copy)
sync   : idle | refreshing | stale | fresh
```

`status` and `sync` are deliberately separate. Whether we are signed in, and
whether we last managed to reach `get-session`, are different facts; collapsing
them is what makes an offline launch look like a sign-out.

| `sync` | Meaning |
|---|---|
| `idle` | No refresh attempted — signed out, or browsing as a guest. |
| `refreshing` | A `get-session` call is in flight. |
| `stale` | The user on screen came from cache or an earlier fetch, and the most recent refresh failed for a reason that does *not* imply the session is dead (offline, timeout, 5xx). **The user stays signed in.** The UI may show a subtle "showing offline data" affordance. Never gate access on this. |
| `fresh` | The server confirmed the user on the last refresh. |

Derived predicates the UI uses:

- `isResolved` = `status != unknown` — the splash screen waits on this.
- `isAuthenticated` = `status == authenticated`.
- `isGuest` = `status == guest` — browsing without an account; login is optional.
- `isStale` = authenticated && `sync == stale`.
- `isAwaitingProfile` = authenticated && `user == null` → **show skeletons, not
  an empty state**, because a user *is* on the way.

`AuthStatus.unknown` is the pre-bootstrap state and never reappears once
resolved.

**Bootstrap** (runs during DI setup, before the first frame):

```
token = await store.read()
if (token is null or empty):
    clear cached user
    emit (unauthenticated, sync: idle)
    return                              # get-session is NOT called
cachedUser = await userCache.read()
emit (authenticated, user: cachedUser, sync: refreshing)   # optimistic
await refreshSession()
```

If bootstrap throws anywhere, it resolves as **signed out everywhere**: emit
`unauthenticated`, then clear the cached user *and* the token. Emitting alone
used to leave the token on disk while the router read that token to decide who
may be in the app — so the app let the user in while every login-gated screen
showed its signed-out gate, and the login screen itself bounced back to home.

**`refreshSession()`** is single-flight: concurrent callers join the in-flight
future rather than starting a second request.

```
token = await store.read()
if (token is null or empty):
    if (status != guest):
        sessionGeneration++
        emit (unauthenticated, sync: idle); clear cached user
    return
if (sync != refreshing): emit (sync: refreshing)
generation = sessionGeneration
result = await GET /api/auth/get-session
if (generation != sessionGeneration): discard the result entirely
switch (result):
  success(user)        -> write user to cache; emit (authenticated, user, sync: fresh)
  failure(unauthorized)-> onSessionExpired()          # see §3.5
  failure(anything)    -> emit (sync: stale)          # stay signed in
```

`refreshSession()` is called on: bootstrap, app-root mount (which is
foreground-resume revalidation — a session can die while backgrounded), and
after `onAuthenticated`. It is deliberately **not** called again from the root
widget at launch: the bootstrap already does it, and calling both raced — the
root one started while the token read was still in flight, and bootstrap then
joined the request it had started instead of making its own.

**`onAuthenticated(user)`** (called by the login / signup / OTP screens on
success): write the user to cache, emit `(authenticated, user, refreshing)`,
then `refreshSession()`.

**`continueAsGuest()`**: increment the generation, emit
`(guest, user: null, idle)`. Nothing is stored — guest mode is in-memory only
and does not survive a reload. **NOTE (web-side design choice):** on the web a
reload is cheap and frequent, so a guest who reloads would be bounced into the
onboarding/login flow. Persist a `guest` flag in `localStorage` if you want
guest browsing to survive a refresh.

**`signOut()`**: increment the generation, run the service sign-out (§3.7),
clear the cached user, emit `(unauthenticated, user: null, idle)`.

### 3.9 The route guard

The app's guard re-runs on every session change (plus two persisted gates:
onboarding-completed and a one-shot "show the preferences onboarding" flag). Its
decision function is pure and is the behaviour a web router must reproduce
(`AppRouter.resolveRedirect`):

```
onSplash     = location == '/'
onOnboarding = location == '/onboarding'
onAuthFlow   = location ∈ { '/login', '/signup', '/forgot-password',
                            '/verify-otp', '/reset-password' }

1. if (!onboardingFlagLoaded)      -> stay on '/' ; redirect everything else to '/'
2. if (location is the in-app browser or the video player) -> allow, in every
      auth state (a signed-out user opens the browser from Login; free-preview
      lectures must play for guests)
3. if (isGuest)                    -> redirect '/' and '/onboarding' to '/home';
                                      allow everything else
4. signedIn = sessionResolved ? isAuthenticated : hasStoredToken
5. if (signedIn):
       if (preferencesPending && location != '/preferences')
           -> '/preferences?onboarding=true'
       if (onSplash || onOnboarding || onAuthFlow) -> '/home'
       else -> allow
6. if (!onboardingCompleted)       -> '/onboarding' (allow if already there)
7. otherwise                       -> allow if onAuthFlow, else '/login'
```

Line 4 is the subtle one and was a real bug. The stored token is trusted **only
until the session container has answered** — during the launch path it is the
only signal available, and using it is what keeps a returning user off a flash of
the login screen. The moment the session resolves, it becomes the only signal
that counts. Reading the token unconditionally meant that any drift between the
two (a token still on disk after a sign-out whose delete failed) put the app in a
state where every tab showed the "Log in" gate but `/login` itself redirected
back to `/home` — tapping **Log in** could never reach the login screen.

Line 7's "anywhere else → `/login`" is also deliberate and covers more than the
splash: it covers **every in-app screen the user can be sitting on when the
session ends** — the profile tab they just logged out from, or whatever screen a
401 expired the session under. Returning `null` there left the user parked
inside the tab shell staring at a login gate the guard was supposed to have moved
them past. Guests never reach line 7 (they return at line 3), so this cannot
strand someone who deliberately chose to browse without an account.

### 3.10 NOTE — the web build's own auth-transport decision

**This subsection is a web-side design choice, not app behaviour.** The app
stores a bearer token in the OS keychain and attaches it as a header. A browser
has no keychain, and the two realistic options differ in ways that matter:

| Option | How it works | Pros | Cons |
|---|---|---|---|
| **A. httpOnly cookie via your own server route** (recommended) | Your web app proxies the auth calls through a small server route (e.g. `/api/session`). The route calls Better Auth, reads `set-auth-token`, and sets it as an `HttpOnly; Secure; SameSite=Lax` cookie. Subsequent API calls go through the same server, which reads the cookie and adds `Authorization: Bearer …`. | The token is unreachable from JavaScript, so an XSS bug cannot exfiltrate a session. Works with SSR. | Needs a server component. Every API call is proxied, adding a hop. |
| **B. `localStorage` + `Authorization` header from the browser** | Mirror the mobile app exactly: read `set-auth-token`, put it in `localStorage`, attach it as a header from client code. | Simplest; identical to the app; no server needed; direct to `api.coursefisher.com`. | Any XSS reads the token. Requires CORS to expose `set-auth-token` (see below). Not available during SSR. |

If you choose **B**, note a hard requirement: a browser can only read a
non-safelisted response header if the server sends
`Access-Control-Expose-Headers: set-auth-token`. **`UNVERIFIED`** — whether
`api.coursefisher.com` does this is not observable from this repository, and the
mobile app never needed it. Confirm before building on option B. Better Auth also
sets its own session cookie; if that cookie is usable cross-site it may make the
whole question moot, which is again `UNVERIFIED`.

Whichever you choose, the rules from §3.5–§3.7 are **not** optional:

- A 401 from a credential endpoint must never sign the user out.
- A 403 must never sign the user out.
- A 401 on a request that carried no credential must never sign the user out.
- `get-session` answering 200-with-no-user **is** a dead session.
- A network or 5xx failure of `get-session` must leave the user signed in and
  mark the profile stale.

---

## 4. Request & response envelope conventions

### 4.1 Pagination

Documented contract (`docs/student_api.md` §2): list endpoints accept

| Param | Type | Default | Bounds |
|---|---|---|---|
| `page` | integer | `1` | min `1` |
| `limit` | integer | `10` | max `100` — above it the server answers `400` |

and return

```json
{
  "data": [ /* items */ ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

**There is no `total` and no `pageCount`.** You cannot render "page 3 of 12" or a
numeric pager anywhere in this product. Pagination is strictly forward: request
`page + 1` while `hasMore` is true. Build infinite scroll or a "Load more"
button, never a page-number strip.

Client-side page sizes actually sent by the app — these are the real defaults a
web build should match unless it has a reason not to:

| Call | `limit` | `page` |
|---|---|---|
| `GET /courses` (popular rail) | `10` (plus `sortBy=popular`) | not sent |
| `GET /courses` (featured rail) | `20` | not sent |
| `GET /courses` (search / browse) | `10` | `1` |
| `GET /courses/:id/sections` | `10` | `1` |
| `GET /sections/:id/lessons` | `10` | `1` |
| `GET /courses/:id/reviews` | `10` | `1` |
| `GET /courses/:id/chat/messages` | `30` | `1` |
| `GET /courses/:id/chat/members` | `50` | `1` |
| `GET /courses/:id/forum/threads` | `15` | `1` |
| `GET /enrollments/history` | `20` | `1` |
| `GET /wishlists` | `20` | `1` |
| `GET /notifications` | `20` | `1` |
| `GET /advertisements` | `100`, clamped to `1..100`, `page` clamped to `>= 1`, at most **3 pages** | `1..3` |
| `GET /refunds` | `100` (one page is the whole history) | not sent |

### 4.2 List-vs-envelope tolerance

Some endpoints return the paginated envelope, some return a bare JSON array, and
the API is not consistent about which. Every list parse in the app goes through
one tolerant helper (`lib/core/network/json_list_parser.dart`):

```dart
List<T> parseJsonList<T>(dynamic json, T Function(Map<String, dynamic>) fromJson) {
  final list = json is List
      ? json
      : (json is Map<String, dynamic> ? json['data'] as List<dynamic>? : null)
        ?? const [];
  return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
}
```

Semantics to reproduce exactly:

- A bare array → used as-is.
- An object with `data` as an array → that array.
- An object without `data`, or `data` that is not an array, or any other JSON
  type (including `null`) → **empty list, not an error.** An empty section, not
  a failed one.
- A row that is not an object throws, which the client turns into a `Failure`
  for the whole call. (One list — advertisements — hardens against this; see
  §4.4.)

Known shapes, verified from the code and docs:

| Endpoint | Shape |
|---|---|
| `GET /courses` | envelope `{ data, page, limit, hasMore }` |
| `GET /courses/recommended` | **bare array**, not paginated, up to 10 items |
| `GET /banners`, `GET /categories` | envelope |
| `GET /advertisements` | envelope, **no `total`** |
| `GET /transactions`, `GET /refunds` | envelope or bare array — both tolerated |
| `GET /notifications` | envelope with paging at the top level, or the older `{ data, meta: { page, limit, … } }` nesting, or a bare array — all three tolerated |

### 4.3 Single-object envelope tolerance

Write endpoints are equally inconsistent, so several parsers unwrap defensively
before deserialising. Accept **all** of these for the same logical object:

| Endpoint(s) | Unwraps |
|---|---|
| `POST`/`PATCH /courses/:id/reviews[/:id]` | `data` → `review` → the body itself |
| `POST`/`PATCH` chat messages, forum threads & posts | `data` → the body itself |
| `POST /courses/:cid/modules/:mid/respond` | `data` → the body itself |
| `GET /advertisements/:id` | `data` → the body itself (bare today) |
| `GET /transactions/:id` | `data` → the body itself |
| `POST /transactions/:id/payment-proof`, `GET /transactions/:id` (manual path) | `transaction` → the body itself |
| `POST`/`GET /refunds/:id` | `data` → `refund` → the body itself |
| `POST /payments/:provider/initiate` | `payment` → the body itself (eSewa retry only — **out of scope for the web build**) |

Ad-hoc scalar shapes that are also tolerated:

- `GET /courses/:id/chat/unread` — **undocumented shape.** Accepts a bare
  number, `{ count }`, `{ unread }`, `{ unreadCount }`, or `{ meta: { total } }`.
  Anything else reads as `0`.
- `GET /notifications/unread` — reads `unreadCount` as a number; anything else
  reads as `0`.
- `GET /students/me/preferences` — accepts a bare `[1, 4]`, a
  `{ "categoryIds": [1, 4] }` wrapper, a `{ "data": [...] }` wrapper, or a list
  of category objects `[{ "id": 1 }, …]`. Non-integer entries are dropped.

### 4.4 Row-level resilience

One list in the app parses each row in isolation so that a single bad row costs
that row and not the page (`AdvertisementPage`). Both guards there matter and
neither subsumes the other: a type check catches a row that is not an object at
all, and a try/catch catches a row that is one but holds a surprise (a
non-string key, a field the parser cannot coerce). Without the second, one odd
row made the whole call fail and the entire ad inventory vanished.

**Rule for the web build:** apply per-row resilience to any list where a partial
render is better than none — ads, notifications, reviews, course rails. Do *not*
apply it to a single-object fetch, where a missing object genuinely is a failure.

### 4.5 Query-parameter encoding

- Repeatable parameters are encoded **`multi`** style — one key per value:
  `?type=enrollment&type=announcement`. The notifications filter relies on this.
- A parameter whose value is `null` is **omitted entirely**, never sent as an
  empty string. This matters: `?screen=` with no value is a filter for the empty
  string and matches nothing; `?search=` likewise.
- Booleans are sent as the bare literals `true` / `false`.
- The app trims user-entered search text and omits it if it trims to empty.
- A path parameter that can contain URL-unsafe characters is percent-encoded —
  the only such case is `DELETE /notifications/device-tokens/:token`, where the
  FCM token is encoded as a single path component.

### 4.6 Identifier types

| Entity | Id type | Notes |
|---|---|---|
| Course, category, banner, section, lesson, module, bundle, review, resource, announcement, enrollment, transaction, refund, wishlist entry, notification, advertisement, quiz, question, answer, chat message, forum thread, forum post, class session | **integer** | Parsed as `int` and interpolated into paths directly. |
| User / student / instructor / teacher | **string** | e.g. `"usr_abc123"`. The session user's `id` is read with `json['id']?.toString()`, so it tolerates a numeric id too. |
| Certificate | **string UID** | `GET /certificates/verify/:uid`. |
| Payment provider reference | **string** | e.g. `"ESEWA-3300-9f3ac1b2"`. eSewa only — a `manual` order has none. |
| Module offer choice | **string** | `choiceId` in the offer-response body. |
| Device token | **string** | Percent-encoded in the path. |

Course ids are parsed from route path parameters with a tolerant integer parse;
a non-numeric id renders a "Not found" screen (app bar title `Not found`, body
text `Page not found`) rather than firing a request.

### 4.7 Dates, money and enums

- **Dates** are ISO-8601 UTC strings: `"2026-05-12T09:30:00.000Z"`. Fields seen:
  `createdAt`, `updatedAt` / `lastUpdated`, `discountEndsAt` / `saleEndsAt` /
  `discountExpiresAt`, `reviewedAt`, `purchasedAt`, `startTime`, `endTime`.
- **Class times** (`startHour` / `endHour`, aliases `start_hour` / `end_hour` /
  `startTime` / `endTime`) are *not* strictly typed: the parser accepts
  `"06:00"`, `"06:00:00"`, `"6:00 AM"`, a bare hour (`6`), or a full ISO
  timestamp. Anything unreadable hides the row rather than rendering junk.
- **Money** is a **decimal string**, not a number: `"1500.00"`, `"999.00"`, or
  `null` for a free course. Parse it as a decimal string and never as a float for
  display. Prices render as `Rs.` amounts.
- **Signed URL expiries** are Unix epoch **seconds** as a number
  (`"expiresAt": 1751520000`).
- **Enum wire values** are lowercase snake/kebab-free single words unless noted.
  The full set relevant to transport:
  - `level`: `beginner` | `intermediate` | `advanced`
  - `type` (course): `online` | `offline` | `private`
  - `sortBy`: `newest` | `popular` | `trending`
  - transaction `status`: `pending` | `completed` | `failed` | `refunded`
  - enrollment `status`: `active` | `completed` | `cancelled` | `refunded`
  - enrollment `accessType`: `free` | `partial` | `full`
  - enrollment intent `mode`: `free` | `full` (default `full`)
  - payment `provider`: **`manual`** (what the website sends — manual bank-QR is
    the web build's only checkout), `esewa_sdk` (what the mobile app sends for
    its eSewa path), `esewa` (the documented hosted-web-form token, out of
    scope). See the payments chapter §2 and §8.
  - device `platform`: `ios` | `android` | `web` (anything that is not iOS or
    Android registers as `web` — a browser client sends `web`)
  - notification types: `announcement`, `review`, `enrollment`,
    `course_published`, `course_unpublished`, `course_completed`,
    `transaction_initiated`, `transaction_completed`, `welcome`,
    `instructor_application`, `instructor_approved`, `certificate_issued`,
    `quiz_passed`, `qa_question`, `qa_answer`
  - OTP `type` for `send-verification-otp`: `email-verification`
  - social `provider`: `google` | `apple` (also `facebook` per the docs, unused)
  - `accountType` on sign-up: always `student` from this client

### 4.8 Error body shape

```json
{
  "statusCode": 404,
  "message": "Course not found",
  "error": "Not Found"
}
```

Documented status meanings (`docs/student_api.md` §2):

| Status | Meaning |
|---|---|
| `400` | Validation failed / bad input |
| `401` | Missing or invalid session token |
| `403` | Authenticated but not allowed (e.g. not enrolled) |
| `404` | Resource not found |
| `409` | Conflict (e.g. duplicate enrollment / review) |
| `429` | Rate limited (throttled endpoints) |

**Request bodies are validated strictly — unknown fields are rejected.** Never
send a field the endpoint does not document. This is why every request builder in
the app omits null optionals rather than sending them as `null`.

Some 4xx bodies also carry a **`code`** string (e.g. `EMAIL_NOT_VERIFIED`,
`INVALID_OTP`, `OTP_EXPIRED`, `TOO_MANY_ATTEMPTS`). The client preserves it so
callers can branch on it; see §5.2.

---

## 5. The Failure taxonomy

Everything that can go wrong is normalised into exactly **nine** variants before
it reaches any screen (`lib/core/error/failure.dart`). No screen ever sees an
HTTP status, a socket error or a JSON exception. Reproduce this taxonomy
verbatim — the copy, the icons, the titles and the retry rule are all keyed off
it, and every feature doc in this set assumes it exists.

### 5.1 The nine variants

| Variant | Payload | Default `displayMessage` (used when `message` is null) |
|---|---|---|
| `network` | `message?` | `No internet connection. Please check your network.` |
| `timeout` | `message?` | `The request timed out. Please try again.` |
| `server` | `statusCode` (int, required), `message` (String, **required**), `code?` | the `message` itself — never a default |
| `validation` | `errors` (`Map<String, List<String>>`, required), `message?` | `Please correct the highlighted fields.` |
| `unauthorized` | `message?` | `Your session has expired. Please sign in again.` |
| `notFound` | `message?` | `We couldn't find what you were looking for.` |
| `cancelled` | `message?` | `Request cancelled.` |
| `cache` | `message?` | `Couldn't read locally stored data.` |
| `unknown` | `message?` | `Something went wrong. Please try again.` |

### 5.2 What maps to what

Single mapping boundary (`lib/core/network/failure_mapper.dart`). The order of
these cases is the order they are tested in.

| Thrown thing | Becomes |
|---|---|
| A `Failure` (thrown directly by a parser) | **itself, untouched** |
| HTTP error, `connectionTimeout` | `timeout()` |
| HTTP error, `sendTimeout` | `timeout()` (unreachable in practice — no send timeout is configured) |
| HTTP error, `receiveTimeout` | `timeout()` |
| HTTP error, `transformTimeout` | `timeout()` |
| HTTP error, `cancel` | `cancelled()` |
| HTTP error, `connectionError` (socket errors, DNS failure, **and the offline guard's own rejection**) | `network()` — with **no** message, so the default copy is used |
| HTTP error, `badCertificate` | `network('Invalid server certificate.')` |
| HTTP error, `badResponse` (any status outside 200–299) | see the status table below |
| HTTP error, `unknown` (any other transport failure, including a throwing token store) | `unknown(<transport message, often null>)` |
| A parse exception | `unknown(<its message>)`, default text `Failed to parse data.` |
| A cache exception | `cache(<its message>)`, default text `A local storage error occurred.` |
| A precondition exception | `unknown(<its message>)` |
| Anything else | `unknown(error.toString())` |

Status-code mapping for a `badResponse`:

| Status | Becomes |
|---|---|
| `401` | `unauthorized(message)` |
| `403` **with** a `code` field in the body | `server(statusCode: 403, message, code)` — so callers can branch on e.g. `EMAIL_NOT_VERIFIED` |
| `403` **without** a `code` | `unauthorized(message)` |
| `404` | `notFound(message)` |
| `422` | `validation(errors: <extracted>, message)` |
| anything else (incl. `400`, `409`, `429`, `5xx`) | `server(statusCode, message, code)` |

`message` extraction, in order: `data['message']`, then `data['error']`, then
`data['detail']` — the first one that is a non-empty string wins. If none is,
the message becomes **`Request failed (<status>).`** — and if there is no
response object at all the status reads `0`, producing the literal string
`Request failed (0).`

`code` extraction: `data['code']?.toString()` when the body is a JSON object.

Field-error extraction for `422` normalises both common server shapes:

```json
{ "errors": { "email": ["is invalid"] } }     →  { "email": ["is invalid"] }
{ "errors": { "email": "is invalid" } }       →  { "email": ["is invalid"] }
```

Anything else under `errors` is stringified into a single-element list. If
`errors` is absent, the map is empty and the failure still carries its message.

> **Note the gap:** `400` and `409` both land in `server`, not `validation`. The
> OTP flows return `400` with a `code`, and a duplicate review returns
> `400`/`409` — so form screens must read `code` off a `server` failure, not
> expect `validation`. Only a literal `422` produces field errors.

### 5.3 Presentation: icon, title, retryability

Each variant maps to a fixed icon and title (`lib/core/extensions/failure_extension.dart`).
Use these for a consistent error surface; substitute your own icon set.

| Variant | Title | Icon (Material) | `isRetryable` |
|---|---|---|---|
| `network` | `No connection` | `wifi_off_rounded` | **true** |
| `timeout` | `Timed out` | `timer_off_rounded` | **true** |
| `unauthorized` | `Session expired` | `lock_outline_rounded` | false |
| `notFound` | `Not found` | `search_off_rounded` | false |
| `validation` | `Check your input` | `rule_rounded` | false |
| `cache` | `Storage error` | `sd_card_alert_outlined` | false |
| `cancelled` | `Cancelled` | `cancel_outlined` | false |
| `server` | `Server error` | `error_outline_rounded` | **only when `statusCode >= 500`** |
| `unknown` | `Something went wrong` | `error_outline_rounded` | **true** |

`isRetryable` decides whether a **Try again** button is offered by default. A
409 duplicate or a 404 gets no retry button; a 503 does. Note that `unknown` is
retryable — which includes parse errors, on the theory that a malformed response
may be transient.

A `validation` failure also exposes a per-field lookup: the **first** error
string for a given field name, or null. That is what form fields bind their
inline error text to.

### 5.4 The message constants

A separate, small set of reusable copy (`lib/config/utils/constants/app_messages.dart`):

| Constant | Exact string |
|---|---|
| `genericError` | `Something went wrong. Please try again.` |
| `noInternet` | `No internet connection. Please check your network.` |
| `noData` | `No data available.` |
| `sessionExpired` | `Your session has expired. Please sign in again.` |

Three of the four duplicate the `Failure` defaults exactly, by design — the
strings must stay identical whether they come from a mapped failure or from a
hard-coded empty state. `noData` has no `Failure` counterpart and is the generic
empty-state line.

Other exact strings produced by the transport and auth layers:

| String | When |
|---|---|
| `No internet connection.` | the offline guard's internal message — **discarded**, the user sees the `network` default instead |
| `Invalid server certificate.` | TLS validation failure |
| `No active session.` | `get-session` answered 200 with no user |
| `The sign-out request timed out.` | server revoke exceeded 5 s |
| `Google sign-in was cancelled.` | native picker dismissed |
| `Apple sign-in was cancelled.` | native sheet dismissed |
| `The server started a browser OAuth redirect instead of returning a session.` | a social sign-in answered `{ url, redirect: true }` |
| `The response contained no user.` | an auth response parsed to a user with an empty id |
| `No transaction found for this course.` | `GET /transactions?courseId=` returned nothing |
| `Failed to parse data.` | default parse-exception text |
| `A local storage error occurred.` | default cache-exception text |

### 5.5 The three error surfaces

Every failure is shown through one of exactly three components. Match the
behaviour, not necessarily the pixels.

**Full-screen error** (`AppErrorView`) — used when the whole screen has no data:

- Failure icon at 56 px in the theme's error colour.
- Failure **title** in the large-title style, centred.
- Failure **`displayMessage`** in body style, muted colour, centred.
- A filled **`Try again`** button with a refresh icon, shown when a retry
  handler is supplied.
- Padding: 24 px all round.
- Crucially it **scrolls to fill its viewport**, so the screen's pull-to-refresh
  still answers a drag while the error is showing — which is precisely when a
  user reaches for it. On the web the equivalent is: do not `overflow: hidden`
  your error state, and keep whatever refresh affordance the page has alive.

**Per-section error** (`SectionErrorView`) — used when one section of a screen
failed and the rest is fine:

- A bordered card (1 px outline-variant border, 4 px radius, 16 px padding, a
  faintly raised surface colour).
- Failure icon at 28 px in the error colour.
- Failure `displayMessage` in body style, muted, centred.
- A text **`Try again`** button with an 18 px refresh icon.
- Never takes over the page.

**Transient error** — a floating snackbar carrying `displayMessage` on the
theme's error background, 4 s default duration. There is also a variant that
shows the message, waits 1 s so it can be read, and *then* navigates — use it
instead of firing a snackbar and navigating in the same frame, otherwise the
message is lost behind the new screen.

And one non-error surface that belongs here because it replaces a 401:

**Login gate** (`LoginRequiredView`) — shown to guests on login-only surfaces
(My Learning, Wishlist, Profile) *instead of* letting the request 401:

- Lock icon, default title **`Sign in to continue`**, a per-surface message, and
  a **`Log in`** button.
- The button **replaces** the navigation stack rather than pushing login on top,
  because the auth flow is redirect-driven: pushing login onto the shell leaves
  it stranded on top after sign-in.

For a login-only *action* taken by a guest (tapping a wishlist heart), the app
shows a snackbar — default copy **`Log in to continue`** — then routes to login
after 1 s.

---

## 6. `Result<T>` and consumption patterns

Every service method returns `Result<T>`, a closed two-case union
(`lib/core/utils/result.dart`). **No service throws.**

```
Result<T> = Success<T>(T data) | ResultFailure<T>(Failure failure)
```

API surface:

| Member | Behaviour |
|---|---|
| `isSuccess` / `isFailure` | booleans |
| `dataOrNull` | the value, or `null` on failure |
| `when({success, failure})` | exhaustive fold to a single value |
| pattern matching | `switch (result) { case Success(:final data): … case ResultFailure(:final failure): … }` |

Three consumption patterns appear throughout the app; a web build should adopt
the same three so error handling is uniform:

**1. Fold straight into state** — the common case:

```dart
final result = await _service.fetchWishlist();
safeEmit(result.when(
  success: (items)   => state.copyWith(status: success, items: items),
  failure: (failure) => state.copyWith(status: failure_, failure: failure),
));
```

**2. Keep the `Result` itself in state, per section.** A screen whose sections
can fail independently stores one `Result` per section rather than one status for
the screen. The Home dashboard does exactly this: banners, categories, featured,
recommended and popular are five concurrent requests, each landing as its own
`Result`, each with its own retry. One failing section shows a
`SectionErrorView`; the rest of the page renders normally. **This is the pattern
to copy for any dashboard.** The five calls are started together and awaited in
sequence, so they run concurrently, and one emit publishes all five results.

**3. Match on the failure variant to branch.** Only two places need this, both
in the session layer: `ResultFailure(failure: UnauthorizedFailure())` means the
session is dead, and every other failure means "keep the user signed in and mark
the profile stale".

A pattern worth calling out because it is a **transport-level workaround, not a
feature**: two methods fetch a *list* and then pick from it in memory because
there is no endpoint for the single thing they want.

- `GET /transactions?courseId=<id>` returns every order for a course; the client
  picks one — a **settled** order beats an in-flight one, and among equals the
  most recent wins (by `createdAt`, falling back to descending `id`). If nothing
  matches, the client synthesises `notFound('No transaction found for this
  course.')`.
- `GET /refunds?limit=100` returns the caller's whole refund history; the client
  picks the newest refund whose `transactionId` matches.

Neither is a preference. Reproduce them until the backend grows the endpoints
(§12).

---

## 7. Cubits, `safeEmit`, and the web equivalent

Every state container in the app extends one base class whose entire purpose is a
single guard (`lib/core/base/app_cubit.dart`):

```dart
void safeEmit(State state) {
  if (!isClosed) emit(state);
}
```

The rule is: **call it after every `await`, immediately before emitting.** The
hazard it prevents is the classic one — a container that awaits a network call
and then emits can be disposed mid-flight (the user navigated away while the
request was in flight), and emitting after disposal throws, which then surfaces
as an "uncaught error" report for an ordinary user action.

It is race-free rather than merely "usually works" because Dart is
single-threaded: the `isClosed` check and the `emit` it guards run as one
uninterruptible step with no `await` between them.

**Web equivalent — required, not optional.** In React the identical hazard is
setting state after unmount; in any framework it is writing to a store whose
owner is gone. Implement one of:

- An `AbortController` per screen, aborted on unmount, with the fetch's
  rejection swallowed when `signal.aborted`.
- A mounted flag (`isMounted.current`) checked immediately before every state
  write that follows an `await`.
- A per-request generation counter checked before the write — this additionally
  solves the *stale response* problem, which the app also has and solves the same
  way (the session container's generation counter, §3.8: a `get-session` response
  that lands after the session changed is discarded outright).

Prefer all three together: abort to stop the work, the mounted flag to stop the
write, the generation counter to stop the *wrong* write.

Other conventions every feature state machine follows, and the web build should
too:

- **State is immutable with a `copyWith`.** A field that must be *cleared* needs
  an explicit flag, because `value ?? this.value` can never set null — the
  session state carries a `clearUser` flag for exactly this reason, and without
  it a signed-out state silently leaked the previous account's name.
- **`ensureLoaded()` vs `load()`.** `ensureLoaded()` is idempotent and safe to
  call from render: it returns immediately if the data is already loaded or a
  load is in flight. `load()` always fetches and is what pull-to-refresh calls.
  The distinction exists because shared singletons are resolved on every shell
  rebuild.
- **A previous *failure* is worth retrying by `ensureLoaded()`.** A network blip
  at launch would otherwise leave stale UI until the user found the right screen
  and pulled to refresh. (One exception: the ad inventory bounds its automatic
  retries at 2, because it is called from render on every course page and an
  unbounded rule turns a down backend into one failed request per screen for the
  whole session.)
- **Singletons must reset on sign-out.** Any shared container holding
  per-account data drops back to its initial state when the session ends, so the
  next account does not inherit the previous one's feed, wishlist or badge count,
  and so a fresh sign-in refetches instead of finding a non-initial status. The
  home dashboard, wishlist and notification containers all do this, driven by
  subscribing to the session stream rather than by anything in the view tree.
- **Session-driven loading, not render-driven.** The wishlist used to load only
  if someone called `ensureLoaded()` from a render pass, which meant the fetch
  happened only if the navigation shell happened to rebuild after sign-in — so on
  the runs where it did not, every heart in the app read "not saved". It now
  subscribes to the session stream *and* fires immediately at construction if a
  session is already live, because the stream only reports *changes* and a lazily
  constructed singleton usually arrives after the change it was waiting for.
- **Optimistic writes roll back.** The wishlist toggle inserts a placeholder row
  with a temporary negative id (`-courseId`), fires the request, then swaps the
  placeholder for the server row on success (so a later delete has a real id) or
  removes it on failure. Copy the shape: optimistic insert → replace with the
  authoritative row → rollback + error snackbar on failure.

---

## 8. Dependency-injection graph

The app uses a service locator with two lifetimes. The distinction maps cleanly
onto web idioms and the *reason* for each choice matters more than the mechanism.

| Lifetime | App mechanism | What it means | Web analogue |
|---|---|---|---|
| **Lazy singleton** | `registerLazySingleton` | One instance for the process, created on first use. Used for anything stateless (services) or anything whose state must be shared app-wide. | Module-level singleton, or a root-level context/store provider. |
| **Factory** | `registerFactory` | A fresh instance per resolution. Used for short-lived, screen-scoped state. | A hook / component-scoped store created on mount. |
| **Parameterised factory** | `registerFactoryParam` | A fresh instance constructed with arguments the caller supplies. | A store factory taking props. |
| **Eager singleton** | `registerSingleton` | Constructed during setup. Only `AppInfo` (version string). | Build-time constant. |

### 8.1 Infrastructure

| Registration | Lifetime | Depends on |
|---|---|---|
| `AppInfo` | eager singleton | — (loaded from the platform package before DI) |
| `ErrorReporter` | lazy singleton | — |
| `ConnectivityService` | lazy singleton | — |
| `TokenStorage` | lazy singleton | platform secure storage |
| `ApiClient` | lazy singleton | `TokenStorage`, `ConnectivityService`, and a session-expiry callback |

The session-expiry callback is wired as `() => locator<AuthCubit>().onSessionExpired()`
and is resolved **lazily inside the closure**, not captured at registration
time. `ApiClient → AuthCubit → AuthService → ApiClient` is a genuine cycle, and
it only stays acyclic because the closure runs long after registration, on a real
401. **Reproduce this deferral** — a web build that constructs its HTTP client
with a direct reference to the auth store will hit the same cycle.

### 8.2 Services (all lazy singletons, all stateless apart from the two noted)

| Service | Constructed with | Endpoints it owns |
|---|---|---|
| `GoogleSignInService` | — | native SDK. **Singleton because the Google SDK allows exactly one `initialize`.** |
| `AppleSignInService` | — | native sheet. Stateless; singleton only to match its neighbour. |
| `AuthService` | `ApiClient`, `TokenStorage`, `GoogleSignInService`, `AppleSignInService` | all `/api/auth/*` |
| `AuthUserCache` | platform secure storage | local only (`session_user`) |
| `AdvertisementService` | `ApiClient` | `/advertisements`, `/advertisements/:id` |
| `HomeService` | `ApiClient` | `/banners`, `/categories`, `/courses`, `/courses/recommended`, `/courses/:id/preview`, `/courses/:id/related`, `/courses/:id/modules`, `/courses/:id/modules/:mid`, `/courses/:id/modules/bundles`, `/courses/:cid/modules/:mid/respond`, `/instructors/:id` |
| `CourseService` | `ApiClient` | `/courses/:id/sections`, `/courses/:cid/sections/:id`, `/sections/:id/lessons`, `/sections/:sid/lessons/:id`, `/courses/:id/reviews[/:id]`, `/courses/:id/announcements`, `/courses/:id/resources` |
| `LearningService` | `ApiClient` | `/enrollments/history` |
| `LearnService` | `ApiClient` | `/courses/:id/modules`, `/courses/:cid/modules/:mid`, `/courses/:cid/modules/:mid/respond`, `/courses/:id/modules/bundles`, `/courses/:id/curriculum`, `/courses/:id/progress`, `/modules/:id/{notes,resources,assignments,announcements,progress/me}`, `/courses/:id/module-assignments/submissions/mine`, `/module-assignments/:id/submissions` |
| `ChatService` | `ApiClient` | `/courses/:id/chat/*` |
| `ForumService` | `ApiClient` | `/courses/:id/forum/threads`, `/forum/threads/:id[/vote|/report|/posts]`, `/forum/posts/:id[/vote|/report]` |
| `EsewaService` | — | native payment sheet (mobile only; **no web counterpart — out of scope**) |
| `PaymentService` | `ApiClient` | `/enrollments/intent`, `/transactions`, `/transactions/:id`, plus the eSewa-only `/payments/:provider/initiate` and `/payments/:provider/status/:ref` |
| `ManualPaymentService` | `ApiClient` | `/settings/payment-qr`, `/transactions/:id/payment-proof`, `/transactions/:id` |
| `RefundService` | `ApiClient` | `/refunds`, `/refunds/:id` |
| `WishlistService` | `ApiClient` | `/wishlists`, `/wishlists/:id` |
| `NotificationService` | `ApiClient` | `/notifications*`, `/notifications/device-tokens[/:token]` |
| `NotificationStreamService` | `ApiClient` | `/notifications/stream` (SSE). **Stateful** — owns the connection. |
| `PushService` | — | FCM registration. **Stateful.** No web counterpart needed unless you add web push. |
| `ProfileService` | `ApiClient` | `/students/me`, `/students/me/preferences` |
| `OnboardingStore` | platform secure storage | local only |

### 8.3 State containers

| Container | Lifetime | Depends on | Why that lifetime |
|---|---|---|---|
| `AuthCubit` | **lazy singleton** | `AuthService`, `AuthUserCache` | the app-wide session source of truth; drives the router |
| `LoginCubit` | factory | `AuthService`, `AuthCubit` | one form per screen |
| `SignupCubit` | factory | `AuthService` | |
| `ForgotPasswordCubit` | factory | `AuthService` | |
| `ChangePasswordCubit` | factory | `AuthService` | |
| `OtpVerificationCubit` | **factory with params** (`email`, `purpose`) | `AuthService`, `AuthCubit` | one OTP screen, parameterised by which flow opened it |
| `ResetPasswordCubit` | **factory with params** (`email`, `otp`) | `AuthService`, `AuthCubit` | carries the verified OTP |
| `OnboardingGate` | lazy singleton | `OnboardingStore` | folded into the router's refresh listenable; loaded at startup so the router can decide before leaving the splash |
| `AdvertisementCubit` | **lazy singleton** | `AdvertisementService` | Home and every course page read the same inventory and do the screen/course matching client-side; one fetch, shared |
| `AdvertisementDetailCubit` | factory | `AdvertisementService` | |
| `HomeCubit` | **lazy singleton** | `HomeService` | the navigation shell hands the same instance to the Home and Explore tabs so `ensureLoaded()` can actually be a no-op. **As a factory this was a bug**: every shell rebuild handed out a fresh initial container, so every auth change and every return from a non-shell route re-ran the whole dashboard fetch and dropped Home back to skeletons while the previous instance leaked |
| `SearchCubit` | factory | `HomeService` | |
| `InstructorCubit` | factory | `HomeService` | |
| `CourseDetailCubit` | factory | `HomeService`, `AuthCubit` | |
| `SectionsCubit` | factory | `CourseService` | |
| `SectionDetailCubit` | factory | `CourseService` | |
| `LessonDetailCubit` | factory | `CourseService` | |
| `ReviewsCubit` | factory | `CourseService` | |
| `WriteReviewCubit` | factory | `CourseService`, `AuthCubit` | needs the signed-in user id to find the caller's own review |
| `AnnouncementsCubit` | factory | `CourseService` | |
| `ResourcesCubit` | factory | `CourseService` | |
| `MyLearningCubit` | factory | `LearningService` | |
| `LearnCubit` | factory | `LearnService` | |
| `ModuleContentCubit` | factory | `LearnService` | |
| `ChatCubit` | factory | `ChatService` | one per chat screen; polls the thread while open |
| `ForumListCubit` | factory | `ForumService` | |
| `ForumThreadCubit` | factory | `ForumService` | |
| `CheckoutCubit` | factory | `PaymentService`, `EsewaService` | one checkout per course screen — the **eSewa** path, unreachable by tap today and out of scope for the web build. The live path is `ManualCheckoutCubit` |
| `ManualCheckoutCubit` | factory | `PaymentService`, `ManualPaymentService` | **The live checkout, and the one the web build implements** — manual bank-QR |
| `RefundRequestCubit` | factory | `RefundService` | one sheet, one request |
| `TransactionDetailCubit` | factory | `PaymentService`, `RefundService` | one fetch per opened screen — the row's status is exactly what the notification that opened it is about, so it must always be fresh |
| `TransactionsListCubit` | factory | `PaymentService` | one fresh fetch per opened screen |
| `WishlistCubit` | **lazy singleton** | `WishlistService`, `AuthCubit` | Home cards and the Wishlist tab toggle one source of truth |
| `NotificationCubit` | **lazy singleton** | `NotificationService`, `NotificationStreamService`, `PushService`, `AuthCubit` | the bell badge and the list must never disagree: marking read in the list drops the badge, an SSE arrival bumps it. It owns both live channels for the same reason — one session, one stream, one device token |
| `NotificationPreferencesCubit` | factory | `NotificationService` | |
| `ProfileCubit` | **lazy singleton** | `ProfileService`, `AuthCubit` | the Profile tab, Edit Profile and Preferences screens share and mutate one profile state. Takes the session container so the header can paint from the cached user while `/students/me` refreshes behind it |
| `PreferencesCubit` | factory | `HomeService` | reads `/categories` for the picker |
| `PreferencesPromptGate` | lazy singleton | — | in-session flag: sign-up requests the one-time preferences onboarding, the router redirects to it, the preferences screen clears it |

### 8.4 Startup order

1. `AppConfig.init()`.
2. Firebase init — **non-fatal**: a failure disables push and is logged, the app
   still runs. No web counterpart is required.
3. Register the FCM background message handler **before the app renders**.
   (Mobile-only; irrelevant on the web, but the *principle* — register
   background handlers on the path to first render, not lazily from a
   signed-in screen — applies to a service worker too.)
4. Load `AppInfo` (version string) once, up front.
5. `setupLocator()` — register everything above, then, **without awaiting**,
   kick off `AuthCubit.bootstrap()` and `OnboardingGate.load()`.
6. Render the root, which shows a splash while the session resolves.

Steps 5 and 6 are the important shape: the session resolve is started before the
first frame but **not awaited**, and the router holds on the splash until the
session (and the onboarding flag) have answered. A web build should do the same —
start the session probe during app initialisation, render a skeleton shell, and
gate route resolution on `isResolved`.

---

## 9. Connectivity, retries, caching and what the user sees

### 9.1 The offline guard

There is exactly one app-wide "no internet" check, sitting in front of every
request so offline is handled in one place rather than per call.

The probe is a **bounded DNS lookup of `one.one.one.one` with a 2 s deadline**:

| Outcome | Result |
|---|---|
| Lookup returns at least one address with a non-empty raw address | `connected` |
| Socket exception (no route, DNS failure) | `offline` |
| Timeout after 2 s | **`connected`** — fail *open* |

Failing open on a timeout is deliberate. On a slow or uncertain connection the
request proceeds and the HTTP timeouts decide, surfacing a `timeout` failure
rather than a misleading "you're offline". This method **never throws**; the
interceptor nevertheless guards against a throw, because a throw there must
surface as a failure and not a hang.

When the probe says offline, the request is rejected immediately with a
connection error, which maps to `network()` — so the UI shows the standard **No
connection** state *without waiting out a 180 s connect timeout*. That is the
whole point of the guard.

**NOTE (web-side design choice):** a DNS probe is not available in a browser.
Use `navigator.onLine` plus the `online`/`offline` events as the cheap
pre-flight, and keep the same two rules: (a) when you are confident the client
is offline, fail fast with the `network` variant rather than waiting out a
timeout; (b) when you are *not* confident, let the request go and let the
timeout decide. Do not treat a single failed fetch as "offline" — it maps to
`network` only when the transport says connection error.

### 9.2 Retry policy

**There is no automatic transport-level retry.** No exponential backoff, no
retry interceptor, no idempotency keys. A failed request fails, and the user
retries it by tapping **Try again** (full-screen or per-section) or pulling to
refresh. This keeps every retry user-initiated and visible.

The four places that retry without the user asking, and their exact bounds:

| Where | Policy |
|---|---|
| Secure token read | 1 retry, 150 ms apart, 3 s deadline each; then resolve as "no token" |
| Notifications SSE reconnect | backoff schedule **1 s, 2 s, 5 s, 10 s, 30 s**, capped at the last entry, indefinitely while the stream is wanted. Resets to the start on a successful connect |
| Ad inventory auto-load | at most **2** automatic attempts per process; after that only an explicit refresh tries again |
| Session refresh on foreground resume | one attempt per resume; single-flight so concurrent callers join |

Two polling loops exist (these are *refresh* loops, not retries):

| Where | Interval |
|---|---|
| Course chat message thread, while the screen is on top | **20 s** |
| Payment status poll after checkout — **eSewa only** (4 attempts, 3 s apart, then stop) | **3 s** |

**The second loop does not exist on the web build.** It polls
`GET /payments/:provider/status/:providerRef`, which only an eSewa order has. The
website's manual bank-QR checkout ends in a staff approval observed through
`myEnrollmentStatus` on `GET /courses/:id/preview` — reconcile on the
notification stream, not on a timer. See
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §7.10.

### 9.3 Cache freshness windows

| Cache | Window | Behaviour on a failed refresh |
|---|---|---|
| Advertisement inventory, and each `?screen=` slice independently | **10 minutes** | Keep the ads already on screen; re-check after the window. Never blank a slot over a dropped request |
| Session user (`session_user`) | no expiry | Serves the signed-in UI until `get-session` answers; a failed answer marks the profile `stale` but keeps the user signed in |
| Home dashboard | no expiry — loaded once per process, refreshed only by pull-to-refresh, reset on sign-out | |
| Wishlist | no expiry — loaded once per session, reset on sign-out | |

The ad window's rationale generalises: *a window rather than a fetch per visit.*
Opening five course pages in a minute is the same handful of rows five times.
Without a window the ads were whatever the app fetched at launch for as long as
the process lived, so a campaign could end mid-session and keep showing.

Two throttling mechanics worth copying verbatim:

- **Stamp the attempt, not the success.** The "last attempt" timestamp is set
  when a load *finishes*, success or handled failure alike, so a backend that is
  down is retried on the window schedule rather than on every render.
- **An in-flight set de-duplicates concurrent callers.** Three ad slots on one
  page all ask in the same frame; the in-flight marker collapses them to one
  request.

### 9.4 What the user sees, by failure and by context

| Context | Loading | Empty | Failed |
|---|---|---|---|
| Whole screen, no data yet | a skeleton that **mirrors the real layout** so the swap does not jump | empty-state component with an icon, title, message and optional action | `AppErrorView` (§5.5) with `Try again` when retryable |
| One section of a dashboard | that section's skeleton; siblings render normally | that section renders nothing, or its own empty line | `SectionErrorView` in place, siblings unaffected |
| A write (toggle, submit, vote) | inline spinner on the control; the optimistic result is already drawn | — | rollback + error snackbar carrying `displayMessage` |
| A login-only surface viewed by a guest | — | — | **`LoginRequiredView`, never a 401.** Guard client-side; do not fire the request |
| Advertisements, in every state | **nothing** | **nothing** | **nothing** |
| Session refresh failure (non-401) | — | — | stay signed in, mark `stale`, optionally show an "offline data" affordance |
| Session refresh 401 / no-user | — | — | tear the session down and redirect to `/login` |

The advertisement row is the deliberate exception and the rule behind it is worth
stating: **a missing course rail is the user's problem; a missing ad is only the
advertiser's.** The ad strip renders nothing when empty, loading or failed — the
one section in the app with no skeleton and no retry.

### 9.5 The SSE stream

One streaming endpoint exists: `GET /notifications/stream`, the live in-app
notification feed, scoped to the signed-in caller. It is called through the raw
HTTP client rather than the `Result` wrapper because the response is a byte
stream.

Request specifics:

```
GET /notifications/stream
Accept: text/event-stream
Cache-Control: no-cache
Authorization: Bearer <token>
receiveTimeout: 0  (disabled)
```

`Cache-Control: no-cache` is sent because proxies that buffer would defeat the
point of an event stream. The receive timeout is **disabled** because the
connection is idle by design between heartbeats and the app-wide 180 s receive
timeout would kill it.

Two event names come down the wire:

| `event:` | `data:` | Handling |
|---|---|---|
| `notification` | one notification object in the user shape | parse and publish; the badge and list update instantly |
| `heartbeat` | empty, every **25 s** | swallowed — it exists only to hold the socket open |

Frame parsing rules implemented by hand, and all five matter:

1. A blank line terminates a frame and dispatches what was collected.
2. A line starting with `:` is a comment (some servers use them as keep-alives)
   and is ignored.
3. A line with no colon at all is ignored.
4. `field: value` — a **single** optional space after the colon is part of the
   SSE framing and is stripped, not part of the value.
5. Multiple `data:` lines in one frame are joined with `\n`.

Only `event` and `data` fields are read; `id` and `retry` are ignored, so there
is **no `Last-Event-ID` resumption**.

Resilience contract:

- The stream is in-process **per server instance**, so it is best-effort live
  delivery and **never a guarantee**. `GET /notifications` is always the source
  of truth.
- After every *re*connect (never the first connect, which the caller has already
  paired with a fresh load) a "resubscribed" signal fires so the caller re-fetches
  the list and picks up anything that happened while the socket was down.
  **Implement this.** Without it, every notification delivered during a
  disconnect is lost.
- Reconnect backoff: 1 s, 2 s, 5 s, 10 s, 30 s, capped, forever while wanted.
- A cancellation caused by an explicit disconnect is not treated as a dropped
  connection.
- A malformed frame is dropped with a log, never crashing the stream.
- `connect()` is idempotent — a second call while connected is a no-op.

**NOTE (web-side design choice):** the browser's native `EventSource` handles
framing, reconnection and `Last-Event-ID` for you, but it **cannot send an
`Authorization` header**. Your options are a `fetch`-based reader (which is what
the mobile app effectively does, so the parsing rules above transfer directly), a
cookie-based session so `EventSource` authenticates implicitly, or a short-lived
token in the query string. Whichever you choose, keep the two behavioural
guarantees: re-fetch the list on every reconnect, and treat the list as
authoritative over the stream.

---

## 10. Error reporting and logging

### 10.1 The four error sinks

The app is booted inside a guarded zone so that *every* error is captured in one
place (`lib/core/bootstrap.dart`):

| Sink | Catches | Reported as |
|---|---|---|
| Framework error handler | errors in the UI build/render pipeline | non-fatal, reason = the error's context or `FlutterError` |
| Platform dispatcher handler | errors outside framework callbacks | **fatal**, reason `PlatformDispatcher` |
| Guarded zone | async errors that escape both | **fatal**, reason `Zone` |
| State-container observer | errors thrown inside cubits | (documented intent; the concrete wiring is `UNVERIFIED`) |

The reporter interface takes `(error, stackTrace, {reason, fatal, context})`
where `context` is a map of custom keys.

The shipping implementation always logs to the console **first and
unconditionally**, so a crash is never lost to a reporting failure, then:

- returns immediately in debug builds — debug crashes are the ones already on
  screen in front of you, and uploading them buries the real ones under noise
  from every hot reload;
- returns immediately if Firebase has no initialised app — init is allowed to
  fail, and a throw *inside* the error handler would replace the original crash
  with a confusing second one;
- otherwise sets each `context` entry as a custom key and records the error,
  with `fatal` deciding whether it lands in the crash-free-users metric or the
  non-fatal tab;
- swallows any failure of the upload itself, because the caller is usually an
  error handler.

**Web equivalent:** register `window.onerror`, `window.onunhandledrejection`,
and your framework's error boundary; log to the console unconditionally first;
gate upload on production; never let the reporter throw.

### 10.2 Logging

A thin wrapper with three levels (`d`, `i`, `e`) and a `name` tag, behind **two
gates in this order**: a compile-time debug check and the runtime
`enableLogging` flag. The compile-time gate means that in a release build the
entire body of every method folds away — **no log strings are left in the
shipped binary to read.** The runtime gate never throws, so if config is not
initialised yet (tests, very early startup) logging is simply off rather than
crashing the caller.

It writes to **both** the VM-service log and stdout, because the VM-service log
alone is invisible for anything logged during startup — and the session bootstrap
runs before the first frame, which is precisely the window most worth seeing.

Tags in use on the transport path: `AUTH`, `NOTIFY`, `ADS`, `ERROR`, `FATAL`,
`INFO`, `DEBUG`.

Two things are logged that a web build should replicate, because they are the
only way to diagnose the two silent auth failures:

- `Captured set-auth-token from <path>` / `Failed to persist set-auth-token: …`
- `Token PERSISTED + verified (<n> chars)` / `Token write did NOT persist! wrote
  <n> chars, read back <m> chars` — a write that silently does not stick is the
  "signed in warm, signed out cold" bug from §3.3, and this is what makes it
  visible.

Tokens are logged **by length only**, never by value. Keep that.

> **Security note carried over from the app:** the router's own diagnostic
> logging is gated on debug mode, because left on it prints every redirect and
> route change — ids and query strings included — to the device console in a
> shipped build. Apply the same discipline to any client-side route logging on
> the web.

---

## 11. Master endpoint index

Every endpoint the mobile app actually calls, extracted from
`lib/feature/*/services/*.dart`. **Auth** column: `bearer` = the app always has a
session when it calls this; `optional` = documented as working with or without a
token, where a token personalises the response; `public` = no token needed.

The **Specified in** column names the sibling document in `docs/web/` that owns
the request/response detail, by domain. (This is chapter `01`; the numbering of
the others follows the file order — match by domain title if a number differs.)

### 11.1 Auth — Better Auth, mounted at `/api/auth`

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `POST` | `/api/auth/sign-up/email` | public | Register. Returns **no session** (`token: null`) and emails a 6-digit OTP | Auth & onboarding |
| `POST` | `/api/auth/sign-in/email` | public | Email + password sign-in | Auth & onboarding |
| `POST` | `/api/auth/sign-in/social` | public | Google / Apple ID-token exchange | Auth & onboarding |
| `POST` | `/api/auth/sign-out` | bearer | Revoke the session (best-effort, 5 s budget) | Auth & onboarding |
| `GET` | `/api/auth/get-session` | bearer | Current session + user. **200 with null body = dead token** | this chapter, §3.6 |
| `POST` | `/api/auth/forget-password` | public | Link-based reset (web dashboard flow; wired but unused by mobile UI) | Auth & onboarding |
| `POST` | `/api/auth/send-verification-email` | public | Resend the verification *email* (link flow) | Auth & onboarding |
| `POST` | `/api/auth/change-password` | bearer | Re-authenticating password change; may rotate the session | Auth & onboarding |
| `POST` | `/api/auth/email-otp/request-password-reset` | public | Step 1 of the OTP reset — always answers `{ success: true }` whether or not the email exists | Auth & onboarding |
| `POST` | `/api/auth/email-otp/reset-password` | public | Step 2 — verify OTP + set the new password in one call | Auth & onboarding |
| `POST` | `/api/auth/email-otp/send-verification-otp` | public | Resend the sign-up OTP. **Rate-limited 3 / 60 s** | Auth & onboarding |
| `POST` | `/api/auth/email-otp/verify-email` | public | Verify the sign-up OTP — **this is what mints the session** | Auth & onboarding |

Request bodies (exact keys, optional keys omitted when null):

```jsonc
// POST /api/auth/sign-up/email
{ "name": "Asha Sharma", "email": "student@example.com", "password": "••••••••",
  "accountType": "student",          // always "student" from this client
  "phoneNumber": "+9779800000000",   // omitted if empty
  "bio": "Aspiring developer" }      // omitted if empty

// POST /api/auth/sign-in/email
{ "email": "student@example.com", "password": "••••••••", "rememberMe": true }

// POST /api/auth/sign-in/social  — idToken MUST be nested
{ "provider": "google", "idToken": { "token": "<jwt>" } }
{ "provider": "apple",  "idToken": { "token": "<jwt>" } }

// POST /api/auth/forget-password
{ "email": "…", "redirectTo": "https://…" }   // redirectTo omitted if null

// POST /api/auth/email-otp/request-password-reset
{ "email": "…" }

// POST /api/auth/email-otp/reset-password
{ "email": "…", "otp": "123456", "password": "••••••••" }

// POST /api/auth/email-otp/send-verification-otp
{ "email": "…", "type": "email-verification" }

// POST /api/auth/email-otp/verify-email
{ "email": "…", "otp": "123456" }

// POST /api/auth/change-password
{ "currentPassword": "…", "newPassword": "…", "revokeOtherSessions": true }
```

Session response shape, and the exact parse rules:

```jsonc
// 200 from sign-in / verify-email
{
  "token": "eyJ…",           // may be absent — the set-auth-token header is authoritative
  "user": {
    "id": "usr_abc123",
    "email": "student@example.com",
    "name": "Asha Sharma",
    "emailVerified": true,
    "image": null,
    "accountType": "student",
    "phoneNumber": "+9779800000000",
    "bio": null
  }
}
```

| Field | Nullable | If absent |
|---|---|---|
| `token` | yes | Not an error — the header copy is used. On sign-up it is `null` by design |
| `user` | no (see below) | The user object is looked for at `user`, then at `data.user`, then the **whole body** is tried as a user |
| `user.id` | — | Defaults to `""`, and an **empty id is the tell that the response described no user at all** → `ParseException('The response contained no user.')` |
| `user.email`, `user.name` | — | Default to `""` |
| `user.emailVerified` | — | Defaults to `false` |
| `user.image`, `accountType`, `phoneNumber`, `bio` | yes | stay null |

Two rejections the parser performs **before** looking for a user, both of which
must be reproduced:

- If the body has `redirect: true` **or** a `url` string, throw. A social
  sign-in with no verifiable credential makes Better Auth *start* a browser OAuth
  flow and answer `{ url, redirect: true }`. That is not a session, and it must
  not parse into one — otherwise the router sends a signed-out user to home. A
  bare `idToken: "<jwt>"` string (instead of the nested object) is exactly what
  triggers this.
- The `change-password` response's token is read from `json['token']` only.

### 11.2 Profile & preferences

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/students/me` | bearer | The signed-in student's profile | Profile & settings |
| `PATCH` | `/students/me` | bearer | Update profile — body `{ "phoneNumber"?, "bio"? }`, ≤ 32 / ≤ 1000 chars, nulls omitted | Profile & settings |
| `GET` | `/students/me/preferences` | bearer | Preferred category ids | Profile & settings |
| `PUT` | `/students/me/preferences` | bearer | **Replace** them — body `{ "categoryIds": [1, 4, 7] }`, non-empty | Profile & settings |

### 11.3 Home & catalogue

| Method | Path | Auth | Query sent by the app | Specified in |
|---|---|---|---|---|
| `GET` | `/banners` | optional | none | Home & discovery |
| `GET` | `/categories` | optional | none | Home & discovery |
| `GET` | `/courses` | optional | popular rail: `sortBy=popular&limit=10`; featured rail: `limit=20`; search: `search`, `categoryId`, `isFeatured`, `level`, `type`, `sortBy`, `minPrice`, `maxPrice`, `minRating`, `page=1`, `limit=10` (nulls omitted) | Home & discovery / Search |
| `GET` | `/courses/recommended` | optional | none — returns a **bare array**, max 10, not paginated | Home & discovery |
| `GET` | `/courses/:id/preview` | optional | none. **This, not `/courses/:id`, is what the app calls for course detail** | Course detail |
| `GET` | `/courses/:id/related` | optional | none — "Students also bought" | Course detail |
| `GET` | `/instructors/:id` | optional | none | Instructor profile |

### 11.4 Cohort modules & bundles

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/modules` | bearer | Flat, display-ordered cohort curriculum (live/recorded classes plus promo `offer` cards), each with `isUnlocked` | Course detail / Learn |
| `GET` | `/courses/:cid/modules/:mid` | bearer | One module, including `joinClassUrl` and `recordedClassUrl` | Learn |
| `GET` | `/courses/:id/modules/bundles` | bearer | Installment bundles with the caller's ownership (`isUnlocked`, `ownedModuleIds`, `pricePaid`, `purchasedAt`) | Learn / Payments |
| `POST` | `/courses/:cid/modules/:mid/respond` | bearer | Record a response to a promo `offer` module. Body is **omitted entirely** for a plain acknowledgement, or `{ "choiceId": "<id>" }` when the card offers choices | Learn |

### 11.5 Sections, lessons, reviews, announcements, resources

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/sections` | bearer | `search?`, `page=1`, `limit=10` | Curriculum |
| `GET` | `/courses/:cid/sections/:id` | bearer | — | Curriculum |
| `GET` | `/sections/:id/lessons` | bearer | `search?`, `page=1`, `limit=10` | Curriculum |
| `GET` | `/sections/:sid/lessons/:id` | bearer | — **access-gated**: `videoUrl` / `content` withheld unless enrolled or the lesson is free-preview | Curriculum |
| `GET` | `/courses/:id/curriculum` | bearer | Sections → lessons for the player's "Course Content" tab | Learn |
| `GET` | `/courses/:id/reviews` | optional (`UNVERIFIED`) | `rating?`, `page=1`, `limit=10`. Also called with `limit=100` as the "have I reviewed this?" workaround (§12.5) | Reviews |
| `POST` | `/courses/:id/reviews` | bearer + enrolled | `{ "rating": 1..5, "comment"? }` — **`comment` is omitted when empty** so nothing stores `""` | Reviews |
| `PATCH` | `/courses/:cid/reviews/:id` | bearer + author | `{ "rating", "comment" }` — **`comment` is always sent, even empty**, because an emptied box means "remove my comment" and omitting the key would leave the old text | Reviews |
| `DELETE` | `/courses/:cid/reviews/:id` | bearer + author | — | Reviews |
| `GET` | `/courses/:id/announcements` | bearer | — | Course detail |
| `GET` | `/courses/:id/resources` | bearer + enrolled | — unpurchased paid resources `403` | Course detail |

### 11.6 Per-module content (the course player)

| Method | Path | Auth | Purpose | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/progress` | bearer | Course-wide completion header (`totalModules`, `completedModules`, percent) | Learn |
| `GET` | `/modules/:id/notes` | bearer | — | Learn |
| `GET` | `/modules/:id/resources` | bearer | — | Learn |
| `GET` | `/modules/:id/assignments` | bearer | — | Learn |
| `GET` | `/modules/:id/announcements` | bearer | — | Learn |
| `GET` | `/modules/:id/progress/me` | bearer | — | Learn |
| `GET` | `/courses/:id/module-assignments/submissions/mine` | bearer | The caller's submissions across the course | Learn |
| `POST` | `/module-assignments/:id/submissions` | bearer | `{ "files": [ … ], "metadata": { "notes": "…" } }` — creates or overwrites | Learn |

### 11.7 Course chat

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/chat/messages` | bearer | `page=1`, `limit=30` | Chat |
| `POST` | `/courses/:id/chat/messages` | bearer | `{ "body": "…", "parentId"? }` | Chat |
| `PATCH` | `/courses/:cid/chat/messages/:mid` | bearer | `{ "body": "…" }` | Chat |
| `DELETE` | `/courses/:cid/chat/messages/:mid` | bearer | — | Chat |
| `POST` | `/courses/:id/chat/read` | bearer | `{ "lastReadMessageId": 123 }` | Chat |
| `GET` | `/courses/:id/chat/unread` | bearer | — **undocumented response shape**, see §4.3 | Chat |
| `GET` | `/courses/:id/chat/members` | bearer | `page=1`, `limit=50` | Chat |

`GET /chat/unread` (cross-room counts) is defined in the app's endpoint list but
**never called**.

### 11.8 Course forums (Q&A / discussions)

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/courses/:id/forum/threads` | bearer | `page=1`, `limit=15`, `sort` (always sent), `type?`, `search?` (trimmed, omitted if empty) | Forums |
| `POST` | `/courses/:id/forum/threads` | bearer | `{ "type", "title", "body", "sectionId"?, "lessonId"? }` | Forums |
| `GET` | `/forum/threads/:id` | bearer | Thread with its posts | Forums |
| `PATCH` | `/forum/threads/:id` | bearer | `{ "title"?, "body"?, "type"? }` | Forums |
| `DELETE` | `/forum/threads/:id` | bearer | — | Forums |
| `POST` | `/forum/threads/:id/vote` | bearer | **no body** — upvote | Forums |
| `DELETE` | `/forum/threads/:id/vote` | bearer | **no body** — remove the upvote | Forums |
| `POST` | `/forum/threads/:id/report` | bearer | `{ "reason", "details"? }` | Forums |
| `POST` | `/forum/threads/:id/posts` | bearer | `{ "body", "parentId"? }` | Forums |
| `PATCH` | `/forum/posts/:id` | bearer | `{ "body"?, "isAnswer"? }` | Forums |
| `DELETE` | `/forum/posts/:id` | bearer | — | Forums |
| `POST` / `DELETE` | `/forum/posts/:id/vote` | bearer | **no body** | Forums |
| `POST` | `/forum/posts/:id/report` | bearer | `{ "reason", "details"? }` | Forums |

Note the vote idiom: a toggle is expressed as `POST` to add and `DELETE` to
remove the *same* path, with no body either way.

### 11.9 Enrollment, payments, refunds

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `POST` | `/enrollments/intent` | bearer | see below | Payments & checkout |
| `GET` | `/enrollments/history` | bearer | `page=1`, `limit=20` — this is "My Learning" | My Learning |
| `POST` | `/payments/:provider/initiate` | bearer | `{ "transactionId": 128 }`. **Retry only** — never the first call. **eSewa only; out of scope for the web build** | Payments & checkout |
| `GET` | `/payments/:provider/status/:providerRef` | bearer | The authoritative post-payment check. **eSewa only; a `manual` order has no `providerRef` and nothing to poll. Out of scope for the web build** | Payments & checkout |
| `GET` | `/transactions` | bearer | `status?` (`pending`/`completed`/`failed`/`refunded`) **or** `courseId?` | Payments & checkout |
| `GET` | `/transactions/:id` | bearer | One order | Payments & checkout |
| `POST` | `/transactions/:id/payment-proof` | bearer | **`multipart/form-data`** with `phoneNumber` (text) + `file` (the image, filename and media type inferred) | Payments & checkout |
| `GET` | `/settings/payment-qr` | bearer (the app always sends one; whether the server *requires* it is `UNVERIFIED`) | One platform-wide QR image for manual checkout. Returns exactly `{ "paymentQrImageUrl": "…" }`, defaulting to `""` when the key is absent | Payments & checkout |
| `POST` | `/refunds` | bearer | `{ "transactionId": 128, "reason": "…" }` — reason is **trimmed**, ≥ 3 chars | Payments & checkout |
| `GET` | `/refunds` | bearer | `limit=100`, `status?` | Payments & checkout |
| `GET` | `/refunds/:id` | bearer | One refund | Payments & checkout |

`POST /enrollments/intent` body, exactly as the app builds it — **the three
purchase shapes are mutually exclusive and the order of the checks matters**:

```jsonc
{
  "courseId": 42,
  // exactly one of the next three, chosen in this priority order:
  "sectionIds": [3, 4],     // if non-empty → partial purchase; `mode` is OMITTED
  "bundleIds": [7],         // else if non-empty → bundle purchase; `mode` is OMITTED
  "mode": "full",           // else → "free" | "full" (default "full")
  "couponCode": "WELCOME10",// omitted when null or empty
  "provider": "manual"      // REQUIRED, always sent
}
```

**`provider` on the website is always `"manual"`.** That is the scope decision
for this build — the site ships manual bank-QR checkout — and it is verified, not
assumed: the app's live manual checkout sends exactly `provider: 'manual'` to this
endpoint today, gets back a `transaction` with **no `payment` object**, and
completes the purchase through `GET /settings/payment-qr` plus
`POST /transactions/:id/payment-proof`. **No backend change is needed for the
website to take payment.**

The app's *eSewa* path sends `esewa_sdk` instead, and `docs/payment_api.md`
documents an `esewa` token for a hosted web form. Both are **out of scope** —
recorded in `05-enrollment-payments-transactions-refunds.md` (Enrolment &
Payments) §8 as phase-two reference. `UNVERIFIED`: whether `esewa` is accepted
verbatim, and what redirect target a web gateway return would use. Neither blocks
this build.

### 11.10 Wishlist

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/wishlists` | bearer | `page=1`, `limit=20` | Wishlist |
| `POST` | `/wishlists` | bearer | `{ "courseId": 42 }` | Wishlist |
| `DELETE` | `/wishlists/:id` | bearer | — **the wishlist *entry* id, not the course id** | Wishlist |

The entry-vs-course id distinction is why the optimistic insert needs a
placeholder id and must be swapped for the server row: without the real entry id
a later removal cannot address the row.

### 11.11 Notifications

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/notifications` | bearer | `page=1`, `limit=20`, `isRead?` (bool), `category?`, `type?` (**repeatable**: `?type=a&type=b`) | Notifications |
| `GET` | `/notifications/:id` | bearer | — | Notifications |
| `GET` | `/notifications/unread` | bearer | — reads `unreadCount` | Notifications |
| `GET` | `/notifications/filters` | bearer | Advisory chip set for the filter UI — categories + types worth offering | Notifications |
| `PATCH` | `/notifications/:id/read` | bearer | **no body**; returns the updated notification | Notifications |
| `PATCH` | `/notifications/read-all` | bearer | **no body** | Notifications |
| `GET` | `/notifications/stream` | bearer | **SSE**, see §9.5 | Notifications |
| `GET` | `/notifications/preferences` | bearer | — | Notifications |
| `PATCH` | `/notifications/preferences` | bearer | all-optional booleans: `pushEnabled`, `courseUpdates`, `transactionUpdates`, `qaUpdates` | Notifications |
| `POST` | `/notifications/device-tokens` | bearer | `{ "token": "<fcm-token>", "platform": "ios"\|"android"\|"web" }` | Notifications |
| `DELETE` | `/notifications/device-tokens/:token` | bearer | token is **percent-encoded** as one path segment | Notifications |

### 11.12 Advertisements

| Method | Path | Auth | Query / body | Specified in |
|---|---|---|---|---|
| `GET` | `/advertisements` | **public** | `page` (≥ 1), `limit` (clamped 1–100), `screen?` (omitted when empty). **`courseId` and `isPublished` are never sent — see §12.2** | Advertisements |
| `GET` | `/advertisements/:id` | **public** | — returns the *identical* object the list returns; there is no richer detail payload | Advertisements |

### 11.13 Defined but never called

These paths exist in the app's endpoint registry and are unreferenced by any
service. Treat them as documented-but-unexercised: the web build may need them,
but **nothing in this repository verifies their behaviour.**

`/banners/:id` · `/categories/:id` · `/courses/:id` (the non-preview detail
route) · `/courses/:cid/sections/:id` via the alias helper ·
`/sections/:sid/lessons/:id` via the alias helper · `/resources/:id` ·
`/enrollments/:id` · `/transactions/:id/invoice` · `/transactions/:id/receipt` ·
`/lessons/:id/progress` · `/courses/:id/quizzes` · `/quizzes/:id` ·
`/quizzes/:id/attempts` · `/courses/:id/questions` · `/questions/:id` ·
`/questions/:id/answers` · `/answers/:id` · `/courses/:id/sessions` ·
`/sessions/:id` · `/courses/:id/attendance/me` · `/certificates` ·
`/certificates/verify/:uid` (public) · `/wishlists/:id` via the alias helper ·
`/chat/unread` · `/api/auth/reset-password`.

Also present and **dead**: a hard-coded absolute URL to
`https://jsonplaceholder.typicode.com/users/1`, a leftover from an early theme
showcase. Do not port it.

Documented in `docs/student_api.md` but **absent from the app entirely** —
verify before use: `GET /enrollments/course/:courseId`,
`PATCH /enrollments/:id`, `GET /transactions/my` (the app uses
`GET /transactions`), `POST /transactions/:id/receipt` (the app uses
`POST /transactions/:id/payment-proof`).

---

## 12. Backend gaps, traps and rules the web build must obey

Each item below was verified against the source in this pass. They are *not*
preferences — every one of them is a workaround for real server behaviour, and a
web build that "fixes" them reintroduces the bug named alongside.

### 12.1 `GET /api/auth/get-session` answers 200 with a null body for a dead token

Covered in full in §3.6. The consequence for the web: **you cannot rely on a 401
to discover an expired session.** You must check for the absence of `user` in a
200 response, and you must classify that as *unauthorized*, not as a generic
error.

### 12.2 Three server-side traps on `GET /advertisements`, all handled client-side

1. **`?courseId=<id>` is an exact match**, so it returns only the ads pinned to
   that course and drops every global (`courseId: null`) one — the opposite of
   what a course page needs. **It is never sent.** Pinned-vs-global is decided
   client-side, and `courseId` means two different things: on a course page it
   *filters* (null = every course, set = that course only); on every other
   surface it is only the ad's *destination*, the thing the ad page turns into a
   "View course" button. Filtering on it everywhere made a home ad that named a
   course match nothing at all — so it was published, paid for, and invisible.
2. **`?isPublished=` is a no-op** — `true` and `false` return the same rows. It
   is never sent.
3. **`?screen=` is a literal string match** against a free-form token the admin
   panel writes. `screen=course-detail` works (verified live); `course_detail`
   and `courseDetail` both return `[]`. So the filtered response is only ever
   *added to* the unfiltered inventory, never trusted alone, and `screen`,
   `placement` and `type` are parsed through a normaliser that strips `_`, `-`
   and spaces and lowercases, with an `unknown` fallback. An unrecognised
   `screen` is placed **nowhere** rather than guessed.

Because of 1 and 3, the client fetches the **whole inventory** (paged, hard-capped
at 3 pages of 100) into one app-wide cache and every surface selects from it in
memory. Ordering is **bucketed, not sorted**, because the platform's sort is not
stable and a promo strip that reshuffles between rebuilds is a visible bug.

The list response carries **no `total`.**

`GET /advertisements/:id` returns the identical object as the list, so a detail
page can be seeded from the tapped row and needs nothing before painting.

### 12.3 Link URLs in ad payloads are repaired, not just validated

The admin panel's link box is free text, and a live ad ships with
`"google.com"`. A **bare hostname is promoted to `https://`.** Everything else
without an `http`/`https` scheme — a relative `/uploads/x`, `javascript:`,
`intent://` — is **dropped**. `data:` is allowed for a creative image only. Copy
this exactly; the `javascript:` case is a real XSS vector on the web, where it is
considerably more dangerous than it was in a Flutter app.

### 12.4 `GET /instructors/:id` returns no identity fields

Verified live: the response carries
`{ headline, bio, rating, reviewsCount, studentsCount, coursesCount, courses[] }`
and **no `id`, `name` or `image` at all.** The photo and name exist only on the
course payload (`course.instructors[].image` / `teacher.image`).

So the response is **merged onto a seed** passed from the course page rather than
replacing it: identity stays with the seed, everything else is the endpoint's to
answer. Swapping the model wholesale blanked the instructor's photo and name the
instant the fetch landed. Without a seed (a deep link) identity falls back to
`courses[0].teacher`, which gives a name but still no photo.

**Ask the backend to send `id`, `name` and `image` on `GET /instructors/:id`** —
then the seed is purely a speed optimisation again. Until then a web build must
implement the same merge, and a direct link to an instructor page will show a
name but no avatar.

### 12.5 There is no way to ask "have I already reviewed this course?"

There is no `GET /courses/:id/reviews/mine`, and the course preview carries no
`myReview`. As a stopgap the app fetches the review list with `limit: 100` and
matches each review's author id against the signed-in user's id.

**The hole:** a review the admin has not **published** is invisible in that
list, so the student is shown a blank form and the `POST` comes back as a
duplicate (`400`/`409`). Handle that duplicate gracefully — it is a normal
outcome, not an exception.

**Ask the backend for `myReview` on the course preview.** One nullable field
removes the extra request and closes the hole.

### 12.6 The iOS app cannot sell, which is why the website must

App Review guideline 3.1.1 requires in-app purchase for anything that unlocks
content in the app, and it names this app's exact mechanism:

> "Apps may not use their own mechanisms to unlock content or functionality, such
> as license keys, augmented reality markers, **QR codes**, cryptocurrencies and
> cryptocurrency wallets, etc."

The person-to-person exception (3.1.3(d)) does not rescue it: it covers real-time
services *between two individuals* and states that "one-to-few and one-to-many
real-time services must use in-app purchase" — and Course Fisher's live classes
are cohorts, one instructor and many students. So on iOS and macOS every purchase
entry point is gated off, and the copy shown instead is exactly:

> `This course isn't available for enrolment in the app right now.`

That string deliberately does **not** say "buy it on our website": guideline
3.1.3(a) bars steering users to an external purchase without the External Link
Account Entitlement, and that steer is itself a rejection.

**Consequences for the website, which are the whole point of this spec set:**

- The web is the **only** surface that may run a real checkout. **Scope decision
  from the product owner: it ships manual bank-QR checkout, and the eSewa
  gateway is not in scope.** Build it fully: `POST /enrollments/intent` with
  `provider: "manual"`, the platform QR from `GET /settings/payment-qr`, the
  proof upload at `POST /transactions/:id/payment-proof`, the "under review"
  wait observed through `myEnrollmentStatus` on `GET /courses/:id/preview`, the
  order list and the refund request. **There is no gateway handoff, no redirect
  and no payment-status poll in that flow**, and it needs no backend changes —
  see `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments)
  §7 and §19.
- The **intended backend state is that every course and every bundle is priced
  Rs. 0**, so the free path runs and no purchase UI is reached anywhere. The
  gate exists because pricing is backend data, one edit away from resurrecting a
  QR flow in front of a reviewer. A web build should expect Rs. 0 pricing in
  practice and still implement the paid path correctly.
- **`mode: "free"` is not a shortcut to full access.** On a *paid* course it
  grants **free-tier** access only — free sections and previews, the rest stays
  locked, and a locked section leads back to a purchase. Only a wholly-free
  (Rs. 0) course grants full access.
- **Bundles matter as much as courses.** An installment bundle can be priced even
  when the course is free, so a free course can still surface a purchase path.
  Gate and implement both.

### 12.7 Fields the app reads that the backend does not always send

The course-detail UI is built so that **every one of these hides its section
when the data is absent** — no placeholders, no "N/A", no empty rows. The parser
accepts any of the listed aliases.

| UI element | Field | Accepted JSON keys |
|---|---|---|
| Subtitle under the title | `subtitle` | `subtitle` / `shortDescription` / `headline` |
| "(N ratings)" | `ratingsCount` | `ratingsCount` / `reviewsCount` / `totalRatings` |
| "N students" | `studentsCount` | `studentsCount` / `enrollmentsCount` / `totalStudents` |
| "Last updated MM/YYYY" | `updatedAt` | `updatedAt` / `lastUpdated` |
| Language | `language` | `language` |
| Captions | `captions` | `captions` / `subtitles` (array of strings) |
| "X left at this price" | `discountEndsAt` | `discountEndsAt` / `saleEndsAt` / `discountExpiresAt` |
| What you'll learn | `whatYouWillLearn` | `whatYouWillLearn` / `learningOutcomes` / `objectives` |
| Requirements | `requirements` | `requirements` / `prerequisites` |
| "N lectures" | `lecturesCount` | `lecturesCount` / `lessonsCount` / `totalLectures` |
| "Xh Ym total length" | `totalDurationMinutes` | `totalDurationMinutes` / `durationMinutes` |
| "This course includes" | `articlesCount`, `resourcesCount`, `hasCertificate` | `articlesCount`; `resourcesCount` / `supportFilesCount`; `hasCertificate` / `certificate` |
| Rich instructors | `instructors[]` | `instructors` / `teachers`; per item `name`, `headline`/`title`, `image`/`avatarUrl`, `bio`/`about`, `rating`, `reviewsCount`, `studentsCount`, `coursesCount` |
| Student-feedback bars | `ratingDistribution` | `ratingDistribution` / `ratingBreakdown` → `{ "5": 57, "4": 33, … }` |
| "Students also bought" | `relatedCourses[]` | `relatedCourses` / `alsoBought` / `studentsAlsoBought` — **note this moved to `GET /courses/:id/related`** |

Two card-level fields that must be sent on the **list** endpoints
(`/courses`, `/courses/recommended`, `/wishlists`, `/enrollments/history`), not
only on detail, and which `docs/student_api.md`'s documented list shape omits:

- **Class schedule** — `startHour` / `endHour` (aliases `start_hour`,
  `end_hour`, `startTime`, `endTime`), the cohort's recurring daily window. See
  §4.7 for the tolerant parse. Unreadable values hide the row.
- **Course length** — `durationValue` + `durationUnit`
  (`day`/`week`/`month`/`year`, singular or plural, any case). These are
  **null on every course today**, so the rendered value is measured from the
  course's `startTime`/`endTime` span instead. An **unknown unit** (e.g.
  `"sessions"`) falls back to the date span rather than printing junk, and a
  course with neither hides the badge.

Derived rather than fetched: the **discount percentage** is computed from
`price` / `discountedPrice`; there is no backend field and none is needed.

### 12.8 Curriculum lessons are missing from the sections payload

`sections[]` currently carries only `id`, `slug` and `title`. To render the
expandable lecture rows (title, Video/Article, duration) the sections need
embedded `lessons[]` with `{ title, type, durationSeconds }`, or at minimum a
per-section `lessonsCount`. Until then the expandable curriculum cannot be
rendered from that payload.

### 12.9 The featured rail has no server-side filter

`?isFeatured=true` exists as a documented filter, but the app does **not** use it
for the featured rail: it fetches `/courses?limit=20` and keeps the items where
`isFeatured == true` client-side. Reproduce or improve at your discretion, but
know that the client-side filter means the rail can come back empty even though
featured courses exist beyond the first 20 rows.

### 12.10 Apple's one-shot name is dropped

Apple releases `givenName` / `familyName` on the **first authorization only** and
never again. Better Auth's `/sign-in/social` body has nowhere to put a name (it
accepts only `provider` and `idToken`), and `PATCH /students/me` takes only
`phoneNumber` and `bio`. So the app requests the name scope, assembles the name,
logs it, and **discards it** — the display name falls back to whatever the
backend derives from the token, often a private
`@privaterelay.appleid.com` email.

**Ask the backend to accept a `name` on `/api/auth/sign-in/social`, or to add
`name` to `PATCH /students/me`.** Either one closes it. This is mobile-specific
(Apple sign-in on the web needs a Services ID and a hosted redirect, which the
app deliberately does not implement), but the missing `name` on
`PATCH /students/me` blocks the web too: **there is no way for a user to change
their display name.**

### 12.11 There is no `DELETE /students/me`

Account deletion is not an API operation. `/students/me` exposes only `GET` and
`PATCH`. Deletion happens on the web dashboard at
`https://dashboard.coursefisher.com/delete-account`, which asks for the account
email and mails a confirmation link. The app links directly to that page.

A website in this product family should own that flow properly (it is the surface
Apple's guideline 5.1.1(v) and Google both point at), and if
`DELETE /students/me` ever ships, replace the link-out with a real call.

### 12.12 Rate limits to respect

| Endpoint | Limit | Source |
|---|---|---|
| `POST /api/auth/email-otp/send-verification-otp` | **3 / 60 s** | endpoint registry comment |
| `POST /transactions/:id/receipt` | **5 / minute** | `docs/student_api.md` §6 |
| `GET /advertisements` | `limit` above **100** returns `400` | ad service clamps to 1–100 |
| `GET /refunds` | `limit` capped at **100** server-side | refund service comment |
| Everything else | `429` is a documented status; no specific limits are recorded | `docs/student_api.md` §2 |

Surface a `429` as a `server` failure carrying the server's message. Because
`isRetryable` is false for a 4xx below 500, the default UI shows **no** retry
button on a 429 — which is the right behaviour, but a resend button with its own
cooldown is better where one exists.

### 12.13 Public vs gated, as a single rule

`docs/student_api.md` states that **every** endpoint below the auth section
requires a session unless marked public, and `docs/payment_api_2.md` refines
that: the pre-enrollment catalogue (`/courses`, `/courses/recommended`,
`/courses/:id`) is *optional-auth* — a token personalises the response but is not
required — and those routes never expose paid lesson content, resources or
assignments.

Verified public (no token): `/advertisements`, `/advertisements/:id`,
`/certificates/verify/:uid`.

Called without a session by the app today: `/banners`, `/categories`,
`/courses`, `/courses/recommended`, `/courses/:id/preview`, plus the ad
endpoints. `UNVERIFIED`: whether `/banners` and `/categories` are formally
optional-auth or merely unenforced. The app's own release notes flag the risk —
if the backend ever enforces auth on them, the Home screen surfaces a
full-screen error until sign-in.

Access tiers, which every gated read endpoint resolves consistently:

| Tier | How you get it | Lesson content | Resources / assignments |
|---|---|---|---|
| **Anonymous** (no token) | — | preview only, via the course preview | none — `401` |
| **Signed in, not enrolled** | logged in | preview + any free section | free sections' resources only; everything else `403` |
| **Free tier** (`mode: "free"`) | free join of a paid course | free sections + preview lessons | free sections' resources |
| **Partial** (`sectionIds`) | bought specific sections | those sections' lessons | those sections' resources |
| **Full** (`mode: "full"`, or a free course) | full purchase / Rs. 0 course | the whole course | all course & section resources |

Plus these rules:

- Access is granted while the enrollment status is **`active` or `completed`**.
  **`cancelled` and `refunded` grant nothing.**
- Lesson **list** and **detail** withhold `videoUrl` / `content` for lessons the
  caller cannot access. Unpurchased paid resources return `403`.
- Course-level **quizzes** and non-free **resources** require **full** access — a
  free-tier or section-only purchase unlocks section lessons but not
  course-wide extras.
- **Completion and certificates are earned by full-access students only.**
- A free-tier member can later upgrade, and on approval the **same** enrollment
  becomes full access.
- A second intent is blocked with **`409`** if the caller already has full
  access, a matching free-tier row, or a pending transaction for the course.
- `couponCode` and `sectionIds` are rejected on free-tier and wholly-free
  courses.

**Gate client-side.** The app never fires a request it knows will 401 — a guest
sees the login gate instead. Do the same: a 401 in the console is a bug in your
gating, not a user-facing state.

---

## 13. Open questions and UNVERIFIED items

Ranked by how much they block the build. **Item 1 is kept in place, struck
through, because it was the headline blocker in an earlier draft and the scope
decision resolved it** — the real ranking starts at item 2.

1. **~~What `provider` value does a web checkout send?~~ — RESOLVED.** The
   website sends **`provider: "manual"`** to `POST /enrollments/intent`, and
   calls no `/payments/:provider/*` route at all. Manual bank-QR is the build's
   checkout by product-owner decision, and the value is verified against the
   app's live manual path. `POST /payments/:provider/initiate` and
   `GET /payments/:provider/status/:providerRef` are eSewa-only and out of scope.
   What remains open is **eSewa-only and phase-two**: whether the `esewa` token
   is accepted verbatim and what redirect target a browser return would use
   (`05-enrollment-payments-transactions-refunds.md`, Enrolment & Payments, §8b
   and §21 #14). **It blocks nothing** — see that chapter's §19.2.
2. **Does `api.coursefisher.com` send `Access-Control-Expose-Headers:
   set-auth-token`?** Without it a browser cannot read the token from the
   response and option B in §3.10 is impossible. `UNVERIFIED`.
3. **Is the Better Auth session *cookie* usable from a browser client
   cross-site (`SameSite`, `Secure`, `Domain`)?** If it is, cookie-based auth may
   remove the whole bearer-token question, including for SSE. `UNVERIFIED`.
4. **What is the full CORS configuration** — allowed origins, methods, headers,
   `credentials`? Nothing in this repository observes it, because a native client
   is not subject to CORS. `UNVERIFIED`, and it blocks the first request a
   browser makes.
5. **Is `GET /settings/payment-qr` public or session-protected?** The app only
   ever calls it with a session in hand, so its auth requirement is
   `UNVERIFIED`.
6. **Is `POST /api/auth/send-verification-email` a credential endpoint?** It is
   *not* in the app's credential list, so a 401 from it signs the user out —
   which is wrong if it is called without a session (§3.5). Verify the status it
   returns for an unknown email.
7. **What does `GET /courses/:id/chat/unread` actually return?** The shape is
   undocumented and the client accepts five different forms (§4.3).
8. **Are `/banners` and `/categories` formally optional-auth?** The app calls
   them unauthenticated and it works today; the documentation says otherwise
   (§12.13). `UNVERIFIED`.
9. **Does `GET /courses/:id` (without `/preview`) still exist, and how does it
   differ?** The app calls only `/courses/:id/preview`; `docs/payment_api_2.md`
   documents `/courses/:id` as "the whole preview in one response" and states
   there are *no* standalone `:id/sections` / `:id/reviews` / `:id/resources`
   routes — yet the app calls all three successfully. The two disagree.
   `UNVERIFIED`; treat `/preview` plus the standalone routes as the working
   contract since that is what ships.
10. **Where is the cubit-error observer wired?** The bootstrap documents a
    state-container error observer as one of its four sinks, but no concrete
    assignment is present in the bootstrap code path read for this chapter.
    `UNVERIFIED` — it may simply be unimplemented, in which case an error thrown
    inside a state container reaches the guarded zone instead.
11. **Backend fields and endpoints to request**, collected from §12 — none of
    these block the build, but each one removes a workaround:
    - `myReview` on the course preview (§12.5)
    - `id`, `name`, `image` on `GET /instructors/:id` (§12.4)
    - `name` accepted on `/api/auth/sign-in/social` **or** added to
      `PATCH /students/me` (§12.10) — the latter also unblocks "change your
      display name" on the web
    - `startHour`/`endHour` and `durationValue`/`durationUnit` on every **list**
      endpoint, not just detail (§12.7)
    - `lessons[]` (or `lessonsCount`) embedded in `sections[]` (§12.8)
    - a single-transaction-for-a-course endpoint, to replace
      `GET /transactions?courseId=` + client-side picking (§6)
    - a single-refund-for-a-transaction endpoint, same reason (§6)
    - a `total` on paginated responses, if numeric pagination is ever wanted
      (§4.1)
    - `DELETE /students/me` (§12.11)
