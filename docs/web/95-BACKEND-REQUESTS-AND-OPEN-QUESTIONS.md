# Backend Requests and Open Questions

Everything the backend still owes the website, and everything nobody has yet
verified. This is the hand-off list: it is written so it can be forwarded to the
backend team as-is, without the rest of the brief attached.

## Scope

This chapter consolidates every **backend gap**, **`UNVERIFIED`** item, **"still
open"** note and **"ask the backend"** request recorded across the twelve domain
chapters, plus the gaps recorded in the mobile repo's own engineering notes and
its app-store blocker list. Each item was checked against the chapter that owns
it; where two chapters disagreed, the disagreement is itself listed.

It contains no new findings of its own. Every row points at the chapter that
specifies the behaviour in full, and none of the big reference tables are
reproduced here — follow the cross-reference for request/response detail.

**It is not a design document.** Nothing here describes what the website should
look like or how it should behave. It describes only what the API does not
currently provide, what nobody has tested, and what somebody needs to answer.

### Priority key

| Tag | Meaning |
|---|---|
| **P0** | Blocks the web build. Work stops, or ships broken, until this is answered. |
| **P1** | Degrades the web build. A feature is absent, wrong, or built on a guess. |
| **P2** | Nice to have. Removes a workaround, a request, or a rough edge. |

### Marking conventions

- **Verified** — checked against the shipping client or observed live. Stated as fact.
- **`UNVERIFIED`** — nobody has tested it. Never treat as specified.
- **Recommendation** — a proposal from the spec authors, not existing behaviour.

### What is in this chapter

| § | Section | Item IDs | Count |
|---|---|---|---|
| 1 | Blockers for the website specifically | `B1`–`B9` | 9 |
| 1.0 | — plus: in-scope checkout confirmations (none blocking) | `C1`–`C6` | 6 |
| 1 | — plus: eSewa gateway, **phase two, not blocking** | `X1`–`X2` | 2 |
| 2 | Missing fields | `F1`–`F42` | 42 |
| 3 | Missing endpoints | `E1`–`E26` | 26 |
| 4 | Server-side behaviour to fix or confirm | `S1`–`S53` | 53 |
| 5 | Documentation debt | `D1`–`D22` | 22 |
| 6 | Unverified assumptions, each with the cheapest experiment | `U1`–`U99` | 99 |
| 7 | The shortest path through this list | — | 7 |

**259 items in total: 19 P0, 145 P1, 90 P2** (the remainder are recorded for
context and carry no ask). Every ID is stable — quote it in a reply and the
reference is unambiguous.

---

## 1. Blockers for the website specifically

### 1.0 First, the thing that is *not* a blocker: checkout

**The in-scope checkout — manual bank-QR — works against the API exactly as it
exists today and requires no backend change whatsoever.** Say this plainly to
the backend team, because it inverts the expectation that "the website has to
take payment" implies backend work.

The whole flow is five calls, every one of them already live and already
exercised by the mobile app:

```
1. POST /enrollments/intent   { courseId, mode:"full" | bundleIds:[…], couponCode?, provider:"manual" }
                              -> { transaction, status:"pending", isFree:false }
                                 (no `payment` object is returned for manual — by design)
2. GET  /settings/payment-qr  -> { paymentQrImageUrl }         // one platform-wide QR
3. ...the student pays from their own banking / wallet app, off-site...
4. POST /transactions/:id/payment-proof
                              multipart/form-data: phoneNumber (text) + file (screenshot)
                              -> the updated transaction, STILL status "pending"
5. ...a staff member approves in the admin dashboard, out of band...
   the site observes it via `myEnrollmentStatus` on GET /courses/:id/preview
   (payment_pending -> active). There is no manual status endpoint to poll.
```

Recovery from a returning student's `409` is the same story: `GET
/transactions?status=pending`, match on `courseId`, then `GET /transactions/:id`
to see whether `paymentProofUrl` is already set. All existing endpoints.

The full state machine, error copy and edge cases are in
`05-enrollment-payments-transactions-refunds.md` (Enrolment, Payments,
Transactions & Refunds).

**Therefore: none of the blockers below are about taking money.** They are about
a browser being able to talk to this API at all.

#### In-scope checkout: confirmations wanted, none of them blocking

These are questions about the manual flow. Each one affects how *well* it is
built, not whether it can be built. They recur with full context in §4 and §6.

| ID | Question | Priority |
|---|---|---|
| C1 | `POST /transactions/:id/payment-proof` vs the documented `POST /transactions/:id/receipt` — which is canonical? Does `payment-proof` also accept `phoneNumber`? Is it rate-limited? | **P1** |
| C2 | The proof upload's real accepted MIME types and maximum size. The app's copy claims "Image, max 10 MB" and enforces nothing. Is a PDF accepted? | **P1** |
| C3 | Does a **second** `payment-proof` upload replace the first, or error? Decides whether the site can offer "replace my screenshot" before review. | **P1** |
| C4 | Is `GET /settings/payment-qr` public or session-protected? Will there ever be more than one QR (per course? per amount?)? Confirm the response key `paymentQrImageUrl`. | **P2** |
| C5 | Is `?courseId=` on `GET /transactions` real and an exact match? The `409`-recovery path depends on it and it is undocumented. | **P1** |
| C6 | Does the backend emit a notification when staff approve a manual payment, or is re-opening the course genuinely the only signal? | **P1** |

---

### B1 — CORS for the web origin, including `Access-Control-Expose-Headers: set-auth-token` · **P0**

**This is the single easiest blocker to miss and the first one you will hit.**

**What is missing.** No CORS configuration is observable from this product's
codebase, because a native mobile client is not subject to CORS at all. The
website will live on a different origin (`https://app.coursefisher.com` or
similar) from the API (`https://api.coursefisher.com`), so **every** request the
browser makes is cross-origin and subject to preflight.

**What it blocks.** The first request. Literally nothing works until this is
configured — not the public catalogue, not sign-in, not checkout.

**The half that is easy to overlook.** Better Auth returns the session token in
a **response header** called `set-auth-token` on sign-in and sign-up (and in the
response body, but the body token *may be absent* and the header is the
authoritative source). A browser **cannot read a non-safelisted response header**
unless the server explicitly allows it:

```
Access-Control-Expose-Headers: set-auth-token
```

Without that single header, `fetch` cannot see the token, the web app silently
falls back to the body token, and when the body token is absent the user cannot
be signed in **at all** — with no error anywhere to explain why. See
`01-architecture-and-api-foundation.md` (Architecture & API Foundation) §3.10
and `02-auth-and-account.md` (Auth & Account) §3.

**Proposed shape.** Configure the API to answer a preflight from the site's
origin(s) with at least:

```http
Access-Control-Allow-Origin: https://app.coursefisher.com   # exact origin, not "*", if credentials are used
Access-Control-Allow-Methods: GET, POST, PATCH, PUT, DELETE, OPTIONS
Access-Control-Allow-Headers: Authorization, Content-Type, Accept, Cache-Control
Access-Control-Expose-Headers: set-auth-token
Access-Control-Allow-Credentials: true      # only if the cookie flow is chosen — see B2
Access-Control-Max-Age: 600
Vary: Origin
```

Additional requirements, each of which has bitten a web build somewhere:

| Requirement | Why |
|---|---|
| The **allow-list must include every environment** the site runs from: production, staging, preview deploys, and `http://localhost:3000` / `:5173` for development | A dev who cannot run the site locally cannot build it |
| `multipart/form-data` `POST` must survive preflight on `/transactions/:id/payment-proof` | It is the in-scope checkout's only write. A non-simple `POST` with a file triggers a preflight |
| `/notifications/stream` needs the same treatment, plus `Accept` and `Cache-Control` in `Allow-Headers` | See B3 |
| `Access-Control-Allow-Origin` must **not** be `*` if credentials are used | The browser rejects the combination outright |
| A `4xx`/`5xx` error response must carry the CORS headers too | Otherwise the browser masks the real error as a generic "CORS failure" and the site cannot show the server's message |

**Cheapest experiment:** see U1 and U2 in §6.

---

### B2 — Is the **bearer** flow or the **cookie** flow canonical for a browser client? · **P0**

**What is missing.** A decision, and confirmation of what the server actually
supports.

There are two contradictory signals in the existing material:

| Source | Says |
|---|---|
| The shipping mobile app | Bearer. Reads `set-auth-token`, stores it, sends `Authorization: Bearer <token>` on every request. Verified. |
| `docs/payment_api.md` | A session **cookie**. |

Both appear to be supported server-side, and **the discrepancy is flagged rather
than resolved** — nothing in the client codebase can settle it, because a native
app never receives a cookie it would use. `UNVERIFIED`.

**What it blocks.** The entire session architecture of the website, which cannot
be retrofitted cheaply:

| If bearer is canonical | If cookie is canonical |
|---|---|
| Needs `Access-Control-Expose-Headers: set-auth-token` (B1) | Needs `Set-Cookie` with `SameSite=None; Secure` for a cross-site browser client, plus a `Domain` that covers both hosts |
| Token lives in `localStorage` (XSS-readable) or is proxied through a server route that sets its own httpOnly cookie | Needs `Access-Control-Allow-Credentials: true`, a non-wildcard `Access-Control-Allow-Origin`, and every `fetch` using `credentials: 'include'` |
| Works with SSE via `fetch` (B3, option A) | Works with SSE via the browser's native `EventSource` + `withCredentials` — **if** the stream route accepts cookie auth, which is separately `UNVERIFIED` |
| Not available during server-side rendering | Works with SSR |
| No CSRF surface | **Needs CSRF protection** — a cookie the browser attaches automatically is a CSRF vector, and Better Auth's own CSRF support may or may not be enabled. `UNVERIFIED` |

**The question for the backend, in one line:** *does
`api.coursefisher.com` set a session cookie that a browser on a different origin
will send back, and if so what are its `SameSite`, `Secure` and `Domain`
attributes?* If the answer is yes, the cookie flow removes the bearer question
entirely — including for SSE. If the answer is no, B1's expose-header becomes
mandatory rather than merely important.

Specified in `01-architecture-and-api-foundation.md` §3.10 (which lays out both
options and recommends the httpOnly-cookie-via-own-server-route variant),
`02-auth-and-account.md` §3, and
`12-app-shell-navigation-and-global-behaviour.md` (App Shell, Navigation &
Global Behaviour) §28.

**Cheapest experiment:** U3, U4 in §6.

---

### B3 — Can `EventSource` authenticate on `GET /notifications/stream`? · **P0** for the live feed

**What is missing.** A confirmed authentication path for the SSE stream from a
browser.

**The problem, stated exactly.** The mobile app authenticates the stream like
every other request: the interceptor puts `Authorization: Bearer <token>` on
`GET /notifications/stream`. **The browser's built-in `EventSource` API cannot
set request headers** — it accepts only `withCredentials`. So one of three things
must be true, and only the backend can confirm which:

| Option | How | Status |
|---|---|---|
| **A. `fetch` + `ReadableStream`** — recommended | `fetch('/notifications/stream', { headers: { Authorization: 'Bearer …', Accept: 'text/event-stream', 'Cache-Control': 'no-cache' } })`, then read `res.body` through a `TextDecoderStream` and parse SSE frames by hand | **Works today with no backend change** — and it is exactly what the mobile app already does (it reads a raw byte stream and parses frames itself), so the parser is a direct port. Costs the built-in auto-reconnect, which has to be implemented anyway. **Still needs CORS to allow `Authorization`, `Accept` and `Cache-Control` on this route (B1).** |
| **B. Cookie session** — `EventSource(url, { withCredentials: true })` | Requires the stream route to accept a session cookie, the cookie to be set for the API origin, and credentialed CORS | **`UNVERIFIED`.** Nothing proves the stream accepts cookie auth. Depends on B2. |
| **C. `?token=` query parameter** | `EventSource('/notifications/stream?token=…')` | **`UNVERIFIED` and not recommended.** No evidence the backend supports it, and a token in a URL lands in access logs, referrer headers and browser history. |

**What it blocks.** The live in-app notification feed. Without it the site must
poll `GET /notifications`, which is a degradation rather than a stoppage — but
the live feed is also the **only** signal that a manual payment was approved
while the tab is open, so it is load-bearing for the in-scope checkout's
experience.

**What to ask for, concretely:**

1. Confirm that a `fetch`-based read carrying `Authorization: Bearer …` is
   acceptable on this route (it should be — it is what the app does).
2. Confirm CORS permits `Authorization`, `Accept` and `Cache-Control` as request
   headers on the streaming route, and that the streaming *response* carries the
   CORS headers.
3. **Confirm nothing in front of the API buffers `text/event-stream`.** A
   buffering reverse proxy or CDN turns a live feed into batch delivery, and the
   symptom is always "SSE works locally, dies in production". Nginx needs
   `proxy_buffering off;` on this path.
4. Confirm the heartbeat interval (believed 25 s, `UNVERIFIED`) is shorter than
   every idle timeout between the browser and the app server.
5. **Recommendation, P2:** add an `id:` field to SSE frames so a reconnect can
   send `Last-Event-ID` and replay the gap. Today the server sends no `id:`, so
   a reconnect cannot know what it missed and the only recovery is a full
   re-fetch of page 1 plus the unread count on every reconnect.

Specified in `09-notifications.md` (Notifications) §14 (frame format, backoff,
merge, de-dup) and §28.1–28.2 (the browser translation).

---

### B4 — Is the public catalogue formally callable without a token? · **P0**

**What is missing.** A guarantee, in writing, that the pre-enrolment catalogue is
optional-auth and will stay that way.

**The contradiction.** `docs/student_api.md` states that **every** endpoint below
the auth section requires a session unless marked public — and it marks none of
these public. Meanwhile the mobile app calls all of them **with no token at
all** and it works today:

`/banners` · `/categories` · `/courses` · `/courses/recommended` ·
`/courses/:id/preview` · `/advertisements` · `/advertisements/:id` ·
`/certificates/verify/:uid`

