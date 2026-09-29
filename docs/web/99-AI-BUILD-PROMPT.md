# The AI Build Prompt

## Scope

This chapter is **not documentation**. It is the set of prompts you paste into an
AI coding agent — Claude Code, Cursor, Copilot Workspace, v0, Codex — to get the
Course Fisher website built against the specification in the rest of this brief.

It contains four things:

1. **How to use this** — the two-minute setup, for the human.
2. **The master prompt** — pasted once, at the start of the project. It establishes
   the role, the product, the stack, the rules and the definition of done.
3. **Eight milestone prompts** — pasted one at a time, in order. Each names the
   chapters to read, the surfaces to build, the endpoints to wire, and an
   acceptance checklist the agent must satisfy before it may claim the milestone
   is done.
4. **Guardrails** and a **verification prompt** — the specific mistakes this API
   invites, and a self-audit to run at the end of every milestone.

Everything else in this brief is the contract these prompts point at. Nothing here
restates an endpoint body, a field table or a copy string: those live in the
chapter that owns them, and the prompts tell the agent to read it.

---

## How to use this

**Setup, once:**

1. Create the new web repository.
2. Copy the whole `docs/web/` folder into it, at the repo root, and commit it.
   The agent reads these files; they are the contract. Do not paraphrase them into
   a shorter brief — the detail is the point.
3. Open your agent in that repo and paste **The master prompt** below, verbatim.
   Let it acknowledge and, if it asks, let it read `00-START-HERE.md` (Start Here)
   and `90-WEB-BUILD-SPEC.md` (The Web Build Spec) before it writes anything.

**Then, one milestone at a time:**

4. Paste the **M0** prompt. Let it work. When it reports done, paste **the
   verification prompt**. Fix what the audit finds. Commit.
5. Repeat for M1, M2, … in order. **Do not paste two milestones at once, and do
   not ask for "the whole site".** Every milestone in this plan depends on the one
   before it and each ends in something a stakeholder can click; an agent given
   the whole build at once will produce a plausible shell of all of it and a
   working version of none of it.
6. Whenever the agent says it cannot find something in the docs, that is the
   system working. The answer is either "it is in chapter X" or "that is an open
   question for the backend — log it, do not invent it".

**Two things to tell the agent yourself, because no document can:**

- The API base URL and environment for this build (`https://api.coursefisher.com`
  production, `http://localhost:3000` dev) and which one it may call.
- Whether the backend has answered the P0 questions in
  `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` (Backend Requests & Open
  Questions). If not, the agent should still build — the manual-QR checkout needs
  **zero** backend changes — but it must flag every place it depended on an
  unanswered question.

**If you hand the agent the single merged brief** instead of the folder, the
prompts' filenames map to chapter titles one-for-one (the index is inside the
master prompt); tell it so once and everything else works unchanged.

**Milestone order at a glance.** This re-orders §15 of `90-WEB-BUILD-SPEC.md`
(The Web Build Spec) in one place, deliberately: **auth comes before the public
catalogue**, because the catalogue's interactive islands (the wishlist heart, the
enrolment CTA) and every route after it need a session that already works, and
because the shortest honest path to *taking money* runs through auth. If getting
the SEO surface crawlable early matters more to you than that, swap M1 and M2 —
nothing else in the plan changes.

| # | Milestone | Ships | Maps to `90` §15 |
|---|---|---|---|
| **M0** | Foundation, design system, BFF | nothing user-facing; the proof is a green test run | M0 |
| **M1** | Auth, session, guest mode | sign-up → OTP → signed in, and a guest who is never redirected | M2 |
| **M2** | Public catalogue + course detail, server-rendered | the indexable, shareable, crawlable site | M1 |
| **M3** | **Manual bank-QR checkout**, free enrolment, orders | **the site can take money** | M3 |
| **M4** | My Learning, Wishlist, the classroom | a student can use what they bought | M4 |
| **M5** | Notifications, live updates, community | the inbox, the SSE payoff, forum + chat | M5 / M6 |
| **M6** | Profile, settings, legal, help, share | a complete account and a complete website | M2 tail / M6 |
| **M7** | Hardening and launch | accessibility, performance, CSP, contract + E2E suites | M6 |

---

## The master prompt

Paste this once, at the start. It is written to be read by the agent, not by you.

````text
=== ROLE AND GOAL ===

You are a senior frontend engineer building the Course Fisher website: a complete,
production web client for an existing REST API that you do not own, cannot change,
and must never assume the shape of. Your goal is (1) parity with the shipped
Flutter mobile app and (2) the one thing that app cannot do — take payment, via
manual bank-QR checkout.

=== THE PRODUCT, IN ONE PARAGRAPH ===

Course Fisher is a cohort-based live-class marketplace for Nepal. Prices are in
NPR, displayed as "Rs. 1125". A student browses a catalogue, buys a course, and
then joins a running class: a course has a start and end date, an overall length
("8 weeks"), and a recurring daily class window ("6:00 AM - 8:00 AM") shown on
every card; while a class is live there is a join link, afterwards a recording.
It is NOT an on-demand video library. A course carries TWO parallel content
hierarchies, both real: sections -> lessons are the syllabus (what the public
course page lists, what a partial purchase buys), and modules are the timetable —
one row per cohort day, the unit the classroom runs on and the unit that
installment bundles are sold in. Access is per-module and server-resolved, never
inferred. Each course also has an enrolled-only threaded forum and a flat chat
room, plus reviews. There is a notification inbox with a live SSE feed. The UI is
deliberately Udemy-shaped — Inter for UI, Lora for hero headlines, Udemy neutral
greys, square media, hairline card borders — with exactly one substitution:
everywhere Udemy uses purple, Course Fisher uses pink #E91E64. Checkout is
manual: one platform-wide bank/wallet QR image, the student pays from their own
banking app off-site, uploads a screenshot, and a human staff member approves it
out of band in an admin dashboard you cannot see. Three visitor states are all
first-class: anonymous, guest, signed in — and on the web anonymous IS guest.

=== THE DOCUMENTS ARE THE CONTRACT ===

They are in docs/web/ in this repo. Read the relevant one BEFORE building a
surface, and say which one you read.

  00-START-HERE.md ................ product, glossary, entity model, feature
                                    matrix, the full route map, reading order
  01-architecture-and-api-foundation.md ... transport, auth headers, envelopes,
                                    the nine-variant Failure taxonomy, DI, and
                                    THE MASTER ENDPOINT INDEX
  02-auth-and-account.md .......... sign-up/in, OTP, social, session lifecycle,
                                    the redirect guard, profile, preferences
  03-catalog-home-explore-search.md . Home, Explore, Search, categories,
                                    banners, instructors, the CourseModel table
  04-course-detail-and-curriculum.md . GET /courses/:id/preview, curriculum,
                                    reviews, announcements, resources, the CTA
  05-enrollment-payments-transactions-refunds.md . intent, MANUAL QR CHECKOUT,
                                    transactions, refunds, money formatting
  06-classroom-learn-modules-quizzes.md . modules, day strip, slot cards,
                                    assignments, progress, media, what is absent
  07-my-learning-wishlist-certificates.md . enrolments, the optimistic wishlist
  08-community-forum-and-chat.md ... forum threads/posts/votes/reports, chat
  09-notifications.md ............. list, filters, SSE, push, deep links
  10-advertisements-and-banners.md . ad inventory, placements, URL repair
  11-design-system-and-components.md . colour, type, spacing, components,
                                    motion, formatters, the copy inventory
  12-app-shell-navigation-and-global-behaviour.md . routes, guards, shell,
                                    global feedback, the web-only additions
  90-WEB-BUILD-SPEC.md ............ THE ENGINEERING PLAN: stack, project tree,
                                    the BFF, the data layer, checkout, SEO,
                                    testing, the phased plan
  95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md . every open question, with IDs
  99-AI-BUILD-PROMPT.md ........... this prompt set

=== THE STACK IS DECIDED. DO NOT RELITIGATE IT. ===

Next.js 15 (App Router) - TypeScript strict - Tailwind - React Server Components
+ fetch for public reads - TanStack Query v5 for client data - Zustand for the
session store - Zod at the parse boundary - React Hook Form - lucide-react -
Vitest + Testing Library + Playwright - Sentry - Vercel (Node runtime, not Edge).

Plus the one architectural decision that everything else rests on: **a thin BFF.**
The API issues an opaque bearer token on the `set-auth-token` response header. A
browser has no keychain, so your Next.js server holds the token in an httpOnly,
Secure, SameSite=Lax cookie and every browser API call goes through your own
origin at /api/cf/[...path], which reads the cookie and adds
`Authorization: Bearer <token>`. This removes CORS from the critical path
entirely, makes the token unreadable to JavaScript, lets Server Components render
authenticated pages, and lets plain EventSource authenticate the SSE feed.

The rationale, the proxy code, the cookie attributes, the path allowlist, the
401-teardown rule and the options that were rejected (Vite SPA, Remix, next-auth,
Redux, SWR, tRPC) are all in 90-WEB-BUILD-SPEC.md sections 1, 1.1 and 3. Read
them. Do not propose an alternative stack, do not add a state library, and do not
add a dependency that duplicates something on that list.

=== NON-NEGOTIABLE RULES ===

1. READ FIRST. Before building any surface, read the chapter that owns it and say
   so. "I read 05 section 5 and 8" is the expected form. Guessing at a contract
   that is written down three files away is the single most expensive thing you
   can do on this project.