(`/advertisements`, `/advertisements/:id` and `/certificates/verify/:uid` are
**verified public**. The rest are called anonymously and merely work.)
`docs/payment_api_2.md` partly refines this — it describes the pre-enrolment
catalogue as optional-auth, where a token personalises the response but is not
required — which is a third, more encouraging answer. `UNVERIFIED` which is
authoritative.

**What it blocks.**

- The **anonymous landing page**. A website whose catalogue 401s for visitors has
  no funnel at all — and the funnel is the reason the website is being built.
- **Server-side rendering and SEO.** A public course page must be renderable by a
  crawler with no session. `GET /courses/:id/preview` being anonymously callable
  is the precondition for Open Graph unfurls, `Course`/`Offer` structured data,
  and a cacheable guest view.
- Any future enforcement change silently breaks the whole public site. The mobile
  app's own release notes already flag this risk: if the backend ever enforces
  auth on `/banners` or `/categories`, the Home screen shows a full-screen error
  until sign-in.

**What to ask for.** Mark these routes **optional-auth** in the API reference and
in code, and treat a change to that as a breaking change. Confirm specifically
that `GET /courses/:id/preview` returns a usable payload with no `Authorization`
header (with `myEnrollmentStatus` absent or null rather than a 401).

Specified in `01-architecture-and-api-foundation.md` §12.13,
`03-catalog-home-explore-search.md` (Catalog, Home, Explore & Search) §18.5, and
`12-app-shell-navigation-and-global-behaviour.md` §28.

---

### B5 — What `platform` value does a web client send to `POST /notifications/device-tokens`, and does the sender reach web tokens? · **P1**

**What is missing.** Not the value — that part is settled. The value is `"web"`:
the platform enum has exactly three members (`ios` · `android` · `web`), the
client's "anything else" branch already resolves to `web`, and
`docs/student_api.md` documents the same three. **Verified.**

**What is missing is confirmation on the send side**, and it is the part that
decides whether web push works:

| Question | Why it matters |
|---|---|
| Does the backend's FCM sender actually **target web registration tokens**? | A web registration token has a different shape from a mobile one. The FCM v1 API treats them identically, but nothing in this product proves the backend's sender path does. |
| Does the sender **filter recipients by `platform`** anywhere? | If it sends only to `ios`/`android`, a registered web token receives nothing and there is no error to notice. |
| Is there a **per-user device-token cap**, and what is its eviction policy? | A browser mints one token per browser **profile**. A user with Chrome, Safari and a work profile is three tokens before they own a second device. A low cap silently evicts their phone. |

**What it blocks.** Web push — the only channel that reaches a student whose tab
is closed, and therefore the only way "your manual payment was approved" arrives
without them going looking for it.

**Also needed, but not a backend task** — flagged here because ownership is
easily dropped between teams:

| Requirement | Status |
|---|---|
| A **Web app registered in the Firebase console** for project `course-fisher-2f8f2` | **Does not exist.** Only Android and iOS apps are configured; the generated options file throws for web. A Web app must be created, yielding its own `apiKey`, `appId`, `authDomain`, `projectId`, `messagingSenderId`. Sender id `881310562687`, project id `course-fisher-2f8f2`. |
| A **VAPID key pair** (Web Push certificate) | **Does not exist.** Generate in Firebase console → Project settings → Cloud Messaging → Web configuration. Without it, web token acquisition fails. |
| A **service worker at the origin root** (`/firebase-messaging-sw.js`) | Web-build work. Its scope must cover the whole site. |
| **HTTPS** | Service workers and Web Push require a secure context. |
| Awareness that **Safari / iOS Safari** support Web Push only on macOS 13+ / Safari 16.4+, and on iOS only for a site installed to the Home Screen as a PWA | Plan for a substantial share of users who can never receive web push, and make the in-app feed primary accordingly. |

Specified in `09-notifications.md` §16, §17 and §28.3.

---

### B6 — How long does manual proof review actually take? · **P1**

**What is missing.** A number, and the operating window it applies in. This is an
**ops/product answer, not code** — but the website cannot ship its most important
piece of copy without it.

**What it blocks.** The "under review" state, which is where every paying student
on the website waits. The mobile app's copy says only:

> `We've received your payment proof. An admin will review it shortly — check back on this course to see when it unlocks.`

"Shortly" is a placeholder. On a website taking real money from strangers it is
the difference between a student waiting calmly and a student filing a chargeback
or paying twice.

**What to ask for:**

| Question | Used for |
|---|---|
| Typical and worst-case review time | The expectation sentence: "Most payments are approved within N hours." |
| Working hours and days — is review staffed at 02:00? At the weekend? During Dashain? | Whether the copy must say "on the next working day" |
| Is the student notified on approval, or only on rejection? | Whether the site needs to poll or can rely on a notification (see C6) |
| Is there any queue-position or "received" acknowledgement the API can expose? | A progress signal beyond a static message |
| What does staff see, and what turns a rejection into actionable copy? | Rejection is **not terminal** — `status: "failed"` plus `adminRemarks` carries the reason, and retry is a fresh `intent`. The remarks field is what the student reads, so it needs to be written for a student, not for an internal log |

Copy strings and the rejection path are in
`05-enrollment-payments-transactions-refunds.md` §7 and §11.

---

### B7 — Confirm the proof-upload contract before the uploader is built · **P1**

Grouped as a blocker because it is the in-scope checkout's only write and its
constraints are entirely unknown. Items C1, C2 and C3 above. Summarised:

- Which endpoint is canonical — `POST /transactions/:id/payment-proof` (what the
  app uses, undocumented) or `POST /transactions/:id/receipt` (what the docs
  describe, `5 req/min`)?
- Accepted MIME types and maximum size. The app's client-side constraints are
  `maxWidth: 1600`, `imageQuality: 85` and a copy string claiming 10 MB that
  nothing enforces.
- Replace-or-error on a second upload.

**What it blocks.** Client-side validation that matches the server's. Without it
the site either rejects files the server would have accepted, or lets a student
upload a 40 MB photo and shows them a raw `413`.

---

### B8 — No server-side source for social/SEO metadata · **P1**

**What is missing.** Confirmation, not data. The fields exist: `title`,
`subtitle`/`shortDescription`/`headline`, and the course thumbnail.

**What to confirm:**

- The thumbnail is a **stable, absolute** URL suitable for `og:image` — ideally
  ≥ 1200 × 630. `UNVERIFIED`; the live creative dimension recorded elsewhere in
  this product is 1408 × 768.
- `GET /courses/:id/preview` is callable unauthenticated (B4) so a crawler and
  an SSR pass can both read it.
- Nothing in the payload is a signed, time-limited URL that would expire inside a
  cached page. (Note which fields **are** signed: `paymentProofUrl`,
  `billImage`, `invoiceImage`, `contactPhone` and the receipt URL — none of those
  belong in a shared or cached page, ever.)

Specified in `12-app-shell-navigation-and-global-behaviour.md` §28 and
`04-course-detail-and-curriculum.md` (Course Detail & Curriculum) §18.

---

### B9 — No App Links / Universal Links association · **P2 for the web build, P1 for the product**

**What is missing.** `/.well-known/assetlinks.json` (Android) and
`/.well-known/apple-app-site-association` (iOS) served from the web origin, plus
the matching `autoVerify` intent filter and `associated-domains` entitlement in
the apps.

**What it blocks.** An `https://` course link cannot open the app, so today the
**website is the only thing that can honour a shared link** — which is
acceptable, and arguably desirable while the website is the commercial surface.
It becomes a real gap the moment marketing shares a link expecting the app to
catch it.

The web build owns serving the two association files; the apps own the other
half. Do it once the web URLs are live.

Specified in `12-app-shell-navigation-and-global-behaviour.md` §28.

---

### Phase two — eSewa gateway checkout · **NOT BLOCKING THIS BUILD**

> **Out of scope.** The product owner has confirmed the website ships **manual
> bank-QR only**. The two items below are recorded because the backend already
> supports the gateway path and it is the obvious next addition — but **nothing
> in this build depends on either**, and neither belongs on a P0 list.

| ID | Item | Detail |
|---|---|---|
| **X1** | **The web return URL** | `docs/payment_api.md` shows the backend `302`ing `success_url` / `failure_url` to the **mobile deep link** `course_fisher://payment?status=success&txn=3300`. A browser cannot follow that. `UNVERIFIED`: whether the redirect target can be pointed at a web URL, whether it is configurable per request, per client, or fixed. Resolve this *before* any gateway work starts — it is that path's highest-risk unknown. |
| **X2** | **The `"esewa"` provider token** | The app sends `provider: "esewa_sdk"` because it drives the native SDK. A browser needs the hosted-form variant, believed to be `provider: "esewa"`, which returns `payment: { provider, method: "POST", url, fields: { amount, total_amount, transaction_uuid, product_code, success_url, failure_url, signed_field_names, signature } }` — the client renders one hidden input per `fields` entry and submits. `payment.fields.transaction_uuid` is the `providerRef` for `GET /payments/:provider/status/:providerRef`. **`UNVERIFIED`: the exact accepted provider token, and the full set of accepted provider values.** Confirm before building. |

Two rules that would apply if and when this is built, recorded so they are not
rediscovered: **never unlock on the redirect alone** (both `/success` and
`/status` re-verify server-to-server with eSewa; `status` is idempotent and
authoritative), and **`POST /payments/:provider/initiate` is retry-only** — the
happy path is `intent` then `status`. Never send `esewa_sdk` from a browser, and
never poll a web ref against `esewa_sdk` or vice versa; they are separate
transaction namespaces.

Also open on this path, all `UNVERIFIED` and all phase two: whether
`transactionStatus` from the status poll can ever disagree with `accessGranted`;
what values `payment.kind` can take besides `"sdk"`; and whether a `khalti`
provider exists at all (named in the project notes, implemented nowhere — no
service, no model, no UI, no mention in any API doc).

Full specification in `05-enrollment-payments-transactions-refunds.md`
(Enrolment & Payments) §8 — "Other payment providers — documented, out of scope
for the web build", covering the eSewa Mobile SDK (§8a), the eSewa ePay v2 hosted
form (§8b) and Khalti (§8c). The in-scope manual checkout is that chapter's §7,
and its web build guide is §19.

---

## 2. Missing fields

One table, grouped by endpoint. Every field listed here is one the client
**already parses** — the aliases column is not a wish list, it is the set of key
names the shipping parser will accept today, so the backend can pick whichever
name fits its schema and the client needs no change.

Every one of these fields is **nullable in the client**, and every UI section
fed by one **hides itself when the field is absent**. Nothing breaks without
them; the page is simply thinner. That is why almost none of them are P0.

### 2.1 `GET /courses/:id/preview` — course detail

The detail page is built to a full Udemy-style layout and currently receives
almost none of it. Specified in `04-course-detail-and-curriculum.md` §17.2 and
`01-architecture-and-api-foundation.md` §12.7.

| ID | Field | What it unblocks | Accepted key names the client already parses | Pri |
|---|---|---|---|---|
| F1 | `subtitle` | The one-line subtitle under the course title | `subtitle` · `shortDescription` · `headline` | **P1** |
| F2 | `ratingsCount` | The "(N ratings)" count beside the star average | `ratingsCount` · `reviewsCount` · `totalRatings` | **P1** |
| F3 | `studentsCount` | The "N students" social-proof line | `studentsCount` · `enrollmentsCount` · `totalStudents` | **P1** |
| F4 | `updatedAt` | "Last updated MM/YYYY" — freshness signal | `updatedAt` · `lastUpdated` | **P2** |
| F5 | `language` | The language row in the header meta | `language` | **P2** |
| F6 | `captions` (array of strings) | The captions row in the header meta | `captions` · `subtitles` | **P2** |
| F7 | `discountEndsAt` | The "X left at this price" urgency line on the price block — **directly commercial on a selling website** | `discountEndsAt` · `saleEndsAt` · `discountExpiresAt` | **P1** |
| F8 | `whatYouWillLearn` | The "What you'll learn" block — the single most-read section of a course page | `whatYouWillLearn` · `learningOutcomes` · `objectives` | **P1** |
| F9 | `requirements` | The "Requirements" block | `requirements` · `prerequisites` | **P1** |
| F10 | `lecturesCount` | "N lectures" in the curriculum header (parsed today, rendered nowhere in the app — the web should render it) | `lecturesCount` · `lessonsCount` · `totalLectures` | **P2** |
| F11 | `totalDurationMinutes` | "Xh Ym total length", and the video-hours line in "This course includes" | `totalDurationMinutes` · `durationMinutes` | **P1** |
| F12 | `articlesCount` | The "N articles" row of "This course includes" | `articlesCount` | **P2** |
| F13 | `resourcesCount` | The "N downloadable resources" row | `resourcesCount` · `supportFilesCount` | **P2** |
| F14 | `hasCertificate` | The "Certificate of completion" row | `hasCertificate` · `certificate` | **P2** |
| F15 | `instructors[]` (rich) | The full instructor block: photo, headline, bio, rating, review/student/course counts | `instructors` · `teachers`; per item `name`, `headline`/`title`, `image`/`avatarUrl`, `bio`/`about`, `rating`, `reviewsCount`, `studentsCount`, `coursesCount` | **P1** |
| F16 | `ratingDistribution` | The five student-feedback bars. **Settle counts vs. percentages first** — see S16 | `ratingDistribution` · `ratingBreakdown` → `{ "5": 57, "4": 33, … }` | **P1** |
| F17 | `relatedCourses[]` | "Students also bought" — a cross-sell rail, directly commercial | `relatedCourses` · `alsoBought` · `studentsAlsoBought`. **Note:** one chapter records this as having moved to `GET /courses/:id/related`; confirm which is live | **P1** |
| F18 | `myReview` (nullable object, or at minimum `myReviewId`) | Removes the review-list scan entirely and closes a real hole — see E2. **The highest-value single field on this list** | new field | **P1** |
| F19 | `lessons[]` on each `sections[]` entry | The expandable curriculum — the biggest content area on the page. See E3 for the full ask | new field | **P0** |
| F20 | `videoUrl` on lessons the caller is entitled to (free previews, lessons in free sections) | A "Preview" row the student can actually preview. One API doc states the preview withholds `videoUrl` for *every* lesson including free previews, which would make every curriculum row inert — confirm | existing field, currently withheld | **P1** |

### 2.2 Every **list** endpoint that returns courses

`/courses` · `/courses/recommended` · `/wishlists` · `/enrollments/history`

These two pairs are on the **course** object and drive meta text on **every card
in the product**. They are documented on detail and absent from the documented
list shape — so the same card renders differently depending on which endpoint
fed it. Specified in `03-catalog-home-explore-search.md` §18.1 and
`07-my-learning-wishlist-certificates.md` (My Learning, Wishlist & Certificates)
§19.

| ID | Field | What it unblocks | Accepted key names | Pri |
|---|---|---|---|---|
| F21 | `startHour` / `endHour` | The class-schedule pill on every card ("6:00–7:30 AM"). The **same pair** already drives `class_reminder` notifications, so the data exists | `startHour`/`endHour` · `start_hour`/`end_hour` · `startTime`/`endTime`. Parser accepts `"06:00"`, `"06:00:00"`, `"6:00 AM"`, a bare hour (`6`), or a full ISO timestamp; anything unreadable hides the row | **P1** |
| F22 | `durationValue` + `durationUnit` | The course-length meta text ("8 weeks", "10 days"). **Null on every live course today**, so the client falls back to measuring the `startTime`→`endTime` span | `durationValue` (number) + `durationUnit` (`day`/`week`/`month`/`year`, singular or plural, any case). An unknown unit falls back to the date span rather than printing junk | **P2** |
| F23 | `startTime` / `endTime` on the **embedded course** of `/enrollments/history` and `/wishlists` | Without these the F22 fallback has nothing to measure either, so My Learning cards show **no** schedule and **no** length — on the one screen where "class is at 6 AM" matters most | existing fields, simply not on the trimmed embedded course | **P1** |
| F24 | `avgRating` | The orange rating row on every card. Not a backend bug — **no course in the live catalogue has ratings yet**. Listed so nobody sizes a layout for a row that is currently always absent | existing field, always null | — |

The **visual** consequence of F21, F22 and F24 — which components render empty,
and how the cards and rails resize when they do — is spelled out in
`11-design-system-and-components.md` (Design System & Components) §16.1. The
short version: build all three components and expect them to be empty today, and
do not size a rail for a rating row that is currently never drawn.

### 2.3 `GET /instructors/:id`

**Verified live:** the response carries `{ headline, bio, rating, reviewsCount,
studentsCount, coursesCount, courses[] }` and **no `id`, `name` or `image` at
all.**

| ID | Field | What it unblocks | Pri |
|---|---|---|---|
| F25 | `id`, `name`, `image` | A **public, shareable instructor page.** The app survives this by merging the response onto a seed passed from the course page it was opened from (identity from the seed, everything else from the endpoint). **A website has no seed for a link someone shared on Facebook** — it can fall back to `courses[0].teacher` for a name, but there is no photo anywhere in the response, so a direct link renders a nameless-or-faceless profile. Swapping the model wholesale instead of merging blanks the photo and name the instant the fetch lands, which is the bug the merge exists to prevent | **P1** |

Specified in `03-catalog-home-explore-search.md` §18.3,
`12-app-shell-navigation-and-global-behaviour.md` §28, and
`01-architecture-and-api-foundation.md` §12.4.

### 2.4 Transactions and refunds

Specified in `05-enrollment-payments-transactions-refunds.md` §21.

| ID | Endpoint | Field | What it unblocks | Pri |
|---|---|---|---|---|
| F26 | the transaction object | `myRefund` (or `refund`), nullable | Removes a whole extra request. Today, to learn whether a refund was already filed on a completed order, the client fetches `GET /refunds?limit=100` and filters client-side — on every completed order | **P2** |
| F27 | `POST /refunds` response | `transactionId`, always echoed | The response may omit it, which is why the client backfills it in two separate places | **P2** |
| F28 | `GET /transactions` envelope | `total` | See F40 | **P2** |

### 2.5 Forum and chat

Specified in `08-community-forum-and-chat.md` (Community, Forum & Chat) §38.

| ID | Endpoint | Field | What it unblocks | Pri |
|---|---|---|---|---|
| F29 | every thread and post (and, ideally, every chat message) | `isMine` (aliases the client accepts: `mine` · `isOwn` · `isAuthor`) | **Edit, Delete and Accept-answer on the user's own content.** Without it, ownership falls back to comparing `author.id` — and an author object that arrives with **no `id`** disables all three on the student's own post. This is the same identity omission already confirmed on `GET /instructors/:id` | **P1** |
| F30 | `POST` / `DELETE /forum/posts/:id/vote` response | `{ "voteCount": 12, "hasVoted": true }` | The authoritative vote count. Today the verbs return nothing the client reads, so counts drift between concurrent voters until a refetch | **P1** |
| F31 | the accept-answer `PATCH` response | the thread's `isAnswered` and the post's `isAnswer` | Same reason as F30 | **P2** |
| F32 | `GET /courses/:id/chat/messages` | `myLastReadMessageId` | The **"N new messages" divider.** The client can `POST` a `lastReadMessageId` and can never read one back, so unread state is write-only and the divider has to be guessed | **P1** |

### 2.6 Classroom (modules)

Specified in `06-classroom-learn-modules-quizzes.md` (Classroom, Learn, Modules
& Quizzes) §32.

| ID | Endpoint | Field | What it unblocks | Pri |
|---|---|---|---|---|
| F33 | `GET /courses/:id/modules/:id/assignments` | `mySubmission` (nullable) | Whether the student has submitted, per module. Today the only way to know is to pull the course-wide `submissions/mine` list, which cannot refresh per module | **P2** |
| F34 | the slot card's `offerData` | document `videoUrl` | It is **already used in production** (the payment slot relies on it) but the documented `IOfferData` shape lists only `ctaUrl`, `image`, `layout`, `choices`. Add it to the contract or confirm it is real | **P2** |
| F35 | a module | `cancellationReason` — **already sent and documented** | Listed for the opposite reason: the backend sends it, the backend's own note asks clients to render it inline in case the student missed the push, and the mobile client **does not parse it**. A cancelled class currently shows as an unrecognised status with no explanation. **The web build should implement this** — no backend work needed | — |

### 2.7 Notifications

Specified in `09-notifications.md` §29.

| ID | Endpoint | Field | What it unblocks | Pri |
|---|---|---|---|---|
| F36 | `GET /notifications/filters` | a `types` array per category — e.g. `{ "categories": [{ "value": "commerce", "label": "Commerce", "types": ["transaction_initiated", …] }] }` | Local evaluation of a category filter. Without the mapping a category-filtered list **drops live SSE arrivals** until its next reconcile, which is the only correctness hole in the live-merge logic. The parser already accepts objects with `value` + `label`, so adding `types` breaks nothing | **P1** |
| F37 | `transaction_completed` notifications | the **order** id — `"target": { "type": "transaction", "id": 4821, "courseId": 72 }` (preferred), or `"relatedId": 4821` carrying the order id rather than a copy of the course id | A direct link to the right receipt. Today the client opens the receipt **by course** and lets the screen look the order up — a round trip, and it picks the wrong order when a course has been paid for more than once. **No client release is required for either shape** | **P1** |
| F38 | course-nested notification targets (`module`, `assignment`, `lesson`, `qa_question`) | `courseId`, always | The tap does **nothing** without it — the route needs both ids. This exact bug was already observed with announcements | **P1** |
| F39 | `transaction` / `forum_thread` / `course` targets | `target.id`, always, with correct semantics | The id **is** the route parameter. A `module` target's `id` must be the module id, never the note/resource/announcement id | **P1** |

### 2.8 Pagination — every list endpoint

| ID | Field | What it unblocks | Pri |
|---|---|---|---|
| F40 | `total` on the `{ data, page, limit, hasMore }` envelope | **Numeric pagination anywhere on the site.** Infinite scroll works with `hasMore` alone; a page-number control, an "1–20 of 137" count and a result-count header all need `total`. Confirmed absent on `/advertisements`; believed absent everywhere, since it is the house envelope | **P2** |

### 2.9 Auth and profile

Specified in `02-auth-and-account.md` §17.1.

| ID | Endpoint | Field | What it unblocks | Pri |
|---|---|---|---|---|
| F41 | `PATCH /students/me` | `name` | **Changing your display name — impossible today on any surface.** The `PATCH` body accepts only `phoneNumber` and `bio`. This is the same fix that rescues Apple's one-shot name (E4), and it also makes the Profile menu's own subtitle "Name, phone and bio" honest | **P1** |
| F42 | `POST /api/auth/change-password` (with `revokeOtherSessions: true`) | always return the replacement token, in the body or the `set-auth-token` header | Removes a `get-session` probe the client must fire after **every** password change, because it cannot tell whether the session rotated | **P2** |

---

## 3. Missing endpoints

Endpoints that do not exist, ordered by how much the website needs them. Each
row states what is missing, what it blocks, and a proposed shape.

### 3.1 Needed for the website's core surfaces

| ID | Missing endpoint / capability | What it blocks | Proposed shape | Pri |
|---|---|---|---|---|
| **E1** | **Per-section `lessons[]` on the course preview** | The expandable curriculum — the largest content area on a course page. `sections[]` currently carries only `id`, `slug` and `title`, so every section renders "0 lessons" and expands to nothing | Embed on every section of `GET /courses/:id/preview`: `lessons: [{ id, title, type, durationSeconds, isFreePreview, order }]` — the minimum the rows need is `{ title, type, durationSeconds }`. Plus `videoUrl` for anything the caller is entitled to watch (F20), and a per-section `lessonsCount` as a cheap interim if the full array is expensive | **P0** |
| **E2** | **A "did I already review this course?" read** | The write-review flow, on a website where the same student returns on a second device. There is no `GET /courses/:id/reviews/mine` and no `myReview` on the preview, so the client fetches the review list at `limit: 100` and matches `review.student.id` against the signed-in user's id. **The hole:** a review the admin has not *published* is invisible in that list, so the student is shown a blank form and the `POST` comes back as a duplicate they cannot resolve. It also breaks outright past 100 reviews | Preferred: `myReview` on the preview (F18) — one nullable field, no new route. Alternative: `GET /courses/:id/reviews/mine` → the review or `204`. Until either ships, **handle the duplicate gracefully — it is a normal outcome, not an exception** | **P1** |
| **E3** | **A `name` field on `POST /api/auth/sign-in/social`, or `name` on `PATCH /students/me`** | Two things at once. (a) **Apple's one-shot name.** Apple releases `givenName`/`familyName` on the **first authorization only** and never again; the social body accepts only `provider` and `idToken`, and the profile `PATCH` accepts only `phoneNumber` and `bio` — so the name is assembled, logged and **discarded**, and the display name falls back to whatever the backend derives from the token, often a private `@privaterelay.appleid.com` address. Apple's *web* flow returns `user.name` the same one-shot way, so the website inherits the problem exactly. (b) **Changing your display name at all** (F41) | Either `{"provider":"apple","idToken":{"token":"…"},"name":"Asha Sharma"}` on the social endpoint, or `name` accepted by `PATCH /students/me`. **The value is already in hand at the call site.** The `PATCH` variant is strictly better because it closes both | **P1** |
| **E4** | **`DELETE /students/me`** | An in-product account-deletion flow. `/students/me` exposes only `GET` and `PATCH`; deletion happens entirely on a separate web dashboard (`https://dashboard.coursefisher.com/delete-account`), which asks for the account email and mails a confirmation link. The mobile app deep-links straight to that page, which satisfies both app stores as written | `DELETE /students/me` → `204`, with whatever confirmation step the product wants (a re-auth, a typed email) layered on the client. **The website should host a real deletion flow rather than a link to another link** — it is the surface both stores point at. `UNVERIFIED`: what endpoint the existing deletion page itself calls, and what the confirmation email contains | **P1** |
| **E5** | **An avatar upload** | Profile editing looks unfinished. `PATCH /students/me` accepts no image and no multipart upload endpoint exists in the student API; the avatar is whatever `image` the backend holds from the social provider. Every surface has an initials fallback, so it degrades gracefully | `POST /students/me/avatar` as `multipart/form-data`, or accept an `image` URL on the `PATCH` alongside a signed-upload endpoint | **P2** |
| **E6** | **A single-transaction-for-a-course read** | Replaces `GET /transactions?courseId=<id>` plus client-side picking. Today, when a course has several orders, the client picks by rule: settled beats in-flight (`completed` > `failed` > `pending`), then most recent, then highest id | `GET /transactions/course/:courseId` → the one order that matters, using the same precedence | **P2** |
| **E7** | **A single-refund-for-a-transaction read, or a `transactionId` filter on `GET /refunds`** | Replaces fetch-all-and-scan. Failing F26, `GET /refunds?transactionId=` would at least make it one row instead of 100 | `GET /refunds?transactionId=128` | **P2** |
| **E8** | **`POST /coupons/validate`** (or a `discountAmount` echo before commitment) | Showing a student what a coupon is worth **before** they commit. There is no validate endpoint and no UI for a rejected code — an invalid coupon simply surfaces whatever `POST /enrollments/intent` returns, after the order attempt | `POST /coupons/validate { courseId, code }` → `{ valid, discountAmount, message }` | **P2** |
| **E9** | **A trending / top-searches read** | Explore's "Top searches" keywords are **hardcoded in the client** (12 strings). A website that wants real search suggestions has no source | `GET /search/trending` → `{ data: ["python", "flutter", …] }` | **P2** |
| **E10** | **`GET /instructors`** (a directory) | An instructor index page. The route does not exist; instructors are reachable **only** from a course they teach | `GET /instructors?page&limit` with the house envelope | **P2** |

### 3.2 Needed for the classroom