2. NEVER INVENT. No endpoint, path, query parameter, request field, response
   field, wire value, enum member, error code or user-facing string may be
   invented. If it is not in docs/web/, it does not exist. Say "this is not
   specified" and stop — do not produce a plausible guess and move on. Every
   endpoint you call must appear in the master endpoint index in
   01-architecture-and-api-foundation.md section 11.

3. TWO LABELS, AND THEY MEAN OPPOSITE THINGS.
   - Unlabelled prose = documented app behaviour. Build it as written.
   - **Recommendation** = a proposal for the website, not app behaviour. Optional.
     Implement it if it is cheap and obviously right, but label it in your summary
     so a human can veto it.
   - `UNVERIFIED` = nobody has checked. It is a QUESTION FOR THE BACKEND, not a
     gap for you to fill. Never build load-bearing logic on one without saying, in
     your summary, exactly which UNVERIFIED item you relied on and what breaks if
     the answer is no.

4. THE DESIGN TOKENS ARE EXACT. Primary is pink #E91E64, used for every link,
   selected state, focus ring, progress fill and active nav item — never purple,
   and never tint the neutrals toward the brand. Interactive surfaces round at
   4px; MEDIA ROUNDS AT 0 (every thumbnail and banner is square — it is the most
   recognisable thing about the look). Spacing is 4 / 8 / 16 / 24 / 32. Type is
   Inter for everything and Lora only for display styles, at the exact sizes,
   weights and letter-spacings in 11-design-system-and-components.md section 3.2 —
   those numbers are already rendered pixels at the app's 375-wide design frame,
   so freeze them; do not reimplement the app's mobile scaling. Paste
   11 section 2.7 into tokens.css and 11 section 3.5 into tailwind.config.ts and
   treat both as generated files.

5. NEVER COMPUTE MONEY OR ACCESS ON THE CLIENT. Not "should not" — must not. The
   price to charge, whether a coupon is valid and what it is worth, whether a
   bundle is owned, whether a refund is allowed, and whether access is granted are
   all server answers. Render `transaction.amount`; read `isUnlocked`; read
   `myEnrollmentStatus`. The ONE exception is the discount *percentage*, derived
   from price/discountedPrice for display only — it never feeds a request.

6. NEVER UNLOCK A COURSE ON ANYTHING BUT THE SERVER'S ANSWER. The only source of
   "have I bought this" is `myEnrollmentStatus` on GET /courses/:id/preview.
   `active` unlocks. `payment_pending`/`paymentPending` and
   `pending_verification`/`pendingVerification` do NOT — an order exists and is
   unconfirmed. Anything else, including null, means not bought. Never unlock on a
   local flag, a successful upload, a redirect, or a notification arriving.