Specified in `06-classroom-learn-modules-quizzes.md` §32.

| ID | Missing endpoint / capability | What it blocks | Proposed shape | Pri |
|---|---|---|---|---|
| **E11** | **A module-level progress *write*** | Any progress tracking in the classroom. `GET /modules/:id/progress/me` returns `watchedSeconds`, which implies a writer — but none is documented, and the only documented writer (`PUT /lessons/:lessonId/progress`) is lesson-scoped in a UI that has no lessons | `PUT /modules/:moduleId/progress { watchedSeconds?, isCompleted? }` | **P1** |
| **E12** | **A "mark this class complete" action** | Nothing anywhere can advance `completedModules`. What actually moves it is **`UNVERIFIED`** — presumably attendance or staff marking. Ask, because a progress bar nobody can move is worse than no progress bar | either E11's `isCompleted`, or a named action | **P1** |
| **E13** | **A file-upload path for assignment submissions** | Submitting an assignment with a file. The request contract accepts `files: [{ url, name, cloudinaryPublicId }]`, which presumes a **client-side Cloudinary upload** — and no signing endpoint is documented anywhere | Either a direct multipart submission endpoint, or a signed-upload endpoint (`POST /uploads/sign`). Plus the accepted MIME types and size limit, both `UNVERIFIED` | **P1** |
| **E14** | **A batched per-module content read** | Opening one day in the classroom costs **five** requests — notes, resources, assignments, announcements and module progress are all per-module with no batching. Five parallel requests per tab click is far more visible on the web than on mobile | `GET /modules/:id/content` returning all five, or an `?include=notes,resources,assignments,announcements` parameter on module detail | **P2** |
| **E15** | **Quiz endpoints, with response shapes** | Quizzes entirely. Not implemented anywhere in the client, and the graded-result body, the list and detail shapes, the question-type vocabulary, attempt limits and timers are **all undocumented**. `UNVERIFIED` in full | A documented contract before any web work starts | **P2** |
| **E16** | **Live-session and attendance shapes** | Live classes and attendance. **Every field of a session and of an attendance summary is `UNVERIFIED`** — no example exists anywhere | A documented contract | **P2** |
| **E17** | **A decision: `/questions` or `/forum`?** | Not an endpoint — a **product decision the backend owns.** `docs/student_api.md` documents a full `/questions` Q&A tree that the client never calls, while the shipped client uses `/forum`. Two overlapping discussion APIs is itself the gap | Pick one. Retire or document the other | **P1** |

### 3.3 Needed for moderation, safety and UGC compliance

Specified in `08-community-forum-and-chat.md` §38.11 and §32. **App-store
reviewers ask about this**, and a website hosting the same user-generated content
inherits the same expectation.

| ID | Missing endpoint / capability | What it blocks | Proposed shape | Pri |
|---|---|---|---|---|
| **E18** | **`POST /courses/:courseId/chat/messages/:id/report`** | **The chat has no reporting at all.** Forum threads and posts each have a report endpoint; chat has none | Mirror the forum's: `{ reason, details? }` | **P1** |
| **E19** | **`POST /courses/:courseId/reviews/:id/report`** | Reviews have no reporting either | Same shape | **P1** |
| **E20** | **Any hide / mute / block capability** | A reported item stays **fully visible** to the reporter, and there is no way to mute a user | `POST /users/:id/block`, or a client-side hide backed by a server-side preference | **P2** |
| **E21** | **A paged forum replies endpoint the client can trust** | `GET /forum/threads/:id` embeds the **full** `posts` array, so a popular thread is one unbounded response rendered in a non-lazy list. A path helper for `GET /forum/threads/:threadId/posts` exists in the client but is never called and its existence is **`UNVERIFIED`** | Confirm `GET /forum/threads/:id/posts?page&limit` exists and paginates; the web build will use it and lazy-render | **P1** |
| **E22** | **A `chat_message` / `chat_mention` notification type, and a `chat` target type** | **Zero out-of-band signal that a course chat is active.** There is no chat type in the ~39-value notification enum, so a new message produces no push and no in-app row — and combined with F32 (unread is write-only) a student has no way to learn a conversation is happening | A rate-limited or digested `chat_message` type, plus `target.type: "chat"` so a tap can open the room. The backend's own screen-mapping table already names a `chat` target that is absent from the client enum | **P1** |

### 3.4 Advertising and banners

Specified in `10-advertisements-and-banners.md` (Advertisements & Banners) §26.

| ID | Missing endpoint / capability | What it blocks | Proposed shape | Pri |
|---|---|---|---|---|
| **E23** | **Impression and click reporting** | **Advertisers are billed for placement with no delivery evidence**, and the platform cannot distinguish a mis-targeted ad from an unpopular one. The only trace anywhere is a client-side log line | `POST /advertisements/:id/impression` and `…/click`, or a single events endpoint. **Note:** on the web this then needs a consent story | **P2** |
| **E24** | **Campaign scheduling on an ad** — `startsAt` / `endsAt` / `isActive` | Scheduling a campaign ahead, and ending one cleanly. A campaign that ends mid-session keeps showing until the client's 10-minute freshness window lapses | Add the three fields and exclude out-of-window rows from the public list | **P2** |
| **E25** | **An ordering field on an ad** — `priority` or `sortOrder` | An advertiser buying the first slot. Order within a placement is the server's arrival order and nothing else. (The client deliberately **buckets rather than sorts**, because the platform's sort is not stable and a promo strip that reshuffles between rebuilds is a visible bug — so do not "fix" this by making the client sort) | An integer, applied server-side | **P2** |

### 3.5 Certificates

| ID | Missing | What it blocks | Proposed shape | Pri |
|---|---|---|---|---|
| **E26** | **Any documented payload for `GET /certificates` and `GET /certificates/verify/:uid`** | The whole certificates feature. **Two paths exist, with no schema, no example and no model anywhere.** Specifically unresolved: does a list item carry a **`uid`** (the verify path's parameter) as well as an **`id`** (what the `certificate_issued` notification's `target.id` carries)? Right now a notification **cannot be turned into a verify link**, because the two identifiers are different types and only one is in the payload | Document both response bodies. Include `uid` on the list item. Then give `certificate_issued` a real destination — today it degrades to the course page, or to My Learning when there is no course | **P1** |

---

## 4. Server-side behaviour to fix or confirm

Behaviour that exists and is wrong, ambiguous, or undocumented. Every item in
§4.1 is a **verified** server behaviour that the client works around — a web
build that "optimises" any of them back into the obvious approach reintroduces
the bug named alongside.

### 4.1 The three `GET /advertisements` traps — verified, and all worked around client-side

All three are specified in full in `10-advertisements-and-banners.md` §6 and
§26, and in `01-architecture-and-api-foundation.md` §12.2.

| ID | Behaviour | What it costs | Fix | Pri |
|---|---|---|---|---|
| **S1** | **`?courseId=<id>` is an exact match.** It returns only the ads *pinned* to that course and **drops every global ad** (`courseId: null`) — the exact opposite of what a course page needs | The parameter is unusable, so the client **never sends it** and fetches the whole inventory instead (paged, hard-capped at 3 pages of 100) into one app-wide cache that every surface selects from in memory. Filtering on it everywhere previously made a home ad that named a course match nothing at all: it was published, paid for, and invisible | Make it "this course **or** global": `courseId = :id OR courseId IS NULL`. Then a course page can fetch only what it needs. **Until then, do not send it** | **P2** |
| **S2** | **`?isPublished=` is a no-op.** `true` and `false` return the same rows | The parameter is unusable and an unpublished draft is indistinguishable from a live ad on the public endpoint | Make it filter, and **default the public endpoint to published-only** | **P1** |
| **S3** | **`?screen=` is a literal string match** against a free-form token the admin panel writes. `screen=course-detail` works (verified live); `course_detail` and `courseDetail` both return `[]` | The client must send a guessed token and **merge the result into an unfiltered fetch**, never trusting the filtered response alone — because a token spelled differently tomorrow comes back empty. Client-side, `screen`/`placement`/`type` are normalised (strip `_`, `-`, spaces; lowercase) with an `unknown` fallback, and an unrecognised `screen` is placed **nowhere** rather than guessed | Make `screen` an **enum** (`home`, `course_detail`, …), validate it on write, and match case-insensitively | **P1** |

Two more on the same endpoint, both verified:

| ID | Behaviour | Fix | Pri |
|---|---|---|---|
| **S4** | **`GET /advertisements/:id` returns exactly the list row** — there is no richer detail payload. The detail page's description and CTA label can only come from the free-form `metadata` object, which is **`null` on every live ad** | Add first-class `description` and `ctaLabel` fields, or specify `metadata`'s shape and populate it. Also add `width` / `height` / `altText` — 16:9 is currently assumed and crops the live 1408 × 768 creative by about 3%, and the accessible name falls back to the marketing title or the literal word "Advertisement" | **P2** |
| **S5** | **`type` is meaningless to the client** — `video` and `popup` render as still images inline, and `card` is identical to `banner` | Either drop the field or define what each type must render as | **P2** |

**Do not confuse the two ad inventories.** `/advertisements` and `/banners` are
separate, and neither is related to `ModuleType.ad`, which is a slot-card type
inside the course feed. See `10-advertisements-and-banners.md` §1.

### 4.2 Pagination and envelopes

| ID | Behaviour | What it costs | Fix | Pri |
|---|---|---|---|---|
| **S6** | **No `total` on any paginated response.** The house envelope is `{ data, page, limit, hasMore }`. Confirmed absent on `/advertisements`; believed absent everywhere | Numeric pagination is impossible. "How many ads exist" requires paging to the end | Add `total`. See F40 | **P2** |
| **S7** | **`limit` caps differ and are undocumented.** `GET /advertisements` returns `400` above 100; `GET /refunds` is capped at 100 server-side; the documented default is `limit=10` with a max of 100 | A client that raises `limit` for a wide desktop grid can hit an undocumented ceiling | Document the cap per endpoint, and answer with a clamped result rather than a `400` where possible | **P2** |
| **S8** | **Is `hasMore` reliable on `/enrollments/history` and `/wishlists`?** The mobile client sends a fixed `limit=20` and never reads `hasMore`, so it has never been exercised | The website intends to page properly on both | Confirm; consider raising the default | **P1** |

### 4.3 Auth and session behaviour

| ID | Behaviour | What it costs | Fix | Pri |
|---|---|---|---|---|
| **S9** | **`GET /api/auth/get-session` answers `200` with a null/empty body for a dead token**, rather than `401` | **Every client must special-case this or leave users stranded in a signed-in shell forever.** You cannot rely on a `401` to discover an expired session — you must check for the absence of `user` in a `200` response and classify *that* as unauthorized. The client additionally rejects a user object whose `id` is empty, because that is the only signal a body described no user | Return `401`. It is correct and it deletes a class of bug | **P1** |
| **S10** | **`POST /api/auth/sign-in/social` reads a bare `idToken: "<jwt>"` string as *no credential*** and answers `200` with a browser-redirect payload instead of an error | A client that sends the obvious shape gets a `200` that is not a session. The correct shape is nested: `{"provider":"google","idToken":{"token":"<jwt>"}}`. The client rejects any response carrying `redirect: true` or a `url` string rather than faking a session | Reject a bare string with a `400`, or accept it. Silently succeeding with a non-session is the worst of the three | **P2** |
| **S11** | **Does `PATCH /students/me` treat `""` as "clear this field"?** The mobile edit screen always sends both values, so clearing a field sends `""` — and the request builder includes it (it omits only `null`) | `UNVERIFIED`. The website will either clear a bio by accident or fail to clear one | Define it. The web build should send `null` to clear until it is defined | **P2** |
| **S12** | **`GET /students/me/preferences` has no pinned response shape.** The client accepts **four**: a bare array, an array under `categoryIds`, an array under `data`, and elements that are either objects with `id` or bare integers | Nobody can write a typed client | Pin one shape and document it | **P1** |
| **S13** | **Is `POST /api/auth/send-verification-email` a credential endpoint?** It is **not** in the client's credential list, which means a `401` from it **signs the user out** — wrong if it is ever called without a session | A spurious sign-out | Confirm whether it requires a session, and what status it returns for an unknown email | **P2** |
| **S14** | **Rate limits are almost entirely unrecorded.** Known: `POST /api/auth/email-otp/send-verification-otp` is **3 per 60 s**; `POST /transactions/:id/receipt` is **5 per minute**. Everything else: `429` is a documented status with no documented threshold | A website cannot build a sensible cooldown. Note the client treats `429` as non-retryable (it is a 4xx), so the default error view shows **no retry button** — correct, but a resend button with its own cooldown is better where one exists | Publish the limits. Also confirm whether any endpoint sends `Retry-After` — the client never reads one | **P1** |

### 4.4 Documentation-vs-reality mismatches on live paths

These are the cases where two sources disagree about a path or a status the
website must call. **Where the docs settle it, the verdict is stated; where they
do not, it is a question.**

| ID | Item | `docs/student_api.md` says | `docs/payment_api*.md` says | The shipping app does | Verdict | Pri |
|---|---|---|---|---|---|---|
| **S15** | Transaction list path | `GET /transactions/my` | — | **`GET /transactions`** with `status` and `courseId` query params. The client's own endpoint file asserts the query params were verified live | **The app's path is what ships and what the `409`-recovery flow depends on — treat `GET /transactions` as real.** But the doc was never updated, so **confirm, and document the other as an alias or delete it** | **P1** |
| **S16** | Course detail path | `GET /courses/:id` | `GET /courses/:id` — "the whole preview in one response" | **`GET /courses/:id/preview`** | **`/preview` is canonical** — it is what ships and what carries `sections`, `lessons`, `instructors`, the rating breakdown and `myEnrollmentStatus`. **Confirm whether plain `GET /courses/:id` still exists and how it differs** | **P1** |
| **S17** | Standalone sub-resources | `GET /courses/:courseId/reviews` exists | "There are **no** standalone `:id/sections`, `:id/reviews` or `:id/resources` routes" | Calls all three, successfully | **The app is right — the docs are wrong.** Treat `/preview` **plus** the standalone routes as the working contract. Confirm and fix the doc | **P1** |
| **S18** | Manual proof upload | `POST /transactions/:id/receipt` (single `file` field, 5 req/min) | — | **`POST /transactions/:id/payment-proof`** as multipart with `phoneNumber` + `file` | **Unresolved — this is C1.** Two endpoints for overlapping jobs. **Which is canonical? Does `payment-proof` accept `phoneNumber`? Is it rate-limited?** The in-scope checkout depends entirely on the answer | **P1** |
| **S19** | Refund reads | Only `POST /refunds` documented | — | Calls `GET /refunds` (with `limit: 100`) and `GET /refunds/:id` | **Confirm both exist**, with their query params and envelope | **P1** |
| **S20** | Gateway payment routes | Absent from the endpoint index entirely | `/payments/:provider/initiate`, `/status`, `/success`, `/failure` documented here only | Calls `initiate` and `status` | Fold them into the student reference. **Phase two for the web build** | **P2** |
| **S21** | Duplicate review status | `409` | `400` | Treats either as a generic server error and prints the body's `message` | **Unresolved.** Confirm which the server returns. Until then, handle both — and note that a duplicate is a **normal outcome** here, not an exception (E2) | **P1** |
| **S22** | `ratingDistribution` semantics | — | documents `ratingBreakdown` as raw **counts** (`{"1":2,…,"5":73}` summing to `reviewsCount: 128`) | the app prints the raw value with a **`%`** sign and fills the bar at `value/100`, i.e. it expects **percentages summing to 100** | **Unresolved, and it renders wrongly either way.** If the server sends counts, "73 reviews" prints as **"73%"**. Settle it: percentages summing to 100 are what the UI wants; otherwise send `ratingsCount` alongside so the client can normalise | **P1** |
| **S23** | Reviews on the detail payload | not mentioned | embedded as `reviews[]` | **not parsed** — the course model has no `reviews` field | If the preview really does embed them, the reviews screen's first request is redundant. Confirm | **P2** |
| **S24** | `/enrollments/course/:courseId` and `PATCH /enrollments/:id` | both documented | — | **neither is ever called** | Confirm they exist and pin their response bodies before the website uses them. `PATCH … { "status": "cancelled" }` is the documented self-service cancel and has no UI anywhere | **P2** |
| **S25** | Videos on the preview | — | states the preview deliberately withholds `videoUrl` for **every** lesson, **including free previews** | expects `videoUrl` on entitled lessons | **If the doc is right, every curriculum row is locked and inert — including the ones badged "Preview".** A preview the student cannot preview. Confirm and send it for entitled lessons (F20) | **P1** |

### 4.5 Behaviour to confirm — read-side semantics

| ID | Question | Why it matters | Pri |
|---|---|---|---|
| **S26** | Does `POST /enrollments/intent` accept **more than one id** in `bundleIds`? The client always sends exactly one, despite the parameter being a list | A "buy two installments at once" flow on the web depends on the answer | **P2** |
| **S27** | Does `?isFeatured=true` on `/courses` actually filter? It is documented and **never sent** — the featured rail fetches `/courses?limit=20` and filters `isFeatured == true` **client-side**, which means the rail can come back empty even though featured courses exist beyond the first 20 rows | A correct featured rail on the web | **P1** |
| **S28** | Do `sortBy=newest` and `sortBy=trending` work? Only `popular` is ever sent | A catalogue sort control | **P1** |
| **S29** | Does `GET /courses/recommended` `401` for an anonymous caller, or return a newest/featured fallback? | The anonymous landing page's main rail | **P1** |
| **S30** | Does `GET /banners` honour the documented `search` / `category` params, and does it use the `{ data, page, limit, hasMore }` envelope? **It returns an empty list in production** and its shape is undocumented, so the client guesses three aliases per field | Whether the banner carousel is a feature or dead code. Decide: **populate and document it, give it the same targeting ads have, or retire the endpoint and the feature with it** | **P2** |
| **S31** | On **`POST /wishlists`**: what happens on a **duplicate**? `409`, `200` with the existing row, or a fresh duplicate entry? Is **`DELETE /wishlists/:id` idempotent**? And are **out-of-order writes** safe — a fast double-tap on the heart can issue `POST` then `DELETE` within milliseconds, and there is no in-flight lock | All three are `UNVERIFIED` and all three are visible bugs. The client has **no duplicate handling**, and a `404` on an already-deleted row surfaces as "Couldn't remove course" and **restores a tile that is in fact gone**. Also note `DELETE /wishlists/:id` takes the **wishlist entry id, not the course id** — so `POST` must return the created entry with a real `id` or a later removal cannot address the row | **P1** |

### 4.6 Behaviour to confirm — chat and forum semantics

Every row here is `UNVERIFIED` and specified in `08-community-forum-and-chat.md`
§38 and §40.

| ID | Question | Why it matters | Pri |
|---|---|---|---|
| **S32** | **Is `page=1` of `GET /courses/:id/chat/messages` the *newest* 30 messages?** The client assumes yes | **Highest-risk unknown in the chat.** A conventional ascending API breaks the chat **silently** — no error, just wrong messages in the wrong order | **P1** |
| **S33** | Are message ids **monotonically increasing per room**? | Id is the sole ordering key. The entire merge and de-dup model depends on it | **P1** |
| **S34** | The backend's own guide describes **cursor** pagination on message id; the client sends **`page`/`limit`**. Which is the contract, and what are the parameter names? | Both cannot be right | **P1** |
| **S35** | The SSE event payload shape, event names and keep-alive behaviour on `GET /courses/:id/chat/stream` — **the endpoint exists and is completely unused.** The client polls page 1 every 20 s per open room instead | Real-time chat on the web, and removing a poll per open room | **P1** |
| **S36** | The response shape of `GET /courses/:id/chat/unread` and `GET /chat/unread` — the client's tolerant parser accepts a bare number, `{count}`, `{unread}`, `{unreadCount}` or `{meta:{total}}`, and is keyed unknown | An unread badge that is right rather than lucky | **P1** |
| **S37** | The **multipart contract for chat attachments**: field names, how the 10-file limit is enforced, size and MIME restrictions, and how an attachment appears on a message in the read path. The endpoint accepts them; **the message model has no field for them**, so they are write-only and unreachable | An attachment uploader | **P2** |
| **S38** | What does `sort=unanswered` do — **filter** answered threads out, or **rank them last**? | Whether the filter chip means what it says | **P2** |
| **S39** | Does the server enforce **one accepted answer per thread**? The client enforces it locally only. Can **staff** accept an answer? The app never offers it | Correctness of the accept-answer flow | **P2** |
| **S40** | What does a **vote** return, and what happens on a duplicate `POST …/vote` or a `DELETE` with no existing vote — `200`, `409`, `404`? | See F30. Today the client cannot tell success from a no-op | **P1** |
| **S41** | What does a **locked thread** (`isLocked`, on the wire and ignored) reject — replies only? votes? reports? — and with what status code? | So the web renders a locked state instead of letting a student type into a dead composer | **P2** |
| **S42** | Does the forum list accept **`section`/`lesson`** or **`sectionId`/`lessonId`** filters? The model parses both ids, `POST …/threads` accepts them, the endpoint's own comment advertises the filters, and **no caller sends any of it** | "Ask a question about *this lesson*" — the pieces exist and only the parameter names are unknown | **P2** |
| **S43** | Are repeat **reports** from the same user on the same item de-duplicated? Does `POST …/report` return anything worth reading (a report id, an "already reported" signal)? | The client happily sends duplicates and shows the same confirmation either way | **P2** |
| **S44** | Is **enrolment required to *read*** a course forum, or only to post? Nothing in the client checks either way | Whether a public forum page is possible | **P1** |
| **S45** | Does a `403` body distinguish **"not enrolled"** from **"not the author"** in a machine-readable way? | So the web picks the right copy instead of one generic message | **P2** |
| **S46** | Is `forum_moderated` ever delivered to the **reporting student**? The client classifies it instructor/admin-only | Whether a reporter ever learns the outcome — a question a store reviewer asks | **P2** |
| **S47** | What happens to a deleted user's **threads, replies and chat messages** — anonymised, tombstoned, hard-deleted? | A website hosting the same UGC must be able to answer this. Related to E4 | **P1** |

### 4.7 Behaviour to confirm — notifications and classroom

| ID | Question | Why it matters | Pri |
|---|---|---|---|
| **S48** | Does **`?category=`** on `GET /notifications` exist, is it implemented, and does it **intersect** with `type` rather than replacing it? The client sends it and one doc documents it; the endpoint reference lists only `type` and `isRead` | The filter bar | **P1** |
| **S49** | Does **`GET /notifications/filters`** exist in production, and what is its exact response shape? The client calls it and its parser is deliberately loose because nothing ever pinned it down | The filter sheet, and F36 | **P1** |
| **S50** | Does **`GET /notifications/:id`** return `target` and `deepLink`? The contract says it must; **nothing has ever observed it**, because the app never calls it. A web permalink page would be its first consumer | Notification permalinks | **P2** |
| **S51** | Does a **`promotion`** broadcast honour the preference switches at all? It falls under no category switch and is not named in the "always pushed" list either | **A promotional broadcast that ignores `pushEnabled` is a compliance problem on the web.** Get this answered explicitly rather than inferred | **P1** |
| **S52** | Add **`draft`** and **`cancelled`** to whatever module-status vocabulary clients are given. Both currently fall through to `unknown` in the client's parser, so a **cancelled class is visually identical to an untimed future one** — no badge, no glyph, no chip tint | Combined with F35, a cancelled class currently tells the student nothing. Mostly client work, but the enum needs to be agreed | **P1** |
| **S53** | Does any notification type other than `class_cancelled` populate the raw `targetType` / `targetCourseId` columns? The docs say no; the client ignores them regardless | Whether those columns can be relied on | **P2** |

---

## 5. Documentation debt

Where the written API reference disagrees with what ships. Fixing this section is
cheap and it removes most of §6 — a frontend team building from
`docs/student_api.md` alone would get a meaningful fraction of this product
wrong.

| ID | Where | The debt | Pri |
|---|---|---|---|
| **D1** | The whole classroom | **`docs/student_api.md` does not mention `/modules` at all.** The entire classroom — the module feed, module detail, `respond`, bundles, notes, resources, assignments, announcements, module progress and assignment submissions — is absent. The only written contract is an internal hand-off note. **Ask for these 13 endpoints to be documented properly, with response shapes** | **P1** |
| **D2** | `GET /courses/:id/modules/bundles` | Undocumented, **including the caller-scoped ownership half** (`isUnlocked`, `ownedModuleIds`, `pricePaid`, `purchasedAt`, `access`) that the entire unlock UI depends on | **P1** |
| **D3** | Forum and chat | **Neither surface is documented anywhere.** Every request and response in `08-community-forum-and-chat.md` is reconstructed from the client. Worse: the reference's Q&A section documents a *different, unused* API (`/questions`). **Ask for the `Course forums` and `Course chat` OpenAPI tags** and diff them against that chapter before building | **P1** |
| **D4** | The "Implementation status" table in `docs/student_api.md` | **Stale, and contradicts reality on five rows.** It should be deleted or regenerated — a stale status table is worse than none, because it is believed | **P1** |
| **D5** | `GET /transactions` vs `GET /transactions/my` | See S15. The doc documents a path the app does not call | **P1** |
| **D6** | `?courseId=` on `GET /transactions` | Undocumented, and the `409`-recovery path plus every `transaction_completed` deep link depends on it. See C5 | **P1** |
| **D7** | `POST /transactions/:id/payment-proof` | **Undocumented.** The in-scope checkout depends on it entirely. The docs describe `POST /transactions/:id/receipt` instead. See S18 | **P0** |
| **D8** | `GET /settings/payment-qr` | **Undocumented.** The only source of the manual-payment QR — i.e. of the website's checkout. Confirm the path, the response key `paymentQrImageUrl`, and the auth requirement. **Note the client defaults the value to `''` when absent, so "no QR configured" is a real, renderable state** | **P0** |
| **D9** | `GET /refunds`, `GET /refunds/:id` | Undocumented; only `POST /refunds` is written down. See S19 | **P1** |
| **D10** | `/payments/:provider/*` | Absent from the endpoint index; `initiate`, `status`, `success`, `failure` appear in the payments doc only. Fold them in | **P2** |
| **D11** | Course-bearing list shapes | The documented list shape **omits `startHour`, `endHour`, `durationValue` and `durationUnit`** — the four fields every card's meta text needs. See F21–F23 | **P1** |
| **D12** | `GET /wishlists`, `POST /wishlists` | **Response shapes undocumented.** Only the three paths and one request body are written down, which is why the client guesses across **four** shapes. Ask for both bodies, and specifically for the entry id to be unambiguous: either always nest the course under `course`, or always name the entry id `wishlistId` | **P1** |
| **D13** | Certificates | Two paths, **no schema, no example**. See E26 | **P1** |
| **D14** | `GET /notifications/filters` and `?category=` | Both are documented in the mobile notifications doc and **absent from the main endpoint table**, while the client calls and sends them. See S48, S49 | **P1** |
| **D15** | Course detail path | The reference documents `GET /courses/:id`; the app calls `GET /courses/:id/preview`. See S16 | **P1** |
| **D16** | Standalone sub-resources | One payments doc asserts there are **no** standalone `:id/sections`, `:id/reviews` or `:id/resources` routes; the app calls all three successfully. See S17 | **P1** |
| **D17** | Duplicate review status | `409` in one doc, `400` in another. See S21 | **P1** |
| **D18** | Rating breakdown semantics | Counts in one doc, percentages in another. See S22 | **P1** |
| **D19** | Auth transport | One payments doc cites a session **cookie**; the shipping app uses a **bearer** token from the `set-auth-token` header. **Both appear supported server-side — the discrepancy is flagged, not resolved.** See B2 | **P0** |
| **D20** | Public-vs-gated | The reference states every endpoint below the auth section requires a session unless marked public, **marks none of the catalogue public**, and the app calls six of them anonymously. A third doc calls the catalogue optional-auth. See B4 | **P0** |
| **D21** | `GET /advertisements` | The OpenAPI spec declares the list response as a **bare `object` with no schema**. The only real contract anywhere is one recorded response body checked into a test suite — so a shape change would be entirely silent | **P1** |
| **D22** | `GET /banners`, `GET /banners/:id` | Shapes undocumented; the list returns empty in production and `:id` has never been called. See S30 | **P2** |