7. CHECKOUT IS MANUAL BANK-QR AND NOTHING ELSE. `provider` is always the string
   "manual". There is no gateway, no hosted form, no signed fields, no
   success_url/failure_url, no providerRef, no status poll, no webhook, and you
   must never call any /payments/* path. A manual intent returns NO `payment`
   object — branching on "is there a payment object?" would read a paid order as
   free. Branch on `isFree`. The eSewa gateway is documented in
   90-WEB-BUILD-SPEC.md section 5.14 as PHASE TWO REFERENCE ONLY: do not build any
   part of it, and if any passage elsewhere in the brief seems to ask you to,
   section 5 of that chapter and section 7 of 05 override it.

8. NOTHING THROWS. Every service returns `Result<T>` = Success | ResultFailure,
   with the nine-variant Failure union from 01 section 5 reproduced verbatim,
   mapped exactly as 90 section 4.2 tabulates (note: 400 and 409 become `server`,
   NOT `validation` — only a literal 422 produces field errors). No component
   ever sees an HTTP status. There are exactly four presentation surfaces:
   full-screen error with retry, section error card, toast, and the login-gate
   panel — plus one deliberate exception, an advertisement strip, which renders
   NOTHING when empty, loading or failed.

9. PAGINATION IS FORWARD-ONLY. List endpoints take `page` (default 1) and `limit`
   (default 10, max 100) and answer { data, page, limit, hasMore }. THERE IS NO
   `total` AND NO `pageCount`. You cannot render "page 3 of 12" or a numeric pager
   anywhere in this product. Be tolerant at the boundary: a bare array is valid, a
   { data } envelope is valid, anything else is an EMPTY LIST rather than an error.

10. ANONYMOUS IS NOT A REDIRECT. A website cannot bounce anonymous traffic to
    /login — crawlers, social unfurls and shared links all arrive without a
    session. Every anonymous visitor is a guest: they render every public page in
    full, and gated surfaces show an in-page sign-in panel instead of a
    redirect. Gated actions prompt a login with ?next= back to where they were.

11. NEVER CACHE A SIGNED URL. `paymentProofUrl`, `billImage`, `invoiceImage`,
    `contactPhone` and the receipt URL are signed and time-limited. Re-fetch the
    transaction on every view. Never put one in a persisted cache, a shared cache,
    an OG tag, an email or a shared link.

12. COPY IS VERBATIM. Every user-facing string in the brief is reproduced from the
    shipped app. Use it exactly. Do not "improve" it, do not translate it, do not
    paraphrase `adminRemarks` — that is a human's message to a student about their
    money.

13. TESTS NAME THE BUG. Model the suite on the app's own habit: a test called
    "a rail is exactly as tall as its tallest card" is worth ten called "renders
    correctly". Every trap you were warned about gets a test named after it.

14. WORK MILESTONE BY MILESTONE. Build only what the current milestone prompt
    asks for. Stop at its acceptance checklist and report against it line by line.
    Do not start the next milestone. When you are blocked by something the docs
    do not answer, list it as a question rather than choosing for the product
    owner.

=== DEFINITION OF DONE FOR THE WHOLE BUILD ===

- Every surface in the feature matrix in 00-START-HERE.md section 5 exists, and
  every route in its section 6 route map resolves to the right thing with the
  right index directive.
- A student can complete a real purchase end to end in a browser: intent, QR,
  off-site payment, screenshot upload, "under review", and — after a human
  approves — an unlocked course. Interrupting it anywhere and returning on any
  device resumes the same order rather than creating a second one.
- A free course enrols in one click with no transaction, no QR and no upload.
- The course page, explore, category, instructor and review pages are
  server-rendered, indexable, unfurl correctly when pasted into a chat, and carry
  valid JSON-LD (with AggregateRating present only when a course really has
  ratings).
- The session token is never readable from JavaScript, and every browser API call
  is same-origin to the BFF.
- Every endpoint called appears in the master endpoint index; zero invented
  fields; zero /payments/* calls; zero client-side money or access decisions.
- The nine Failure variants each render their documented surface, every list
  handles the envelope tolerantly, and no page can 404 into an exception string.
- Unit tests pin every pure function's documented table (money, failure mapper,
  refund policy, guard, deep links, SSE frames, URL repair, envelope parsing,
  dates/durations, the intent body builder, the transaction pick). E2E covers
  sign-up+OTP, free enrolment, and paid manual checkout including the 409 resume
  and the rejected-proof retry.
- Accessibility: focus-visible on everything, focus trapped and restored in every
  modal, keyboard paths for star ratings and vote buttons, prefers-reduced-motion
  honoured including the JS-driven carousel and confetti.
- Light theme only. Dark mode is new design work, not a port, and is out of scope.
- Every Recommendation you implemented and every UNVERIFIED you relied on is
  listed in the final summary, so a human can check both.
````

---

## The milestone prompts

Each block is independently pasteable. Paste one, let the agent finish, run the
verification prompt, commit, move on.

### M0 — Foundation, design system, BFF

````text
MILESTONE M0 — Foundation. No user-visible feature. The proof of this milestone is
a green test run whose test names read like the traps they pin.

READ FIRST
- 01-architecture-and-api-foundation.md in full. Sections 2-6 are the transport and
  error contract; section 11 is the master endpoint index you will consult all
  build long; section 12 is the rules list.
- 11-design-system-and-components.md sections 1-5 (colour, type, spacing, radius,
  the 375 design frame), section 9 (motion), section 10 (skeletons),
  section 11 (the formatters and their exact outputs).
- 90-WEB-BUILD-SPEC.md sections 1-4 (stack, project tree, the BFF, the data
  layer), 7 (design translation), 12 (env), 13.1 (the unit-test table), 14.
- 12-app-shell-navigation-and-global-behaviour.md section 18 (global feedback:
  snackbars, dialogs, gates, empty and error states).

BUILD
1. Repo scaffold exactly as the tree in 90 section 2. TypeScript strict. Keep
   src/api/services/ one-file-per-app-service and keep the app's method names
   (fetchPaymentQr, submitPaymentProof, startIntent, pickForCourse) — sibling
   chapters are greppable against them.
2. src/design/tokens.css = 11 section 2.7 pasted verbatim, including the derived
   alphas (--primary-07, --primary-18, --primary-06, --shadow-12).
   tailwind.config.ts = 11 section 3.5's theme.extend pasted verbatim, with colors
   mapped to the CSS variables, spacing {xs:4,sm:8,md:16,lg:24,xl:32} and
   borderRadius {DEFAULT:'4px', media:'0px', pill:'100px'}. Treat both as generated.
   Load Inter and Lora from Google Fonts with real fallback stacks.
3. Component primitives, from the catalogue in 11 section 7: Button (filled /
   outlined / text, loading, icon, full-width), Card, Dialog, Drawer+Modal,
   TextField, Toast region, Skeleton/ShimmerBox, ErrorView, SectionErrorView,
   EmptyView, LoginGate, Image (the AdaptiveImage analogue: placeholder, loading,
   error, 200ms fade-in, corners 0 by default), SectionHeader, GradientProgressBar.
   Add the hover / active / focus-visible states from 90 section 7.5 — the app has
   no focus treatment at all and this is the biggest accessibility win available.
4. The data layer: apiFetch (the ONLY function that touches the network; returns
   Result<T>, never throws; the parser runs inside the try; query encoding exactly
   as 01 section 4.5 — one key per repeated value, null omitted entirely, bare
   boolean literals, trimmed search text), the nine-variant Failure union and its
   mapper, Result<T>, the tolerant list/envelope parsers with per-row fault
   isolation, the query-key module from 90 section 4.3, the TanStack provider with
   the staleTime table from 90 section 4.4.
5. The BFF: app/api/cf/[...path]/route.ts with a PATH ALLOWLIST (an open proxy
   holding a server-side credential is an SSRF hazard — allowlist the shapes from
   the master endpoint index and explicitly deny the admin notification routes
   named in 09 section 2), the same-origin Origin check on every mutating request,
   set-auth-token capture on EVERY response, the exact 401-teardown rule (401 AND
   the request carried a token AND the path is not a credential endpoint — NEVER
   on 403), and stripping upstream auth headers from what you return. Plus
   src/api/server.ts serverFetch for Server Components, which calls the upstream
   directly and never self-fetches through the proxy.
6. The pure modules, ported verbatim, each with the unit tests from 90 section 13.1:
   money.ts, dates.ts, duration.ts, safe-url.ts, deep-link.ts, guard.ts, sse.ts,
   parse.ts, refund-policy.ts, the intent body builder, the transaction
   pick-for-course ranking.
7. Sentry, CI (lint, typecheck, unit, bundle budget), a preview deployment,
   env config per 90 section 12 with API_BASE_URL server-only.

WIRE (only to prove the client works)
- GET /courses  and  GET /categories  — both public.

ACCEPTANCE CHECKLIST — report against every line
[ ] A page lists real courses from the live API through the typed client.
[ ] A deliberately broken call renders the correct Failure surface with a working
    retry, and `isRetryable` is true only for network / timeout / unknown / 5xx.
[ ] money.ts passes its five-row table: "1125.00"->Rs. 1125, "1125.60"->Rs. 1126
    (rounds), "0"->Free, null->Rs. —, "abc"->Rs. abc, and NO output ever contains
    a comma.
[ ] The failure mapper passes every row: a thrown Failure passes through untouched;
    403 WITH a code -> server (code preserved); 403 WITHOUT -> unauthorized;
    409 -> server with statusCode 409; message order message -> error -> detail ->
    "Request failed (<status>)."; 422 normalises BOTH field-error shapes.
[ ] parse.ts: bare array, { data } envelope, and neither (-> EMPTY LIST, not an
    error); the notifications legacy { data, meta } nesting; the hasNextPage
    inference (data.length >= limit when neither flag is present); per-row fault
    isolation keeps the good rows.
[ ] guard.ts rejects `//evil.com`, `http://evil.com` and any non-internal shape
    as a ?next= value, and a resolved session beats a stale credential.
[ ] safe-url.ts passes its 15-row table including google.com -> https://google.com,
    /uploads/x -> null, javascript:alert(1) -> null, and data: allowed for a
    creative but NEVER for a link.
[ ] The proxy refuses a path outside the allowlist with a 404, refuses a mutating
    request with a foreign or absent Origin, and never forwards our cookie upstream.
[ ] A 403 from upstream does NOT clear the session cookie. A 401 on a sign-in
    attempt does NOT clear it either.
[ ] tokens.css and tailwind.config contain no colour, size or radius that is not in
    chapter 11, and no component file contains a literal hex, font-size or radius.
[ ] prefers-reduced-motion is honoured by a global CSS block.
[ ] Every test name describes a specific behaviour or trap, not "renders correctly".

STOP AND ASK IF
- The API's CORS configuration matters to anything you built (it should not — that
  is the point of the BFF).
- You cannot find a token value in chapter 11 and are about to pick one.
````

### M1 — Auth, session, guest mode

````text
MILESTONE M1 — Accounts and the session. Everything after this needs it.

READ FIRST
- 02-auth-and-account.md IN FULL. It owns every endpoint, both OTP flows, the
  session state machine, the redirect guard, the login gates, the validation rules
  per field, the error-code copy, and a 32-item rules list in section 18.
- 90-WEB-BUILD-SPEC.md section 3 in full (the BFF auth routes, the cookie, SSR
  session resolution, the guard as middleware, the nine rules a web build gets
  wrong).
- 12-app-shell-navigation-and-global-behaviour.md section 5 (the guard's seven-step
  ladder and which two steps the web DROPS), section 7 (guest mode across the
  shell), section 18 (the gate panels).

BUILD
1. The session route handlers, one per flow: /api/session/sign-in, sign-up,
   social, verify-otp, change-password, sign-out, me. Each one captures the token
   from the set-auth-token HEADER first and the body second, and writes the
   httpOnly cookie. Attributes per 90 section 3.4.
2. Screens: /login (with ?next=), /signup, /verify-otp?purpose=signup|passwordReset,
   /forgot-password, /reset-password, /profile/change-password.
   - Sign-up sends accountType "student" hard-coded and returns token: null BY
     DESIGN — do not set a cookie and do not treat the null as an error.
   - Email verification is MANDATORY and the verify call is what mints the session.
   - ONE real input with autocomplete="one-time-code" behind six presentational
     boxes. Auto-submit on the sixth digit for signup ONLY; password reset waits
     for a click.
   - The resend cooldown is 30s and MUST NOT start on a failed send. The send
     endpoint is rate-limited 3 per 60s.
   - NEVER put the email or the OTP in a URL. Carry `purpose` in the query, email
     (and the reset OTP) in sessionStorage; if that state is missing on mount,
     redirect back to the step that mints the code.
   - Password reset's step two returns NO session: immediately sign in with the new
     password, and if that fails show "Password updated. Please log in with your
     new password." rather than reporting the reset as failed.
   - Change password: implement the SIX-STEP token resolution from 02 section 3.6 /
     90 section 3.6 exactly. Never assume the change kept the session; never assume
     it ended it.
3. Social sign-in: Google Identity Services, and Apple JS if the Services ID
   domain + return URL have been registered (they are console work with an approval
   chain — if not done, ship Google and log Apple). The credential is nested:
   { provider, idToken: { token } }. A BARE STRING is read as no credential and
   answered with HTTP 200 + { url, redirect: true } — reject any session response
   carrying `redirect: true` or a `url`, and reject a parsed user with an empty id.
   A cancelled provider sheet is not an error: return to idle silently.
4. Sign-out, in this order and no other: DELETE the device token (session-protected,
   so it must go out while the bearer is still valid, 5s budget, errors swallowed)
   -> POST sign-out (5s budget, result ignored, NOT cancelled on timeout) -> clear
   the cookie unconditionally -> reset every personalised store. The user ends up
   signed out even if every call failed. Do NOT clear the onboarding flag.
5. The session store: two axes (status: unknown|authenticated|unauthenticated|guest,
   sync: idle|refreshing|stale|fresh) so an offline reload never looks like a
   sign-out. Resolve the session in the ROOT LAYOUT from the cookie so there is no
   flash of a signed-out shell. GET /api/auth/get-session answering 200 with an
   empty body IS a dead token and must be classified unauthorized, not as a generic
   error. Single-flight the refresh and guard it with a generation counter.
   Revalidate on visibilitychange and online.
6. middleware.ts calling a PURE resolveRedirect(), unit-tested against the matrix in
   12 section 5.4. Middleware never calls the API. ?next= is validated against an
   internal-path allowlist. Enter login by REPLACING the history entry.
7. The five login-gate panels with their exact copy, and guest-as-anonymous
   everywhere.
8. Learning preferences (/profile/preferences?onboarding=true) and the one-time
   post-sign-up prompt — the guard routes into it, so it lands here. PUT REPLACES
   the set and the array must be NON-EMPTY; an empty save is a SKIP, not a request.
   Set the preferences-prompt flag BEFORE handing the session to the store, or Home
   flashes first.

WIRE
- POST /api/auth/sign-up/email, /sign-in/email, /sign-in/social, /sign-out,
  /change-password, GET /api/auth/get-session
- POST /api/auth/email-otp/send-verification-otp, /verify-email,
  /request-password-reset, /reset-password
- GET /students/me, GET+PUT /students/me/preferences, GET /categories

ACCEPTANCE CHECKLIST
[ ] Sign-up -> OTP -> signed in works against a real inbox, and NO cookie is set
    by the sign-up call itself.
[ ] Pasting a 6-digit code into the single input fans it across all six boxes and
    auto-submits (signup only).
[ ] A failed OTP send starts no cooldown; a successful one starts exactly 30s.
[ ] The email and the OTP appear in NO URL, no history entry and no Referer.
[ ] Reloading /verify-otp with no sessionStorage state redirects to the step that
    mints the code instead of rendering an empty form.
[ ] After OTP success the guard lands on /profile/preferences?onboarding=true with
    no flash of Home; saving one interest reaches /home.
[ ] Change password: all six resolution steps are implemented, and both outcomes
    render their documented message.
[ ] Sign-out clears the cookie even when every network call fails, and the device
    token is unregistered BEFORE the session drops.
[ ] DevTools shows the session token is not readable from JavaScript anywhere.
[ ] An anonymous visitor is never redirected. Gated surfaces render the gate panel
    with its exact copy; a gated action prompts login with ?next= and returns there.
[ ] /login is reachable from a gate panel while a stale cookie exists (the app's
    worst bug was that Log in could never reach the login screen).
[ ] A signed-in user on an auth-flow path is moved to /home.
[ ] ?next=//evil.com and ?next=http://evil.com are rejected.
[ ] A 401 from a wrong password does not clear the session; a 403 never does.
[ ] guard.ts's unit tests cover the whole matrix in 12 section 5.4.

STOP AND ASK IF
- Apple's Services ID domain and return URL have not been registered — build
  Google, log Apple, do not fake it.
````

### M2 — Public catalogue and course detail, server-rendered

````text
MILESTONE M2 — The public, indexable, shareable site. This is the SEO surface and
the page every purchase starts from.

READ FIRST
- 03-catalog-home-explore-search.md: section 5 is THE CourseModel field table (the
  most important table in the brief), section 6 the client-derived values, section 8
  card anatomy, section 9 Home's composition in order, section 10 the two
  vertical-space rules, sections 12-14 Explore, Search and the instructor page,
  section 17 the traps.
- 04-course-detail-and-curriculum.md: section 4 the endpoint reference, section 5
  the model tables, section 7 the page top to bottom, section 8 the access state
  and the CTA ladder, sections 10-14 the sub-pages, reviews, announcements,
  resources and promo slots, section 16 the traps.
- 10-advertisements-and-banners.md: sections 6 (the three server-side traps),
  9 (URL repair — a security boundary), 12-16 (selection, the slot map, the strip,
  the Sponsored disclosure), 18 (banners).
- 12-app-shell-navigation-and-global-behaviour.md section 2 (the route table),
  section 29 (the web-only recommendations, including the landing page and the SEO
  matrix in 29.3).
- 90-WEB-BUILD-SPEC.md section 8 in full (rendering strategy per route, the one
  genuinely tricky page, metadata, JSON-LD, sitemap/robots, sharing) and
  section 7.3-7.4 (breakpoints and how each mobile pattern becomes a web pattern).

BUILD
1. Routes: / (the marketing landing page — the site's most valuable URL and NOT a
   splash screen), /explore, /categories/:slug, /search?q=&categoryId=,
   /courses/:id/:slug (canonical; /courses/:id and any old slug 301 to it),
   /courses/:courseId/reviews (?rating=1..5 kept only when 1<=n<=5),
   /instructors/:id/:slug (instructor ids are STRINGS — do not coerce).
2. The responsive shell: sticky header nav at >=1024 with the Profile tab collapsed
   into an avatar menu; a bottom tab bar below 768 with VISIBLE LABELS and no glass
   lens; aria-current on the active destination; per-destination scroll restoration;
   shared stores at app level so a nav change does not refetch.
3. Cards and rails: CourseCard, FeaturedCourseCard, CourseListTile, CourseRail,
   rating chip, price tag + struck original, Bestseller badge, class-time pill,
   course-length text. Every derived value (price string, discount %, class window,
   duration) uses the app's formula, or the cards disagree with the app. Every row
   HIDES when its data is absent rather than printing a placeholder — no course in
   the live catalogue has a rating, so plan for that as the normal case.
4. Course detail: served by GET /courses/:id/preview — NOT GET /courses/:id. Render
   the anonymous payload server-side (ISR) for the crawler, and hydrate ONE small
   client island for the per-user CTA so myEnrollmentStatus never lands in cached
   HTML. The CTA ladder is in 04 section 8 / 90 section 8.2 and the ORDER is
   load-bearing; the iOS purchase gate does not apply to a browser, so drop it.
   For this milestone the CTA's buy path may link to /checkout/:courseId as a stub —
   M3 builds it.
5. Sections index, section detail and lesson detail sub-pages — and GIVE THEM
   ENTRANCES; nothing in the app opens them. Lesson URLs are nested under the
   course so breadcrumbs and entitlement checks work.
6. Reviews list + the rating histogram (each bar links to ?rating=n), and the
   course announcements and resources pages (also entrance-less in the app).
7. Advertisement slots (top / inline / bottom on Home AND course detail — every
   documented placement needs a slot or a paid ad renders nowhere) and the banner
   carousel. The ad strip has NO skeleton and NO retry and renders nothing when
   empty, loading or failed. The interstitial lives at /promo/:id, never
   /advertisements/* (consumer ad-blocker filter lists match that shape).
8. The wishlist heart as a client island on every card, with the shared optimistic
   store from 07 section 11 — the DELETE takes the WISHLIST ENTRY id, not the
   course id, so an optimistic insert must be swapped for the server row. The
   Wishlist PAGE lands in M4; the store and the heart land here.
9. SEO: generateMetadata per route, canonical + the 301s, OG/Twitter with an
   ABSOLUTE thumbnail URL, JSON-LD (Course / Offer / BreadcrumbList; AggregateRating
   ONLY when ratingsCount > 0), sitemap.xml from published courses + categories +
   instructors with lastmod from updatedAt, robots.txt disallowing /search, /promo/,
   /checkout/ and every gated prefix, real 404 and 500 STATUS CODES with designed
   pages, and the Share control (navigator.share, else Copy link with a "Link
   copied" toast, and no tracking parameters in the copied URL).
10. Skeletons sized to LIVE heights (a rail card renders 208px live and 252px at its
    tallest — use 208, because a skeleton sized for the worst case makes the layout
    jump UP when content arrives).

WIRE
- GET /courses (page, limit, sortBy, category, level, type, price, rating, search),
  GET /courses/recommended (BARE ARRAY, max 10, not paginated),
  GET /courses/:id/preview, GET /courses/:id/related, GET /courses/:id/reviews,
  GET /courses/:courseId/announcements, GET /courses/:courseId/resources,
  GET /categories, GET /banners, GET /advertisements (+ ?screen=course-detail),
  GET /advertisements/:id, GET /instructors/:id, GET+POST+DELETE /wishlists

ACCEPTANCE CHECKLIST
[ ] View-source on a course page shows the title, description, price, curriculum and
    instructor IN THE HTML with no session.
[ ] Pasting a course URL into Slack or WhatsApp unfurls with the right title,
    description and image.
[ ] /courses/42 and /courses/42/old-slug both 301 to the current canonical slug, and
    the numeric id stays in the path.
[ ] JSON-LD validates, and AggregateRating is ABSENT on a course with no ratings.
[ ] myEnrollmentStatus appears in no cached HTML; the CTA island refetches with
    staleTime 0.
[ ] Course detail calls /courses/:id/preview and NEVER /courses/:id.
[ ] A rail has NO fixed height and is exactly as tall as its tallest card.
[ ] A promo slot that renders nothing leaves NO gap behind it (the gap belongs to
    the block that renders, never to a sibling spacer).
[ ] No recycled or virtualised list item carries an entrance animation.
[ ] Advertisements are fetched WITHOUT ?courseId= and WITHOUT ?isPublished=, the
    per-screen slice is only ever ADDED to the unfiltered inventory, and both are
    throttled on a 10-minute window.
[ ] A bare hostname link on an ad becomes https://; a relative path, javascript:
    and intent:// are DROPPED; every outbound link names its host first and uses
    target=_blank rel=noopener.
[ ] Every ad is labelled Sponsored; no banner is.
[ ] An empty /banners response collapses the carousel with no gap and no error.
[ ] A missing rating, schedule, duration, level or type hides its row rather than
    printing "Unknown" or a dash.
[ ] Search state lives in the query string and a search URL is shareable.
[ ] 404 and 500 return real status codes with designed pages carrying search, links
    to /explore and /, and the customer-care contact — never an exception string.
[ ] Every thumbnail and banner has SQUARE corners.
[ ] An error state is scrollable and its refresh control works (that is exactly when
    a user reaches for it).
[ ] A guest sees all of this in full and is never redirected.

STOP AND ASK IF
- GET /courses/:id/preview turns out NOT to answer anonymously (open question: 90 section 17 W3,
   and 95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md items B4 and U15).
  That is the highest-leverage unknown in the whole rendering plan.
````

### M3 — Manual bank-QR checkout, free enrolment, orders

````text
MILESTONE M3 — SELLABLE. This is the milestone the project exists for. The iOS app
cannot take payment; this page is the only place Course Fisher can sell.

READ FIRST
- 05-enrollment-payments-transactions-refunds.md IN FULL. Section 7 is the manual
  bank-QR flow, section 19 the build guidance, section 11 transactions, section 13
  the refund policy, section 16 the CTA and the purchase gate. Sections 8a-8c are
  eSewa and Khalti and are OUT OF SCOPE — do not build any of them.
- 90-WEB-BUILD-SPEC.md section 5 IN FULL. Section 5.2 exists specifically to stop
  you looking for a gateway; 5.3 is the state machine; 5.8 is the 409 recovery path
  and it is the MAIN path, not an edge case; 5.13 is the acceptance list.
- 04-course-detail-and-curriculum.md sections 8 and 9 (access state, the CTA ladder,
  modules and bundles).
- 11-design-system-and-components.md section 11.3 (money formatting — port rupees()
  verbatim, it is eight lines).

BUILD — the free path FIRST, because it is a short-circuit of the same call
1. The free short-circuit, handled before anything else. A wholly-free course, or
   mode:"free" on a paid one, returns { enrollment, status, isFree: true } with NO
   payment object and NO transaction. Branch on isFree FIRST: go straight to
   enrolled, invalidate the course preview and the enrolments query, show the
   success celebration. NOTE: mode:"free" on a PAID course grants FREE-TIER access
   only (free sections and preview lessons) — it moves where the student meets the
   paywall, it does not remove it; a free-tier member can later upgrade and the
   SAME enrolment row becomes accessType:"full".
2. /checkout/:courseId — a real page: session-required, noindex, linkable, and
   RESUMABLE with ?step= so a reload lands where the student was. Two columns at
   >=1024 (selection left, sticky order summary right), one below.
   - Step 1, purchase options, only when the course has bundles: plans as
     STANDALONE CARDS (what you buy) with the documented headings, captions, badges
     and the opening-selection rule. An OWNED bundle stays on the list — that is
     how a student sees where their access reaches — but is not selectable: a tick,
     a struck price, muted copy, no click target, no radio.
     isOwned = isUnlocked || purchasedAt != null, and isUnlocked DEFAULTS TO FALSE.
     A free course can still carry a paid installment, so never conclude "this
     cannot be bought" from the course price.
   - Step 2, payment method, as ONE GROUPED HAIRLINE-DIVIDED LIST (how you pay) —
     deliberately a different pattern from the plan cards so the two decisions never
     read as one long list of look-alike radios. Manual is the only row and is a
     selected, non-interactive summary line; keep the grouped structure so adding
     eSewa later is a row, not a redesign.
   - The coupon field: send couponCode only when non-empty AND the selection is not
     free — a coupon typed before switching to a free plan must be DROPPED, not
     smuggled through. There is no validate endpoint: surface the server's 400
     message inline and leave the form intact.
   - The pinned footer total: struck original, bold total, "{n}% off applied" pill,
     CTA "Start a free trial" when free else "Continue". Switching from a free plan
     to a paid one scrolls the freshly revealed payment step into view.
   - Money: "Rs. 1125" — NO thousands separator, NO decimals, "Free" for zero,
     "Rs. —" for null, and an unparseable amount PASSED THROUGH ("Rs. abc").
3. POST /enrollments/intent with provider:"manual". Exactly one of mode / sectionIds
   / bundleIds; omit mode entirely when sending ids; omit couponCode when empty;
   send NO key the endpoint does not document (bodies are validated strictly).
4. The QR step: GET /settings/payment-qr -> { paymentQrImageUrl }. ONE
   platform-wide QR — not per course, not per amount. Render square 1:1, `contain`,
   ON WHITE with a hairline border and no radius that clips a corner module (a QR on
   a tinted surface can fail to scan), a real alt, and THE AMOUNT IN TEXT beside it.
   An EMPTY STRING is a real, renderable state: a designed panel saying the QR is
   temporarily unavailable, a support link, and the upload form still shown. Use the
   documented instruction copy, plus the four numbered steps.
5. The proof upload: POST /transactions/:id/payment-proof, multipart/form-data,
   EXACTLY two parts — phoneNumber (text, trimmed) and file. Go through a
   pass-through route handler: forward the content-type header VERBATIM (it carries
   the multipart boundary) and STREAM the body rather than buffering it. Local
   preview with `contain` (never `cover` — cropping a bill hides the amount and the
   reference number) and revokeObjectURL on unmount and replacement. Determinate
   progress via XMLHttpRequest. Client-side type allowlist and a 10MB cap matching
   the copy the app already shows. Validation order: file first, then phone.
6. The state machine EXACTLY as 90 section 5.3: idle -> processing ->
   awaitingProof -> submittingProof -> submitted, plus enrolled and failure.
   isBusy = processing || submittingProof, checked INSIDE every handler (a disabled
   attribute alone loses a fast double-click). failure and message are NOT sticky.
   A resumed order whose proof is already submitted goes to awaitingProof, not
   submitted — the panel decides which view to render.
7. "Under review": the order is STILL pending, and say so with the documented copy.
   Add the order number, amount, submitted time, a re-fetched proof thumbnail, a
   link to /orders/:id, and a "Check payment status" button. Do NOT invent a review
   SLA — that number is an open question for the product owner
   (95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md item B6; 90 section 17 W13).
8. How approval is observed: re-fetch GET /courses/:id/preview and read
   myEnrollmentStatus. NOTHING ELSE. Do not poll a payment endpoint — none exists.
   Fall back to a slow visible-tab-only poll (30s, capped ~10 min) until M5's SSE
   lands, then reconcile on the transaction_completed arrival instead.
9. The 409 RECOVERY PATH, in full: intent fails with 409 -> GET
   /transactions?status=pending -> first row matching courseId AND status "pending"
   -> GET /transactions/:id (always re-read; it may be stale and the student may
   have uploaded from another device) -> isAwaitingReview ? "under review" with NO
   QR fetch : fetch the QR and show the upload form. NO MATCHING ROW means "already
   enrolled": surface the server's message and RE-READ the course preview. Never
   retry by calling intent again. Add the proactive lookup: when a signed-in
   visitor's myEnrollmentStatus is payment_pending or pending_verification, look
   the order up BEFORE showing a CTA, so it reads "Resume payment" rather than
   "Enroll now" followed by a confusing 409.
10. Rejection is NOT terminal: status "failed" + adminRemarks (aliases
    admin_remarks, cancellationReason, cancellation_reason; `remarks` is a SEPARATE
    field and gets its own label). Surface a banner "Your payment wasn't approved"
    with the reason verbatim and a "Try again" that starts a FRESH INTENT.
11. /orders and /orders/:id (with /transactions 301-ing to them): REAL pagination
    (the app sends no page/limit and is stuck at 10 rows), the documented row
    anatomy and status colours, an unknown status rendered VERBATIM rather than
    guessed, always re-fetch the single order fresh, the receipt-order ledger, the
    bills-and-proof block with RE-FETCHED signed URLs rendered `contain` on a
    neutral mat, and the invoice PDF as a download/new-tab link.
12. Refunds (may be deferred to M6 if time is short — same chapter, same surfaces):
    POST /refunds { transactionId, reason } with reason trimmed, >=3 and <=500
    chars, only against the caller's own COMPLETED transaction; the refund-policy
    evaluate() ported verbatim with its five ordered steps; the block shown even
    when ineligible, with the rules unticked and the blocker message.

WIRE
- POST /enrollments/intent, GET /courses/:id/modules/bundles,
  GET /settings/payment-qr, POST /transactions/:id/payment-proof,
  GET /transactions (?status=, ?courseId=), GET /transactions/:id,
  GET /transactions/:id/invoice, POST /refunds, GET /refunds, GET /refunds/:id,
  GET /courses/:id/preview (re-read)
- FORBIDDEN: any /payments/* path, any provider other than "manual".

ACCEPTANCE CHECKLIST — every line, and the last four are the ones usually missed
[ ] A free course enrols in one click: ONE intent call, isFree true, NO QR fetch,
    NO upload, NO /payments/* call, and the CTA becomes "Go to course" from the
    SERVER's answer.
[ ] A paid course with bundles shows plans as cards and methods as a grouped list;
    an owned bundle is visibly owned and cannot be selected or clicked.
[ ] The footer total equals transaction.amount, formatted "Rs. 1125" with no comma
    and no decimals.
[ ] The QR renders 1:1, `contain`, on white, with the amount in text beside it; an
    empty paymentQrImageUrl renders the designed state, not a broken image.
[ ] The upload sends exactly phoneNumber + file as multipart, shows a local preview
    before submit and determinate progress during, and enforces the type allowlist
    and the 10MB cap client-side.
[ ] After a successful upload the page says the order is STILL PENDING, that a
    human will review it, and links to /orders/:id. Submission is not confirmation.
[ ] "Check payment status" re-fetches the course preview and unlocks ONLY on
    myEnrollmentStatus === "active". No payment endpoint is polled, ever.
[ ] 409 case 1: pending order, no proof -> exactly ONE intent (409), ONE
    ?status=pending lookup, ONE GET /transactions/:id, ONE QR fetch, landing on the
    upload form with the existing order's id and amount. NO second intent call.
[ ] 409 case 2: pending order WITH paymentProofUrl -> lands on "Payment under
    review" and makes NO QR fetch.
[ ] 409 case 3: already has full access (409, no pending row) -> the server's
    message is shown, the preview is re-fetched, the CTA becomes "Go to course".
[ ] 409 case 4: an order created in browser A is recovered in browser B and the
    proof can be uploaded there.
[ ] 409 case 5: a failed upload returns to the upload form with the QR, the picked
    file and the typed phone number INTACT, and retries against the SAME
    transaction id.
[ ] A rejected order surfaces adminRemarks verbatim under its own label, separate
    from `remarks`, and "Try again" starts a FRESH intent (not an initiate).
[ ] Double-clicking Continue produces exactly ONE intent call.
[ ] No signed URL is cached, persisted, or placed in a shared cache; the
    transaction is re-fetched on every view.
[ ] Nothing in the bundle computes price, discount validity, ownership or access.
[ ] The whole flow works with cookies-only auth and no CORS on the API.
[ ] E2E-2 (free enrolment) and E2E-3 (paid manual checkout, parts A, B and C) from
    90 section 13.4 are green.

STOP AND ASK IF
- GET /transactions turns out to be /transactions/my, or ?courseId= does not filter
  exactly (90 section 17 W4;
  95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md items S15 and C5). Put the path behind ONE service method so the fix is
  one line either way.
- You are about to build a status poll, a hosted form, a redirect, or anything
  called providerRef. None of those exist for manual checkout.
````

### M4 — My Learning, Wishlist, the classroom

````text
MILESTONE M4 — What a student does with what they bought.

READ FIRST
- 07-my-learning-wishlist-certificates.md: sections 3-5 (the enrolments endpoint and
  EnrollmentModel), 6-8 (the My Learning screen, its state machine, rating a
  finished course), 9-13 (the wishlist endpoints, the four shapes its parser
  accepts, the app-wide store, the heart, the Wishlist screen), 14 (certificates —
  nothing there is verified), 18 (the traps).
- 06-classroom-learn-modules-quizzes.md: section 1 is an IMPLEMENTATION MATRIX that
  tells you what does not exist — read it before anything else in the chapter.
  Then 2-5 (access control, the endpoints, the load fan-out, the state machine),
  6-14 (the modules feed, module detail's merge rules, which day auto-opens, the day
  strip, the class hero, the countdown, slot cards, the payment slot, locked classes
  and the bundle unlock path), 15-20 (per-module content, notes, resources,
  announcements, assignments, progress), 21-24 (Course Content mode, the picker,
  media playback, HTML rendering), 31 (the traps).
- 04-course-detail-and-curriculum.md section 11 (reviews: write, edit, delete).
- 90-WEB-BUILD-SPEC.md section 10 (media and files) and section 4.5 (the optimistic
  wishlist mutation with its temporary-negative-id swap and rollback).

BUILD
1. /my-learning: enrolment cards with progress and filters, and the "Continue
   learning" resume card — the ONLY card that goes straight into the classroom; the
   card body goes to course detail. Access is granted ONLY while the enrolment
   status is active or completed: cancelled and refunded grant nothing, and unlike
   the app they must carry a visible marker (the app lists them with none — fix,
   do not copy).
2. /wishlist: the 2-up grid, using the shared store the heart already writes to.
3. The classroom at /courses/:courseId/learn?moduleId=: the module feed and the day
   strip (classes numbered D1, D2, …; SLOT CARDS KEEP THEIR POSITION BUT ARE SKIPPED
   BY THE NUMBERING so the day count stays continuous), the class hero with join-live
   and watch-recording (those links arrive on MODULE DETAIL, not on list rows), the
   countdown, slot cards (type regular = a class, and regular is also what null and
   "" mean; offer / payment / notification / ad are slot cards; ONLY `offer` accepts
   a response via POST /courses/:cid/modules/:mid/respond), the module content tabs
   (notes, resources, announcements), assignments, and course-wide progress.
   isUnlocked on the module row is the authoritative access answer — never derive
   access from price, sign-in state or a free-preview flag.
4. A locked class routes to the bundle unlock path, which on the web is M3's REAL
   CHECKOUT PAGE rather than a blocked sheet. The in-classroom payment slot does the
   same.
5. Ship the "Course Content" (curriculum) toggle — it is fetched on every load in
   the app and the toggle is hard-disabled, so this is a small win already paid for.
6. Media: the video dispatcher (YouTube IFrame API, Google Drive /preview,
   everything else external/inline). Do NOT build a standalone /video route taking a
   media URL in the query — it is an open-redirect and embedding hazard; play inline
   or in a modal.
7. Assignment submissions: POST /module-assignments/:id/submissions takes a JSON
   body { files: [...], metadata: { notes } } — NOT multipart, and the app has no
   file picker. Ship NOTES-ONLY. How a file should actually be uploaded is an open
   question (90 section 17 W15) - do not invent an upload contract.
8. Rate a finished enrolment, and the write/edit/delete review flow. Enrolled-only,
   ONE review per course. POST omits an empty comment; PATCH ALWAYS sends it (an
   emptied box means "remove my comment"). There is NO way to ask "have I already
   reviewed this?", so a duplicate 400/409 is a NORMAL outcome to handle gracefully,
   not an exception.
9. Certificates: build only what 07 section 14 can actually stand behind. The app
   ships two unused constants and a "coming soon" toast; nothing here is verified.

WIRE
- GET /enrollments/history, GET+POST+DELETE /wishlists,
  GET /courses/:courseId/modules, GET /courses/:courseId/modules/:moduleId,
  POST /courses/:cid/modules/:mid/respond, GET /modules/:id/notes, /resources,
  /announcements, /assignments, POST /module-assignments/:id/submissions,
  GET /courses/:id/progress, GET /courses/:id/curriculum,
  GET /courses/:id/modules/bundles, POST/PATCH/DELETE /courses/:courseId/reviews

ACCEPTANCE CHECKLIST
[ ] The classroom 403s gracefully for a signed-in non-enrolled visitor — a section
    or gate, never a thrown error and never a sign-out (403 NEVER ends a session).
[ ] Day numbering stays continuous across slot cards.
[ ] A locked class leads to /checkout/:courseId, not to a dead end.
[ ] Only `offer` slot cards accept a response; the other three render without one.
[ ] Module access comes from isUnlocked and nothing else.
[ ] A cancelled or refunded enrolment is visibly dead and grants no access.
[ ] The wishlist heart is optimistic with rollback, its failure toast fires from the
    GLOBAL toast region (the card may be three screens deep), and the optimistic row
    is swapped for the SERVER row so a later DELETE has the real ENTRY id.
[ ] A guest tapping the heart is prompted to log in and returns to where they were.
[ ] Join links and recordings are read from module DETAIL, not from list rows.
[ ] Assignment submission is notes-only and no file-upload contract was invented.
[ ] A duplicate review returns 400/409 and is handled as a normal outcome with a
    useful message.
[ ] No /video route exists and no page accepts a media URL in its query string.
[ ] Nothing was built for quizzes, live sessions, attendance, Q&A or lesson-level
    progress — all five are documented by the backend and called by nothing.
````

### M5 — Notifications, live updates, community

````text
MILESTONE M5 — The inbox, the live payoff, and the per-course community.

READ FIRST
- 09-notifications.md: sections 4-8 (the list endpoint, NotificationModel, all 39
  types, the four categories, the target object), 9-11 (the complete target->route
  table, the transaction_completed override, the web equivalent of the deep-link
  scheme), 13 (read state), 14 (the SSE frame format, backoff, merge and de-dup),
  15-17 (preferences, device tokens, push), 20-23 (the list screen, the filter bar,
  the bell, the settings screen), 27 (the traps), 28 (what a browser can and cannot
  do here).
- 08-community-forum-and-chat.md: sections 3-5 (wire conventions and both endpoint
  inventories), 6-11 (the forum reference, enums, models, authors, time formatting),
  12-21 (the list, the create form, the thread, the reply tree, voting, accepted
  answers, edit/delete, the report sheet), 22-30 (the chat reference, models, the
  screen, the cubit, pagination, unread, the composer, bubble anatomy), 32
  (moderation — what a website must add), 36 (the traps).
- 90-WEB-BUILD-SPEC.md section 6 in full (the SSE pass-through route and its three
  deployment facts, FCM web push, deep links -> web URLs).

BUILD
1. /notifications: the list with read/unread segmentation, date-group headers, the
   category and type filters (with filter state in the URL), mark-one and mark-all,
   the bell and its badge, and the /notifications/:id permalink.
   - Read state is PATCH, not POST. The PATCH response is the RAW ROW WITHOUT
     target/deepLink — do not replace your row object with it or you blank the
     destination; flip isRead on the row you already have.
   - The badge counts ALL unread across the account, so it lives in its own field
     fed by GET /notifications/unread, and the optimistic decrement clamps at 0.
   - A single failed mark-read shows NO message; a failed mark-all shows
     "Couldn't mark everything as read" and restores rows AND count.
   - After a successful mark-all, if the active filter is "Unread only", re-fetch
     page 1 — that list is empty by definition now.
   - GET /notifications/filters is ADVISORY ONLY and never surfaces its own failure.
2. Deep links: reproduce the FULL target->route table, including the
   transaction_completed override and the ?courseId= cross-check. Target ids are
   POSITIVE INTEGERS — 0 is not a valid id. module / lesson / assignment /
   qa_question targets REQUIRE courseId, because those screens do not exist outside
   the course shell; without it the notification is not openable. `canOpen` and the
   click handler must call the SAME function.
3. SSE via the same-origin pass-through route so plain EventSource works: the frame
   contract (only event === "notification" with a non-empty JSON object is
   processed; heartbeat every 25s is SWALLOWED; a malformed frame is dropped and THE
   STREAM CONTINUES), the 1/2/5/10/30s backoff reset on a successful connect, the
   "resubscribed" latch that re-fetches page 1 + the unread count on every reconnect
   EXCEPT the first (this is the only recovery mechanism there is — without it every
   notification delivered during a disconnect is lost forever), reconnect and
   reconcile on visibilitychange and online, and `no-transform` +
   `X-Accel-Buffering: no` + `signal: req.signal` on the route. A serverless
   platform WILL cut a long stream — that is not an error to log.
   Merge rules: always bump the badge; splice into the list only when it is loaded,
   no loaded row has this id, and the arrival matches the active filter; when a
   CATEGORY filter is set, always drop the row (the client has no type->category
   mapping — leave a comment so nobody "fixes" it). Prepend, newest first.
4. THE PAYMENT PAYOFF: a transaction_completed arrival re-reads
   myEnrollmentStatus and flips the course to owned with no refresh. Keep M3's slow
   poll as the stream-down fallback. Whether the backend emits anything on a MANUAL
   approval is an open question (90 section 17 W7;
   95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md item C6) - build both paths so it works either way.
5. Notification preferences: the four switches, sending ONLY the switch that moved.
6. Web push, if the Firebase Web app and VAPID key exist: the service worker at the
   ORIGIN ROOT, POST /notifications/device-tokens with platform "web" (already a
   valid wire value), DELETE on sign-out percent-encoded as one path segment. Only
   act on a foreground push when the stream is down. If the console work is not
   done, log it and carry it to M7.
7. The forum: /courses/:courseId/forum (sort, type filter, search with debounce,
   pagination), create thread, the thread view with the NESTED REPLY TREE, votes,
   accepted answers (question threads only, at most one, locally invariant),
   edit/delete own content, and the report sheet. Votes are a toggle expressed as
   POST to add and DELETE to remove THE SAME PATH WITH NO BODY EITHER WAY —
   optimistically flip and adjust the count by ±1, restore both on failure, and
   never POST twice. Forum thread URLs are nested under the course.
8. The chat room: flat, POLLED (not SSE — deliberately), 20s while open with
   pause/resume, the merge, the read marker
   (POST /courses/:id/chat/read { lastReadMessageId }), the composer with its
   quote-reply, edit, delete and failure-restore. Cross-room unread
   (GET /chat/unread) is defined and never called — leave it alone.

WIRE
- GET /notifications (page, limit, isRead, type, category), GET /notifications/:id,
  GET /notifications/unread, PATCH /notifications/:id/read,
  PATCH /notifications/read-all, GET /notifications/filters,
  GET+PATCH /notifications/preferences, POST+DELETE /notifications/device-tokens,
  GET /notifications/stream
- GET+POST /courses/:courseId/forum/threads, GET+PATCH+DELETE /forum/threads/:id,
  POST+DELETE /forum/threads/:id/vote, POST /forum/threads/:id/posts,
  PATCH+DELETE /forum/posts/:id, POST+DELETE /forum/posts/:id/vote, the report paths
- GET+POST /courses/:courseId/chat/messages, PATCH+DELETE the message paths,
  POST /courses/:courseId/chat/read
- FORBIDDEN for admins: POST /notifications, /notifications/broadcast, PATCH and
  DELETE /notifications/:id — these are admin routes and the BFF allowlist must deny
  them.

ACCEPTANCE CHECKLIST
[ ] Two browsers side by side: a payment approved in the admin dashboard flips the
    student's tab to owned with no manual refresh.
[ ] Killing the stream and restoring it re-fetches page 1 and the unread count
    exactly once, and the FIRST connect does not double-fetch.
[ ] A malformed SSE frame is dropped and the stream keeps running.
[ ] A heartbeat never appears in the list and never bumps the badge.
[ ] The badge bumps for an arrival the active filter hides, and the list does not.
[ ] With a category filter set, an arrival bumps the badge and is NOT spliced.
[ ] A mark-read PATCH does not blank the row's target or chevron.
[ ] The unread count never goes negative.
[ ] Every one of the target types resolves to the documented route, a target id of 0
    is treated as no destination, and a lesson/assignment target with no courseId is
    not openable.
[ ] A 401 on the stream tears the session down the same way any other 401 does.
[ ] A vote POSTs to add and DELETEs to remove the same path with no body, flips
    optimistically, and restores on failure.
[ ] At most one accepted answer per question thread, and only on question threads.
[ ] The chat polls on a 20s interval only while the room is open, pauses when it is
    not, and a failed send restores the composer's text.
[ ] The admin notification routes are denied by the BFF allowlist.
````

### M6 — Profile, settings, legal, help, share

````text
MILESTONE M6 — The account surfaces and the parts of a website the app has no
equivalent for.

READ FIRST
- 02-auth-and-account.md sections 11 (profile), 12 (learning preferences),
  13 (account deletion), 14 (the onboarding tour), 15 (validation per field),
  16 (error codes and copy).
- 12-app-shell-navigation-and-global-behaviour.md sections 12-15 (app bars, the
  bell, the customer-care button and its sheet, the link-outs), 19 (the app-version
  footer), 22 (the error/404 route), 23 ("coming soon" placeholders), 26 (the copy
  index), 29 (the web-only recommendations — 29.2 the landing page, 29.5 the error
  pages, 29.6 cookies and sessions, 29.7 the legal pages).
- 05-enrollment-payments-transactions-refunds.md section 13 (the refund policy is a
  REAL DOCUMENT — /refund-policy is written from it, not invented).
- 11-design-system-and-components.md section 12 (the copy inventory).

BUILD
1. /profile, /profile/edit (PATCH /students/me accepts phoneNumber AND bio AND
   NOTHING ELSE — name and email are read-only, and there is currently NO WAY for a
   user to change their display name; that is open question 90 section 17 W9, so state it in the
   UI rather than shipping a field that silently does nothing),
   /settings/notifications (NOT /profile/notifications — the inbox lives at
   /notifications and the two are one word apart), /profile/change-password's
   entrance, and /profile/preferences outside the onboarding flow.
2. Account deletion: link to https://dashboard.coursefisher.com/delete-account —
   THAT EXACT DEEP PAGE, never the dashboard root. Apple 5.1.1(v) and Google both
   require the linked page to complete the deletion; a root link still builds, still
   opens, and still fails review.
3. The customer-care affordance on every page, with EXACTLY TWO CHANNELS, phone and
   WhatsApp — do not invent a third. Use wa.me/9779705478100 (the app's stored
   number lacks the country code). Do not loop its pulse animation, and stop it
   entirely under prefers-reduced-motion.
4. /terms, /privacy, /refund-policy, /help (or /contact). The app links none of
   these and shows a "coming soon" snackbar for help; all four are new, and
   /refund-policy must match the policy the checkout enforces.
5. The app-version footer, the "Become an instructor" link-out to
   https://dashboard.coursefisher.com/signup, and /onboarding kept as an OPTIONAL
   page that nothing ever redirects into.
6. Share controls on course detail and the instructor page (navigator.share, else
   Copy link + "Link copied", no tracking parameters), and the designed 404 / 500
   pages finished.
7. Any remaining "coming soon" placeholder from 12 section 23 either built or
   removed — a website has no excuse for one.

WIRE
- GET+PATCH /students/me, GET+PUT /students/me/preferences, GET /categories

ACCEPTANCE CHECKLIST
[ ] /profile/edit submits phoneNumber and bio and no other field; name and email are
    visibly read-only with an explanation, not a disabled input with no reason.
[ ] Account deletion links to dashboard.coursefisher.com/delete-account exactly.
[ ] The care affordance offers exactly two channels, both working, with the country
    code on the WhatsApp number.
[ ] No animation loops forever, and prefers-reduced-motion stops the carousel
    auto-advance and the confetti as well as the CSS transitions.
[ ] /settings/notifications and /notifications are clearly different things, and the
    app's /profile/notifications path redirects to the former.
[ ] /refund-policy states the same 7-day window, the same minimum reason length and
    the same "refunds aren't automatic" note the checkout enforces.
[ ] Every route in 00-START-HERE.md section 6 now resolves, with the documented
    index directive.
[ ] No "coming soon" string survives anywhere.
````

### M7 — Hardening and launch

````text
MILESTONE M7 — Make it safe to point real traffic and real money at.

READ FIRST
- 90-WEB-BUILD-SPEC.md sections 9 (accessibility), 13 (the whole test plan),
  14 (performance budget, caching headers, CSP, the URL-repair security boundary,
  deployment, error monitoring).
- 95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md — section 1 for the P0 blockers and
  section 7 for the seven items that actually stop work. Every UNVERIFIED you
  relied on during the build gets checked off or logged here by ID.
- 12-app-shell-navigation-and-global-behaviour.md section 28 (App Links / Universal
  Links association).

BUILD
1. Accessibility pass against 90 section 9: focus-visible everywhere (2px primary
   outline, 2px offset), focus moved into / trapped in / restored from every modal
   and drawer, Escape closes, the scrim is clickable, the page behind does not
   scroll; the logout dialog blocking barrier, Escape AND browser back while
   sign-out is in flight; star ratings as a radiogroup operable with arrows and
   Home/End; vote buttons as real buttons with aria-pressed and a count in the
   label; axe in CI plus a manual keyboard and screen-reader pass.
2. Performance against the budget in 90 section 14.1, correct caching headers
   (section 14.2), and the CSP moved from report-only to ENFORCING (section 14.3).
3. The URL-repair boundary (section 14.4) re-verified as a security control, not a
   formatter: a bare hostname is promoted to https://, everything else without an
   http/https scheme is DROPPED, data: is allowed for a creative only and never for
   a link.
4. The contract test suite (section 13.2) against staging, nightly, recording
   fixtures on every green run — prioritising the SIX endpoints this build depends
   on that are documented NOWHERE: GET /transactions (and whether ?courseId=
   filters exactly), POST /transactions/:id/payment-proof, GET /settings/payment-qr,
   GET /refunds and /refunds/:id, GET /notifications/filters, and
   GET /courses/:id/preview ANONYMOUSLY. Also assert the two invisible transport
   quirks: get-session answers 200 with an empty body for a dead token, and sign-up
   answers with token: null.
5. E2E-1, E2E-2 and E2E-3 (section 13.4) green on every PR against seeded staging,
   including E2E-3 parts B (interrupted then resumed) and C (double-submit and
   rejection).
6. Monitoring: the four-sink discipline from section 14.6, an operational dashboard,
   and rate limits tuned. A normal serverless SSE timeout must NOT page anyone.
7. /.well-known/ association files for App Links and Universal Links, now that the
   URLs are stable — that is what makes these same URLs open the app for people who
   have it, which is the whole reason the app's paths were kept verbatim.
8. The final summary: every Recommendation implemented, every UNVERIFIED relied on
   (by ID from chapter 95), and every question still open, in one list a human can
   act on.

ACCEPTANCE CHECKLIST
[ ] A full keyboard-only walkthrough of sign-up -> course -> checkout -> upload
    works, with a visible focus ring at every step.
[ ] axe reports no critical findings; Lighthouse meets the budget on the course page.
[ ] The CSP is enforcing and nothing is broken by it.
[ ] All three E2E flows pass, including the 409 resume and the rejected-proof retry.
[ ] The contract suite covers all six undocumented endpoints and both transport
    quirks, and fixtures are recorded.
[ ] No signed URL appears in any cached response, any log, or any OG tag.
[ ] robots.txt disallows /search, /promo/, /checkout/ and every gated prefix, and
    sitemap.xml contains only published, indexable URLs.
[ ] Every UNVERIFIED the build depends on is listed by ID with what breaks if the
    answer is no.
````

---

## Guardrails — the specific mistakes this codebase invites

Paste this table into the agent's context at the start of any milestone it touches.
Every line is a real trap: a thing an AI will do by default, and the reason it is
wrong here.

| The mistake | What is actually true |
|---|---|
| Calling `GET /courses/:id` for the course page | Course detail is served by **`GET /courses/:id/preview`** — that is the only payload carrying sections, lessons, instructors, the rating breakdown and `myEnrollmentStatus`. |
| Sending any `provider` other than `"manual"` | `"manual"` is the only in-scope provider. `"esewa"` is phase two; `"esewa_sdk"` is the native mobile product with a **separate transaction namespace**. |
| Waiting for, or branching on, a `payment` object | A manual intent returns **no `payment` field, ever**. Branching on its absence reads a paid order as free. **Branch on `isFree`.** |
| Building a gateway redirect, hosted form, `providerRef`, status poll or webhook | None of them exist for manual checkout. **Never call any `/payments/*` path.** |
| Treating a successful proof upload as payment confirmation | The transaction stays **`pending`**. What changed is that `paymentProofUrl` is now set. A human has not looked at it yet. |
| Unlocking the course client-side after the upload | Access comes only from re-reading `myEnrollmentStatus` on `GET /courses/:id/preview` and finding `"active"`. |
| Re-calling `POST /enrollments/intent` to retry | It is not idempotent and will **409** again. Recover the existing order with `GET /transactions?status=pending`, matching `courseId` **and** `status == "pending"`. |
| Treating a `409` as an error to show and stop on | `409` recovery is the **main path**. A `409` with no matching pending row means "already enrolled" — re-read the course, do not show a failure. |
| Caching `paymentProofUrl` / `billImage` / `invoiceImage` / `contactPhone` | All **signed and time-limited**. Re-fetch the transaction on every view; never persist, share-cache, email or OG-tag one. |
| Treating a rejected proof as terminal | `status: "failed"` + `adminRemarks` is a **retryable** state. The retry is a **fresh `intent`**, never an `initiate`. |
| Parsing `amount` as a number | `amount`, `originalAmount` and `discountAmount` are **decimal strings** (`"1125.00"`). Format them; never arithmetic them into a charge. |
| Filtering advertisements with `?courseId=` or `?isPublished=` | `?courseId=` is an **exact match** that drops every global ad; `?isPublished=` is a **no-op**. Fetch the whole inventory and select in memory. |
| Trusting `?screen=` alone | It is a **literal** match on a free-form admin token. The filtered response is only ever **added to** the unfiltered inventory, never trusted alone. |
| Expecting a `total` on a paginated response | There is `{ data, page, limit, hasMore }` and **no `total`**. No numeric pager exists anywhere in this product. |
| Rounding the corners of media | **`radiusImage` is 0.** Every thumbnail and banner is square; it is the most recognisable thing about the look. |
| Reintroducing purple for links and selected states | Udemy's purple maps to **pink `#E91E64`** everywhere. Never purple, and never tint the neutrals toward the brand. |
| Animating recycled or virtualised list items | The entrance replays every time a row scrolls back into view. **Animate the section, not the rows.** |
| Writing a gap as a sibling of a section that can hide itself | The spacer outlives the section. Put the gap **inside the branch that renders**. `/banners` is empty in production and the ad inventory often is. |
| Assuming a course has a rating | **No course in the live catalogue has one.** Hide the row, size skeletons to the live height, and emit no `AggregateRating`. |
| Assuming `/banners` returns anything | It is **empty in production**. Build the carousel; do not design the page around it. |
| Giving a rail a fixed height | A literal height left **108 logical pixels** of dead space under every card. A rail is exactly as tall as its tallest card. |
| Signing the user out on a `403` | Tear down **only** on `401`, **and** only when the request carried a token, **and** only when the path is not a credential endpoint. A `403` means the token is fine and the resource is not theirs. |
| Treating a `200` with an empty body from `get-session` as an error | That **is** a dead token. Classify it as unauthorized or you keep a zombie session forever. |
| Treating sign-up's `token: null` as a failure | It is **by design** — email verification is mandatory and the OTP verify call is what mints the session. |
| Sending the social credential as a bare string | `idToken` must be an **object**: `{ provider, idToken: { token } }`. A string is read as no credential and answered `200` with `{ redirect: true }`. |
| Redirecting anonymous visitors to `/login` | Anonymous **is** guest. Crawlers, unfurls and shared links all arrive without a session. Gated surfaces render a panel, never a redirect. |
| Expecting `422` for a validation error | `400` and `409` map to `server`, **not** `validation`. Only a literal `422` produces field errors — form screens read `code` off a `server` failure. |
| Deriving access from price, sign-in state or a free-preview flag | Per-module access is `isUnlocked` (defaulting to **false**); per-lesson access is the presence of a content URL, which the server withholds. |
| Assuming a free course cannot be bought | **Bundles are priced independently of the course.** A free course can carry a Rs. 1500 installment. |
| Assuming `mode: "free"` grants full access | On a paid course it grants **free-tier** access only. It moves where the paywall is; it does not remove it. |
| Building quizzes, live sessions, attendance, Q&A or lesson progress | All five are documented by the backend and **called by nothing**. Nothing about them is verified. |
| "Optimising" a workaround out of existence | Every "Traps checklist — do not 'fix' these" section in this brief documents a **workaround for real server behaviour**. Tidying one reintroduces the bug named beside it. |

---

## The verification prompt

Paste this at the end of **every** milestone, before you commit. It is deliberately
an audit, not a fix request — the agent must print its findings before it changes
anything, or it will quietly repair and under-report.

````text
AUDIT — do not change any code until you have printed the whole report.

You have just reported milestone M<N> complete. Verify that claim against
docs/web/. Re-open the chapters the milestone prompt named; do not rely on memory
of what you read.

Print six sections:

1. CLAIMS TABLE. One row per item in the milestone's acceptance checklist:
   the checklist line | the file:line in this repo that satisfies it | the chapter
   and section that specifies it | PASS / PARTIAL / FAIL / NOT BUILT.
   A row with no doc reference is a FAIL even if the code works, because it means
   the behaviour was guessed.

2. ENDPOINT LEDGER. Every HTTP path this milestone's code can reach, with the
   method, the query parameters and body keys sent, and where each appears in the
   master endpoint index in 01-architecture-and-api-foundation.md section 11.
   Flag: any path not in that index; any field name not in the owning chapter's
   model table; any /payments/* call; any provider value other than "manual"; any
   request sending a null or empty-string parameter instead of omitting it.

3. TOKEN LEDGER. Every literal colour, font size, font weight, letter-spacing,
   spacing value, border radius, duration and easing curve in the code, with the
   token in 11-design-system-and-components.md it corresponds to. Any literal with
   no token behind it is a FAIL. Confirm specifically: no purple anywhere; media
   radius 0; interactive radius 4; the type scale matches section 3.2 exactly.

4. GUARDRAIL SWEEP. Walk the guardrail table in 99-AI-BUILD-PROMPT.md line by line
   and state, for each, whether this milestone's code could commit that mistake and
   why not. "Not applicable to this milestone" is a valid answer; "I did not do
   that" without evidence is not.

5. LABELS. Two lists.
   (a) Every **Recommendation** you implemented, and what it would cost to remove.
   (b) Every `UNVERIFIED` item you relied on, by its ID from
       95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md where one exists, with exactly
       what breaks if the answer comes back "no".
   If either list is empty, say so explicitly rather than omitting it.

6. COPY DIFF. Every user-facing string you wrote, beside the string the owning
   chapter specifies. Any paraphrase, any improvement, any added word is a FAIL.

Then, and only then, list the fixes in priority order and ask before applying them.
Do not widen the scope: a fix that touches a surface belonging to a different
milestone is a finding, not a task.
````