**Documented but absent from the app entirely** — verify before the website uses
any of them, because none has ever been exercised by a real client:
`GET /enrollments/course/:courseId` · `PATCH /enrollments/:id` ·
`GET /transactions/my` · `POST /transactions/:id/receipt` ·
`GET /courses/:id` (plain) · `GET /courses/:courseId/reviews/:id` ·
`GET /resources/:id` · the whole `/questions` tree · quiz endpoints ·
session/attendance endpoints.

---

## 6. Unverified assumptions

Everything nobody has tested, each with the cheapest experiment that would settle
it. **None of this is specified — do not build on any of it without running the
test first.**

Every `curl` below assumes `BASE=https://api.coursefisher.com` and, where a
session is needed, `TOKEN=<a bearer token from a sign-in response>`. The
development base is `http://localhost:3000`. `ORIGIN` is the website's origin,
e.g. `https://app.coursefisher.com`.

### 6.1 Transport, CORS and session — settle these first

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U1** | Is CORS configured for the site's origin at all? | `curl -i -X OPTIONS "$BASE/courses" -H "Origin: $ORIGIN" -H "Access-Control-Request-Method: GET" -H "Access-Control-Request-Headers: authorization"` → look for `Access-Control-Allow-Origin` echoing `$ORIGIN`, and `authorization` in `Access-Control-Allow-Headers` | B1 | **P0** |
| **U2** | Is `set-auth-token` exposed to a browser? | `curl -i -X POST "$BASE/api/auth/sign-in/email" -H "Origin: $ORIGIN" -H 'Content-Type: application/json' -d '{"email":"…","password":"…"}'` → look for **both** a `set-auth-token:` response header **and** `access-control-expose-headers: set-auth-token`. Missing the second means a browser cannot read the first | B1, B2 | **P0** |
| **U3** | Does the API set a **session cookie**, and is it usable cross-site? | Same request as U2 → inspect every `Set-Cookie`. Record `SameSite`, `Secure`, `Domain`, `Path`, `HttpOnly`. `SameSite=Lax` or `Strict` means it will **not** be sent cross-site; `SameSite=None; Secure` means it will | B2, B3 | **P0** |
| **U4** | Does the API accept credentialed cross-origin requests? | The U1 preflight response must carry `Access-Control-Allow-Credentials: true` **and** a non-wildcard `Access-Control-Allow-Origin`. Then: `curl -i "$BASE/students/me" -H "Origin: $ORIGIN" -b "<the cookie from U3>"` | B2 | **P0** |
| **U5** | Does the body token ever arrive **without** the header? | Repeat U2 and diff `set-auth-token` against the body's `token`. One chapter records the body token as "may be absent — the header is authoritative" | B1 | **P1** |
| **U6** | Is Better Auth's CSRF protection enabled? | Ask the backend directly — this is a configuration question, not an observable one. It only matters if the cookie flow is chosen (B2) | B2 | **P1** |
| **U7** | Does `GET /api/auth/get-session` really answer `200` with no user for a dead token? | Sign in, sign out (revoking the token), then reuse the old token: `curl -i "$BASE/api/auth/get-session" -H "Authorization: Bearer $OLD_TOKEN"` → record the status **and** the body | S9 | **P1** |
| **U8** | Does `POST /api/auth/send-verification-email` require a session, and what does it return for an unknown email? | `curl -i -X POST "$BASE/api/auth/send-verification-email" -H 'Content-Type: application/json' -d '{"email":"nobody@example.invalid"}'` — with **no** `Authorization` header | S13 | **P2** |
| **U9** | Session / token **lifetime**, and what `rememberMe: false` actually changes. Also whether `rememberMe` is accepted anywhere other than `sign-in/email` | Ask the backend. The client ignores the `session` object entirely, so nothing observable records it | session UX | **P1** |
| **U10** | The response shapes of `POST /api/auth/forget-password` and `POST /api/auth/reset-password` (the emailed-link flow) | `curl -i -X POST "$BASE/api/auth/forget-password" -d '{"email":"…"}'` and read the body. The reset call has only a path constant in the client — no service method, no model, no caller. Better Auth's own docs specify `{ newPassword, token }` | password reset on the web | **P1** |
| **U11** | Does the backend's Better Auth Apple provider **validate a nonce** on web tokens? | Ask the backend. The mobile flow omits the nonce deliberately (Apple embeds its SHA-256 and the native flow has nothing to compare against), but **a nonce may and should be used on the web** — so this changes | Apple sign-in on the web | **P1** |
| **U12** | Does the backend accept **both** Apple audiences? A native token's `aud` is the **app bundle id** (`com.coursefisher.app`); a **web** token's `aud` is the **Services ID** (`com.coursefisher.signin`) | Ask for the provider config: `clientId` must be the Services ID and `appBundleIdentifier` must be the bundle id. **A backend configured only for the web client rejects every mobile sign-in with `JWTClaimValidationFailed: unexpected "aud" claim value`** — and the converse breaks the web | Apple sign-in, both platforms | **P1** |
| **U13** | Which locale header does the i18n plugin read? Error messages exist in Nepali (`ne`) and English (`en`); the app never sends one, so responses come back in the server default | Ask. Then test: `curl "$BASE/students/me" -H "Accept-Language: ne"` and see whether the error message language changes | localised error copy | **P2** |
| **U14** | Does any endpoint return `429` with a **`Retry-After`** header? | Hit `POST /api/auth/email-otp/send-verification-otp` four times inside 60 s (its limit is 3/60 s) and inspect the `429` response's headers and body | S14 | **P1** |

### 6.2 Public access and SSR

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U15** | Are `/courses`, `/courses/recommended`, `/categories` and `/banners` callable with **no** token? | `for p in courses courses/recommended categories banners; do curl -s -o /dev/null -w "$p %{http_code}\n" "$BASE/$p?limit=1"; done` — with **no** `Authorization` header. Anything but `200` breaks the anonymous landing page | B4 | **P0** |
| **U16** | Is `GET /courses/:id/preview` callable with **no** token, and what does it do with `myEnrollmentStatus`? | `curl -s "$BASE/courses/42/preview" \| head -c 2000` with no auth header → expect `200` and `myEnrollmentStatus` absent or null, **not** a `401` | B4, B8, SSR | **P0** |
| **U17** | Does `GET /courses/recommended` `401` anonymously, or fall back to newest/featured? | Same call as U15, and compare the returned ids against `/courses?sortBy=newest` | S29 | **P1** |
| **U18** | Is the course thumbnail a stable absolute URL suitable for `og:image`, and what are its dimensions? | `curl -sI "<thumbnail url from /courses>"` → read `content-type` and `content-length`; then `curl -s "<url>" \| file -` for dimensions. Aim for ≥ 1200 × 630 | B8 | **P1** |
| **U19** | Is `GET /settings/payment-qr` public or session-protected? | `curl -i "$BASE/settings/payment-qr"` with **no** auth header, then again with one | C4 | **P2** |

### 6.3 The in-scope manual checkout

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U20** | Which of `payment-proof` / `receipt` is canonical, and does `payment-proof` accept `phoneNumber`? | Create a pending manual order, then `curl -i -X POST "$BASE/transactions/$ID/payment-proof" -H "Authorization: Bearer $TOKEN" -F "phoneNumber=9800000000" -F "file=@proof.jpg"` and compare against the same call to `…/receipt` | C1, S18 | **P1** |
| **U21** | The proof upload's accepted MIME types and size limit | Post a 12 MB JPEG, then a 2 MB PDF, then a 500 KB PNG to the same endpoint and record each status and message. The app's "10 MB" is copy only and enforces nothing | C2 | **P1** |
| **U22** | Does a **second** proof upload replace the first or error? | Upload twice to the same transaction, then `curl "$BASE/transactions/$ID" -H "Authorization: Bearer $TOKEN"` and see which `paymentProofUrl` is present | C3 | **P1** |
| **U23** | Is `?courseId=` on `GET /transactions` real and an exact match? | `curl "$BASE/transactions?courseId=42" -H "Authorization: Bearer $TOKEN"` for an account with orders on several courses, and confirm only course 42's come back | C5, S15 | **P1** |
| **U24** | Does `GET /transactions/my` exist alongside `GET /transactions`? | `curl -s -o /dev/null -w "%{http_code}\n" "$BASE/transactions/my" -H "Authorization: Bearer $TOKEN"` and the same for `$BASE/transactions` | S15 | **P1** |
| **U25** | Does the backend emit **any** notification when staff approve a manual payment? | Approve a real order in the admin dashboard with a test student's stream open (`curl -N "$BASE/notifications/stream" -H "Authorization: Bearer $TOKEN" -H 'Accept: text/event-stream'`) and watch for a frame. Then `GET /notifications?limit=5` | C6, B6 | **P1** |
| **U26** | Does `POST /enrollments/intent` accept **more than one** `bundleIds` entry? | `curl -X POST "$BASE/enrollments/intent" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"courseId":42,"bundleIds":[7,8],"provider":"manual"}'` | S26 | **P2** |
| **U27** | Does `GET /transactions/:id/invoice` work for a **manual** order, or only for gateway payments? The app never calls it | `curl -i "$BASE/transactions/$MANUAL_ID/invoice" -H "Authorization: Bearer $TOKEN"` → expect `application/pdf` or a `404`/`400` | printable receipts | **P2** |
| **U28** | Does the backend **email** a receipt or invoice? | Complete one order end to end with a real mailbox and check it. Nothing in the client indicates it does | receipt expectations | **P2** |
| **U29** | What is `contactPhone` for? It is parsed from four aliases on the transaction and **rendered by nothing** | Ask. Candidate use: "paid from 98…" on the receipt | receipt content | **P2** |
| **U30** | Can `transactionStatus` (from the gateway status poll) ever disagree with `accessGranted`? | Phase two only. Ask the backend | X1/X2 | **P2** |

### 6.4 Notifications and push

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U31** | Does `/notifications/stream` accept **cookie** auth (i.e. can native `EventSource` be used)? | `curl -N "$BASE/notifications/stream" -b "<session cookie>" -H 'Accept: text/event-stream'` with **no** `Authorization` header. If frames arrive, option B is viable | B3 | **P0** |
| **U32** | Does it accept a **`?token=`** query parameter? | `curl -N "$BASE/notifications/stream?token=$TOKEN" -H 'Accept: text/event-stream'` with no header. Assume **no** unless frames arrive — and do not use it even then without weighing tokens-in-logs | B3 | **P1** |
| **U33** | Is the SSE heartbeat exactly 25 s, and does anything between the browser and the app server buffer or time out `text/event-stream`? | `curl -N` the stream through the **production** edge and timestamp the keep-alive frames: `curl -N "$BASE/notifications/stream" -H "Authorization: Bearer $TOKEN" -H 'Accept: text/event-stream' \| ts`. Batched arrivals mean a buffering proxy | B3 | **P0** |
| **U34** | Does the server ever send `id:` or `retry:` SSE fields? | Same capture as U33 — grep the raw frames. The client ignores both | B3 | **P2** |
| **U35** | Does the FCM sender reach **web** registration tokens, and does it filter by `platform`? | Create the Firebase Web app, mint one web token, `POST /notifications/device-tokens {"token":"…","platform":"web"}`, then trigger any real notification and see whether it arrives | B5 | **P1** |
| **U36** | Is there a **per-user device-token cap**, and what is its eviction policy? | Register four tokens for one account, then `GET` whatever the backend exposes (or ask). A browser mints one per browser profile | B5 | **P1** |
| **U37** | Does `POST /notifications/device-tokens` accept `"platform":"web"` without complaint today? | `curl -i -X POST "$BASE/notifications/device-tokens" -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d '{"token":"test-web-token","platform":"web"}'` | B5 | **P1** |
| **U38** | The exact **category → type** membership for `commerce`, `content`, `account`, `review` | `curl "$BASE/notifications/filters" -H "Authorization: Bearer $TOKEN"`. If it does not return the mapping, ask for it (F36) — it is not derivable from the client | F36, S49 | **P1** |
| **U39** | What does `GET /notifications/:id` return? Never called by the app, never observed | `curl "$BASE/notifications/1" -H "Authorization: Bearer $TOKEN"` and check for `target` and `deepLink` | S50 | **P2** |
| **U40** | Do `promotion` broadcasts really arrive with `target: null`, and do they honour `pushEnabled`? | Send one test promotion to an account with `pushEnabled: false` and see whether it arrives | S51 | **P1** |
| **U41** | Does iOS suppress **foreground** push banners? Recorded in the repo as untested on a real device (`setForegroundNotificationPresentationOptions` is never called) | Mobile-only; a real-device test. Noted because the web has the analogous question: a foreground `onMessage` shows nothing unless the page calls `showNotification` itself | mobile parity | **P2** |

### 6.5 Catalogue, detail and reviews

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U42** | Does `sections[]` on the preview carry `lessons[]` today? | `curl -s "$BASE/courses/42/preview" \| python3 -c "import json,sys; d=json.load(sys.stdin); print([list(s.keys()) for s in (d.get('sections') or d.get('data',{}).get('sections') or [])])"` | E1 | **P0** |
| **U43** | Is `videoUrl` present on a **free-preview** lesson for an anonymous or non-enrolled caller? | Same call with no auth header; find a lesson with `isFreePreview: true` and check for `videoUrl` | F20, S25 | **P1** |
| **U44** | Does `ratingDistribution` carry **counts** or **percentages**? | Fetch a preview for a course that has reviews and **sum the five values**: `100` → percentages; equal to `reviewsCount` → counts | F16, S22 | **P1** |
| **U45** | Duplicate review: `400` or `409`, and what `code`? | `POST /courses/:id/reviews` twice from the same enrolled account; record status, `code` and `message` | S21, E2 | **P1** |
| **U46** | Does `?isFeatured=true` filter? | `curl -s "$BASE/courses?isFeatured=true&limit=50"` and confirm every row has `isFeatured: true`, and that the count exceeds what the first 20 rows of `/courses` contain | S27 | **P1** |
| **U47** | Do `sortBy=newest` and `sortBy=trending` work? | `for s in newest popular trending; do curl -s "$BASE/courses?sortBy=$s&limit=5" \| python3 -c "import json,sys;print([c['id'] for c in json.load(sys.stdin)['data']])"; done` — three identical id lists means only one sort is implemented | S28 | **P1** |
| **U48** | Does `GET /courses/:id` (plain) still exist, and how does it differ from `/preview`? | `diff <(curl -s "$BASE/courses/42") <(curl -s "$BASE/courses/42/preview")` | S16 | **P1** |
| **U49** | Do the standalone `:id/sections`, `:id/reviews`, `:id/resources` routes exist? | `for p in sections reviews resources; do curl -s -o /dev/null -w "$p %{http_code}\n" "$BASE/courses/42/$p" -H "Authorization: Bearer $TOKEN"; done` | S17 | **P1** |
| **U50** | Does the preview embed `reviews[]`? | Grep the U16 payload for a `reviews` key. If it does, the reviews screen's first request is redundant | S23 | **P2** |
| **U51** | Does `GET /instructors/:id` really return no `id`, `name` or `image`? (Recorded as **verified live** — re-check after any backend change) | `curl -s "$BASE/instructors/<id>" \| python3 -c "import json,sys;print(sorted(json.load(sys.stdin).keys()))"` | F25 | **P1** |
| **U52** | Does `GET /banners` use the house envelope, and does it honour `search` / `category`? It returns **empty in production** | `curl -s "$BASE/banners"` and `curl -s "$BASE/banners?search=x"` — compare keys and rows | S30 | **P2** |
| **U53** | What do `?type=`, `?placement=` and `?search=` do on `GET /advertisements`? **No caller has ever sent any of them** | `for q in "type=banner" "placement=top" "search=x"; do curl -s "$BASE/advertisements?$q" \| python3 -c "import json,sys;d=json.load(sys.stdin);print(len(d['data']))"; done` and compare against the unfiltered count | S1–S3 | **P2** |
| **U54** | Re-confirm the three ad traps after any backend change | **`?isPublished=`:** `diff <(curl -s "$BASE/advertisements?isPublished=true") <(curl -s "$BASE/advertisements?isPublished=false")` — identical output means still a no-op. **`?courseId=`:** `curl -s "$BASE/advertisements?courseId=42"` and check whether any row has `courseId: null`. **`?screen=`:** compare `screen=course-detail` against `course_detail` and `courseDetail` | S1, S2, S3 | **P1** |

### 6.6 Enrolments, wishlist and certificates

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U55** | The `GET /wishlists` response shape — which of four? And is the embedded course the **full** list shape or a trimmed summary? | `curl -s "$BASE/wishlists" -H "Authorization: Bearer $TOKEN"` for an account with items, and print the full body. The wishlist card renders a level badge, rating chip, class-time pill, byline and price — **all five hide when absent**, so the card degrades safely but looks completely different | D12 | **P1** |
| **U56** | The `POST /wishlists` response shape — does it return the created entry with a **real `id`**? And what happens on a duplicate? | `curl -i -X POST "$BASE/wishlists" -H "Authorization: Bearer $TOKEN" -d '{"courseId":42}'`, **twice**. The client depends on getting a real entry id, because `DELETE /wishlists/:id` takes the **entry** id, not the course id | S31 | **P1** |
| **U57** | Is `DELETE /wishlists/:id` idempotent? | Call it twice on the same id and record both statuses. A `404` on the second surfaces to the user as "Couldn't remove course" and **restores a tile that is gone** | S31 | **P1** |
| **U58** | Are out-of-order wishlist writes safe? | Fire `POST` then `DELETE` for the same course ~10 ms apart (two backgrounded curls) and check the final state. There is **no in-flight lock** on the client's heart | S31 | **P1** |
| **U59** | How does `GET /wishlists` **order** rows? | Add three items in a known order and read the list back. Nothing sorts client-side (optimistic additions are **prepended**) | list stability | **P2** |
| **U60** | Does `GET /enrollments/history` return `cancelled` / `refunded` rows? | `curl -s "$BASE/enrollments/history" -H "Authorization: Bearer $TOKEN"` for an account with a refunded enrolment. The client parses and **displays** them with no marker that they are dead — and access is granted only while status is `active` or `completed` | dead-row handling | **P1** |
| **U61** | Is `hasMore` accurate on `/enrollments/history` and `/wishlists`? | Add 25 items, then request `?limit=20` and check `hasMore`, then `?page=2` | S8 | **P1** |
| **U62** | Does `GET /enrollments/:id` still send `progress` as a **bare number**? The client has a scalar fallback for exactly that | `curl -s "$BASE/enrollments/1" -H "Authorization: Bearer $TOKEN"` and inspect the `progress` type. If both endpoints now agree on the object shape, the fallback can go | S24 | **P2** |
| **U63** | Both **certificates** payloads — no example, no model, no field names, no envelope confirmation anywhere | `curl -s "$BASE/certificates" -H "Authorization: Bearer $TOKEN"` for a student with one, and `curl -s "$BASE/certificates/verify/<uid>"` with **no** auth. Record whether an item carries a `uid` as well as an `id` | E26 | **P1** |
| **U64** | Does `GET /certificates` require **full** access or merely a session, and what does it return for a student with none — empty `data` or `403`? | Same call from a signed-in student with no certificates | E26 | **P2** |
| **U65** | Does `GET /certificates/verify/:uid` leak anything beyond the verification facts? **Critical — the page that consumes it is public** | `curl -s "$BASE/certificates/verify/<uid>"` and read every field | E26, privacy | **P1** |
| **U66** | The `:uid` format — length, character set, whether it is URL-safe unescaped | Same call; inspect the value | E26 | **P2** |

### 6.7 Classroom, forum and chat

| ID | Unknown | Cheapest experiment | Blocks | Pri |
|---|---|---|---|---|
| **U67** | Is `page=1` of `GET /courses/:id/chat/messages` the **newest** messages? | `curl -s "$BASE/courses/1/chat/messages?page=1&limit=5" -H "Authorization: Bearer $TOKEN"` then `page=2`, and compare the id ranges. Higher ids on page 1 → newest-first, which is what the client assumes. **Run this before writing any chat code** | S32 | **P1** |
| **U68** | Are chat message ids monotonic per room? | Post three messages and read their ids | S33 | **P1** |
| **U69** | Cursor vs `page`/`limit` on chat, and the parameter names | `curl -s "$BASE/courses/1/chat/messages?before=999&limit=5"` and variants (`cursor`, `beforeId`, `after`), comparing against the `page`/`limit` result | S34 | **P1** |
| **U70** | The `GET /courses/:id/chat/stream` event payload, event names and keep-alive | `curl -N "$BASE/courses/1/chat/stream" -H "Authorization: Bearer $TOKEN" -H 'Accept: text/event-stream'` and post a message from another session | S35 | **P1** |
| **U71** | The `GET /courses/:id/chat/unread` and `GET /chat/unread` shapes | `curl -s` both. The client accepts five forms for the first | S36 | **P1** |
| **U72** | Does the server return the caller's own `lastReadMessageId` anywhere? | `POST /courses/1/chat/read {"lastReadMessageId":37}`, then re-read the message list and every chat endpoint, grepping for it | F32 | **P1** |
| **U73** | The chat **attachment** multipart contract | `curl -i -X POST "$BASE/courses/1/chat/messages" -H "Authorization: Bearer $TOKEN" -F "body=hi" -F "files=@a.jpg" -F "files=@b.jpg"` — then read the message back and see whether the attachments appear at all | S37 | **P2** |
| **U74** | Does `GET /forum/threads/:threadId/posts` exist and paginate? | `curl -s -o /dev/null -w "%{http_code}\n" "$BASE/forum/threads/1/posts?page=1&limit=10" -H "Authorization: Bearer $TOKEN"` | E21 | **P1** |
| **U75** | Does the server send `isMine` (or `mine`/`isOwn`/`isAuthor`) on threads and posts? Do `author` objects always carry an `id`? | `curl -s "$BASE/forum/threads/1" -H "Authorization: Bearer $TOKEN"` for a thread the caller authored, and grep for both | F29 | **P1** |
| **U76** | What does a vote return? What happens on a duplicate `POST …/vote` or a `DELETE` with no vote? | `curl -i -X POST "$BASE/forum/posts/1/vote" -H "Authorization: Bearer $TOKEN"` **twice**, then `DELETE` twice. Record all four bodies and statuses | F30, S40 | **P1** |
| **U77** | Does `sort=unanswered` filter or rank? Does `isPinned` affect server-side ordering under any `sort`? | `curl -s "$BASE/forum/threads?sort=unanswered"` and check whether any returned thread has `isAnswered: true` | S38 | **P2** |
| **U78** | Does the forum list accept `section`/`lesson` or `sectionId`/`lessonId`? | Try all four parameter names against a course with lesson-scoped threads and compare counts | S42 | **P2** |
| **U79** | What does a **locked** thread reject, and with what status? | Lock a thread in the admin dashboard, then attempt a reply, a vote and a report | S41 | **P2** |
| **U80** | Are repeat reports de-duplicated? Does `POST …/report` return a body worth reading? | `curl -i -X POST "$BASE/forum/posts/1/report" -H "Authorization: Bearer $TOKEN" -d '{"reason":"spam"}'` twice | S43 | **P2** |
| **U81** | Is enrolment required to **read** a course forum? | `curl -s -o /dev/null -w "%{http_code}\n" "$BASE/forum/threads?courseId=42" -H "Authorization: Bearer $NON_ENROLLED_TOKEN"` | S44 | **P1** |
| **U82** | Does a `403` body distinguish "not enrolled" from "not the author"? | Trigger both and diff the bodies | S45 | **P2** |
| **U83** | Is `PATCH /forum/threads/:id` author-only, and which fields does it accept? No client exercises it | `curl -i -X PATCH "$BASE/forum/threads/1" -H "Authorization: Bearer $TOKEN" -d '{"title":"x"}'` as the author and as a non-author | forum edit on the web | **P2** |
| **U84** | Is either surface rate-limited, at what threshold, and what does the `429` body say? | Post 20 forum replies in a minute | S14 | **P2** |
| **U85** | What actually advances `completedModules`? | Ask. Nothing in any client can move it, and no endpoint is documented | E12 | **P1** |
| **U86** | The **assignment-submission** upload path, accepted MIME types and size limit | Ask. The request contract accepts `files: [{ url, name, cloudinaryPublicId }]`, implying a client-side Cloudinary upload with **no documented signing endpoint** | E13 | **P1** |
| **U87** | Quiz response shapes — the graded-result body, list and detail shapes, the question-type vocabulary, attempt limits, timers | Ask. **All of it is undocumented and unimplemented.** Do not build speculatively | E15 | **P2** |
| **U88** | Session and attendance shapes — **every field** | Ask. Entirely undocumented | E16 | **P2** |
| **U89** | Q&A (`/questions`) list and detail shapes | Ask — but settle E17 first (two overlapping discussion APIs). Do not implement both | E17 | **P2** |
| **U90** | What happens to a deleted user's UGC? | Ask. Delete a test account through the dashboard flow and re-read its threads and messages | S47, E4 | **P1** |
| **U91** | What endpoint does the existing `/delete-account` dashboard page call, and what does the confirmation email contain? | Ask, or walk the flow with a test account and watch the network tab | E4 | **P2** |
| **U92** | Is `offerData.videoUrl` officially part of the slot contract? It is **used in production** and absent from the documented shape | Ask. Then `curl -s "$BASE/courses/42/modules" -H "Authorization: Bearer $TOKEN"` and grep for it | F34 | **P2** |

### 6.8 Loose ends recorded elsewhere

| ID | Unknown | Note | Pri |
|---|---|---|---|
| **U93** | The `PASSWORD_TOO_LONG` threshold | The code exists server-side, so a maximum exists. The client enforces a minimum of **8** everywhere, no maximum, no character-class rule, no strength meter, and never trims. Ask for the number | **P2** |
| **U94** | The **OTP expiry window**, the attempt limit behind `TOO_MANY_ATTEMPTS`, and whether that limit resets on a resend | The client never displays a countdown — it only reacts to `OTP_EXPIRED`. A website that shows "expires in 5:00" needs the real number | **P1** |
| **U95** | The status code and `code` for a **duplicate email** on sign-up | Likely `400`/`409` with a Better Auth code. `curl -i -X POST "$BASE/api/auth/sign-up/email"` with an existing address | **P1** |
| **U96** | The rate limits on `/api/auth/sign-in/email`, `/api/auth/email-otp/reset-password` and `/api/auth/email-otp/verify-email` | Only `send-verification-otp`'s 3/60 s is recorded. See S14 | **P1** |
| **U97** | `https://wa.me/9705478100` — the customer-care link has **no country code**, and `wa.me` requires a full international number | Not an API question, but it is broken in the mobile app and would be broken on the web. **The web build should use `9779705478100`** | **P2** |
| **U98** | Whether a `429` on a first request can strand a visitor with **no retry button** | The client marks 4xx as non-retryable, so the default error view offers no retry. Correct for most 4xx; wrong for `429`. A web build should special-case it with a cooldown | **P2** |
| **U99** | Where the state-container error observer is wired | Documented as one of the bootstrap's four error sinks, with no concrete assignment found in the code path read. Possibly simply unimplemented. Web-side concern only insofar as the site should have a real one | **P2** |

---

## 7. The shortest path through this list

If the backend team can only answer a handful of things before the web build
starts, these are the ones that stop work:

1. **U1 + U2** — CORS, and `Access-Control-Expose-Headers: set-auth-token`. Without
   these, nothing works and the failure looks like a client bug.
2. **U3 + B2** — bearer or cookie? Decide before any session code is written.
3. **U15 + U16** — is the public catalogue anonymously callable? This decides
   whether there is a public website at all.
4. **U31/U33 + B3** — how the browser authenticates the SSE stream, and whether
   anything in front of the API buffers it.
5. **U42 + E1** — `lessons[]` on the preview's sections. The course page's largest
   content area is empty without it.
6. **D7 + D8 + U20** — document and confirm `POST /transactions/:id/payment-proof`
   and `GET /settings/payment-qr`. They are the website's entire checkout and
   **neither is written down anywhere.**
7. **B6** — how long manual review takes. The copy cannot ship without a number.

Everything else degrades the site; these seven stop it.

---

## Spec gaps found by the completeness sweep

A cross-document sweep over all sixteen files in `docs/web/` checked four things:
that every endpoint, screen, cubit, model and shared component the app contains
appears somewhere in the set; that no two chapters contradict each other; that
every `docs/web/NN-…` filename referenced actually exists; and that the set is
ready to be concatenated into one brief.

**Coverage came out clean.** All **103** endpoint paths in the app's service
layer and endpoint-constants file are specified in at least two chapters; all **36** app routes appear in
both `00-START-HERE.md` (Start Here) §6 and
`12-app-shell-navigation-and-global-behaviour.md` (App Shell & Navigation) §2
with identical proposed web URLs; every screen, every cubit, every model and
**all 26** shared components in `lib/config/feature_custom_widgets/` are
specified, the components exhaustively in
`11-design-system-and-components.md` (Design System). No endpoint, screen or
component is missing from the set.

### Already fixed in place by the sweep

Recorded here so nobody re-opens them, and so the backend team can see which
contradictions were resolved *against the code* rather than left as questions.

| # | Was | Now | Resolved against |
|---|---|---|---|
| **X1** | `00-START-HERE.md` listed only chapters `00`–`12`. `90-WEB-BUILD-SPEC.md`, this chapter and `99-AI-BUILD-PROMPT.md` were **absent from the manifest, the reading order and the "by what you are building" table** — a reader of the front door would never learn the engineering plan existed | All three are in the manifest with a one-line description, `90` is the fourth non-negotiable read, and the backend-questions table points here for the full list | — |
| **X2** | `02-auth-and-account.md` cited six filenames from an abandoned numbering (`01-overview-and-architecture.md`, `03-catalogue-and-discovery.md`, `06-learning-and-progress.md`, `07-notifications.md`, `08-design-system.md`, `09-build-spec.md`) — none exists | Rewritten to the real filenames with titles | the file listing |
| **X3** | `08-community-forum-and-chat.md` cited `09-notifications-and-realtime.md` three times — does not exist | `09-notifications.md` (Notifications) | the file listing |
| **X4** | `04-course-detail-and-curriculum.md` §2 and §18 item 4 told the team to serve **`/courses/:slug`** | **`/courses/:id/:slug`** canonical with `/courses/:id` `301`-ing to it, as `12` §2.3 and `90` §8 already said. The API is id-addressed and there is no lookup-by-slug endpoint | `12` §2.3, `00` §6.3, `90` §8 |
| **X5** | `04-course-detail-and-curriculum.md` — the chapter that owns the conversion page and its CTA — **never named `/checkout/:courseId`**. Its §18 said only "the CTA hands off to `POST /enrollments/intent`", which reads as "call it from this page" and contradicts `05` §19.3 ("a page, not a sheet") | §8.3 now carries a web-translation note and §18 item 1 states the CTA **navigates to `/checkout/:courseId`**, and sends a signed-out visitor to `/login?next=/checkout/:courseId` | `05` §19.3, `12` §29.7 |
| **X6** | `05-enrollment-payments-transactions-refunds.md` §5 said an anonymous caller gets "preview only, via `GET /courses/:id`" | **`GET /courses/:id/preview`** — the only payload carrying `sections`, `lessons`, `instructors`, the rating breakdown and `myEnrollmentStatus` | `04` §2, S16 above |
| **X7** | `90-WEB-BUILD-SPEC.md` §17 numbered its blockers **`B1`–`B18`** while §1 of this chapter numbers **`B1`–`B9`** — nine ids meaning two different questions each, in a document that will be merged into one file | `90` §17 is now **`W1`–`W18`**, with a note naming this chapter as the consolidated owner of every backend ask | — |
| **X8** | `99-AI-BUILD-PROMPT.md` cited `B3`, `B4`, `B6/B13`, `B7/C6`, `B9`, `B15` — silently spanning both `B` spaces *and* both `C` spaces (this chapter's checkout `C1`–`C6` vs `08`'s chat `C1`–`C9`) | Every citation now names its chapter | — |
| **X9** | `09-notifications.md` §28.1 ends "Take **Option A**" (`fetch` + bearer). `90` §6.1 adds an **Option D** — a same-origin SSE pass-through — that the cookie decision in `90` §3 makes the natural answer, and `09` never mentioned it | `09` §28.1 now points forward to Option D and says when to prefer it | — |
| **X10** | `12-app-shell-navigation-and-global-behaviour.md` §2 is titled "**The complete** route table" but is the *app's* inventory: `/checkout/:courseId` and the legal/help pages live 2 400 lines later in §29.7 | §2 now opens with a banner saying it is not the sitemap and naming §29.7 and `05` §7/§19 | — |
| **X11** | `00-START-HERE.md` §7 carried a **third** milestone plan, agreeing with neither `90` §15 (M1 = catalogue, M2 = accounts, M5 = notifications+refunds, M6 = community+hardening) nor `99` (M1 = auth, M2 = catalogue, M0–M7) | `00` §7 now follows `90` §15 row for row and carries a banner explaining that `99` deliberately re-orders M1/M2 and that **the M-numbers are not interchangeable between chapters** | `90` §15, `99`'s own mapping table |
| **X12** | Four chapters had an identically-titled `## 2. Endpoint inventory`. In the merged file the first wins the `#2-endpoint-inventory` anchor, so `04`'s own contents link would have jumped into `03` | Retitled "— catalogue" (`03`), "— course detail" (`04`), "— money" (`05`), "— promotions" (`10`), and `04`'s link updated. **Zero anchor links now break on merge** | — |
| **X13** | The 43-row `CourseModel` field table exists twice — `03` §5 and `04` §5.1 — with no statement of which wins | Contents verified **identical** (same 43 fields, same aliases). `04` §5.1 now names `03` §5 as owner of the wire contract, itself as owner of detail-page null behaviour, and says to change both together | field-by-field diff |
| **X14** | Six chapters wrote "this document" meaning the chapter, which reads wrong once the files are one file | All rewritten to "this chapter" | — |

### Still open — needs a decision or an owner

| # | Item | Who | Priority |
|---|---|---|---|
| **X15** | **Thirteen chapters carry their own `## Contents` section** (`01`–`12` and `90`; `00`, this chapter and `99` do not). After demotion these become thirteen `### Contents` sections sitting under the generated top-level table of contents. They are genuinely useful navigation in a 37 000-line document, so this is a **decision for whoever runs the merge**, not a defect: keep them (and say so in the generated TOC's preamble) or strip them. **Do not strip them silently** — `04`'s is the only one with working anchor links, and they now all resolve. | merge owner | **P2** |
| **X16** | **Fourteen heading slugs repeat across chapters** and will collide in a *generated* table of contents: `scope` (13 chapters), `contents` (13), `request` (4), `state` (3), `1-surfaces-routes-and-ownership` (3), `2-endpoint-inventory--defined-vs-actually-called` (3), `30-unverified-items` (2), `24-permissions-and-gating-matrix` (2), `27-traps-checklist--do-not-fix-these` (2), `3-endpoint-reference--requests-and-responses` (2), `refunds` (2), `appearance` (2), `motion` (2), `response-envelope` (2). No *authored* link depends on any of them — every in-file anchor link in the set resolves and none is ambiguous — but the merge script **must** de-duplicate anchors (append `-1`, `-2`, … the way GitHub does, or prefix each chapter's anchors) or the generated TOC will send every "Scope" entry to chapter `00`. | merge owner | **P1** |
| **X17** | `90-WEB-BUILD-SPEC.md`'s sibling table (its Scope section) lists chapters `01`–`12` but **not this chapter or `99`**. Its §17 now points here, which covers the load-bearing case; adding two rows to that table would close it properly. | doc owner of `90` | **P2** |
| **X18** | **Provenance, not a defect.** Several chapters describe the iOS purchase gate — `inAppPurchasesAvailable` and `kPurchasesUnavailableMessage` in `lib/core/utils/purchases.dart` — including the exact string *"This course isn't available for enrolment in the app right now."* That file exists on the branch the brief was written against (`ios_pay_blocker`), **not on the branch currently checked out**, so a reviewer who greps the working tree will not find it and may think it was invented. It is real, and the quoted string is byte-exact. If anyone re-verifies the brief against the repo, check out that branch first. | doc owner | **P2** |
| **X19** | Three chapters open with a bold `**Scope.**` paragraph (`03`, `10`, `11`) where the other thirteen use a `## Scope` heading. Harmless — both satisfy "one `#`, then scope" — but the three will not appear in the generated TOC alongside the others. Cosmetic. | merge owner | **P2** |

### What the sweep did **not** find

Stated explicitly, because absence of these is the useful result:

- **No uncovered endpoint.** Every path in the app's service layer and endpoint
  constants file is specified, including the ones the app declares but never
  calls (`GET /courses/:courseId/quizzes`, `/sessions/:id`, `/questions/:id`,
  `/courses/:courseId/attendance/me`, `PATCH /lessons/:lessonId/progress`,
  `GET /chat/unread`, `GET /courses/:courseId/chat/unread`,
  `GET /forum/threads/:threadId/posts`, `GET /certificates`,
  `GET /certificates/verify/:uid`, `GET /transactions/:id/invoice`) — each marked
  as never-called rather than quietly omitted.
- **No uncovered screen, cubit or model**, and no shared component missing from
  `11-design-system-and-components.md` (Design System).
- **No disagreement** on: the base URL, the `set-auth-token` header spelling, the
  `{ data, page, limit, hasMore }` envelope and its missing `total`, the
  `limit` default of 10 / maximum of 100, the brand primary `#E91E64`, the
  `radius 4` / `radiusImage 0` pair, the four `MyEnrollmentStatus` values and
  their camel/snake aliases, the 39-value notification-type catalogue, the
  `phoneNumber` + `file` proof-upload parts, the four transaction statuses, or
  the `409`-recovery sequence.
- **No chapter opens with a cover page**, every file has exactly one `#`
  heading, and **no heading level is skipped** in any of the sixteen files.
- **eSewa is confined and labelled.** All ten chapters that mention it
  (`00`, `01`, `04`, `05`, `06`, `07`, `12`, `90`, this one, `99`) mark it out of
  scope or phase two; no chapter presents it as the website's checkout, and no
  eSewa constraint (gateway redirect, `success_url`/`failure_url`,
  `providerRef` poll, `POST /payments/:provider/initiate`) leaks into the manual
  flow.

### The purchase path, walked end to end as a reader

The question the set exists to answer — *how does a person buy a course on this
website, including when it goes wrong* — is answerable without falling off,
**after X5 above**. Before that fix the trail broke at step 2 of 10.

| Step | Where the reader finds it |
|---|---|
| 1. Land on a course page, read the price | `04` §7, `03` §5 (`price` / `discountedPrice` as decimal strings) |
| 2. Press the CTA and arrive at checkout | `04` §8.3 + §18 item 1 → `/checkout/:courseId`; `12` §29.7; `05` §19.3. **This was the broken link (X5).** |
| 3. Sign in first if needed | `/login?next=/checkout/:courseId` — `02` §7 (the redirect guard), `12` §29.6, `90` §3.8 |
| 4. Pick a plan (whole course vs installment bundles, owned ones unselectable) and optionally type a coupon | `05` §9, bundles from `GET /courses/:id/modules/bundles` |
| 5. `POST /enrollments/intent` with `provider: "manual"` | `05` §4 — request, both response shapes, every error |
| 6. Free course short-circuits with `isFree: true` and no `payment` object | `05` §6, including its two traps |
| 7. A returning student's `intent` `409`s | `05` §7.7 and §10 — `GET /transactions?status=pending`, match on `courseId` **and** `pending`, then `GET /transactions/:id`; `paymentProofUrl` already set means skip the form and show "under review". A `409` with no pending row means already enrolled |
| 8. Show the QR from `GET /settings/payment-qr`, handle the empty-string case | `05` §7.2 |
| 9. Upload the screenshot: multipart `phoneNumber` + `file`, both response envelopes, a failure returning to `awaitingProof` **without losing the QR** | `05` §7.3, §7.4 |
| 10. "Under review", and how the student learns the outcome | `05` §7.5, §7.10 — `myEnrollmentStatus` on `GET /courses/:id/preview` is the only signal; `04` §8.3 forbids a request on `isPendingVerification` |
| When it goes wrong: rejection | `05` §7.8 — `status: "failed"` + `adminRemarks` (and its three aliases); retry is a **fresh `intent`**, never `initiate` |
| When it goes wrong: refund | `05` §13 — `POST /refunds`, the policy, the request sheet, approved/rejected states |
| Receipts and the order page | `05` §11, §12; signed time-limited URLs that must never be cached (§7.9) |
| Reload, two tabs, cold landing | `05` §19.5, `90` §5.8 and its acceptance table |

Everything on that path is grounded. The two things still unanswered are both
**copy**, not mechanism: the review SLA (`B6` here, `W13` in `90` §17) and the
proof upload's real MIME/size limits (`C2` here, `W5` in `90` §17). Neither
blocks the build.
