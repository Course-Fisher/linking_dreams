# The Web Build Spec

## Scope

The twelve chapters before this one describe **what Course Fisher does**. This one
describes **how to build it as a website**: the stack, the directory layout, how a
browser holds a session against a bearer-token API on another origin, the data
layer, the checkout, real-time and push, the translation of a 375-pixel phone
design to a responsive site, rendering strategy and SEO, accessibility, media and
uploads, i18n, environment configuration, the test plan, performance/security/
deployment, a phased delivery plan, and the compliance boundary that explains why
the website exists at all.

It is the only chapter that makes engineering decisions. Everywhere a sibling
chapter owns a contract — an endpoint's request body, a model's field aliases, a
screen's copy — this chapter points at it rather than restating it. Where it does
restate something, it is because the decision turns on the detail.

**The one scope decision that shapes everything below: the website ships manual
bank-QR checkout. The eSewa gateway is not in scope.** Manual QR needs **zero
backend changes** — the site can take payment end to end against the API exactly
as it exists today. The eSewa path is recorded as a short, clearly-labelled
phase-two reference in [§5.14](#514-out-of-scope-esewa-gateway-phase-two) and
nowhere else.

The sibling chapters have since been brought in line with that decision:
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) now makes
manual bank-QR its primary, fully-worked path (its §7, with the build guidance in
§19) and confines eSewa and Khalti to a clearly-titled out-of-scope section
(§8a–§8c); `04-course-detail-and-curriculum.md` (Course Detail) §18 item 1 now
says manual bank-QR only. **If you find any remaining passage that presents a
gateway redirect, a hosted form, a `providerRef` or a payment-status poll as
something to build, this chapter and §7 of the payments chapter override it** —
those mechanisms belong to the out-of-scope eSewa path.

Siblings referenced throughout:

| File | Title | What this chapter takes from it |
|---|---|---|
| `01-architecture-and-api-foundation.md` | Architecture & API Foundation | transport, `Failure` taxonomy, `Result`, pagination, the master endpoint index |
| `02-auth-and-account.md` | Auth, Session & Account | every auth endpoint, the OTP flows, the session state machine, the redirect guard |
| `03-catalog-home-explore-search.md` | Catalog, Home, Explore, Search | `CourseModel`, card anatomy, the catalogue endpoints |
| `04-course-detail-and-curriculum.md` | Course Detail & Curriculum | `GET /courses/:id/preview`, `myEnrollmentStatus`, the CTA ladder |
| `05-enrollment-payments-transactions-refunds.md` | Enrolment, Payments, Transactions, Refunds | the manual checkout contract, transactions, refund policy, money formatting |
| `06-classroom-learn-modules-quizzes.md` | The Classroom | modules, the video dispatcher, assignment submissions |
| `07-my-learning-wishlist-certificates.md` | My Learning, Wishlist, Certificates | enrolments, the optimistic wishlist store |
| `08-community-forum-and-chat.md` | Community: Forum & Chat | votes, polling, the reply tree |
| `09-notifications.md` | Notifications | the SSE contract, deep links, FCM web push |
| `10-advertisements-and-banners.md` | Advertisements & Banners | the URL-repair security boundary |
| `11-design-system-and-components.md` | Design System & Components | tokens, type scale, motion, formatters, copy |
| `12-app-shell-navigation-and-global-behaviour.md` | App Shell & Navigation | the route table, the guard, global feedback, web-only route recommendations |

## How to read this chapter

Three labels, used consistently, because an implementer (or an AI coding agent)
building from this file must know which lines are contracts and which are
choices:

| Label | Meaning |
|---|---|
| **Documented** (unlabelled prose about the app) | Observed behaviour of the shipped Flutter app or the live API, transcribed by a sibling chapter. Reproduce it. |
| **Recommendation** | A decision made *here* for the website. Nothing in the repo says this. Change it if you have a better reason, but change it deliberately. |
| `UNVERIFIED` | Nobody has checked. Do not build load-bearing logic on it without asking. Every instance is collected in [§17](#17-blockers--what-the-backend-must-answer). |

Almost all of §§1–4 and §§6–15 are **Recommendation** by nature — they are the
web build's engineering plan, and the app has no opinion about Next.js. The
labels appear where confusion is actually possible.

## Contents

1. [The stack](#1-the-stack)
2. [Project structure](#2-project-structure)
3. [Auth on the web](#3-auth-on-the-web)
4. [The data layer](#4-the-data-layer)
5. [Checkout — manual bank-QR](#5-checkout--manual-bank-qr)
6. [Real-time and push](#6-real-time-and-push)
7. [Design translation](#7-design-translation)
8. [SEO, sharing and rendering strategy](#8-seo-sharing-and-rendering-strategy)
9. [Accessibility](#9-accessibility)
10. [Media and files](#10-media-and-files)
11. [i18n](#11-i18n)
12. [Environment and configuration](#12-environment-and-configuration)
13. [Testing](#13-testing)
14. [Performance, security, deployment](#14-performance-security-deployment)
15. [Phased delivery plan](#15-phased-delivery-plan)
16. [Compliance note](#16-compliance-note)
17. [Blockers — what the backend must answer](#17-blockers--what-the-backend-must-answer)

---

## 1. The stack

**Recommendation.** One stack, chosen against five specific constraints this
product has: a **bearer-token API on a separate origin**, **SEO-critical course
pages**, an **SSE feed**, **file uploads**, and a checkout that must survive
interruption. (The fifth constraint in the original brief — a redirect-based
payment gateway — is out of scope; see §5.14. The stack below would handle it
without change if it ever lands.)

| Layer | Choice | Version | Why it earns its place |
|---|---|---|---|
| Framework | **Next.js, App Router** | 15.x (latest stable) | It is the only mainstream React framework that gives you *both* halves this product needs at once: server rendering for the course pages (§8) **and** a first-class server runtime — Route Handlers — to act as a token-holding proxy (§3). Without a server there is no `httpOnly` cookie and no way to avoid shipping the session token to JavaScript. |
| Language | **TypeScript**, `strict: true` | 5.x | Every API payload in this product is loosely typed and alias-ridden (a transaction's `adminRemarks` has four accepted spellings). Types at the parse boundary are how those aliases stop being tribal knowledge. |
| Styling | **Tailwind CSS** | 3.4+ or 4.x | The design is a fixed token set frozen at a 375px frame (chapter 11 §5.2) — exactly what a theme-extension-driven utility framework expresses well. `tailwind.config` becomes the single machine-readable copy of chapter 11's tables (§7). |
| Server data | **React Server Components + `fetch`** | — | Public catalogue reads happen on the server, cached and revalidated, so a crawler and a first-time visitor both get HTML. |
| Client data | **TanStack Query** | v5 | Four things the app hand-rolls and this library gives you: request de-duplication (the app's in-flight set), freshness windows (the 10-minute ad window), optimistic mutation with rollback (the wishlist heart, votes, read-state), and cursor-style infinite pagination against `hasMore` with no `total`. Its `signal` also delivers the `safeEmit` equivalent for free (§4.6). |
| Session state | **Zustand** | 4.x | One tiny app-wide store for the session (`status`, `user`, `sync`) and the notification badge — the two things chapter 01 §8.3 marks as app-wide singletons. Plain React Context is an acceptable substitute; Redux is not worth its weight here. |
| Boundary validation | **Zod** | 3.x | The tolerant parsers (bare-array-or-envelope, four accepted preference shapes, per-row fault isolation) are easier to write and test as schemas with `.catch()` defaults than as hand-written guards. |
| Forms | **React Hook Form** | 7.x | Field-level server errors that clear on edit are a documented requirement of the change-password screen (chapter 02 §9.7). RHF models that directly. |
| Icons | **lucide-react** (or Material Symbols) | — | Chapter 11 names Material icon glyphs; any set works as long as the *grouping* survives. |
| Tests | **Vitest** + **Testing Library** + **Playwright** | — | §13. |
| Monitoring | **Sentry** | — | The app uses Crashlytics; Sentry is the web analogue with the same four-sink discipline (§14.6). |
| Hosting | **Vercel** | — | §14.5, with one caveat about long-lived SSE connections (§6.1). |

### 1.1 What was considered and rejected

| Option | Why not |
|---|---|
| Vite + React SPA | No server. Course pages would be client-rendered (fatal for §8) and the session token would have to live in JavaScript (§3). |
| Remix / React Router 7 | A genuinely fine alternative — same server-runtime advantage. Next wins on ISR ergonomics for the catalogue and on the hosting story. If the team knows Remix better, the rest of this chapter transfers with the route-handler names changed. |
| Nuxt / SvelteKit | Same reasoning; the team's React familiarity and the component inventory in chapter 11 decide it. |
| Redux Toolkit | Heavier than the problem. The only genuinely global state is the session and the notification badge. |
| SWR | Capable, but TanStack's mutation/rollback and `useInfiniteQuery` are doing real work here (§4.4, §4.5). |
| Apollo / tRPC | The API is REST, third-party and not ours to reshape. |
| next-auth | It manages OAuth flows and its own session; this backend *is* the auth server (Better Auth) and hands out a bearer token with documented quirks (200-with-null-body, `set-auth-token`, token rotation on password change). Wrapping it in another session library adds a translation layer that will fight all three. Hold the cookie yourself — it is about 200 lines (§3). |

---

## 2. Project structure

**Recommendation.** A real tree. The organising principle: **`src/lib/api/` mirrors
the app's service classes one-for-one** (chapter 01 §8.2), so a chapter that says
"`ManualPaymentService` owns `/settings/payment-qr`" maps to exactly one file.

```
course-fisher-web/
├─ app/
│  ├─ layout.tsx                     # <html lang="en">, font links, tokens.css, providers
│  ├─ globals.css                    # Tailwind entry + reduced-motion block
│  ├─ (marketing)/
│  │  ├─ page.tsx                    # "/" landing page (chapter 12 §29.2) — static/ISR
│  │  ├─ terms/page.tsx
│  │  ├─ privacy/page.tsx
│  │  ├─ refund-policy/page.tsx      # the real 7-day policy, chapter 05 §13
│  │  └─ help/page.tsx
│  ├─ (catalog)/
│  │  ├─ explore/page.tsx            # ISR
│  │  ├─ search/page.tsx             # ?q= &categoryId= — SSR, noindex
│  │  ├─ categories/[slug]/page.tsx  # new on the web (chapter 03 §19)
│  │  ├─ courses/[id]/
│  │  │  ├─ [slug]/page.tsx          # canonical course page — ISR + generateMetadata + JSON-LD
│  │  │  ├─ reviews/page.tsx         # ISR
│  │  │  ├─ sections/page.tsx        # session + enrolment
│  │  │  ├─ announcements/page.tsx
│  │  │  └─ resources/page.tsx
│  │  └─ instructors/[id]/[slug]/page.tsx
│  ├─ (auth)/
│  │  ├─ login/page.tsx              # ?next=
│  │  ├─ signup/page.tsx
│  │  ├─ verify-otp/page.tsx         # ?purpose=signup|passwordReset ; email in sessionStorage
│  │  ├─ forgot-password/page.tsx
│  │  └─ reset-password/page.tsx     # OTP never in the URL
│  ├─ (app)/                         # signed-in shell: header nav (≥1024) / tab bar (<768)
│  │  ├─ layout.tsx                  # session provider, nav, toast region, care button
│  │  ├─ home/page.tsx
│  │  ├─ my-learning/page.tsx
│  │  ├─ wishlist/page.tsx
│  │  ├─ notifications/page.tsx
│  │  ├─ notifications/[id]/page.tsx # web-only permalink (chapter 09 §28.4)
│  │  ├─ orders/page.tsx             # was /transactions
│  │  ├─ orders/[id]/page.tsx
│  │  ├─ profile/
│  │  │  ├─ page.tsx
│  │  │  ├─ edit/page.tsx
│  │  │  ├─ preferences/page.tsx     # ?onboarding=true
│  │  │  └─ change-password/page.tsx
│  │  ├─ settings/notifications/page.tsx
│  │  └─ checkout/[courseId]/page.tsx  # THE reason the site exists (§5)
│  ├─ (classroom)/
│  │  └─ courses/[courseId]/
│  │     ├─ learn/page.tsx           # ?moduleId=
│  │     ├─ chat/page.tsx
│  │     ├─ forum/page.tsx
│  │     └─ forum/threads/[id]/page.tsx
│  ├─ promo/[id]/page.tsx            # NOT /advertisements/* — ad-blocker filter lists (ch.12 §2.4)
│  ├─ api/
│  │  ├─ cf/[...path]/route.ts       # the generic authenticated proxy (§3.3)
│  │  ├─ session/
│  │  │  ├─ sign-in/route.ts         # captures set-auth-token → httpOnly cookie
│  │  │  ├─ sign-up/route.ts
│  │  │  ├─ social/route.ts          # Google/Apple id-token exchange
│  │  │  ├─ verify-otp/route.ts      # mints the session
│  │  │  ├─ change-password/route.ts # six-step token resolution (§3.6)
│  │  │  ├─ sign-out/route.ts        # unregister push, revoke, clear cookie
│  │  │  └─ me/route.ts              # get-session probe for client rehydration
│  │  ├─ upload/payment-proof/route.ts  # multipart pass-through (§5.5)
│  │  └─ stream/notifications/route.ts  # SSE pass-through (§6.1)
│  ├─ sitemap.ts
│  ├─ robots.ts
│  ├─ not-found.tsx                  # real 404
│  └─ error.tsx / global-error.tsx   # real 500, wired to Sentry
├─ middleware.ts                     # the redirect guard (§3.8)
├─ src/
│  ├─ api/
│  │  ├─ client.ts                   # apiFetch: the ONE typed request function (§4.1)
│  │  ├─ failure.ts                  # the nine-variant Failure union + mapper (§4.2)
│  │  ├─ result.ts                   # Result<T> = Success | ResultFailure
│  │  ├─ parse.ts                    # parseList, unwrapEnvelope, per-row resilience
│  │  ├─ keys.ts                     # every TanStack query key, in one place (§4.3)
│  │  └─ services/                   # ONE FILE PER APP SERVICE (chapter 01 §8.2)
│  │     ├─ auth.service.ts
│  │     ├─ profile.service.ts
│  │     ├─ home.service.ts
│  │     ├─ course.service.ts
│  │     ├─ learn.service.ts
│  │     ├─ learning.service.ts        # /enrollments/history
│  │     ├─ payment.service.ts         # intent, transactions
│  │     ├─ manual-payment.service.ts  # payment-qr, payment-proof
│  │     ├─ refund.service.ts
│  │     ├─ wishlist.service.ts
│  │     ├─ notification.service.ts
│  │     ├─ notification-stream.service.ts
│  │     ├─ push.service.ts
│  │     ├─ chat.service.ts
│  │     ├─ forum.service.ts
│  │     └─ advertisement.service.ts
│  ├─ models/                        # types + zod schemas, one file per domain model
│  │  ├─ course.ts  enrollment.ts  transaction.ts  refund.ts  notification.ts
│  │  ├─ auth-user.ts  student.ts  bundle.ts  module.ts  advertisement.ts
│  │  ├─ forum.ts  chat.ts  wishlist-item.ts  payment-qr.ts
│  │  └─ index.ts
│  ├─ hooks/                         # useCourse, useWishlistToggle, useNotifications…
│  ├─ stores/
│  │  ├─ session.store.ts            # status | user | sync + generation counter (§3.7)
│  │  └─ ui.store.ts                 # toasts, modal stack
│  ├─ lib/
│  │  ├─ money.ts                    # rupees() + price() — ported VERBATIM (§11.3)
│  │  ├─ dates.ts                    # the exact patterns in chapter 11 §11.1
│  │  ├─ duration.ts                 # displayDiff(), part-minute rounds UP
│  │  ├─ safe-url.ts                 # the ad link-URL repair boundary (§14.4)
│  │  ├─ deep-link.ts                # target → web URL, one function (§6.3)
│  │  ├─ sse.ts                      # the frame parser, ported from chapter 09 §14
│  │  ├─ guard.ts                    # resolveRedirect(), a PURE function (§3.8)
│  │  ├─ youtube.ts                  # youtubeVideoId(), googleDriveFileId()
│  │  └─ refund-policy.ts            # evaluate(), validateReason()
│  ├─ components/
│  │  ├─ primitives/                 # Button, Card, Dialog, Sheet, TextField, Toast…
│  │  ├─ feedback/                   # ErrorView, SectionErrorView, EmptyView, LoginGate, Skeleton
│  │  ├─ media/                      # Image (the AdaptiveImage analogue), VideoPlayer
│  │  ├─ course/                     # CourseCard, CourseRail, CourseByline, PriceTag, RatingChip
│  │  ├─ checkout/                   # PlanCards, MethodList, CouponField, QrPanel, ProofUpload…
│  │  └─ shell/                      # HeaderNav, TabBar, NotificationBell, CareButton
│  └─ design/
│     ├─ tokens.css                  # chapter 11 §2.7, verbatim
│     └─ motion.ts                   # the five durations, the four curves
├─ tailwind.config.ts                # chapter 11 §3.5, verbatim
├─ public/
│  └─ firebase-messaging-sw.js       # MUST be at the origin root (§6.2)
└─ tests/
   ├─ unit/  component/  contract/  e2e/
```

### 2.1 Server vs client components — the rule

**Recommendation.** Decide by *who needs the data*, not by convenience.

| Make it a **Server** Component when | Make it a **Client** Component when |
|---|---|
| The content must be in the HTML for a crawler or first paint: course page, explore, reviews, instructor, landing page, category pages. | It reads the session store, holds form state, runs a mutation, subscribes to SSE, animates, or uses `localStorage`/`sessionStorage`. |
| It only reads public endpoints (`/courses`, `/courses/:id/preview`, `/categories`, `/banners`, `/advertisements`). | It is interactive: the wishlist heart, the checkout wizard, the vote buttons, the chat composer, the filter bar. |
| It needs an authenticated read during SSR — call the upstream API **directly** with the bearer token from the cookie (§3.5), not through your own proxy. | It needs optimistic updates or rollback. |

The pattern that keeps most pages server-rendered: a Server Component fetches
and renders the static shell, and drops one small Client Component into the slot
that needs interactivity (the heart on a card, the CTA on a course page). Do not
make a whole page a client component because one button is interactive.

### 2.2 Naming discipline

- **Route names survive.** Chapter 12 §2 lists the app's `AppRoutes` name
  constants. Keep them as string identifiers in a `routes.ts` even where the URL
  differs (`/transactions` → `/orders`), so a notification deep link that names
  `transaction-for-course` still resolves through one table.
- **Service method names survive.** `fetchPaymentQr`, `submitPaymentProof`,
  `startIntent`, `pickForCourse` — matching the app's names makes every sibling
  chapter greppable against this codebase.
- **Model field names survive, including the aliases.** Parse the aliases at the
  boundary and expose one canonical field, exactly as the app does.

---

## 3. Auth on the web

This is the central architectural decision in the whole build, and it has to be
made before the first request.

### 3.1 The problem, stated exactly

The API is Better Auth at `https://api.coursefisher.com/api/auth/*`. It issues an
**opaque bearer token** two ways on the same response — the `set-auth-token`
response **header** (authoritative) and the body's `token` field (fallback) — and
expects it back as `Authorization: Bearer <token>` (chapter 01 §3.1, chapter 02
§1). The mobile app puts it in the OS keychain. A browser has no keychain.

`docs/payment_api.md` mentions a session **cookie** instead of a bearer token.
Both appear to be supported server-side. **Flag this discrepancy with the backend
rather than silently picking one** — it is blocker W2 in §17. The design below
works either way, which is the point of choosing it.

### 3.2 The two options

| | **(a) Token in the browser** | **(b) Token on your server, cookie in the browser** ← **recommended** |
|---|---|---|
| How | Read `set-auth-token` from the response in JS, keep it in memory + `localStorage`, attach `Authorization` from client code. Mirrors the app exactly. | A Next.js Route Handler calls Better Auth, reads `set-auth-token`, and stores it in an `httpOnly; Secure; SameSite=Lax` cookie. Every subsequent API call goes through your server, which reads the cookie and adds the `Authorization` header. |
| XSS exposure | **Total.** Any injected script — including one that arrives through a compromised npm dependency — can read the token and replay it from anywhere until it expires. There is no mitigation; `localStorage` has no access control. | **None.** `httpOnly` means JavaScript cannot read the cookie. An XSS can still *act as* the user inside the page (it can call your proxy), but it cannot exfiltrate a credential to use later, from another machine, after you have patched. That difference — session-riding versus credential theft — is the whole argument. |
| CORS | Requires `Access-Control-Allow-Origin` for your origin **and** `Access-Control-Expose-Headers: set-auth-token`. Both `UNVERIFIED` (§17 W1, W2). If the header is not exposed, `fetch` cannot see the token and option (a) silently degrades to the body token — which sign-up legitimately returns as `null`. | **No CORS at all for the browser.** Every browser request is same-origin to your own `/api/*`. Your server talks to the API server-to-server, where CORS does not apply. Given that the API's CORS configuration is entirely `UNVERIFIED`, this removes the single largest unknown from the critical path. |
| SSR | Impossible — the token is not available on the server, so no authenticated page can be server-rendered. | Natural — a Server Component reads the cookie and fetches (§3.5). |
| SSE | `EventSource` cannot set headers, so you must hand-roll a `fetch`+`ReadableStream` reader (chapter 09 §28.1 option A). | A same-origin proxy route adds the header, so plain `EventSource` works (§6.1). The cookie decision is what makes this the easy path. |
| Uploads | Direct multipart to the API — needs CORS for `multipart/form-data` and the `Authorization` header on a preflighted request. | A pass-through route streams the body upstream (§5.5). |
| Cost | Nothing to build. | Every client-side API call takes one extra hop through your server. SSE and uploads each need a bespoke pass-through route. You own a small BFF. |

### 3.3 The recommended design: a thin BFF

**Recommendation.** Implement it as **one generic proxy plus a handful of special
cases**. It is small; resist the urge to make it clever.

```ts
// app/api/cf/[...path]/route.ts        (Node runtime, not Edge — see §14.5)
const UPSTREAM = process.env.API_BASE_URL!;          // server-only
const HOP_BY_HOP = new Set(['connection','keep-alive','transfer-encoding',
  'upgrade','proxy-authenticate','proxy-authorization','te','trailer','host',
  'content-length']);

async function handler(req: Request, { params }: { params: { path: string[] } }) {
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  const url = new URL(req.url);
  const target = `${UPSTREAM}/${params.path.join('/')}${url.search}`;

  // ALLOWLIST. Never proxy an arbitrary upstream path: see §14.4.
  if (!isAllowedApiPath(params.path)) return new Response(null, { status: 404 });

  const headers = new Headers();
  for (const [k, v] of req.headers) if (!HOP_BY_HOP.has(k.toLowerCase())) headers.set(k, v);
  headers.delete('cookie');                          // never forward OUR cookie upstream
  if (token) headers.set('authorization', `Bearer ${token}`);

  const upstream = await fetch(target, {
    method: req.method,
    headers,
    body: req.method === 'GET' || req.method === 'HEAD' ? undefined : req.body,
    duplex: 'half',                                  // required to stream a request body
    redirect: 'manual',
    cache: 'no-store',
  });

  // Capture a rotated token on ANY response, exactly like the app's interceptor.
  const rotated = upstream.headers.get('set-auth-token');
  const res = new Response(upstream.body, {
    status: upstream.status,
    headers: stripUpstreamAuthHeaders(upstream.headers),
  });
  if (rotated) writeSessionCookie(res, rotated);
  if (shouldEndSession(upstream.status, Boolean(token), params.path)) clearSessionCookie(res);
  return res;
}
export const GET = handler; export const POST = handler;
export const PATCH = handler; export const PUT = handler; export const DELETE = handler;
```

Four details in there are load-bearing:

1. **A path allowlist.** An open `[...path]` proxy with a server-held credential
   is an SSRF and privilege-escalation hazard: anyone could ask your server to
   call an admin route with the user's token. Allowlist the path *shapes* the
   client is permitted to reach (the endpoint index in chapter 01 §11 is the
   list), and explicitly **deny** the admin notification routes chapter 09 §2
   names (`POST /notifications`, `/notifications/broadcast`, `PATCH`/`DELETE
   /notifications/:id`).
2. **Capture `set-auth-token` on every response, not just auth ones** — that is
   what the app's interceptor does (chapter 01 §3.1), and it is how the
   change-password rotation is caught without special-casing it.
3. **`shouldEndSession` reproduces the 401 rule exactly** (chapter 01 §3.5): tear
   down **only** when the status is `401` **and** the request actually carried a
   token **and** the path is not a credential endpoint (`/api/auth/sign-in`,
   `/api/auth/sign-up`, `/api/auth/email-otp`, `/api/auth/forget-password`,
   `/api/auth/reset-password` — plus, on the web,
   `/api/auth/send-verification-email`, which chapter 01 §3.5 flags as a trap).
   **Never on `403`**: a 403 means the token is fine and the resource is not
   theirs, and signing out on it logs a valid session out for browsing to a paid
   section.
4. **Strip upstream auth headers from what you return.** Do not leak
   `set-auth-token` back to the browser; the cookie is the only copy the client
   needs.

### 3.4 The cookie

**Recommendation.**

| Attribute | Value | Why |
|---|---|---|
| Name | `cf_session` (or `__Host-cf_session`) | The `__Host-` prefix forces `Secure`, `Path=/` and no `Domain`, which is a free integrity guarantee. Use it unless you need to share the cookie with a subdomain. |
| `httpOnly` | `true` | The entire point. |
| `Secure` | `true` | Required in production; allow it off only on `http://localhost`. |
| `SameSite` | `Lax` | Survives top-level navigations (an emailed link, a link from the app store listing) while blocking cross-site `POST`. |
| `Path` | `/` | |
| `Max-Age` | 30 days, **Recommendation** | The Better Auth session/token lifetime is `UNVERIFIED` (chapter 02 §17.2), as is what `rememberMe: false` changes. Until it is confirmed, do not make the cookie outlive the session: treat `get-session` as the authority and let a dead token clear the cookie on the next call. When `rememberMe` is unchecked, use a **session cookie** (no `Max-Age`). |
| Value | the raw bearer token | Nothing needs encrypting — the cookie is already unreadable to JS and never leaves your origin. Sign it only if you want tamper detection; the upstream 401 already gives you that. |

**CSRF.** `SameSite=Lax` blocks cross-site `POST`/`PUT`/`PATCH`/`DELETE`, which
covers the realistic attack. Add a second layer anyway, because it is cheap and
because `SameSite` handling still varies: **require a same-origin `Origin` header
on every mutating proxy request** and reject the request if it is absent or
foreign. That is a five-line check in the proxy and needs no token plumbing.

### 3.5 SSR gets an authenticated fetch

**Recommendation.** A Server Component must **not** call your own `/api/cf/*`
proxy — that is a pointless network round-trip to yourself, and on some hosts a
self-fetch during rendering deadlocks. Instead:

```ts
// src/api/server.ts  — server-only
import { cookies } from 'next/headers';

export async function serverFetch(path: string, init?: RequestInit) {
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  return fetch(`${process.env.API_BASE_URL}${path}`, {
    ...init,
    headers: {
      ...(init?.headers ?? {}),
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    cache: init?.cache ?? 'no-store',   // authenticated reads are never shared-cached
  });
}
```

Two rules:

- **An authenticated server fetch must never be cached in a shared cache.** Set
  `cache: 'no-store'` (or `revalidate: 0`) on anything that reads the cookie, and
  never put user-specific data into an ISR page. The one page that mixes them —
  a course page whose CTA depends on `myEnrollmentStatus` — is solved by
  rendering the page statically and loading the CTA state client-side (§8.2).
- **A public server fetch has no token and *should* be cached.** `/courses`,
  `/courses/:id/preview`, `/categories`, `/banners` and `/advertisements` are
  optional-auth or public (chapter 01 §12.13), so the anonymous render is
  cacheable and shareable. `UNVERIFIED`: whether `GET /courses/:id/preview`
  really answers anonymously (§17 W3) — verify before you depend on it for SSR.

### 3.6 The flows

Each of these maps to one route handler. Contracts, bodies and copy live in
chapter 02 §3 and §9; what follows is only what the *web* has to do differently.

**Sign in — `POST /api/session/sign-in`.** Body `{ email, password, rememberMe }`
straight through to `POST /api/auth/sign-in/email`. On 200: capture the token
(header first, body second), set the cookie, and return the `user` object only.
On a `403` carrying `code: "EMAIL_NOT_VERIFIED"`, return that code so the page can
show `Please verify your email to continue.`, wait ~1s, and move to
`/verify-otp?purpose=signup` with the typed email in `sessionStorage`. A `401`
here is a wrong password, **not** a dead session — do not clear the cookie.

**Sign up — `POST /api/session/sign-up`.** `POST /api/auth/sign-up/email` with
`accountType: "student"` hard-coded (never `"instructor"`; that auto-creates an
organisation). It returns `token: null` **by design** — email verification is
mandatory — so **do not set a cookie and do not treat the null token as an
error**. Redirect to `/verify-otp?purpose=signup`.

**Mandatory email OTP.** Two calls: `POST /api/auth/email-otp/send-verification-otp`
(`{ email, type: "email-verification" }`, rate-limited **3 per 60s**, with a
30-second client cooldown that **must not start on a failed send**), then
`POST /api/auth/email-otp/verify-email` (`{ email, otp }`) — which is what mints
the session. Web specifics:

- **One real input with `autocomplete="one-time-code"` and `inputMode="numeric"`,
  behind six presentational boxes.** Six separate inputs fight autofill and make
  caret/backspace handling brittle. This is the same architecture the app uses and
  it is the right web design.
- **Auto-submit on the sixth digit for `signup` only.** Password reset waits for
  an explicit click so a mistype is not lost to navigation.
- **Never put the email or the OTP in the URL.** Carry `purpose` in the query
  (it drives all the copy); keep `email` (and, for reset, `otp`) in
  `sessionStorage`. If that state is missing on mount — a reload, a pasted link,
  a new tab — **redirect to `/signup` or `/forgot-password`** rather than
  rendering an empty form. In the app the route is simply unreachable without its
  arguments; this is the equivalent.
- On success, **set the preferences-prompt flag *before* handing the session to
  the store**, so the very first guard evaluation routes to
  `/profile/preferences?onboarding=true` and Home never flashes.

**Social sign-in — `POST /api/session/social`.** The body shape is the single
easiest thing to get wrong in the whole product:

```json
{ "provider": "google", "idToken": { "token": "<jwt>" } }
```

`idToken` must be an **object**. A bare string is read as *no credential*, and
Better Auth answers **HTTP 200** with `{ "url": "…", "redirect": true }` — a
browser-OAuth start, not a session. **Reject any session response carrying
`redirect: true` or a `url` string**, and reject a parsed user with an empty
`id`. Both are the difference between a working sign-in and a signed-out user
being routed to Home. No `nonce` is sent by the app; on the web a nonce *may* be
used for Apple (the library manages the round-trip), and whether the backend
validates one is `UNVERIFIED`.

- **Google — Google Identity Services.** Load GIS, render the button or One Tap,
  and post the callback's `credential` as `idToken.token`. Its `aud` is the web
  OAuth client id `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com`
  — which is already what the backend expects. **Your site's origin must be added
  to that client's Authorized JavaScript origins.** No client secret is involved.
- **Apple — Apple JS (Sign in with Apple for the Web).** This is genuinely
  different from the app. The app sends a *native* token whose `aud` is the bundle
  id `com.coursefisher.app`; the web sends a token whose `aud` is the **Services
  ID `com.coursefisher.signin`**, and the flow travels the return URL
  `https://api.coursefisher.com/api/auth/callback/apple` — **a URL no app user
  ever hits**. So: the website's domain must be listed on that Services ID, a
  matching return URL registered, and the domain verified with Apple's
  association file. The backend must accept **both** audiences (`clientId` covers
  the web one, `appBundleIdentifier` the native one). Popup/JS response mode is
  the simpler integration: `AppleID.auth.signIn()` returns
  `{ authorization: { id_token, … }, user? }`; post `id_token` as
  `idToken.token`.
- **Apple's one-shot name is fixable here.** Apple returns `user.name` on the
  first authorization only, and there is currently nowhere to put it (chapter 02
  §17.1 item 1). Hold it client-side and send it the moment the backend accepts a
  `name` on `/api/auth/sign-in/social` or on `PATCH /students/me` (§17 W9).
- A **cancelled** provider sheet is not an error. Drop the form back to idle with
  no message.

**Password reset by OTP.** `/forgot-password` makes **no network request** — it
collects the email and hands off to `/verify-otp?purpose=passwordReset`, which
owns both send and resend. `POST /api/auth/email-otp/request-password-reset`
**always** answers `{ success: true }` whether or not the address exists
(deliberate enumeration protection), so the UI can never say "no such account".
Step two, `POST /api/auth/email-otp/reset-password` `{ email, otp, password }`,
verifies the code **and** sets the password in one call and **returns no
session** — so immediately call sign-in with the new password. If that auto
sign-in fails, **do not report the reset as failed**: show
`Password updated. Please log in with your new password.` and send them to
`/login`.

**Change password — `POST /api/session/change-password`.** The dangerous one.
The app always sends `revokeOtherSessions: true`, and Better Auth implements that
by dropping **all** of the user's sessions *including the caller's* and minting a
fresh one. **Your cookie must be replaced, and you cannot assume it will be.**
Reproduce the six-step resolution from chapter 02 §3.6 in the route handler:

```
1. read the cookie                                  → tokenBefore
2. POST /api/auth/change-password
   failed → return the failure, leave the cookie untouched
3. did a set-auth-token header arrive? → write it   → sessionKept
4. else does the body carry a non-empty token? → write it → sessionKept
5. else was revokeOtherSessions false? → nothing was revoked → sessionKept
6. else probe GET /api/auth/get-session with tokenBefore
     unauthorized (including the empty-200 case) → sessionEnded: clear the cookie
     still resolves a user                        → sessionKept
```

`sessionKept` → `Password changed. Other devices have been signed out.`
`sessionEnded` → `Password changed. Please log in again with your new password.`,
then let the guard move the user to `/login`. Never assume the change kept the
session; never assume it ended it.

**Sign out — `POST /api/session/sign-out`.** Order matters and is the one
ordering constraint in the product:

```
1. DELETE /notifications/device-tokens/<encoded token>   — 5s budget, errors swallowed
      (session-protected: it MUST go out while the bearer token is still valid)
2. POST /api/auth/sign-out                               — 5s budget, result ignored,
      NOT cancelled on timeout (it may still land and revoke)
3. clear the cookie, unconditionally
4. client: reset every personalised store — profile, wishlist, home/recommendations,
      notifications (badge + SSE + push token)
```

The user ends up fully signed out even if every network call failed. **Do not
clear the onboarding flag** — a returning signed-out visitor must not be dragged
through a tour again (and on the web, see §3.8, that gate should not block
anyway).

### 3.7 Session restore on first paint

**Recommendation.** Reproduce the app's two-axis model (chapter 02 §6):

```ts
type SessionStatus = 'unknown' | 'authenticated' | 'unauthenticated' | 'guest';
type SessionSync   = 'idle' | 'refreshing' | 'stale' | 'fresh';
```

Keeping "are we signed in" and "did we last reach the server" separate is what
stops an offline reload looking like a sign-out. Derived flags the UI reads:
`isResolved`, `isAuthenticated`, `isGuest`, `isStale` (show an "offline data"
hint, **never** gate access on it), `isAwaitingProfile` (show skeletons, not an
empty state — a user *is* on the way).

The web has an advantage the app does not: **the server already knows.** In the
root layout, read the cookie and resolve the session *before* the first byte:

```
root layout (Server Component):
  token = cookie
  if (!token)  → hydrate the store as { unauthenticated, null, idle }
  else         → GET /api/auth/get-session
                   200 with a user → { authenticated, user, fresh }
                   200 with NO user → a DEAD token: clear the cookie,
                                       { unauthenticated, null, idle }
                   network / 5xx    → { authenticated, cachedUser?, stale }  ← stay signed in
```

There is therefore **no flash of a signed-out shell and no `unknown` state on the
first render** — the page arrives already knowing. Keep `unknown` in the type
anyway, for client-side transitions.

Three rules carried over verbatim:

- **`GET /api/auth/get-session` answers HTTP 200 with a null/empty body for a
  dead token.** It does **not** 401. An empty 200 is therefore the *only* signal
  that a stored token is dead, and it must be classified as **unauthorized**, not
  as a generic error. Anything softer leaves a permanent zombie session.
- **Single-flight the refresh**, and guard it with a **generation counter** that
  increments on sign-out, session-expiry and guest-switch, so a late
  `get-session` response cannot overwrite a newer decision.
- **Revalidate on return to the foreground.** The web equivalent of the app's
  resume refresh is a `visibilitychange` → visible handler (and an `online`
  handler). A session can die while a tab sits open for a day.

**Guest mode.** In the app, guest is an explicit "Skip" choice and is *not*
persisted. **Recommendation for the web: treat every anonymous visitor as a
guest** (chapter 12 §29.1). It is already a first-class state with a designed
experience on every screen, it gates exactly the right things, and a website
cannot redirect anonymous traffic to `/login` — crawlers, social unfurls and
word-of-mouth links all arrive without a session.

### 3.8 The guard, as middleware

**Recommendation.** Write the decision as a **pure function** and call it from
`middleware.ts`. Chapter 12 §5 records that two regressions hid in the app's
guard precisely because it could only be exercised by running the whole app; the
function there is already extracted and `@visibleForTesting` for that reason.

```ts
// src/lib/guard.ts  — pure, unit-tested against the matrix in chapter 12 §5.4
export function resolveRedirect(i: {
  location: string;            // pathname only, never the query
  hasSession: boolean;         // the cookie is present AND not known-dead
  isGuest: boolean;            // on the web: !hasSession
  preferencesPending: boolean;
}): string | null { … }
```

The app's seven-step ladder translates as follows. **This is a translation, not a
transcription** — two of the app's steps are deliberately dropped:

| App step | Web treatment |
|---|---|
| 1. Hold on `/` until the onboarding flag is read | **Dropped.** There is no splash screen. `/` is the marketing landing page — the site's most valuable URL — and must never be a spinner. |
| 2. `/webview` and `/video` exempt in every auth state | **Dropped with the routes.** An in-app browser inside a browser is a frame around a frame; video plays inline or in a modal (chapter 12 §2.6). |
| 3. A guest may go anywhere but splash/onboarding | **Kept and widened.** Anonymous visitors render every public page. Gated surfaces render the login *panel*, not a redirect. |
| 4. Trust the resolved session over any stored credential | **Kept, and it is the most load-bearing line.** Once the session check has answered, the answer is the only signal. The app's hardest bug was drift between "a token on disk" and "the session the app believes in": every screen showed the "Log in" gate while `/login` itself bounced to `/home`, so **tapping Log in could never reach the login screen.** The web version of that drift is a stale cookie after a failed sign-out. Clear the client session state and the cookie **in one step**. |
| 5. Signed in + `preferencesPending` → `/profile/preferences?onboarding=true` | **Kept.** Note the guard compares the **pathname without the query**, so `/profile/preferences?onboarding=true` equals `/profile/preferences` and cannot loop. Do not persist the flag — it is "once, after sign-up", not "once ever". |
| 5b. Signed in on an auth-flow path → `/home` | **Kept.** A signed-in user must not sit on `/login`. |
| 6. Onboarding not completed → `/onboarding` | **Dropped as a gate.** Keep `/onboarding` as an optional page if the content is good; never redirect into it. The landing page is the web's first-run orientation. |
| 7. Otherwise → `/login` | **Replaced by the gate panel**, plus `?next=<path>`. |

Two deliberate improvements over the app:

- **`?next=` restores the requested path after sign-in.** The app discards it and
  always lands on Home — a real shortcoming on mobile and a glaring one on the
  web, where people share and bookmark URLs. **Validate `next` against an
  allowlist of internal paths** (must start with a single `/`, must not start
  with `//`, must match a known route shape) or you have built an open redirect.
- **Enter login by *replacing* the history entry, never pushing.** Otherwise a
  signed-in user can press Back into the login form, and the app's own reason
  applies: the auth flow is redirect-driven and a pushed login view strands
  itself on top after sign-in.

What middleware should **not** do: call the API. Middleware runs on every request
including static assets; a `get-session` there would be a per-navigation round
trip. Let it decide from the cookie's presence alone, and let the page (or the
root layout) resolve the truth. A stale cookie therefore produces one rendered
page that then corrects itself — which is exactly what the app does with its
"trust the token until the session answers" rule.

### 3.9 Auth rules checklist

Chapter 02 §18 lists 32 of these. The ones a web build will get wrong if it is
not looking:

1. Nest the social credential: `idToken: { token }`, never a bare string.
2. Reject a session response with `redirect: true` or a `url`.
3. Reject a user with an empty `id`.
4. `get-session` 200-with-no-user **is** a 401.
5. Prefer the `set-auth-token` header over the body token.
6. Resolve the post-change-password session in all six steps.
7. Sign out locally no matter what the server says.
8. Unregister the push token **before** dropping the session, bounded and guarded.
9. Keep "signed in" and "last reached the server" separate.
10. Single-flight the refresh; guard it with a generation counter.
11. Sign out on `401` only — never on `403`, never on a credential endpoint,
    never on a request that carried no credential.
12. Never put the email or the OTP in a URL.
13. Set the preferences-prompt flag *before* handing over the session.
14. An empty preferences save is a **skip**, not a `PUT` — the array must be
    non-empty.
15. Delay navigation behind a toast by ~1s, or carry the message to the
    destination (the web can do the latter; a Flutter `SnackBar` cannot).

---

## 4. The data layer

One typed client, one error taxonomy, one place where query keys live. Everything
else in the app is a description of *which* endpoint to call.

### 4.1 One typed client

**Recommendation.** `apiFetch` is the only function that touches the network.

```ts
// src/api/client.ts
export async function apiFetch<T>(opts: {
  path: string;                      // '/courses/42/preview'
  method?: 'GET'|'POST'|'PATCH'|'PUT'|'DELETE';
  query?: Record<string, unknown | unknown[] | null | undefined>;
  body?: unknown | FormData;
  parse: (json: unknown) => T;       // runs INSIDE the try — see below
  signal?: AbortSignal;
  timeoutMs?: number;                // default 30_000; 0 disables (SSE only)
}): Promise<Result<T>>               // NEVER throws
```

Six properties, each reproducing a documented app behaviour:

1. **The parser runs inside the `try`.** A malformed response becomes a `Failure`
   exactly like a 500 does, so no caller has to handle two kinds of error. On the
   web the same rule means: `await res.json()` and your zod parse both go inside
   the same try/catch as the `fetch`.
2. **Nothing throws.** Every service returns `Result<T>` =
   `{ ok: true, data } | { ok: false, failure }`. Consume it with a discriminated
   switch or a `when({ success, failure })` fold.
3. **A parser may throw a `Failure` directly and it passes through untouched.**
   This is how `get-session` turns a 200-with-no-user into an *unauthorized*
   failure rather than a generic one. Make the mapper's first case
   `if (isFailure(e)) return e`.
4. **Query encoding matches the app exactly** (chapter 01 §4.5): repeated
   parameters are **one key per value** (`?type=a&type=b`, never `type[]=a`, never
   `type=a,b`); a `null`/`undefined` value is **omitted entirely**, never sent as
   an empty string (`?screen=` filters for the empty string and matches nothing);
   booleans are the bare literals `true`/`false`; user-entered search text is
   trimmed and omitted when it trims to empty; a path segment that can contain
   URL-unsafe characters is percent-encoded (only `DELETE
   /notifications/device-tokens/:token`).
5. **Base URL depends on where the code runs.** On the client, `path` is prefixed
   with `/api/cf`; on the server, with `process.env.API_BASE_URL` plus the bearer
   header (§3.5). One flag, resolved once.
6. **Timeouts.** The app allows **180 seconds** for connect and receive, which
   exists so a slow Nepali mobile connection is not cut off. In a browser, 180
   seconds of spinner reads as a broken page. **Recommendation:** 30 s default, 90 s
   for uploads, **0 (disabled) for the SSE stream**. Whatever you pick must map to
   the same `timeout` failure variant so the copy stays consistent. Implement it
   with `AbortSignal.timeout()` combined with the caller's signal via
   `AbortSignal.any()`.

### 4.2 The `Failure` taxonomy, mapped

Nine variants, reproduced verbatim from chapter 01 §5. No component ever sees an
HTTP status.

```ts
type Failure =
  | { kind:'network';      message?: string }
  | { kind:'timeout';      message?: string }
  | { kind:'server';       statusCode: number; message: string; code?: string }
  | { kind:'validation';   errors: Record<string,string[]>; message?: string }
  | { kind:'unauthorized'; message?: string }
  | { kind:'notFound';     message?: string }
  | { kind:'cancelled';    message?: string }
  | { kind:'cache';        message?: string }
  | { kind:'unknown';      message?: string };
```

The mapping, in test order:

| Thrown / received | Becomes |
|---|---|
| Something already a `Failure` | itself, untouched |
| `AbortError` from the caller's signal | `cancelled` |
| `AbortError` from the timeout signal | `timeout` |
| `TypeError: Failed to fetch` / offline | `network` — **with no message**, so the default copy is used |
| `401` | `unauthorized(message)` |
| `403` **with** a `code` in the body | `server(403, message, code)` — so callers can branch on e.g. `EMAIL_NOT_VERIFIED` |
| `403` **without** a `code` | `unauthorized(message)` |
| `404` | `notFound(message)` |
| `422` | `validation(errors, message)` |
| anything else (incl. `400`, `409`, `429`, `5xx`) | `server(statusCode, message, code)` |
| a JSON/zod parse error | `unknown(message)`, default text `Failed to parse data.` |

Message extraction, in order: `data.message` → `data.error` → `data.detail`; the
first non-empty string wins, else the literal `Request failed (<status>).`
`code` extraction: `data.code?.toString()`. Field errors for `422` normalise both
server shapes (`{errors:{email:["…"]}}` and `{errors:{email:"…"}}`) into
`Record<string, string[]>`.

> **The gap to remember:** `400` and `409` land in `server`, **not** `validation`.
> The OTP flows return `400` with a `code`, and a duplicate review returns
> `400`/`409` — so form screens must read `code` off a `server` failure. Only a
> literal `422` produces field errors.

Presentation — one component set, keyed off `kind`. The exact titles, icons and
default messages are in chapter 01 §5.3 and chapter 12 §18.3; do not re-derive
them. `isRetryable` is true for `network`, `timeout`, `unknown`, and `server` with
`statusCode >= 500` — it decides whether a **Try again** button is offered. A 409
or 404 gets none; a 503 does.

Three surfaces and nothing else (chapter 01 §5.5): a **full-screen error** with
retry when the page has no data; a **section error** card when one section failed
and the rest is fine; a **toast** for a transient write failure. Plus the **login
gate panel** in place of a 401 on a signed-in-only surface. And the one deliberate
exception: an **advertisement strip renders nothing** when empty, loading or
failed — no skeleton, no retry. *A missing course rail is the user's problem; a
missing ad is only the advertiser's.*

**Gate client-side.** The app never fires a request it knows will 401. Do the
same: a 401 in the console is a bug in your gating, not a user-facing state.

### 4.3 Query keys

**Recommendation.** One module, so invalidation is greppable.

```ts
export const qk = {
  session:            ['session'] as const,
  categories:         ['categories'] as const,
  banners:            ['banners'] as const,
  courses:      (f: CourseFilters) => ['courses', f] as const,
  coursePreview:(id: number)       => ['course', id, 'preview'] as const,
  courseRelated:(id: number)       => ['course', id, 'related'] as const,
  courseModules:(id: number)       => ['course', id, 'modules'] as const,
  courseBundles:(id: number)       => ['course', id, 'bundles'] as const,
  courseReviews:(id: number, rating?: number) => ['course', id, 'reviews', rating ?? null] as const,
  recommended:        ['courses', 'recommended'] as const,
  enrollments:        ['enrollments', 'history'] as const,
  wishlist:           ['wishlist'] as const,
  notifications:(q: NotificationQuery) => ['notifications', q] as const,
  notificationsUnread:['notifications', 'unread'] as const,
  notificationFilters:['notifications', 'filters'] as const,
  notificationPrefs:  ['notifications', 'preferences'] as const,
  transactions: (f: { status?: string; courseId?: number }) => ['transactions', f] as const,
  transaction:  (id: number)       => ['transaction', id] as const,
  refunds:            ['refunds'] as const,
  paymentQr:          ['settings', 'payment-qr'] as const,
  ads:                ['advertisements'] as const,
  adsForScreen: (s: AdScreen)      => ['advertisements', 'screen', s] as const,
  profile:            ['students', 'me'] as const,
  preferences:        ['students', 'me', 'preferences'] as const,
  instructor:   (id: string)       => ['instructor', id] as const,
  forumThreads: (cid: number, f: ForumFilters) => ['forum', cid, 'threads', f] as const,
  forumThread:  (id: number)       => ['forum', 'thread', id] as const,
  chat:         (cid: number)      => ['chat', cid, 'messages'] as const,
};
```

**Every key that returns per-account data must be dropped on sign-out.**
`queryClient.clear()` at sign-out is the blunt version and is correct here — the
app resets the same singletons for the same reason (chapter 01 §7): so the next
account does not inherit the previous one's feed, wishlist or badge count, and so
a fresh sign-in refetches instead of finding a non-initial status.

### 4.4 Cache times and the freshness windows the app actually uses

| Data | `staleTime` | `gcTime` | Source / reason |
|---|---|---|---|
| Advertisement inventory, and **each `?screen=` slice independently** | **10 minutes** | 30 min | **Documented** (chapter 01 §9.3). A window rather than a fetch per visit: opening five course pages in a minute is the same handful of rows five times. Without a window, a campaign that ended mid-session keeps showing. |
| Categories, banners | 1 hour | 24 h | Recommendation — near-static reference data. |
| Course lists (`/courses`, recommended, featured) | 5 minutes | 30 min | Recommendation. |
| `GET /courses/:id/preview` — **anonymous** | 5 minutes | 30 min | Recommendation; also the ISR revalidate window (§8). |
| `GET /courses/:id/preview` — **signed in** (carries `myEnrollmentStatus`) | **0** | 5 min | This is the *only* source of "have I bought this". After a checkout it must be re-read, not remembered. |
| Enrolments, wishlist | until invalidated | session | **Documented**: the app loads each once per session and refreshes only on pull. Invalidate on the mutations that change them. |
| Notifications list / unread count | 0 | 5 min | The SSE stream keeps it live; the list endpoint is always the source of truth. |
| **Transactions (list and detail)** | **0, `refetchOnMount: 'always'`** | 0 | **Documented**: the app refetches a single order on every screen open, because the row's status is exactly what the notification that opened it is about. |
| `GET /settings/payment-qr` | 10 minutes | 10 min | Recommendation — one platform-wide image. |
| Refunds | 0 | 5 min | |
| **Anything carrying a signed URL** (`paymentProofUrl`, `billImage`, `invoiceImage`, `contactPhone`, `…/receipt`) | **never cache, never persist** | — | **Documented**: these are time-limited and a cached URL will 403 later. Re-fetch the transaction on every view. This also means: **never put one in a shared cache, an email, an OG tag, or a persisted query cache.** |

Two throttling mechanics to copy verbatim (chapter 01 §9.3):

- **Stamp the attempt, not the success.** The "last attempt" timestamp is set when
  a load *finishes* — success or handled failure alike — so a backend that is down
  is retried on the window schedule rather than on every render. TanStack does
  this for you; the point is not to defeat it with a manual retry loop.
- **De-duplicate concurrent callers.** Three ad slots on one page ask in the same
  frame; one request should serve all three. TanStack's in-flight de-duplication
  by query key is exactly this.

**Retries.** There is **no automatic transport retry in the app** — a failed
request fails and the user retries visibly. **Recommendation:** set TanStack's
`retry` to `0` for mutations and `1` for queries **only when the failure is
retryable** (`network`/`timeout`/`5xx`), never for `4xx`. Keep the four bounded
exceptions the app does have: the SSE reconnect backoff (§6.1), and the ad
inventory's cap of **2 automatic attempts per session** (it is asked for from
render on every course page, and an unbounded rule turns a down backend into one
failed request per page for the whole session).

### 4.5 Optimistic mutations with rollback

Three mutations are optimistic in the app, and all three matter because the
control's state *is* the feedback.

**Wishlist heart.** The trap is that `DELETE /wishlists/:id` takes the **wishlist
entry id, not the course id** — so an optimistic insert must be replaced by the
server row or a later removal cannot address it.

```
onMutate  : cancel in-flight wishlist queries; snapshot; insert a placeholder row
            with a temporary id of -courseId
onSuccess : swap the placeholder for the SERVER row (which carries the real entry id)
onError   : restore the snapshot + show an error toast
onSettled : invalidate ['wishlist']
```

Note where the failure toast is shown: in the app it fires **from anywhere in the
shell**, because the heart may have been tapped on a card three screens deep
(chapter 12 §8.3). On the web that means the mutation's error handler pushes to
the global toast region, not to local component state.

**Votes** (forum threads and posts). The wire idiom is a toggle expressed as
`POST` to add and `DELETE` to remove the **same** path, **with no body either
way**. Optimistically flip the button and adjust the count by ±1; on failure
restore both. Never `POST` twice.

**Read state.** `PATCH /notifications/:id/read` and `PATCH
/notifications/read-all` (**PATCH, not POST**). Two documented traps:

- The `PATCH` response is the **raw row without `target`/`deepLink`**. **Do not
  replace your row object with it** or you blank the destination and the chevron.
  Flip `isRead` on the row you already have.
- The unread badge counts **all** unread notifications across the account, not
  just the loaded pages — so it lives in its own state field fed by
  `GET /notifications/unread`, and the optimistic decrement is
  `Math.max(0, previous - 1)`. A stale count must never go negative.
- A single failed mark-read shows **no message**. A failed mark-**all** shows
  `Couldn't mark everything as read` and restores both the rows and the count.
- After a successful mark-all, **if the active filter is "Unread only", re-fetch
  page 1** — that list is empty by definition now and must show its empty state.

**What is deliberately *not* optimistic:** assignment submissions (nothing changes
until the server answers, so there is nothing to roll back) and anything in
checkout. In checkout, an optimistic anything is a wrong answer about money.

### 4.6 Pagination and infinite scroll

**Documented.** List endpoints take `page` (default 1, min 1) and `limit`
(default 10, **max 100** — above it the server answers `400`) and return
`{ data, page, limit, hasMore }`. **There is no `total` and no `pageCount`.** You
cannot render "page 3 of 12" or a numeric pager anywhere in this product.
Pagination is strictly forward.

```ts
useInfiniteQuery({
  queryKey: qk.courses(filters),
  initialPageParam: 1,
  queryFn: ({ pageParam, signal }) => svc.fetchCourses({ ...filters, page: pageParam, signal }),
  getNextPageParam: (last) => (last.hasMore ? last.page + 1 : undefined),
});
```

Rules:

- **Be tolerant about the envelope.** One helper handles all of it (chapter 01
  §4.2): a bare array is used as-is; an object with an array `data` uses that;
  anything else — including `null` — yields an **empty list, not an error**. An
  empty section, not a failed one. Notifications additionally tolerate a legacy
  `{ data, meta: { page, limit, hasNextPage } }` nesting, and when neither
  `hasMore` nor `hasNextPage` is present, infer `data.length >= limit` — defaulting
  to `false` silently caps the list at page one.
- **De-duplicate appended pages by id.** An SSE arrival that lands between a
  request and its response will otherwise appear twice.
- **Per-row fault isolation where a partial render beats none** — ads,
  notifications, reviews, course rails. Wrap each row's parse in a try and drop
  the bad one, keeping the page. Do **not** do this for a single-object fetch,
  where a missing object genuinely is a failure.
- **Raise the limits the app leaves on the floor.** `/transactions` is fetched
  with **no `page`/`limit` at all** in the app, so "My Transactions" shows at most
  the server default of 10 rows with no paging UI. Search stops at 50 and Popular
  at 10 — both client limits, not server ones. **The web must page properly.**
- **`/courses/recommended` is a bare array, max 10, not paginated.** Do not build
  a pager for it.

### 4.7 Cancellation — the web's `safeEmit`

**Documented, and required.** The app's entire base class exists for one guard:
`if (!isClosed) emit(state)`, called after every `await`. The hazard is the
classic one — a container that awaits a network call and then writes state can be
disposed mid-flight, and writing after disposal surfaces as an uncaught error for
an ordinary user action.

The web needs **all three** of these, because they solve different problems:

| Mechanism | Stops | How |
|---|---|---|
| `AbortController` | the *work* | TanStack passes a `signal` into every `queryFn` and aborts it on unmount or key change. Thread it into `apiFetch` and swallow the rejection when `signal.aborted` — map it to the `cancelled` variant, and **never surface `cancelled` to the user**. |
| A mounted flag | the *write* | For hand-rolled effects outside TanStack (the SSE reader, the upload progress handler), check before every state write that follows an `await`. |
| A generation counter | the **wrong** write | The session store increments a counter on sign-out / expiry / guest-switch and discards any response minted under an older generation. Do the same for anything whose identity can change under an in-flight request. |

---

## 5. Checkout — manual bank-QR

**This is the most important section in the document, and it describes the only
checkout being built.**

The website exists because the iOS app cannot sell (§16). Checkout is therefore not
a secondary surface here — it is the primary one, and it gets its own route,
`/checkout/[courseId]`: session-required, `noindex`, linkable, and resumable.

### 5.1 The flow, end to end

Five steps. Two of them are not requests.

```
1. POST /enrollments/intent
     { courseId, mode:"full" | bundleIds:[…], couponCode?, provider:"manual" }
   → { transaction, status:"pending", isFree:false }        // NO `payment` field, ever

2. GET /settings/payment-qr
   → { paymentQrImageUrl }                                  // one platform-wide QR, auth required

3. …the student pays from their own banking / wallet app, OFF-SITE…

4. POST /transactions/:id/payment-proof
     multipart/form-data:  phoneNumber (text)  +  file (the screenshot)
   → the updated transaction, STILL status "pending"

5. …a staff member approves in the admin dashboard, OUT OF BAND…
   the site observes it via `myEnrollmentStatus` on GET /courses/:id/preview
   (payment_pending → active).  There is NO manual status endpoint to poll.
```

**Step 1 — the intent.** The only way a student gains access to anything, free or
paid. The body's three purchase shapes are **mutually exclusive** and chosen in
this priority order:

```jsonc
POST /enrollments/intent
Authorization: Bearer <token>
Content-Type: application/json

{
  "courseId": 42,            // required, int
  "sectionIds": [3, 4],      // if non-empty → partial purchase;   "mode" is OMITTED
  "bundleIds": [7],          // else if non-empty → bundle purchase; "mode" is OMITTED
  "mode": "full",            // else → "full" (default) | "free"
  "couponCode": "WELCOME10", // omitted when null or empty
  "provider": "manual"       // REQUIRED. For this build it is ALWAYS "manual".
}
```

Send **exactly one** of the three shapes. Omit `mode` entirely when sending
`sectionIds` or `bundleIds`. Omit `couponCode` when it is empty — never send
`""`, and never send a key the endpoint does not document: **request bodies are
validated strictly and unknown fields are rejected.**

Paid response:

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
  "status": "pending",
  "isFree": false
}
```

Errors: **`409`** — a pending transaction already exists for this course, **or**
the caller already has full access, **or** a matching free-tier row exists (see
§5.8, and note the body carries **no transaction id**). **`404`** — course not
found or unpublished. **`400`** — `couponCode` or `sectionIds` sent with
`mode: "free"` or on a wholly-free course.

**Step 2 — the QR.**

```
GET /settings/payment-qr            (auth required; no special permission)
→ { "paymentQrImageUrl": "https://res.cloudinary.com/…/platform-qr.png" }
```

There is exactly **one platform-wide QR** — not one per course, not one per
amount. See §5.4 for rendering, including the empty-string case.

**Step 3 — off-site.** The student opens their own bank or wallet app and pays.
Nothing happens on the website. This is the step that makes the whole flow
gateway-free, and it is the reason there is no status to poll.

**Step 4 — the proof.**

```
POST /transactions/3300/payment-proof
Content-Type: multipart/form-data

phoneNumber: 9801234567          (text — the number they paid from, trimmed)
file:        <the screenshot>     (file)
```

Response: the updated transaction, either flat or wrapped as
`{ "transaction": {…} }`. **The transaction stays `pending`** — submitted is not
approved. What changes is that `paymentProofUrl` becomes non-null, which is what
flips the derived flag `isAwaitingReview` (= `pending` **AND** a proof is
present). Self-scoped to the caller's own transaction, and only while it is still
`pending`.

**Step 5 — a human.** A staff member approves or rejects in the admin dashboard.
See §5.7 for how the site learns the outcome and §5.9 for rejection.

### 5.2 There is no gateway. Stop looking for one.

**Read this before writing any code, because an implementer who has read anything
about eSewa will go looking for a form, a redirect and a status poll, and will not
find them.**

For `provider: "manual"`, `POST /enrollments/intent` returns **no `payment`
object at all**. There is consequently:

| Thing | Status for manual checkout |
|---|---|
| A hosted checkout form (`payment.method` / `url` / `fields`) | **Does not exist.** Nothing to build, nothing to auto-submit. |
| A gateway redirect away from your site | **Does not happen.** The student never leaves the page. |
| `success_url` / `failure_url` return routes | **Not needed.** No gateway redirects back. |
| Signed fields / a `signature` | **Not present.** Nothing to preserve byte-for-byte. |
| `POST /payments/:provider/initiate` | **Not used.** There is no `/payments/manual/*` leg at all. |
| `GET /payments/:provider/status/:providerRef` | **Not used.** There is no `providerRef` for a manual order, and no authoritative status endpoint. |
| A 3-second status poll | **Do not build it.** Polling a gateway that does not exist tells you nothing. |
| A webhook | None. |

**The consequence to internalise:** `requiresPayment` — the "is there a `payment`
object?" test the eSewa path uses — is the **wrong** test for manual, because a
paid manual order legitimately has no `payment` object and would read as free.
**Branch on `isFree` instead.** This is the single most important line in the
manual state machine.

```ts
// CORRECT for manual:
if (result.isFree) → enrolled, done
else if (!result.transaction) → failure("Could not start manual checkout. Please try again.")
else → load the order + the QR, go to awaitingProof

// WRONG for manual (this is the eSewa branch):
if (result.payment == null) → enrolled      // ← would unlock a paid order for free
```

### 5.3 The state machine

**Documented** — `ManualCheckoutStatus`, verified against the app's cubit:

```
                    ┌──────────────────────────────── failure ◄─── any API call fails
                    │                                     │
  idle ──start──► processing ──┬── isFree ──────────► enrolled
                               │
                               ├── no transaction ──► failure
                               │                       "Could not start manual checkout.
                               │                        Please try again."
                               └── transaction ──► GET /transactions/:id
                                                    │
                                        isAwaitingReview? ──yes──► awaitingProof
                                                    │              (skip the QR fetch;
                                                    no              render "under review")
                                                    ▼
                                            GET /settings/payment-qr
                                                    │
                                          success ──► awaitingProof  (+ transaction + qr)
                                          failure ──► failure        (+ transaction + Failure)

  awaitingProof ──submitProof──► submittingProof ──┬── success ──► submitted
                       ▲                            │               (order still "pending")
                       └────────── failure ─────────┘
                        (QR and order KEPT so the student can retry)
```

| State | Meaning | UI |
|---|---|---|
| `idle` | Nothing started. | The page's plan/method selection. |
| `processing` | `intent` (or a 409 recovery lookup + the QR fetch) in flight. **Counts as busy.** | CTA spinner, CTA disabled. |
| `enrolled` | The free path completed. Defensive — manual is only offered for paid selections. | Refresh the course, show the success celebration. |
| `awaitingProof` | `transaction` is set, and **either** `qr` is set (show the upload form) **or** the order already has a proof (show "under review"). | The QR + upload panel. |
| `submittingProof` | The upload is in flight. **Counts as busy.** | Button spinner, fields disabled, progress bar. |
| `submitted` | Proof accepted; the order is still `pending`. | Refresh the course (the CTA picks up `payment_pending`), show the confirmation. |
| `failure` | An API call failed. | Error toast carrying `failure.displayMessage`. |

`isBusy = processing || submittingProof`. **`failure` and `message` are not
sticky** — both are dropped on every transition, so a stale error never survives
the next step.

**The resumed-order subtlety, and why it is not a bug.** When a 409 recovery (or
a page reload) lands on an order whose proof is **already** submitted, the state
goes to `awaitingProof`, **not** `submitted`. `submitted` is reserved for a fresh
submission *in this session*, because the "open the panel" branch is keyed on
`awaitingProof`; emitting `submitted` there would either skip opening the panel or
stack a second one. The panel itself then decides which view to render:

```ts
const underReview = status === 'submitted' || Boolean(transaction?.isAwaitingReview);
```

### 5.4 The checkout UI

The app draws this as a bottom sheet; on the web it is a page,
`/checkout/[courseId]`, with a `?step=` in the URL so a reload lands where the
student was. **Recommendation:** two columns at ≥1024px (selection left, a sticky
order summary right), one column below.

#### Step 1 — purchase options

Rendered only when the course has installment bundles
(`GET /courses/:id/modules/bundles`). **Documented copy:**

| Element | With the full course offered | Installments only |
|---|---|---|
| Heading | `Choose your plan` | `Choose an installment` |
| Caption | `Unlock everything at once, or pay by installment.` | `Pick the installment that covers the classes you need.` |
| Full-course card | title `Full course`, subtitle `All N installment(s) included` | not shown |
| Full-course badge | `Save Rs. X` — **only when no bundle is owned** and the bundles' prices sum to more than the course's display price | — |
| Bundle card | subtitle `N module(s)`; title falls back to `Installment {order + 1}` when `title` is null or blank | same |
| Bundle badge | `Owned` / `Free trial` (price 0) / none | same |

**An owned bundle stays on the list** — that is how the student sees where their
access reaches — **but stops behaving like an option**: no click target, no radio,
a tick instead, a struck-through price, muted copy, and it must not be
selectable. The "buy it twice" failure is the one thing not to allow.

**Opening selection** (documented): the first **not-owned** bundle priced 0, if
any; else, when the full course is not on offer, the first not-owned bundle of any
price; else the Full course. Opening on a free bundle is what makes an
"Enrol for free" CTA honest.

`isOwned = isUnlocked || purchasedAt != null`. `isUnlocked` **defaults to
`false`** when absent — wrongly marking a bundle owned would strand the student
with no way to buy it. A partially-owned bundle (`ownedModuleIds` non-empty but
shorter than `moduleIds`) is still worth buying and stays selectable.

**The trap that matters: a free course can still have a paid installment.**
Bundles are priced independently of the course, so a course with `isFree: true`
can carry a Rs. 1500 installment. **Never derive "this course cannot be bought"
from the course price — check the bundles too.**

#### Step 2 — payment method

Heading `How you'll pay`, numbered `2` **only when there were plans to pick**.

| Row | Title | Subtitle | State |
|---|---|---|---|
| Manual / bank-QR | `Manual transaction (pay via QR)` | `Scan, upload proof — an admin reviews it shortly` | **live, and the default and only selection** |
| eSewa | `Pay with eSewa` | `Instant — verified automatically` | **not built** (§5.14) |

With one method, show the row as a **selected, non-interactive summary line**
rather than a lone radio button that cannot be unselected — and keep the grouped
list structure so adding eSewa later is a row, not a redesign.

**The layout decision worth copying verbatim.** The app draws the two decisions as
deliberately *different* patterns so they never read as one long list of
look-alike radios:

> **Plans are standalone cards (what you buy). Payment methods are one grouped,
> hairline-divided list (how you pay).**

Two questions that look identical is how people pick the wrong one and how a
checkout loses trust. Keep the distinction on the web: cards with their own
borders and prices for plans; a single bordered group with dividers for methods.

#### The coupon field

Label `Coupon code (optional)`, hint `e.g. WELCOME10`. Send `couponCode` **only
when it is non-empty *and* the selection is not free** — a coupon typed before
switching to a free option must be **dropped, not smuggled through**. Sending one
with `mode: "free"` or on a wholly-free course is a `400`.

There is **no "validate this coupon" endpoint** and no UI for a rejected code:
an invalid coupon simply surfaces whatever `intent` returns. **Recommendation:**
show the server's `400` message inline under the field and leave the rest of the
form intact so the student can clear the code and continue. (A
`POST /coupons/validate`, or a `discountAmount` echo before payment, would let the
web show the discount before committing — §17 W12.)

#### The running total and the CTA

A **pinned footer** (sticky summary card on desktop), so the amount is always in
view however far the plan list scrolls:

```
Total                       [Rs. 1500]  Rs. 1125
                            30% off applied
                        [      Continue      ]
```

- `Total` on the left; the struck original price then the bold total on the right;
  a `{discountPercent}% off applied` pill underneath when a discount is showing.
- **Discount decorations apply to the Full-course selection only** — a bundle
  carries no discount fields.
- CTA is **`Start a free trial`** when the selection is free, else **`Continue`**.
- **Free selection replaces the whole payment step** (both the method list and the
  coupon field would be dead controls) with a success-tinted notice:
  `No payment needed` / `You'll be enrolled instantly` — or
  `You'll be enrolled in {bundleTitle} instantly`.
- **Everything owned**: `You already own every installment` /
  `If a class is still locked, refresh the course — access can take a moment to
  land.` The CTA goes flat rather than starting a checkout for nothing.
- One motion detail worth copying: switching from a free plan to a paid one should
  **scroll the freshly revealed payment step into view** (immediately under
  reduce-motion). A checkout that silently grows a required step below the fold is
  how people end up distrusting the Continue button.

**Money formatting must match the app exactly** or the same data reads as a
different product: `Rs. 1125`, **no thousands separator, no decimals**, `Free` in
place of the whole string for zero, `Rs. —` for null, and an unparseable amount
**passed through** (`Rs. abc`) so a surprise from the server stays visible. Port
`rupees()` verbatim — it is eight lines, and chapter 11 §11.3 has the TypeScript.

### 5.5 The QR step

```
GET /settings/payment-qr  →  { "paymentQrImageUrl": "https://…/platform-qr.png" }
```

| Field | Type | Default when absent |
|---|---|---|
| `paymentQrImageUrl` | string | **`''`** |

**The empty string is a real, renderable state.** The model defaults it to `''`,
so the UI must handle "there is no QR configured" without crashing and without
showing a broken image. **Recommendation:** render a bordered panel with the
amount, the instruction copy, and a line saying the QR is temporarily
unavailable, plus a "Contact support" link to the care channels — and still show
the proof-upload form, because a student who already has the bank details can
still pay. Log it; an empty platform QR is an operational incident.

Rendering rules (documented):

- Square, **1:1 aspect ratio**. While loading, a square placeholder with a
  spinner — *not* a collapsed box that jumps when the image lands.
- Drawn **`contain` on a white background with a hairline border**. This is not
  decoration: **a QR on a tinted surface can fail to scan.** Do not put it on
  `--surface-container-low`, do not tint it, do not apply a border radius that
  clips a corner module, and do not put it inside a dark-mode inversion.
- Give it a real `alt` (`"Bank payment QR code"`) and, next to it, the **amount in
  text** — a QR is unreadable to a screen reader and unusable on a desktop where
  the phone doing the scanning is a different device.
- **Recommendation for desktop:** the student is typically scanning with a phone
  that is not this device, so also offer the QR at a size that scans off-screen
  (≥ 240px rendered) and a "Open on your phone" affordance — e.g. a short link or
  the page URL as a secondary QR. Do not block the flow on it.

Instruction copy (documented, adapted for a page rather than a sheet):

| Element | String |
|---|---|
| Title | `Pay via QR` |
| Blurb | `Scan the code below to pay, then upload your payment proof. An admin will review it shortly.` |
| Amount line (**Recommendation**, web addition) | `Pay exactly Rs. 1125` — the total from the transaction's `amount`, not a locally computed figure |
| Phone label | `Phone number used to pay` |
| Phone hint | `98XXXXXXXX` (numeric keyboard / `inputmode="numeric"`) |
| Screenshot label | `Payment screenshot` |
| Empty picker caption | `Camera or gallery · Image, max 10MB` |
| Picked-image action | `Change photo` |
| Submit button | `Submit proof` |
| Error: no file | `Add a payment screenshot` |
| Error: no phone | `Enter the phone number used to pay` |

**Recommendation:** on the web, replace "Camera or gallery" with
`Drag a file here, or choose one · Image, max 10MB`, and keep the camera path on
mobile by setting `capture="environment"` on the file input. The rest of the copy
stands.

**Say plainly what the student must do**, because this is the step that fails
silently when the copy is vague. Recommended ordered instructions beside the QR:

1. `Open your bank or wallet app and scan this code.`
2. `Pay exactly Rs. {amount}.`
3. `Take a screenshot of the confirmation.`
4. `Come back here and upload it below with the phone number you paid from.`

### 5.6 The proof upload

`POST /transactions/:id/payment-proof`, `multipart/form-data`, **exactly two
parts**:

| Part | Type | Value |
|---|---|---|
| `phoneNumber` | text | The number the student paid from, **trimmed**. Free text; the app only checks it is non-empty. |
| `file` | file | The payment screenshot. |

**The pass-through route.** Do not send multipart directly to the API from the
browser — that needs CORS for a preflighted `multipart/form-data` request with an
`Authorization` header, which is `UNVERIFIED`. Instead:

```ts
// app/api/upload/payment-proof/route.ts   (Node runtime)
export async function POST(req: Request) {
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  if (!token) return json({ error: 'Unauthorized' }, 401);
  if (!isSameOrigin(req)) return json({ error: 'Forbidden' }, 403);

  const transactionId = Number(new URL(req.url).searchParams.get('transactionId'));
  if (!Number.isInteger(transactionId) || transactionId <= 0) return json({ error: 'Bad id' }, 400);

  // Stream the body straight through; do NOT buffer the whole file in memory.
  const upstream = await fetch(
    `${process.env.API_BASE_URL}/transactions/${transactionId}/payment-proof`,
    { method: 'POST',
      headers: { authorization: `Bearer ${token}`,
                 'content-type': req.headers.get('content-type')!,   // keep the boundary!
                 'content-length': req.headers.get('content-length') ?? '' },
      body: req.body, duplex: 'half' },
  );
  return new Response(upstream.body, { status: upstream.status,
                                       headers: { 'content-type': 'application/json' } });
}
```

Two things that break if you get them wrong: **forward the `content-type` header
verbatim** (it carries the multipart boundary — rebuilding a `FormData` on the
server changes the boundary and can silently drop the file), and **stream rather
than buffer** (a 10 MB upload buffered in a serverless function is a memory
ceiling and a cold-start cost).

**Accepted types and size.** The app's copy says "Image, max 10MB" and **enforces
nothing**; the server's real accepted MIME types and size limit are `UNVERIFIED`
(§17 W5). **Recommendation — validate conservatively client-side and surface the
server's message when it refuses:**

| Rule | Value |
|---|---|
| `accept` attribute | `image/png,image/jpeg,image/webp,image/heic,image/heif` |
| Client-side allowlist | `image/png`, `image/jpeg`, `image/webp`, `image/heic`, `image/heif` — checked on `file.type` **and** by extension, because some browsers report an empty type for HEIC |
| Client-side size cap | **10 MB**, matching the copy the app already shows. Reject above it with `That image is larger than 10MB. Please upload a smaller screenshot.` |
| Downscale before upload (**Recommendation**) | Mirror the app's `maxWidth: 1600, imageQuality: 85`. A phone screenshot is often 3–8 MB; a canvas downscale to 1600px wide at JPEG q85 brings it to a few hundred KB, which is faster and less likely to hit an unknown server limit. Keep the original if the API ever rejects the re-encoded type. Skip re-encoding HEIC (browsers cannot decode it reliably) and reject it with a clear message instead if you cannot convert it. |
| PDF | Not offered. Whether the server accepts one is `UNVERIFIED`; the copy says "Image". |

**Local preview before submit.** Required — a student must be able to see they
picked the right screenshot. `URL.createObjectURL(file)` into an `<img>`, shown at
a contained size (**never `cover`** — cropping a bill hides the amount and the
reference number, which is the whole reason it is being looked at), with a
`Change photo` action overlaid. **`URL.revokeObjectURL` on unmount and on
replacement**, or you leak the blob.

**Upload progress.** `fetch` has no upload-progress event. Use **`XMLHttpRequest`**
for this one request (`xhr.upload.onprogress`) — or `fetch` with no progress and an
indeterminate bar. **Recommendation:** XHR with a determinate bar, because a
student on a slow Nepali mobile connection uploading a multi-megabyte screenshot
needs to see it moving. Show `Uploading… 43%`, disable both fields and the button
while it runs, and keep the preview visible.

**The retry rule — do not lose the QR.** On a failed upload, return to
**`awaitingProof`** with the transaction **and the QR still in state**, show the
failure's `displayMessage` as an error toast, and leave the picked file and the
typed phone number in place. The student has already paid; making them re-scan
the QR or re-pick the file is the worst possible response to a dropped request.
`UNVERIFIED`: whether a second upload **replaces** the first or errors (§17 W6) —
until that is answered, treat a retry as the normal path and surface the server's
message if it refuses.

**Validation order (documented):** file first, then phone. Missing file →
`Add a payment screenshot`; missing phone → `Enter the phone number used to pay`.
Both as error toasts, and no request is made.

### 5.7 "Under review", and how approval is observed

On success the order is **still `pending`**. Say so.

| Element | String (documented) |
|---|---|
| Title | `Payment under review` |
| Body | `We've received your payment proof. An admin will review it shortly — check back on this course to see when it unlocks.` |
| Button | `Got it` |
| Confirmation toast (on the course/learn page) | `Payment proof submitted! An admin will review it shortly.` |

**Recommendation — additions the web should make**, because a web page can hold
more state than a dismissible sheet:

- Show the **order number**, the **amount**, the **submitted time**, and a
  thumbnail of the uploaded proof (re-fetched, never a cached signed URL).
- A **`Check payment status`** button (see below).
- A link to `/orders/{id}` so the student has a permanent home for this order.
- **How long it takes.** The student's first question. The repo does not answer
  it and neither does any doc: **`UNVERIFIED` — ask the product owner for the
  review SLA** (§17 W13). Until then write a range the operations team will
  actually meet, e.g. *"Reviews usually complete within a few hours during
  business hours."* Do not invent a number; an unmet promise here generates
  support load and chargebacks.

**How approval is observed.** There is **no manual status endpoint and no
dedicated push notification for a manual approval**. The signal is the course's
own `myEnrollmentStatus` on `GET /courses/:id/preview`:

| Wire value(s) | Meaning | What the UI does |
|---|---|---|
| `"active"` | Purchased. | Unlock. CTA becomes `Go to course`. |
| `"payment_pending"` / `"paymentPending"` | An order exists but is unconfirmed. | **Do not unlock.** CTA `Check payment status`. |
| `"pending_verification"` / `"pendingVerification"` | A manual proof is with an admin. | **Do not unlock.** CTA `Payment under review`. |
| anything else, including `null` | Not bought. Guests always land here. | CTA `Enroll now`. |

Both camelCase and snake_case are accepted; anything unrecognised degrades to
"not bought" rather than throwing.

**So the "check" mechanism is: re-fetch `GET /courses/:id/preview` and read
`myEnrollmentStatus`.** Nothing else.

```
Check payment status  →  invalidate qk.coursePreview(courseId)  →  refetch
    still payment_pending / pending_verification
        → toast: "Your payment is still under review. We'll notify you once it's verified."
    now active
        → unlock, show the success celebration, invalidate the enrolments + orders queries
```

Rules:

- **Do not poll a payment endpoint.** None exists for manual.
- **Do not poll the preview on a timer while the SSE stream is up.** Chapter 09
  §28.4 is explicit: a `transaction_completed` arrival on the live feed is the
  moment to re-read `myEnrollmentStatus`. Reconcile on the stream event; fall back
  to a **slow** poll (**Recommendation: every 30 s, capped at ~10 minutes, and
  only while the tab is visible**) when the stream is down.
- The app's own CTA behaviour, which the web should keep: tapping the CTA while
  `pendingVerification` shows the toast and **does not re-fetch** — there is
  nothing new to learn from a gateway that does not exist. On the web, a
  deliberate `Check payment status` button *should* re-fetch, because the student
  clicked it; the distinction is that the re-fetch is explicit, not automatic.
- **Four notification types land on money** (chapter 09 §6a, chapter 05 §18) and
  all of them resolve to an order page: `transaction_initiated`,
  `transaction_completed`, `refund_approved`, `refund_rejected`. They are grouped
  under the `transactionUpdates` preference switch, labelled
  `Payments & refunds` / `Checkout, payment confirmations and refund decisions`.
  Whether the backend emits `transaction_completed` on a **manual** approval is
  `UNVERIFIED` (§17 W7) — build the reconcile path so it works either way.

### 5.8 `409` recovery — the main path, not an edge case

**This is the single most easily-missed piece of the flow, and without it a
student who dropped off mid-payment is stuck re-clicking "Enrol" and getting a
`409` forever.** On the web it is *more* likely than on mobile: a closed tab, a
different device, a browser that ate the navigation.

**The problem.** `POST /enrollments/intent` `409`s when a pending transaction
already exists for the course — and **the 409 body carries no transaction id**.
Nor does an enrolment lookup help: a *pending* payment has not created an
enrolment yet. Meanwhile the client may well have lost the transaction id.

**The recovery, exactly:**

```
intent fails
  └─ is it a server failure with statusCode === 409 ?
       no  → surface the failure, done
       yes → GET /transactions?status=pending
             find the FIRST row where courseId === <this course> AND status === "pending"
               found → resume on it:
                          GET /transactions/:id                      (re-read: it may be stale)
                            isAwaitingReview (pending AND paymentProofUrl set)
                                → awaitingProof, SKIP the QR fetch, render "under review"
                            otherwise
                                → GET /settings/payment-qr → awaitingProof (upload form)
               none  → treat the 409 as "ALREADY ENROLLED":
                          surface the server's own message, and RE-CHECK the course
                          (re-fetch the preview; myEnrollmentStatus corrects the CTA)
```

Details that matter:

- Matching is a **linear scan for the first match**, not a ranked pick — for a
  pending order any match is as good as another.
- **Not every 409 is recoverable this way.** `intent` also 409s when the caller
  *already* has full access or a free-tier row. A 409 with no matching pending row
  means "already enrolled" — and the correct response is to re-read the course,
  not to show an error and stop.
- **Never retry by calling `intent` again.** It is not idempotent and it will
  409 again. (And `POST /payments/:provider/initiate` does not apply to manual at
  all — there is no `/payments/manual/*` leg.)
- **Always re-read `GET /transactions/:id` before showing the upload form.** The
  row you were handed — from the intent response or the pending list — may be
  stale, and the student may already have uploaded a proof from another device.
  Asking again for a screenshot they already sent is the failure this re-read
  prevents.
- The endpoint path is a documented discrepancy: **the app calls
  `GET /transactions`** with `status` and `courseId` query parameters;
  `docs/student_api.md` documents `GET /transactions/my`. Confirm which the server
  serves (§17 W4) and put it behind one service method so the fix is one line.
  `?courseId=` is also undocumented but relied on (§17 W4).

**Proactive recovery (Recommendation, a web improvement).** The app discovers a
pending order only by 409-ing. The web can afford one extra request: **when a
course page or the checkout page loads for a signed-in user whose
`myEnrollmentStatus` is `payment_pending` or `pending_verification`, look the
pending order up first** (`GET /transactions?courseId=<id>`) so the CTA reads
`Resume payment` or `Payment under review` instead of `Enroll now` followed by a
confusing 409.

**Acceptance test for this path** — it is a first-class flow and gets its own
test (§13.4):

| # | Given | When | Then |
|---|---|---|---|
| 1 | A pending order exists for course 42 with no proof | The student clicks Continue on `/checkout/42` | Exactly **one** `intent` call (409), **one** `?status=pending` lookup, **one** `GET /transactions/:id`, **one** QR fetch; the page lands on the upload form showing the existing order's id and amount. **No second `intent` call.** |
| 2 | A pending order exists for course 42 **with** `paymentProofUrl` set | Same | The page lands on **"Payment under review"**, and **no QR fetch is made.** |
| 3 | The student already has full access (409, no pending row) | Same | The server's message is shown, the course preview is re-fetched, and the CTA becomes `Go to course`. |
| 4 | A pending order was created in browser A | The student opens `/checkout/42` in browser B | Browser B recovers the same order id and can upload the proof there. (The transaction lives server-side; nothing in this flow depends on client storage.) |
| 5 | The upload fails with a 500 | The student retries | The QR is still on screen, the file and phone number are still filled in, and the second attempt uses the **same** transaction id. |

### 5.9 Rejection is not terminal

Staff can reject a proof. That sets the transaction to **`status: "failed"`** and
puts the reason in **`adminRemarks`** — whose accepted aliases are
`admin_remarks`, `cancellationReason`, `cancellation_reason`. (`remarks` is a
**separate** field, a general note on the order; render them under separate
labels so neither reads as the other's explanation.)

**Retry is a fresh `intent`**, not an `initiate` — the old order is settled as
`failed`, so a new `intent` will not 409 on it.

**Recommendation for the UI:**

- On the course page, a `failed` order should not silently look like "never
  bought". Surface a dismissible banner: **`Your payment wasn't approved`** with
  the `adminRemarks` text beneath it and a **`Try again`** button that starts a
  fresh checkout.
- On `/orders/:id`, show the rejection reason under a `Admin remarks` label with
  the status hero in the error colour, plus a link back to the course.
- Do **not** paraphrase `adminRemarks`. It is a human's message to this student
  about their money.

### 5.10 The free short-circuit — handle it before anything else

A wholly-free course (`isFree: true`), or a paid course joined with
`mode: "free"`, returns immediately with **no `payment` object and no
transaction**:

```jsonc
// wholly-free course
{ "enrollment": { "id": 512, "accessType": "full", "status": "active", "courseId": 42,
                  "progress": { … }, "pricePaid": "0.00", "enrolledAt": "…" },
  "status": "completed", "isFree": true }

// free tier on a paid course (mode: "free")
{ "enrollment": { "accessType": "free", "status": "active", … },
  "status": "active", "isFree": true }
```

**Branch on `isFree` first, before the QR, before the upload, before everything.**
On `isFree: true`: go straight to `enrolled`, invalidate the course preview and
the enrolments query, and show the success celebration.

Two things not to get wrong:

- **`mode: "free"` is not a shortcut to full access.** On a *paid* course it
  grants **free-tier** access only: free sections and preview lessons, nothing
  else. Course-level quizzes, non-free resources, completion and certificates all
  require **full** access. So a locked section reached from a free-tier enrolment
  leads straight back to a purchase — the free join does not remove the paywall,
  it moves where the student meets it. Only a wholly-free (Rs. 0) course grants
  full access without a payment. A free-tier member **can** upgrade, and on
  approval the **same** enrolment row becomes `accessType: "full"`.
- **The intended backend state is that every course and every bundle is priced
  Rs. 0**, so in practice the free path is what runs today. Expect Rs. 0 pricing
  and still implement the paid path correctly — pricing is backend data, one edit
  away from mattering.

**Access is granted only while the enrolment's status is `active` or
`completed`.** `cancelled` and `refunded` grant nothing.

### 5.11 Orders, receipts and refunds

#### The orders list — `/orders`

`GET /transactions` (optionally `?status=`), **with real `page`/`limit`** — the
app sends neither and therefore shows at most 10 rows. Sort newest-first
client-side as a safety net: `createdAt` descending when both rows have one, else
`id` descending.

Row anatomy (documented): a tinted status badge; title = `courseTitle` trimmed,
or **`Order #<id>`** when there is no course title; subtitle = `#<id>` (only when
a course title took the title slot) · the **local** `createdAt` as
`MMM dd, yyyy, hh:mm a` · the status label, joined with ` · `; trailing =
`rupees(amount)` in bold.

Status presentation — same colour language as the notification list: **green =
money went through, red = failed/rejected, amber = a wait**:

| Wire `status` | Extra condition | Label | Colour |
|---|---|---|---|
| `completed` | — | `Completed` | success green `#006C45` |
| `failed` | — | `Failed` | theme `error` |
| `pending` | `paymentProofUrl != null` | **`Awaiting review`** | amber `#B4690E` |
| `pending` | no proof | `Pending` | amber `#B4690E` |
| `refunded` | — | `Refunded` | success green |
| anything else | — | **the raw status string, verbatim** | muted grey |

An unknown status **renders rather than crashing**, and is shown verbatim rather
than mapped to a guess.

Empty state: `No transactions yet` / `Orders you place will show up here, along
with their payment status.` Guest state: the login gate with title
`Track your payments` and message `Log in to see every order and its payment
status.`

#### The order detail page — `/orders/:id`

**Always re-fetch the single order fresh** — never render from the list row. The
body, top to bottom (chapter 05 §11 has the full spec):

1. **Status hero** — a panel tinted to the status colour, the status label
   upper-cased, and `rupees(amount)` as the headline figure when present.
2. **Course card** — only when `courseTitle` is non-blank. Context, not a link in
   the app; **Recommendation: make it a link on the web.**
3. **`Payment details`** — a hairline-ruled ledger in receipt order: `Order`
   `#<id>` · `Placed` · `Reviewed` (`reviewedAt` = when staff last acted) ·
   `Price` (`originalAmount`) · `Discount` (`- Rs. X`, only when it parses to > 0)
   · **`Paid amount`** (bold).
4. **`Bills & proof`** — only when there is a proof **or** an invoice.
   `Your Payment Bill / Proof` (source `paymentProofUrl ?? billImage`) and
   `Official Invoice` (`invoiceImage`).
5. **`Notes`** — `Remarks` and `Admin remarks`, separately labelled.
6. **`Refund`** — once the refund lookup has finished (below).

**The four artefacts, easily conflated:**

| Thing | Source | Who creates it |
|---|---|---|
| Payment proof / bill | `transaction.paymentProofUrl` (alias `billImage`) | the **student**, via the proof upload |
| Official invoice | `transaction.invoiceImage` | **staff**, once a payment is approved |
| Invoice PDF | `GET /transactions/:id/invoice` → `application/pdf` | server-generated. **The app never calls it — the web is its natural home.** Serve it as a download / new-tab link, never an inline `<img>`. `UNVERIFIED` whether it exists for a **manual** order (§17 W8). |
| Receipt | `POST /transactions/:id/receipt` (upload, **5 req/min**) and `GET …/receipt` → `{ url, expiresAt }` (unix **seconds**) | documented, never called. The app uses `payment-proof` for the student's upload instead. |

**The signed-URL rule, restated because it is the one that bites:**
`paymentProofUrl`, `billImage`, `invoiceImage`, `contactPhone` and the
`GET …/receipt` URL are **all signed and time-limited**. Re-fetch the transaction
(or the receipt endpoint) **on every view**. Never bake one into a cached page, a
persisted query cache, an email, an OG tag or a shared link — it will 403 later.

Image rendering: full width, **`object-fit: contain` on a neutral mat**, ~180px
tall, with a `View` action opening a zoomable lightbox and a `Download` link to
the signed URL. **`contain`, not `cover`** — a bill is a document, and `cover`
crops away exactly the amounts and dates the student opened it to check. Honour
the content type: the artefact may be an image or a PDF.

#### Refunds

**The client can only ever *request*.** Approving, rejecting and moving the money
are staff actions taken outside the site.

```
POST /refunds   { "transactionId": 128, "reason": "Enrolled by mistake" }
GET  /refunds?limit=100[&status=pending|approved|rejected]
GET  /refunds/:id
```

`reason` is **trimmed** and must be **≥ 3 characters** (the API's own floor);
the client additionally caps it at **500** with an input formatter. Valid only
against one of the caller's own **`completed`** transactions. The `POST` echo may
omit `transactionId`, so **backfill it from the request**.

There is **no server-side filter by transaction**, so "the request for this order"
is `GET /refunds?limit=100` plus a client-side newest-match pick (`createdAt`
descending, else `id` descending). Run that lookup only when the order is
`completed` **or** `refunded`, keep a `refundChecked` flag so the refund block
stays hidden until the lookup finishes (otherwise the card renders "request one"
and flips to "under review" a beat later), and **never fail the page on it** — a
lookup that errors leaves the block showing the request card, and the server
refuses a duplicate with a message of its own.

**The policy — port `refund-policy.ts` verbatim and unit-test it** (§13.1):

```
windowDays = 7 ; minReasonLength = 3 ; maxReasonLength = 500

evaluate({ transaction, existing, now }), in this exact order:
1. status !== "completed"                        → blocked: notPaid
2. amount parses AND amount <= 0                 → blocked: nothingPaid
3. existing != null AND existing.isOpen          → blocked: alreadyRequested
4. createdAt == null                             → ELIGIBLE, daysLeft = null
5. elapsed = whole days since createdAt
   elapsed >= 7                                  → blocked: windowClosed
   else                                          → ELIGIBLE, daysLeft = 7 - elapsed
```

`elapsed` is **whole days, truncating**: day 0–6 eligible, day 7 exactly closed.
`isClosingSoon = eligible && daysLeft <= 1`. **`isOpen = !isRejected`** — so
`pending`, `approved` **and `unknown`** all block a second request, while a
**rejected** request does not (the student may appeal with a fuller
explanation). Status parsing is deliberately generous:
`pending|requested|open` → `Under review`;
`approved|accepted|refunded|completed` → `Approved`;
`rejected|declined|denied` → `Rejected`; anything else → `Requested`.

The three-rule student-facing checklist, the review note, the blocker messages and
the sheet copy are all in chapter 05 §13 — use them verbatim, including the note
that does the most work:

> `Refunds aren't automatic. Our team reviews every request and will contact you
> on your registered phone or email. If it's approved, the amount goes back to the
> account you paid from.`

**Show the refund block even when the student is not eligible**, with the rules
unticked and the blocker message. "Why can't I ask for my money back" becomes a
support ticket if it goes unanswered.

### 5.12 Double-submit, the in-flight lock, and what must never be computed client-side

**`POST /enrollments/intent` is not idempotent.** Neither is `POST /refunds`.
The protections:

| Protection | How |
|---|---|
| **In-flight lock** (`isBusy`) | One boolean derived from the state machine: `processing || submittingProof`. **Every** entry point checks it and returns immediately — the CTA, the keyboard `Enter` on the form, the plan cards, the coupon field's submit. This is the app's own guard and it is the primary defence. |
| Disabled CTA | Disable on the first click, not on the response. A disabled attribute alone is not enough (a fast double-click can land two events before React re-renders) — gate on the lock *inside* the handler too. |
| **Idempotency on the server** | There is none, and none is offered. `409` **is** the de-duplication, which is exactly why §5.8 is a first-class flow and not an error handler. |
| Multi-tab | Two tabs on `/checkout/42` will both try. The second gets a 409 and **recovers onto the same order** — which is the correct outcome. Do not try to coordinate tabs with a lock; let 409 recovery do its job. |
| Reload mid-flow | The transaction id must be recoverable from the server, never only from the client. On mount, if `myEnrollmentStatus` is pending, look the order up (§5.8). `sessionStorage` may cache the id as a *speed* optimisation; it must never be the only copy. |
| Double upload | Guarded by the same lock. `UNVERIFIED` whether a second upload replaces or errors (§17 W6). |
| Refund double-submit | The request sheet is single-shot; a second request needs a second sheet. Plus `isOpen` blocks it, plus the server refuses a duplicate. |

**What must never be computed client-side. Not "should not" — must not:**

| Never compute | Why | Where the truth is |
|---|---|---|
| **The price to charge** | The server computes the payable amount from the list price, the bundle, and the coupon. A client figure that disagrees is either an overcharge or a discount you did not authorise. | `transaction.amount` on the intent response. Render that. |
| **Whether a coupon is valid, or its value** | There is no validate endpoint; only `intent` knows. | `transaction.discountAmount` / `originalAmount` after the intent lands. |
| **Whether access is granted** | The whole point of the flow. | `myEnrollmentStatus` on `GET /courses/:id/preview`, and nothing else. |
| **Whether a bundle is owned** | `isUnlocked` is caller-scoped server data and defaults to `false` when absent. | `GET /courses/:id/modules/bundles`. |
| **Whether a refund is allowed** | The client checklist buys an honest screen; the server has the final say. | `POST /refunds`' response. |
| **The order's status** | Only staff move it. | `GET /transactions/:id`, re-fetched. |

The discount **percentage** is the one figure that *is* derived client-side, from
`price` / `discountedPrice` — there is no backend field and none is needed. It is
display only; it never feeds a request.

### 5.13 Acceptance criteria for the checkout milestone

| # | Criterion |
|---|---|
| 1 | A free course enrols in one click with no transaction, no QR and no upload, and the CTA becomes `Go to course` from the server's answer. |
| 2 | A paid course with bundles shows plans as cards and the payment method as a grouped list; an owned bundle is visibly owned and cannot be selected. |
| 3 | The running total matches `transaction.amount` after the intent, formatted `Rs. 1125` — no separator, no decimals, `Free` for zero. |
| 4 | The QR renders 1:1, `contain`, on white, with the amount in text beside it, and an empty `paymentQrImageUrl` produces a designed state rather than a broken image. |
| 5 | The proof upload sends exactly `phoneNumber` + `file` as multipart, shows a local preview and determinate progress, and enforces the type allowlist and the 10 MB cap client-side. |
| 6 | A failed upload returns to the upload form with the QR, the file and the phone number intact, and retries against the **same** transaction id. |
| 7 | After a successful upload the page says the order is still pending, a human will review it, and links to `/orders/:id`. |
| 8 | `Check payment status` re-fetches the course preview and unlocks only on `myEnrollmentStatus === "active"`. **No payment endpoint is polled.** |
| 9 | All five `409` recovery cases in §5.8 pass, including the second-device case. |
| 10 | A rejected order surfaces `adminRemarks` and offers a fresh checkout. |
| 11 | No signed URL is ever cached, persisted, or placed in a shared cache. |
| 12 | Double-clicking Continue produces exactly one `intent` call. |
| 13 | Nothing in the bundle computes price, discount validity or access. |
| 14 | The whole flow works with cookies-only auth and no CORS on the API (every call goes through the BFF). |

### 5.14 Out of scope: eSewa gateway (phase two)

**Not being built. Recorded so nobody has to rediscover it.**

The backend already supports an eSewa path, and the app contains a complete,
tested implementation of the mobile half (`CheckoutCubit`, `EsewaService`) which is
currently **commented out of the app's method list** — manual is the only offered
method there too. The web half would work like this:

- A browser sends **`provider: "esewa"`** (never `"esewa_sdk"` — that is the
  native mobile product with a **separate transaction namespace**; a ref minted by
  one and verified against the other fails a real payment). The exact accepted
  token would need confirming.
- `intent` then returns a **ready-to-submit hosted-checkout form**:
  `payment: { provider, method: "POST", url, fields: { amount, total_amount,
  transaction_uuid, product_code, success_url, failure_url, signed_field_names,
  signature } }`. The client builds an HTML form with one hidden input per
  `fields` entry and submits it. **Do not build the form yourself and do not
  reformat a value** — the signature covers exactly the fields named in
  `signed_field_names`.
- `payment.fields.transaction_uuid` is the **`providerRef`**.
- `GET /payments/:provider/status/:providerRef` is the **authoritative, idempotent
  confirmation**. **Never unlock on the redirect alone** — both `success` and
  `status` re-verify server-to-server with eSewa. The client never calls
  `/payments/:provider/success` or `/failure`; those are the gateway's redirect
  targets.
- `POST /payments/:provider/initiate { transactionId }` is **retry only** — a new
  attempt on the same order, minting a fresh `providerRef`. Never the first call.
- **The blocker that makes this phase two rather than a small addition:** the
  backend's `success_url`/`failure_url` currently `302` to the **app deep link**
  `course_fisher://payment?status=…&txn=…`. A web return URL would have to exist
  and be configurable. Whether it can be is `UNVERIFIED`.

**None of this is in the P0 blocker list**, because nothing in this build depends
on it. Khalti is named in the project notebook and **implemented nowhere** — no
provider token, no SDK, no endpoint, no mention in any API doc. Do not build a
Khalti path speculatively; the `:provider` URL segment means adding one later
costs nothing structurally.

---

## 6. Real-time and push

Two live channels, and they answer different questions: SSE serves a tab that is
**open**; push reaches a user whose tab is **closed**. For this build, the live
channel earns its place specifically because of §5.7 — after a proof upload the
student is waiting on a human, and the stream is what turns that wait into
something other than manual refreshing.

### 6.1 SSE — `GET /notifications/stream`

**The blocker, and the answer.** The API authenticates the stream like every other
request: `Authorization: Bearer <token>`. **The browser's built-in `EventSource`
cannot set request headers** — it accepts only `withCredentials`. Chapter 09 §28.1
lists three ways out:

| Option | Status |
|---|---|
| A. `fetch` + `ReadableStream`, parsing SSE frames by hand | Works today with no backend change; it is exactly what the Flutter app does, so the frame parser ports directly. |
| B. Cookie session + `EventSource(url, { withCredentials: true })` | `UNVERIFIED` — nothing proves the stream accepts cookie auth cross-origin. |
| C. `?token=` query parameter | `UNVERIFIED`, and a token in a URL lands in access logs, referrers and history. Do not assume it. |

**Recommendation — a fourth option that the cookie decision in §3 makes the
natural answer: a same-origin pass-through route.** Your server holds the token,
so it can open the upstream stream with the header and pipe it to the browser.
Then the browser uses plain `EventSource` against your own origin, needs no
header, and gets the platform's framing and reconnection for free.

```ts
// app/api/stream/notifications/route.ts
export const runtime = 'nodejs';        // needs streaming; see the Vercel caveat below
export const dynamic = 'force-dynamic';

export async function GET(req: Request) {
  const token = (await cookies()).get(SESSION_COOKIE)?.value;
  if (!token) return new Response('Unauthorized', { status: 401 });

  const upstream = await fetch(`${process.env.API_BASE_URL}/notifications/stream`, {
    headers: { authorization: `Bearer ${token}`,
               accept: 'text/event-stream',
               'cache-control': 'no-cache' },
    signal: req.signal,               // client disconnect tears the upstream down
    cache: 'no-store',
  });
  if (!upstream.ok || !upstream.body) return new Response('Upstream error', { status: 502 });

  return new Response(upstream.body, {
    headers: {
      'content-type': 'text/event-stream; charset=utf-8',
      'cache-control': 'no-cache, no-transform',
      'connection': 'keep-alive',
      'x-accel-buffering': 'no',      // stops nginx-style proxies buffering the stream
    },
  });
}
```

Three deployment facts that will otherwise cost a day each:

- **`no-transform` and `X-Accel-Buffering: no` are not optional.** A buffering
  proxy or CDN turns a live feed into a batch delivery, and the symptom is "SSE
  works locally, not in production". Nginx needs `proxy_buffering off;` for this
  path.
- **A serverless function has a maximum duration.** On Vercel that is minutes, not
  hours, so a long-lived SSE connection **will** be cut — by the platform, not by
  a bug. This is fine *because* the reconnect-and-reconcile discipline below
  already exists; but you must implement it, and you must not log a normal
  platform timeout as an error. If long-lived streams matter more than the
  simplicity, run this one route on a long-running Node host instead
  (**Recommendation:** start on Vercel, measure, move only if reconnect churn is
  visible).
- **`signal: req.signal`** — without it, a browser that closes the tab leaves the
  upstream connection open until the function dies.

**The frame contract** (documented; chapter 09 §14 has the full parser, and you
need it even with `EventSource` because the *dispatch* rules are yours):

| `event:` | `data:` | Handling |
|---|---|---|
| `notification` | one notification in the user shape | Parse and publish — the badge bumps, the list splices. |
| `heartbeat` | **empty**, every **25 s** | **Swallowed.** It exists only to hold the socket open. |

A frame is processed **only** when `event === "notification"` **and** `data` is
non-empty and decodes to a JSON **object**. Everything else is dropped silently. A
decode error is logged and **the stream continues** — one bad frame never kills the
connection. **`id:` and `retry:` are not sent**, so there is **no
`Last-Event-ID` resume**: reconnecting cannot replay what was missed.

**The reconnect and recovery contract — implement all five points:**

1. Backoff **1 s, 2 s, 5 s, 10 s, 30 s**, then 30 s forever while a stream is
   wanted. **Reset to the start on a successful connect.** (With `EventSource` you
   get *a* reconnect schedule for free but not *this* one; if you need the exact
   schedule, use the `fetch` reader — option A — which is the same parser either
   way.)
2. An abort caused by **your own** teardown is not a drop — schedule nothing.
3. **Fire a "resubscribed" signal on every reconnect *except the first*, and have
   it re-fetch page 1 of the list plus the unread count.** This is the only
   recovery mechanism that exists. Without it, **every notification delivered
   during a disconnect is lost forever.** Implement the "first connect is not a
   resubscribe" latch, or every cold start does a redundant double fetch.
4. Additionally reconnect **and** reconcile on `visibilitychange` → visible and on
   `online`. A laptop waking from sleep is the common case, and these are the
   browser's equivalents of app resume.
5. **The list endpoint is always the source of truth.** The stream is in-process
   per server instance — best-effort live delivery, never a guarantee. Nothing in
   the client should build a feed out of stream events alone.

**Merging an arrival into a loaded page** (documented, and the rules are not
interchangeable):

1. **Always** bump the badge: `unreadCount + 1` when `!isRead`. The notification
   exists whether or not the current filter shows it.
2. **Splice into the list only when all three hold:** the list is in a loaded
   state; **no loaded row already has this id**; and the arrival matches the active
   filter.
3. Otherwise emit the badge bump **only**.
4. Prepend — newest first, matching the server's order.

Local filter matching mirrors the server so the stream can never inject a row the
user filtered out: drop when `isRead` disagrees; drop when a type filter is set and
does not contain this type; and **when a `category` filter is set, always drop** —
`category` is a server-side bundle of types and the client has **no mapping for
it** (§17 W10). Put a comment on that line so nobody "fixes" it. The badge still
bumps; the list picks the arrival up on its next reconcile.

**One 401 on the stream means the session is dead:** clear the session, stop the
stream, drop the badge — the same teardown as any other 401.

**Recommendation — dev-only observability.** The app dumps every SSE arrival
verbatim under a `NOTIFY-RAW` tag in debug builds, because when a tap goes nowhere
the only two questions are "what arrived" and "what was done with it". Do the
same with a dev-only `console.group`.

### 6.2 FCM web push

**Nothing about web push exists in this repo yet.** The API side is ready
(`platform: "web"` is one of exactly three accepted values, verified in the app's
code); the Firebase side is not.

| Requirement | Status |
|---|---|
| A **Web app** registered in Firebase console for project **`course-fisher-2f8f2`** | **Does not exist.** The generated options file throws `UnsupportedError` for web — only Android and iOS are configured. Creating one yields its own `apiKey`, `appId`, `authDomain`, `projectId`, `messagingSenderId`. Sender id **`881310562687`**. |
| A **VAPID key pair** (Web Push certificate) | **Does not exist.** Generate it in Firebase console → Project settings → Cloud Messaging → Web configuration, and pass the public key to `getToken({ vapidKey })`. Without it, token acquisition fails. |
| A **service worker at the origin root** — `/firebase-messaging-sw.js` | Must be written and served from the site root so its scope covers the whole site. This is the direct analogue of the mobile background handler: **the browser runs it with none of your app's state**, exactly like the separate isolate FlutterFire spawns. It must initialise Firebase itself with the same web config. |
| **HTTPS** | Service workers and Web Push require a secure context (`localhost` excepted). |
| Permission prompt | `Notification.requestPermission()`. |

**Registration.** `POST /notifications/device-tokens`
`{ "token": "<fcm-token>", "platform": "web" }`. It **upserts**, so re-sending the
same token is safe and a rotated token needs nothing more than the same POST. A
failure is **logged and swallowed** — a device with no registered token simply
gets no push, while the list, the stream and the badge keep working. Never surface
it.

**`platform: "web"` is not a guess** — the enum has exactly three values
(`ios`/`android`/`web`), the "anything else" branch already resolves to `web`, and
`docs/student_api.md` documents the same three. **What is `UNVERIFIED` is whether
the backend's FCM sender actually targets web registration tokens and does not
filter recipients by platform** (§17 W11) — confirm before promising push to web
users. Also confirm there is no per-user device-token cap; a browser mints one
token per browser profile, so a user can easily hold several.

**Unregistration is session-protected and must go out *before* sign-out**
(`DELETE /notifications/device-tokens/<percent-encoded token>`, 5 s budget, errors
swallowed). Do it after and it 401s, and the device keeps receiving the previous
account's push. This is the one ordering constraint in the whole subsystem.

**Permission UX (Recommendation).** Ask **contextually, never on first paint**. A
browser that gets a cold prompt is very likely to be denied *permanently*, and
unlike mobile there is no OS-settings round-trip a user is likely to make. The two
honest moments in this product:

1. Right after a **proof upload** — "We'll notify you the moment your payment is
   approved" is a real reason and the student wants it.
2. Right after an **enrolment** — class reminders.

Show your own explanatory panel first, and only call
`Notification.requestPermission()` when the user clicks *your* button.

**Behaviour mapping:**

| Mobile | Web |
|---|---|
| Foreground message | `onMessage` in the page. **Only act on it when your SSE stream is down** — otherwise SSE already delivered the same notification and acting doubles the count. The browser shows no notification for a foreground message; call `ServiceWorkerRegistration.showNotification` yourself if you want one. |
| Background tap | service worker `notificationclick` → `clients.openWindow(url)`, or focus an existing client and post it a message. |
| Terminated tap | Same `notificationclick` path. The mobile "park the launch tap" problem reappears as *the SPA may not have booted when the click arrives* — **encode the destination in the opened URL**, which sidesteps it entirely. This is one place the web is simpler than mobile. |
| Null-token retry on resume | Retry token acquisition on `visibilitychange` → visible (and after the permission state changes) **when you do not have one**. Same reasoning: a user who allowed notifications in site settings after dismissing the prompt. Without this a device that produced no token stays unreachable for the whole session, because FCM never rotates a token it never issued. |
| `onTokenRefresh` | **No direct web equivalent.** Re-read the token on every app start and POST it if it differs from the last one registered. Web tokens can be invalidated by the browser (cleared site data, changed permission). Delete the token and `DELETE` it server-side on sign-out. |

**Safari reality check.** Web Push needs macOS 13+/Safari 16.4+, and on **iOS it
works only for a site added to the Home Screen** as a PWA (iOS 16.4+). Plan for a
substantial share of users who can never receive web push, and make the in-app
feed and email the primary channels accordingly.

**The service worker must not touch the API.** It needs no authenticated access —
it renders the notification the push carries and opens a URL on click. Do not put
the session token anywhere a service worker's `fetch` can reach it.

### 6.3 Deep links → web URLs

There is no `linkingdreams://` on the web. **Write one function** that takes a
`{ type, id, courseId }` target and returns a web URL, and feed **both** the
REST/SSE `target` object **and** a parsed `data.deepLink` into it. Do not build a
second routing table.

| Deep link | Web URL |
|---|---|
| `linkingdreams://course/12` | `/courses/12` |
| `linkingdreams://module/88?courseId=12` | `/courses/12/learn?moduleId=88` |
| `linkingdreams://lesson/301?courseId=12` | `/courses/12/learn` |
| `linkingdreams://assignment/14?courseId=12` | `/courses/12/learn` |
| `linkingdreams://transaction/55` | `/orders/55` |
| `linkingdreams://forum_thread/77` | `/courses/{courseId}/forum/threads/77` (fall back to the flat path) |
| `linkingdreams://profile` | `/profile` |
| `linkingdreams://qa_question/201?courseId=12` | `/courses/12` |
| `linkingdreams://certificate/9` (no courseId) | `/my-learning` |

**Still implement the scheme parser.** A web push's `data.deepLink` and an emailed
link both carry the scheme form, and it is the documented fallback when
`targetType`/`targetId` are absent. Both spellings are accepted
(`linkingdreams` canonical, `linking_dreams` legacy) and **a standard URL parser
returns null for the underscored one** — RFC 3986 forbids `_` in a scheme — so the
prefix must be stripped by hand before parsing the remainder.

Three routing rules to keep:

1. **Route on the `target` object, never on `type` + `relatedId`.** The mapping is
   not guessable: `quiz_passed` carries a **quiz** id in `relatedId` and targets
   the **course**; `transaction_completed` targets the **course** while
   `transaction_initiated` targets the **transaction**; `announcement`'s
   `target.id` is the **course** id.
2. **A target naming a course always reaches at least the course.** Anything with
   a `courseId` degrades to the course page rather than dead-ending. Only a target
   with no course context at all resolves to nothing — and then the tap opens the
   notification list.
3. **The chevron must never lie.** Draw the "this row is clickable" affordance
   from the *same* function the click calls. If they disagree, a user gets a
   chevron promising a screen and a click that does nothing — which is exactly how
   announcement taps broke in the app.
4. **Ignore `targetType` and `targetCourseId`** — they are raw database columns,
   `null` for every type except one. The effective destination is the computed
   `target` object.

The one type-driven override: for **`transaction_completed`** with a `course`
target, let `course = target.courseId ?? target.id`; if `relatedId` is absent or
equals `course`, route to the by-course order lookup; if `relatedId` is present
**and different**, it can only be the order id, so route to `/orders/{relatedId}`
**and pass `?courseId=<course>`** as the cross-check. A push carries no
`relatedId`, so a pushed `transaction_completed` always resolves by course.

---

## 7. Design translation

Chapter 11 is the visual contract and contains the full tables. **Do not restate
them — import them.** This section is only the translation decisions.

### 7.1 Tokens as CSS custom properties, then Tailwind

Two artefacts, generated once and treated as generated:

1. **`src/design/tokens.css`** — paste chapter 11 §2.7 verbatim at `:root`. It is
   already written as CSS custom properties with names mirroring the Dart role
   names, so a component spec in chapter 11 maps 1:1 to a variable. It includes the
   **derived alphas the app actually paints** (`--primary-07` for a class-time
   pill, `--primary-18`/`--primary-06` for the empty-state medallion gradient,
   `--shadow-12` for the nav pill), which is the half people reinvent badly.
2. **`tailwind.config.ts`** — paste chapter 11 §3.5's `theme.extend` verbatim. Its
   `fontSize` entries carry size, line-height, letter-spacing **and** weight
   together, so one utility reproduces a Flutter text style exactly. Then map
   `colors` to the CSS variables (`primary: 'var(--primary)'`, …) so there is one
   source of truth, and set `spacing: { xs:4, sm:8, md:16, lg:24, xl:32 }` and
   `borderRadius: { DEFAULT:'4px', media:'0px', pill:'100px' }`.

Three token facts that will be "tidied" into a mismatch if nobody says them:

- **The brand primary is pink `#E91E64`.** Udemy's purple maps onto it everywhere
  — links, selected states, "See all", focus rings, progress fills, the active nav
  item. **Never reintroduce purple**, and do not tint the neutrals toward the
  brand: the surfaces are pure white and pure greys precisely so the pink is the
  only accent on the page.
- **`radiusImage = 0`. Every thumbnail and banner has square corners.** This is
  the single most recognisable thing about the look. Interactive surfaces round at
  **4**.
- **There are two rounding systems, not one.** Hand-written widgets round at 4;
  bare Material controls round at 16/22/28/100 and several shared components drop
  bare Material controls, so those radii are on screen. Chapter 11 §4.4 has the
  effective radius per component. **Use that table, not the "only two knobs"
  slogan.** On the web you get to choose — **Recommendation: standardise on 4 for
  everything interactive, 0 for media, 100 for pills, and 6 for dialogs**, and
  accept the small divergence from the app's accidental Material radii, since
  nothing about them is intentional.

### 7.2 The 375×812 design basis — do not port the scaling

The app wraps everything in `ScreenUtil` with a `designSize` of **375×812**, which
defines four scaling suffixes (`.w`, `.h`, `.r`, `.sp`). **On a 375×812 device all
four factors are exactly 1**, which is why every number in chapter 11 is already
the rendered pixel value, and why the app's smoke tests pin the viewport to
`375×812 @1×`.

**Do not reimplement the scaling.** It is a phone-only trick for keeping a design
proportional between a 360-wide Android and a 430-wide iPhone; applied to a
1440-wide desktop it produces 3.8× type. Instead:

1. **Freeze every token at its design value.** The tables already are.
2. Lay out with ordinary responsive CSS — flex, grid, `max-width`, breakpoints.
3. Let type scale in **at most one or two deliberate steps** at large
   breakpoints, if at all. Whether hero/display sizes should step up at ≥1024px is
   a product decision with no repo answer.

In practice only a handful of *theme* values use the scaling at all (button
padding, input padding, nav height, border widths); the whole hand-written widget
layer is unscaled constants. **The app is already a fixed-pixel design at the 375
frame**, which is what makes this port straightforward.

### 7.3 Breakpoints and content widths

**Recommendation** (chapter 11 §5.3 — nothing in the repo specifies web
breakpoints; this needs product sign-off). Chosen so the phone layout is the ≤640
case verbatim.

| Breakpoint | Gutter | Max content width | Card grid | Rails |
|---|---|---|---|---|
| `< 640px` (phone) | 16px | full | 1 column; the wishlist stays 2-up | horizontal scroll, snap, no arrows |
| `640–1023px` (tablet) | 24px | 100% | 2–3 columns | horizontal scroll + arrows |
| `1024–1279px` (laptop) | 32px | 1140px, centred | 3 columns | arrow-paged |
| `≥ 1280px` (desktop) | 32px | **1200px**, centred | 4 columns | arrow-paged |

Card sizing to carry across: a rail card is **172px wide** with a 16:9 thumbnail;
a featured card is **300px wide**; the wishlist grid is 2-up with a **0.60 aspect
ratio**. **On desktop, keep the 172px card width and grow the number of columns
rather than stretching cards** — the card's internals (two-line title clamp,
schedule pill, price row) are tuned to that width.

**Screen padding is applied once.** `BaseScaffoldWrapper` is the app's only source
of horizontal screen padding, and screens never add their own. Do the same: the
gutter lives on the page shell, once. (Consequence in the app worth knowing: a
"full-bleed" banner is still inside the gutter, so it is 343px wide on a 375
phone, not 375. On the web you may genuinely full-bleed a hero; that is a
deliberate improvement.)

### 7.4 How each mobile pattern becomes a web pattern

| App pattern | Web |
|---|---|
| **Horizontal course rail** | Stays a rail at `< 1024px` (`display:flex; align-items:flex-start; overflow-x:auto;` with scroll snap). At `≥ 1024px` either keep it with arrow paging, or promote "Popular"/"Recommended" to a **grid** where a full section index is more useful than a scroller. **A rail must have no fixed height** — it is exactly as tall as its tallest card. A literal height left **108 logical pixels** of dead space under every card on the live catalogue, because no course has a rating yet and the height had been picked for the worst case. |
| **Bottom tab bar (5 icon-only tabs)** | `≥ 1024px`: a **sticky header** — wordmark → `Explore` / `My Learning` / `Wishlist` → search field → notification bell + **avatar menu** holding the Profile items. The Profile *tab* becomes a menu, because a desktop header with five equal links plus an avatar reads as two competing navigations. `< 768px`: keep a bottom tab bar, same five slots and order — but **add visible labels** (a first-time web visitor has not learned the icons, and icon-only gives you nothing for WCAG 2.5.3) and **drop the glass lens** (a touch-drag affordance with no mouse or keyboard equivalent). Mark the active destination with the brand pink and `aria-current="page"`. |
| **`indexedStack` tab state preservation** | No free equivalent — a route change unmounts the previous view. Replicate only two things: **scroll position per destination**, and **shared stores** (wishlist, notifications, dashboard) at app level so switching does not refetch. Do not try to keep five route trees mounted. |
| **Re-tapping the active tab resets it** | Clicking the active nav item scrolls to top and clears in-page filters. |
| **Bottom sheets** (checkout, refund request, filters, report, care) | **Dialog/modal at `≥ 768px`, bottom drawer below.** Trap focus, restore it on close, `Escape` closes, the scrim is clickable, and the page behind does not scroll. The checkout sheet specifically becomes a **page** (§5.4) because it must be linkable and resumable. |
| **Pull-to-refresh** | **Nothing.** But the affordances it replaces must exist: an explicit refresh control (or automatic revalidation on focus) wherever the app supports a pull — Home, My Learning, Wishlist, course detail, orders, notifications — **including in the empty and error states**, which is exactly when a user reaches for it. Never `overflow: hidden` an error state. |
| **Swipe-to-mark-read** on a notification | An on-hover **`Mark read`** button on the row, plus a keyboard shortcut. (The app's swipe deliberately never removes the row; neither should the web.) |
| **Snackbar** | A toast: bottom-centre on mobile, bottom-right on desktop, 4 s default, **replacing** any visible toast, inside an `aria-live="polite"` region (`assertive` + `role="alert"` for errors). A toast **carrying an action must not auto-dismiss in under 5 s** — 3 s is not enough to read and click. For a state the user needs to keep seeing, prefer an inline banner. |
| **Splash screen** | Delete it. `/` is the marketing landing page. |
| **Two-step Android back-to-exit, page slide transitions, the nav pill's long-press lens, haptics** | No web meaning. Drop all four. A route change should be an instant navigation or a short fade, never a horizontal slide. |
| **The always-present customer-care FAB** | Keep a support affordance — it is `BaseScaffoldWrapper`'s default, not something each screen opts into — but **stop it pulsing forever** on the web. A persistent animated element is an accessibility and attention cost. |

### 7.5 Hover, focus and press — states the app has no concept of

The app never overrides `overlayColor`, so Flutter's Material 3 state-layer
defaults apply (nominally 8% hover, 10% focus/press). Those percentages are the
framework's, not the product's. **Recommendation, in the same spirit:**

| State | Treatment |
|---|---|
| Hover, button | the foreground colour at **8%** as a state layer |
| Active/press | **10%** |
| Hover, card / list row | fill with `--surface-container-low` (`#F5F5F5`) |
| Hover, "See all" and inline links | underline |
| **`:focus-visible`, everything interactive** | a **2px `--primary` outline with a 2px offset**. The app has no focus treatment at all; this is the single biggest accessibility improvement the web build makes. |
| Disabled | keep the app's one deliberate exception: a **disabled-while-busy filled button keeps its brand fill dimmed to 70%** rather than going grey, because grey reads as "broken" and dimmed reads as "working". |

### 7.6 Motion

Five durations and four curves, total (chapter 11 §9). Entrance reveal **400 ms
`easeOutCubic`** (fade + 12px slide-up), stagger step **70 ms**, state swap
**350 ms**, image fade-in **200 ms**, shimmer **1200 ms** linear loop. House rule:
**200–400 ms, `easeOut*`**; anything longer is either looping ambience or a
one-off celebration.

Two rules:

- **Honour `prefers-reduced-motion` for everything, not just the three widgets the
  app guards.** Add the global CSS block from chapter 11 §9.3 **and** explicitly
  disable the JS-driven pieces it cannot reach: carousel auto-advance (4 s
  interval) and the confetti canvas.
- **Never apply an entrance reveal to items inside a virtualised list or grid.**
  The animation replays whenever a fresh element is created, so rows re-animate
  every time they scroll back into view. **Animate the section, not the rows.** On
  the web the same trap hides in react-window/virtuoso rows and in any `key` that
  changes across renders.

### 7.7 Skeletons

> **A skeleton mirrors the real layout so the swap does not jump — and it mirrors
> the layout at its *live* height, not its worst-case height.**

The second half is the part that is easy to get wrong, and the app documents the
measurement: a rail card renders **208px** on the live catalogue and **252px** at
its tallest; a featured card **290** and **334**. The skeleton uses **208** and
**290** — the live figures — because a skeleton sized for the worst case leaves the
layout jumping *up* when content arrives.

Rules: mirror the real block order and heights (measure, do not guess); use the
same gaps; round skeleton blocks the way the real element is rounded (**0** for
images, **4** for interactive surfaces); cross-fade in rather than cutting; and **a
skeleton is for the *first* load — a refresh keeps the previous content on
screen**. One deliberate exception: an advertisement strip has **no skeleton and no
retry**.

### 7.8 One spacing rule worth its own paragraph

> **A gap belongs to the widget below it, and a section that can vanish owns its
> own gap.**

Never emit a spacer as a **sibling** of a section that can render nothing — the
spacer outlives the section. `/banners` is empty in production and the ad
inventory often is, so on Home the separators written around those two slots were
drawn over nothing **every single time**. Put the gap inside the branch that
renders (`padding-top` on the rendered block). On the web: conditional
`margin-top` on the block, or a `flex`/`grid` `gap` on a container whose empty
children genuinely render nothing (`return null`, not an empty `<div>`).

### 7.9 Dark mode

**Documented:** the app is **forced to light** (`themeMode: ThemeMode.light`). A
dark palette exists in the code but is unreachable, has never been rebranded — its
primary is still a leftover blue `#B3C5FF` — and **must not be ported.**

**Recommendation: ship light-only in v1.** Then, if dark mode is wanted, treat it
as **new design work**, not a port, and budget it properly, because three of the
four accent tokens are hardcoded for a white surface and must be **re-derived, not
inverted**: the rating orange `#E59819`, the rating text `#B4690E`, the bestseller
yellow `#ECEB98`/`#3D3C0A`, and the hairline `#D1D7DC`. Also note the QR panel
(§5.4) must stay white-on-white in any theme, or it stops scanning.

If you do build it, follow the standard three-state pattern — a complete light
palette on bare `:root`, overrides under
`@media (prefers-color-scheme: dark) :root:not([data-theme="light"])`, and again
under `:root[data-theme="dark"]` — and give `body` an explicit background token so
a transparent body never borrows a host's theme.

---

## 8. SEO, sharing and rendering strategy

The app has **no metadata, no share URLs, no 404 design and no sitemap**. All of
this is new, and it is a large part of why the website is worth building: **most
content endpoints need no auth** (chapter 01 §12.13 — `/courses`,
`/courses/recommended`, `/courses/:id/preview`, `/categories`, `/banners`,
`/advertisements` are public or optional-auth), so course pages can be fully
server-rendered for crawlers with no session at all.

### 8.1 Rendering strategy per route

**Recommendation.** `revalidate` values are starting points.

| Route | Strategy | Revalidate | Why |
|---|---|---|---|
| `/` (landing) | **Static / ISR** | 1 h | Marketing copy plus a couple of catalogue rails. |
| `/explore` | **ISR** | 10 min | A category grid and course rails; identical for everyone. |
| `/categories/:slug` | **ISR** | 10 min | New on the web. Indexable long-tail. |
| `/search?q=…` | **SSR**, `noindex, follow` | — | Per-query; never cached, never indexed (thin, near-duplicate). |
| `/courses/:id/:slug` | **ISR** + a client island for the CTA | 10 min | The single most valuable indexable page. The **anonymous** preview renders statically; `myEnrollmentStatus` is per-user and must **not** be baked into the cached HTML, so the CTA block hydrates client-side (see §8.2). |
| `/courses/:courseId/reviews` | **ISR**, indexable; `?rating=n` variants `noindex, follow` | 30 min | |
| `/instructors/:id/:slug` | **ISR** | 1 h | Indexable author page. |
| `/promo/:id` | **SSR**, `noindex, nofollow` | — | Seeded from the tapped row; `GET /advertisements/:id` returns the identical object the list returns, so it can paint instantly. |
| `/login`, `/signup`, `/forgot-password` | Static, `noindex, follow` (or indexable if you want them found) | — | |
| `/verify-otp`, `/reset-password` | **Client-only**, `noindex, nofollow` | — | They depend on `sessionStorage` state and must never be indexed or shared. |
| `/home`, `/my-learning`, `/wishlist`, `/notifications*`, `/orders*`, `/profile*`, `/settings/*`, `/checkout/*`, `/courses/*/learn`, `/chat`, `/forum*`, `/sections*`, `/announcements`, `/resources` | **SSR, `cache: 'no-store'`**, `noindex, nofollow` | — | Per-user. Never in a shared cache. |
| `/terms`, `/privacy`, `/refund-policy`, `/help` | **Static** | — | Indexable. |
| `/sitemap.xml`, `/robots.txt` | Generated | 1 h | §8.5. |

**The hard rule:** an authenticated read must never land in a shared cache. Set
`cache: 'no-store'` on every fetch that reads the session cookie, and never put
user-specific data into an ISR page.

### 8.2 The one genuinely tricky page

A course page is public content with a per-user call to action. Do not solve it by
making the whole page dynamic — that throws away the SEO win.

```
/courses/42/flutter-from-scratch   (ISR, anonymous)
├─ Server: GET /courses/42/preview  (no token)  → title, subtitle, description,
│          sections, instructors, rating breakdown, price, thumbnail
│          → generateMetadata + JSON-LD + the whole visible page
└─ Client island: <EnrolmentCta courseId={42} />
       useQuery(qk.coursePreview(42), { staleTime: 0 })   ← signed-in read via the BFF
       renders one of: Enroll now | Enroll for free | Go to course
                       | Resume payment | Payment under review | Check payment status
```

The CTA ladder is documented in chapter 05 §16 and chapter 04 §8; the order is
load-bearing. Adapted for the web (the iOS purchase gate does not apply here, so
the gate step is gone):

```
1. hasPurchased             → open the classroom
2. isPendingVerification    → "Your payment is still under review. We'll notify you
                               once it's verified."  (+ a Check payment status action)
3. isPaymentPending         → re-check the preview + "Checking your payment status…"
                               (NEVER a second checkout — a fresh intent would 409)
4. not signed in            → /login?next=/checkout/42   (or the course page)
5. course.isFree            → start the free intent immediately
6. otherwise                → /checkout/42
```

`UNVERIFIED`: whether `GET /courses/:id/preview` really answers anonymously
(§17 W3). If it does not, this page must be SSR'd with a service token or the
public fields must come from `GET /courses` instead — **verify this before
committing to the rendering plan**, it is the highest-leverage unknown in §8.

### 8.3 Metadata

Use `generateMetadata` per route. The full recommended matrix — `<title>`,
description source, canonical, index directive and JSON-LD per route — is in
chapter 12 §29.3; do not duplicate it here. The rules that matter more than the
table:

- **One canonical per course.** `/courses/12`, `/courses/12/old-slug` and
  `/courses/12/new-slug` must all **301** to the current slug, and every internal
  link must use it. **Keep the numeric id in the path** — the API is id-addressed
  and the slug is decoration, so a renamed course never 404s.
- Course description source, in order: `subtitle` → `shortDescription` →
  `headline`, truncated to ~155 characters; fall back to the first sentence of
  `description`. (Those three are aliases of one field; chapter 01 §12.7 has the
  full alias table.)
- `og:image` = the course thumbnail as an **absolute** URL.
  `twitter:card = summary_large_image`. `UNVERIFIED`: the thumbnails' dimensions
  and whether the URLs are stable (§17 W14) — a signed or short-lived thumbnail URL
  in an OG tag is a broken unfurl.
- `<html lang="en">`, `og:locale` set. Prices are `Rs.` and the audience is Nepal.
  If Nepali copy ever ships, use `hreflang`, not a separate domain.

### 8.4 JSON-LD

Per course page: `Course`, `Offer`, `BreadcrumbList`, and `AggregateRating` **only
when there really are ratings**.

```jsonc
{ "@context": "https://schema.org", "@type": "Course",
  "name": "Flutter From Scratch",
  "description": "…",
  "url": "https://coursefisher.com/courses/42/flutter-from-scratch",
  "image": "https://…/thumb.jpg",
  "provider": { "@type": "Organization", "name": "Course Fisher",
                "url": "https://coursefisher.com" },
  "inLanguage": "en",
  "offers": { "@type": "Offer", "price": "1125", "priceCurrency": "NPR",
              "availability": "https://schema.org/InStock",
              "url": "https://coursefisher.com/checkout/42" },
  // ONLY when ratingsCount > 0:
  "aggregateRating": { "@type": "AggregateRating",
                       "ratingValue": "4.6", "ratingCount": 128 } }
```

Three rules:

- **`AggregateRating` only with real ratings.** The live catalogue has courses with
  no ratings at all — a fact the app's card layout was tuned around. Emitting a
  rating of `0` or a count of `0` is a structured-data error and can earn a manual
  action.
- **`Offer` must reflect what the site can actually sell.** Manual bank-QR only.
  Do not mark up a price the user cannot pay, and if a course is Rs. 0, say so
  (`price: "0"`).
- `priceCurrency` is **`NPR`**. The *display* string stays `Rs. 1125` (§11).

Elsewhere: `Person` + an `ItemList` of courses on an instructor page;
`CollectionPage` + `BreadcrumbList` on explore and category pages;
`Organization` + `WebSite` with a `SearchAction` on `/`; `Course` with `review[]`
on a reviews page.

### 8.5 Sitemap, robots, canonicals

- **`sitemap.xml`** generated from published courses, categories and instructors,
  with `lastmod` from the course's `updatedAt` (aliases `updatedAt` /
  `lastUpdated`). Paginate it if it grows past 50,000 URLs.
- **`robots.txt`**: `Disallow: /search`, `/promo/`, `/checkout/`, and every gated
  prefix (`/home`, `/my-learning`, `/wishlist`, `/orders`, `/profile`, `/settings`,
  `/notifications`, `/courses/*/learn`, `/courses/*/chat`, `/courses/*/forum`);
  point at `/sitemap.xml`.
- Canonical on every indexable page; self-canonical on filtered variants pointing
  at the unfiltered page.

### 8.6 Sharing

**The website is the first place a Course Fisher link can be created at all** — the
app's share button is a stub (`Sharing coming soon`). So get it right:

- The canonical course URL **is** the share URL. Nothing else.
- A **Share** control on course detail and the instructor page:
  `navigator.share()` where available, otherwise a **Copy link** button with a
  `Link copied` toast.
- **No tracking parameters in the copied URL.** A `?utm_…` that ends up in a
  thousand shared links fragments your analytics and your canonical signals.
- Real 404 and 500 **status codes** with designed pages: search, links to
  `/explore` and `/`, the customer-care contact, and never an exception string.

---

## 9. Accessibility

**The app has never been audited**, has no focus treatment anywhere, and carries
`semanticLabel` on almost none of its images. The website should do better, and
that is a deviation worth making deliberately. The concrete list:

| Area | Requirement |
|---|---|
| **Focus rings** | `:focus-visible` on **every** interactive element: 2px `--primary` outline, 2px offset. Never `outline: none` without a replacement. |
| **Focus management in modals** | Focus moves into the dialog/drawer on open (to the heading or the first control), is **trapped** while open, `Escape` closes, and focus is **restored to the trigger** on close. The scrim is clickable. The page behind does not scroll. This applies to the checkout drawer, the refund sheet, the filter sheet, the report sheet, the logout dialog and the image lightbox. |
| **The logout dialog specifically** | Mid-sign-out it must block the barrier click, `Escape` **and** browser back — the app blocks all three, because mid-sign-out there is nothing to go back to. |
| **Star ratings, keyboard path** | A rating input is a `radiogroup` of five radios (or a `slider` with `aria-valuetext`), operable with Arrow keys and `Home`/`End`, each option labelled `1 star` … `5 stars`. Never a row of non-focusable `<span>`s with click handlers. The read-only display rating is `role="img"` with `aria-label="Rated 4.6 out of 5"` and the glyphs `aria-hidden`. |
| **Vote controls, keyboard path** | A real `<button>` with `aria-pressed` reflecting the voted state and an `aria-label` that includes the count (`Upvote — 12 votes`). The count updates optimistically, so announce it via the label rather than a separate live region. |
| **`aria-live` for async state** | The toast region is `aria-live="polite"` (errors `assertive` + `role="alert"`). Loading regions carry `aria-busy="true"`; a skeleton container is `role="status"` with an accessible name like "Loading courses" so a screen reader announces *loading* rather than reading shimmer boxes. **Upload progress** is announced through a `role="progressbar"` with `aria-valuenow`. |
| **Contrast — the two real risks** | Body `#1C1D1F` on `#FFFFFF` is ≈16.6:1 and meta `#6A6F73` on white ≈4.8:1 — both pass AA. **White on the pink primary is ≈4.0:1**, which passes AA for large text (18px+, or 14px bold) and **fails for small text**. So: keep button labels **≥14px bold**, and put **no small pink-on-white or white-on-pink body text anywhere**. **The bestseller badge** (`#3D3C0A` on `#ECEB98`) is high-contrast and fine — but it is 11px, so keep the weight at 600+ and never shrink it. **The amber `#B4690E`** (the "Pending" / "Awaiting review" status colour, and the rating-average text) measures roughly **4.2:1 on white by our own calculation** — i.e. it **fails AA for normal-size text** and passes only at large/bold sizes. `UNVERIFIED` as a product figure; nothing in the repo audited it. **Measure it in your own tooling, and either keep it to ≥14px bold labels or darken it** — never lighten it. The same check applies to the rating orange `#E59819`, which is decorative (glyphs, `aria-hidden`) and therefore exempt as long as the numeral beside it carries the meaning. |
| **Never rely on colour alone** | The rating row already pairs colour with the numeral; the "Bestseller" and "Sponsored" badges are text; every order status pairs its colour with a **word**. Keep all three. |
| **Alt text** | `alt="<course title>"` on every course thumbnail, `alt="<banner title>"` on banners, `alt="Bank payment QR code"` on the QR, `alt="Payment proof"` on an uploaded bill. Decorative gradients, medallions and icon glyphs get `aria-hidden="true"` and empty `alt`. This fixes a real gap: the app excludes most images from semantics because callers rarely pass a label. |
| **Reduced motion** | Already honoured by the app in spirit; §7.6 makes it global, including the carousel and the confetti. |
| **Target sizes** | ≥ **44×44 px** for every touch target (WCAG 2.5.8 asks 24×24 as a minimum; 44 is the app's own effective size and the right target). The places this bites: the wishlist heart on a card, the carousel dots, the "Mark read" row action, the star inputs, and the close button on a drawer. |
| **Labels in name** | The bottom tab bar gets **visible labels** on the web (§7.4). An icon-only control's accessible name must contain its visible text when it has any. |
| **Forms** | Every input has a real `<label>`; errors are associated with `aria-describedby` and announced; the OTP field is one input with `autocomplete="one-time-code"`; the file input is reachable and labelled (a styled drop zone must still contain a focusable `<input type="file">`). |
| **Headings and landmarks** | One `<h1>` per page, a sensible heading order, `<nav>`/`<main>`/`<footer>`, and a **skip-to-content** link — the app has no keyboard users to serve and therefore none of this. |
| **Tables and lists** | The order ledger and the payment-details rows are a description list (`<dl>`), not a grid of divs. |
| **Zoom / reflow** | The layout must survive 200% zoom and a 320px-wide viewport with no horizontal page scroll. Wide content (the ledger, a code block, a diagram) scrolls **inside its own container**. |

---

## 10. Media and files

### 10.1 Images

| Rule | Detail |
|---|---|
| **Square corners on all media** | `radiusImage = 0`. Thumbnails, banners, ad creatives. This is the look. |
| Aspect ratios | Course thumbnail **16:9**; the payment QR **1:1**; the bill/invoice preview **contained** in a ~180px-tall mat; an avatar a circle. Reserve the box before the image loads (`aspect-ratio` + `width`) so nothing shifts. |
| `next/image` | Use it for catalogue images: `fill` or explicit `width`/`height`, `sizes` matching the breakpoints in §7.3, `loading="lazy"` except the above-the-fold hero, and `remotePatterns` in `next.config` for the CDN hosts (Cloudinary and whatever else the API returns). |
| **Data URIs** | Ad creatives may legitimately be `data:` URIs (§14.4). `next/image` cannot optimise those — render them through a plain `<img>` (or `unoptimized`), and only ever as an `<img src>`, never as a document target. |
| Error state | Swap to the placeholder block: `#E3E3E3` with a grey "no image" glyph at 40% of the short side, clamped 16–48px. Fade the loaded image in over **200ms**. |
| **`contain`, not `cover`, for documents** | A bill or invoice is a document; `cover` crops away exactly the amounts and dates the student opened it to check. |
| Signed URLs | §5.11. Never in an OG tag, a cached page, an email or a persisted cache. |

### 10.2 Video

**Documented, and the reasoning matters because an implementer will otherwise
"simplify" it away.**

| Source | How it plays |
|---|---|
| **YouTube** | Through the **YouTube IFrame Player API** (`YT.Player`), **not** a hand-written `<iframe src=".../embed/…">`. The app needs programmatic control — swapping the video in place when the selection changes (`loadVideoById`) without tearing the player down — plus `strictRelatedVideos` (recommendations stay tied to this channel rather than the open web) and captions off by default. The web equivalent is the same API. |
| **Google Drive** | An iframe on **`https://drive.google.com/file/d/<id>/preview`** — Google's own embedded player, which works unauthenticated for publicly-shared files. Show a thin (3px) progress bar while it loads. |
| **Everything else** (Vimeo, a raw `.mp4`, a Zoom recording) | **Open externally**, `target="_blank" rel="noopener"`. Nothing else plays in place: those sources gate playback behind sign-in and their embeds break silently inside a frame, so handing them out is the reliable path. Failure copy: `Couldn't open this video`. |

URL classification — port `youtubeVideoId(url)` and `googleDriveFileId(url)`
verbatim (chapter 06 §2394-2423). YouTube handles `watch?v=`, `youtu.be/`,
`/embed/`, `/shorts/`, `/live/` and any subdomain or country TLD containing
`youtube.`; Drive handles `/file/d/<id>/…` and `?id=<id>`.

Thumbnails: YouTube → `https://img.youtube.com/vi/<id>/hqdefault.jpg` (480×360 —
**`maxresdefault` 404s on old videos**), `cover`, with a scrim and the iconic
68×48 red play button. Drive → a blue-to-black gradient with a `Google Drive`
caption row.

**Web-specific additions (Recommendation):** play inline or in a modal rather than
on a `/video` route. The app's route takes the URL in out-of-band router state
specifically so it cannot be deep-linked; **a web route accepting an arbitrary
media URL in the query string is an open-redirect and embedding hazard.** If a
standalone page is ever wanted, address it by lesson or module id and resolve the
URL server-side. Add a `frame-src` CSP allowlist for `youtube.com`,
`youtube-nocookie.com` and `drive.google.com` (§14.3).

### 10.3 PDFs, resources and downloads

**There is no download anywhere in the classroom.** Every file — a note
attachment, a resource, an assignment brief — is *opened externally*, and the OS
or browser decides whether to preview or download it. No progress UI, no offline
cache, no "saved for offline" state.

On the web this is free: `target="_blank" rel="noopener"`, or `download` where you
genuinely want a save. Two notes:

- The invoice PDF (`GET /transactions/:id/invoice`, `application/pdf`) is the one
  document the web should surface properly — a printable receipt is exactly what a
  website is for. Serve it as a download/new-tab link, never an inline `<img>`.
- Resource rows carry a `type`: a **file** downloads, a **link** opens in a new
  tab. Honour the content type rather than assuming.

### 10.4 Uploads

Two upload paths in the whole product, and they are completely different:

| Upload | Transport | Notes |
|---|---|---|
| **Payment proof** | `multipart/form-data` — `phoneNumber` + `file` | The only multipart endpoint. Full spec in §5.6: pass-through route, forward the `content-type` boundary verbatim, stream rather than buffer, type allowlist, 10 MB client cap, optional downscale to 1600px/q85, local preview, XHR progress, retry without losing the QR. Server limits `UNVERIFIED` (§17 W5). |
| **Assignment submission** | **JSON, not multipart** | `POST /module-assignments/:id/submissions` with `{ "files": [], "metadata": { "notes": "…" } }`. Each file entry, when files are ever supported, is `{ url, name?, cloudinaryPublicId? }` — i.e. **the client uploads to Cloudinary out of band and echoes the public id back**. There is no file-type whitelist and no size limit anywhere in the app because there is no upload UI to constrain, and the server side is `UNVERIFIED`. **Recommendation: ship notes-only submissions in v1** (which is exactly what the app does) and ask the backend for either a direct multipart submission endpoint or a signed-upload contract before building a file picker (§17 W15). Re-submitting **overwrites** the previous submission and resets its status to `submitted`; there is one submission per student per assignment. |

**There is no avatar upload anywhere in the student API** (`PATCH /students/me`
accepts only `phoneNumber` and `bio`), and **`name` and `email` are immutable**.
Every surface showing an avatar already has an initials fallback, so this degrades
gracefully — but a profile editor will look incomplete without it, and the Profile
menu's own subtitle ("Name, phone and bio") is wrong. **Recommendation:** label it
`Phone and bio`, show `Name` and `Email` as read-only fields, and raise the
missing endpoints (§17 W9).

---

## 11. i18n

**Documented.** The backend returns error messages in **Nepali (`ne`) and English
(`en`)** via its i18n plugin. **The app never sends a locale header**, so responses
come back in the server default, and **the header name the backend reads is
`UNVERIFIED`** (§17 W16).

**Recommendation for v1: ship a single locale, `en`, but structure for `ne`.**
Concretely:

1. **All of our own copy goes in a message catalogue** from day one
   (`src/i18n/en.json`), keyed rather than inlined. The copy is already fully
   enumerated in the chapters (chapter 11 §12, chapter 12 §26, chapter 09 §26,
   chapter 05's checkout and refund strings), so this is a transcription job, not a
   design job — and doing it later means touching every component.
2. **Do not translate API content.** Course titles, descriptions, instructor bios,
   announcements, forum posts and chat messages are user/admin-authored and come
   back in whatever language they were written in. Only *our* chrome is
   translatable.
3. **Server error messages are already localised by the backend.** Once the locale
   header is confirmed, forward it from the BFF (read the user's locale preference,
   or `Accept-Language`, and set it on the upstream request) — that is a one-line
   change in one file *because* every call goes through the proxy. This is a
   concrete payoff of the §3 decision.
4. Use `next-intl` or the App Router's own `[locale]` segment when `ne` actually
   ships; do not build the routing now.

### 11.1 Money formatting must match the app exactly

This is not an i18n concern and must **not** be handed to `Intl.NumberFormat`.
Port the two renderers verbatim:

```ts
// (a) course/bundle prices — applied to a number
export const price = (v: number) => `Rs. ${Math.round(v)}`;

// (b) API amounts — applied to the decimal strings the API returns ("1125.00")
export function rupees(amount: string | null | undefined): string {
  const value = Number.parseFloat(amount ?? '');
  if (Number.isNaN(value)) return `Rs. ${amount ?? '—'}`;  // unparseable PASSES THROUGH
  if (value === 0) return 'Free';                          // a Rs. 0 order is a free enrolment
  return `Rs. ${Math.round(value)}`;                        // matches toStringAsFixed(0)
}
```

| Input | Output |
|---|---|
| `"1125.00"` | `Rs. 1125` |
| `"1125.60"` | `Rs. 1126` — **rounds**, does not truncate |
| `"0"` / `"0.00"` | `Free` |
| `null` | `Rs. —` (an em dash) |
| `"abc"` | `Rs. abc` — a surprise from the server stays **visible** rather than being swallowed |

Non-negotiables:

- **No thousands separators anywhere.** `Rs. 1125`, never `Rs. 1,125`. Confirmed
  across the ledger, the status hero, the orders list, the checkout footer, the plan
  cards and the paywall. `Intl.NumberFormat('en-IN')` would insert them and
  silently break parity on every screen.
- **No decimals, ever.**
- **`Rs.` with the period, then a single space.** Never `NPR`, never `रू`, never a
  symbol. (`NPR` appears only in JSON-LD's `priceCurrency`, §8.4.)
- A discount row is a **literal prefix**: `'- ' + rupees(discountAmount)` →
  `- Rs. 1125`. The minus is not part of the number.
- **`Free` replaces the whole string**, including the `Rs.` — so a zero total in
  the checkout footer reads `Free`, in the success colour.

### 11.2 Dates, durations and numbers

Pin the locale to **`en`** rather than inheriting the browser's, and port the exact
patterns — the app's formatters run on the device locale with no explicit argument,
and pinning avoids the question entirely.

- Order timestamps: **`MMM dd, yyyy, hh:mm a`** (`Aug 16, 2026, 05:23 AM`) —
  zero-padded hour, rendered from the **local** time zone via `.toLocal()` on a UTC
  ISO string.
- "Requested …" on a refund: **`MMM d, yyyy`** (`Sep 5, 2026`).
- Duration labels round a **part-minute UP** and pluralise **only "day"**:
  `5m 20s → "6 min"`, `3h 11m 30s → "3 hr 12 min"`, `1 day 4h → "1 day 4 hr"`.
- Relative time returns the **empty string** under a minute and prints `1hrs` for
  one hour. Reproduce both quirks or the same data reads differently.
- Two different title-casers exist in the app and are **not** interchangeable: one
  preserves the rest of each word (`"the COMPLETE guide" → "The COMPLETE Guide"`),
  the other lowercases it (`→ "The Complete Guide"`). Chapter 11 §11.5 says which
  is used where.

---

## 12. Environment and configuration

**Documented, and it is the cautionary tale:** the app has **no `.env`, no
`--dart-define` and no build flavours**. Every value — including the **eSewa client
id and secret id** — is hard-coded in a Dart file that ships inside the binary.
Those two are test-environment credentials, and on a mobile client they were never
going to be safe anyway; but **the website must not repeat the pattern.** A secret
in a client bundle is a secret on the internet.

### 12.1 The variables

**Recommendation.** `NEXT_PUBLIC_*` is **compiled into the browser bundle** — treat
everything with that prefix as published.

| Variable | Scope | Example | Notes |
|---|---|---|---|
| `API_BASE_URL` | **server only** | `https://api.coursefisher.com` | Dev: `http://localhost:3000`. No trailing slash. **Server-only on purpose:** the browser never talks to the API directly (§3), so there is no reason to publish it, and keeping it private means a misconfigured client cannot bypass the BFF. |
| `SESSION_COOKIE_NAME` | server only | `__Host-cf_session` | |
| `SESSION_COOKIE_MAX_AGE` | server only | `2592000` (30 days) | §3.4 |
| `NEXT_PUBLIC_SITE_URL` | public | `https://coursefisher.com` | Canonical origin, for metadata, sitemap and OG absolute URLs. |
| `NEXT_PUBLIC_GOOGLE_CLIENT_ID` | public | `881310562687-5holajht3nqs2jam2htpumo0s71fba4f.apps.googleusercontent.com` | A web OAuth **client id**, not a secret. Public by design. Your origin must be on its Authorized JavaScript origins. |
| `NEXT_PUBLIC_APPLE_SERVICES_ID` | public | `com.coursefisher.signin` | The **Services ID**, not the App ID. Public. |
| `NEXT_PUBLIC_APPLE_REDIRECT_URI` | public | `https://api.coursefisher.com/api/auth/callback/apple` | Must be registered on the Services ID. |
| `NEXT_PUBLIC_FIREBASE_API_KEY` | public | — | From the **Web app** that must be created in Firebase (§6.2). Firebase web config is public by design; access control is Firebase rules, not key secrecy. |
| `NEXT_PUBLIC_FIREBASE_APP_ID` | public | — | |
| `NEXT_PUBLIC_FIREBASE_PROJECT_ID` | public | `course-fisher-2f8f2` | |
| `NEXT_PUBLIC_FIREBASE_MESSAGING_SENDER_ID` | public | `881310562687` | |
| `NEXT_PUBLIC_FIREBASE_AUTH_DOMAIN` | public | — | |
| `NEXT_PUBLIC_FIREBASE_VAPID_KEY` | public | — | The Web Push **public** key. Must be created (§6.2). |
| `NEXT_PUBLIC_DASHBOARD_URL` | public | `https://dashboard.coursefisher.com` | Instructor sign-up and the delete-account page live here. **Link to them; do not duplicate them** — both are store-compliance surfaces. |
| `NEXT_PUBLIC_SUPPORT_WHATSAPP` | public | `9779705478100` | **Note the fix:** the app ships `9705478100`, which has **no country code**, and `wa.me` requires a full international number. Use the corrected value. |
| `NEXT_PUBLIC_SUPPORT_PHONE` / `_EMAIL` | public | — | From the care sheet (chapter 12 §14). |
| `SENTRY_DSN` | server only | — | |
| `NEXT_PUBLIC_SENTRY_DSN` | public | — | The browser DSN is necessarily public; scope it and enable Sentry's ingest allowlist. |
| `SENTRY_AUTH_TOKEN` | **secret, CI only** | — | Source-map upload. Never in the runtime env. |
| `NEXT_PUBLIC_ENV` | public | `production` / `preview` / `development` | Gates dev-only logging and the noindex header on previews. |
| `REVALIDATE_SECRET` | **secret** | — | If you add an on-demand revalidation webhook so an admin publishing a course busts the ISR cache. |

**No secret belongs in this build today.** That is worth stating plainly: manual
bank-QR checkout needs **no gateway credentials**, so the website's attack surface
contains no payment secret at all. The only genuinely secret values are
`SENTRY_AUTH_TOKEN` (CI) and `REVALIDATE_SECRET` (if used). Keep it that way —
**if eSewa is ever added (§5.14), its client id and secret id go in server-only
variables and are used only inside a route handler.** They must never reach
`NEXT_PUBLIC_*`, and the app's hard-coding of them is not a precedent.

### 12.2 Rules

- **One place resolves config**, validated at boot with a zod schema that throws on
  a missing required variable. The app's own discipline is worth copying: config is
  initialised before anything reads it, and a "maybe" accessor exists so very
  early code (logging, tests) degrades to *off* rather than crashing.
- **`.env.example` is committed; `.env.local` is not.** The example carries every
  key with a safe placeholder so a new developer's first run fails loudly on a
  missing value rather than mysteriously at the first request.
- **Preview deployments get `X-Robots-Tag: noindex`** on every response (§14.5).
- Never log a token value. The app logs tokens **by length only**
  (`Token PERSISTED + verified (184 chars)`), which is what makes the silent
  "signed in warm, signed out cold" failure visible without leaking the credential.
  Keep that.

---

## 13. Testing

The app's own test suite is the model: a small number of tests that each pin a
**specific regression**, named after the bug. Copy that habit — a test called
"a rail is exactly as tall as its tallest card" is worth ten called
"renders correctly".

### 13.1 Unit tests (Vitest) — the pure functions

Every one of these is a pure function with a documented table of inputs and
outputs, which makes them the cheapest and highest-value tests in the build.

| Module | What to pin |
|---|---|
| `money.ts` | The five-row table in §11.1: `"1125.00"→Rs. 1125`, `"1125.60"→Rs. 1126` (**rounds**), `"0"→Free`, `null→Rs. —`, `"abc"→Rs. abc`. Plus: **no output ever contains a comma.** |
| `failure.ts` (the mapper) | Every row of §4.2, including: a thrown `Failure` passes through untouched; `403` **with** a `code` becomes `server` (code preserved) while `403` **without** becomes `unauthorized`; `409` becomes `server` with `statusCode: 409`; message extraction order `message → error → detail → "Request failed (<status>)."`; the `422` field-error normalisation of **both** server shapes. |
| `refund-policy.ts` | The five-step order in §5.11 and the exact arithmetic: paid 2 days ago → `daysLeft === 5`; 6 days ago → `daysLeft === 1` **and** `isClosingSoon`; **exactly 7 days ago → `windowClosed`**; `amount <= 0` → `nothingPaid` but an unparseable amount does **not** block; a **rejected** existing request does **not** block a new one while `unknown` does; **"a status this build has never seen still renders"**. |
| `guard.ts` | The matrix in §3.8, and specifically the regression: once the session has resolved, a stale credential must **not** grant access — otherwise `/login` bounces to `/home` and Log in becomes unreachable. Plus: `?next=` rejects `//evil.com`, `http://evil.com`, and anything not matching an internal route shape. |
| `deep-link.ts` | Mirror chapter 09 §10's 29-case matrix. The must-haves: `transaction_completed` with `relatedId === courseId` → by-course lookup; with `relatedId !== courseId` → `/orders/:relatedId?courseId=`; `quiz_passed` routes to the **course**, not to `relatedId`; a `lesson`/`assignment` target with no `courseId` is **not openable**; **`canOpen` and the click handler call the same function**. Both scheme spellings parse; `https://example.com/course/12` and `''` parse to `null`. |
| `sse.ts` (the frame parser) | A blank line dispatches; a `:`-prefixed line is a comment; a line with no colon is ignored; **exactly one** leading space after the colon is stripped; multiple `data:` lines join with `\n`; only `event` and `data` are honoured; a malformed payload is dropped **and the stream continues**. |
| `safe-url.ts` | The 15-row table in §14.4 verbatim, including `google.com → https://google.com`, `/uploads/x → null`, `javascript:alert(1) → null`, and `data:` allowed for a creative but **never** for a link. |
| `parse.ts` | Bare array vs `{data}` envelope vs neither (→ **empty list, not an error**); the notifications' legacy `{data, meta}` nesting; **the `hasNextPage` inference** (`data.length >= limit` when neither flag is present — defaulting to `false` silently caps the list at page one); per-row fault isolation keeps the good rows. |
| `dates.ts` / `duration.ts` | The exact patterns and both quirks: a part-minute rounds **UP**, only "day" pluralises, relative time returns **`''`** under a minute and `1hrs` for one hour. |
| Intent body builder | The three mutually-exclusive shapes and their priority; `mode` **omitted** when `sectionIds`/`bundleIds` is sent; `couponCode` omitted when empty; `provider` always present; **no extra keys** (the API rejects unknown fields). |
| Transaction pick-for-course | The ranking: `completed` (2) > `failed` (1) > everything else (0), then `createdAt` descending, then `id` descending. |

### 13.2 Contract tests — against the real API

These are the tests that catch the backend changing under you, and they are worth
more here than anywhere else because **six endpoints this build depends on are
undocumented** (§17). **Recommendation:**

- One suite, run against a **staging** base URL with a test account, **nightly in
  CI and on demand** — not on every PR (it is slow and it needs credentials).
- For each endpoint the build uses: assert the **shape** (zod `.parse` on the real
  response, which is the same parser production uses), not the values.
- **Record the responses as fixtures** on every green run, and let the fast PR
  suite run against the fixtures. A fixture that stops matching is the earliest
  possible warning of a breaking change.
- Priority list — the ones with no documentation to fall back on:
  `GET /transactions` (does it exist at that path, and does `?courseId=` filter
  exactly?), `POST /transactions/:id/payment-proof` (field names, response
  envelope, what a second upload does), `GET /settings/payment-qr` (path, key name,
  auth requirement), `GET /refunds` and `GET /refunds/:id`,
  `GET /notifications/filters`, `GET /courses/:id/preview` **anonymously**,
  `POST /enrollments/intent` with `provider: "manual"` (and the 409 body).
- Also assert the two transport quirks, because they are invisible until they
  bite: **`GET /api/auth/get-session` answers 200 with an empty body for a dead
  token**, and **`POST /api/auth/sign-up/email` answers with `token: null`.**

### 13.3 Component tests (Vitest + Testing Library)

Model them on the app's smoke-test pattern: render with faked services, pump, and
assert the success layout is present and nothing threw.

- **One smoke test per page.** Build it with faked data and assert it renders its
  success layout without throwing. Add one for every new page; the app's own rule.
- Fake at the **service layer** (swap the module, or use MSW), never by mocking
  `fetch` per test.
- Pin the viewport to **375×812** for the mobile assertions, so the design-frame
  numbers in chapter 11 hold 1:1 — exactly what the app's tests do.
- The specific regressions worth a component test:
  - **a rail is exactly as tall as its tallest card** (no fixed height);
  - **a promo slot that hides itself leaves no gap behind** (the sibling-spacer bug);
  - the skeleton's height matches the live content's height, so the swap does not jump;
  - an **owned bundle** is rendered as owned and is **not** selectable;
  - the checkout footer total equals `transaction.amount`, formatted with no comma;
  - **an empty `paymentQrImageUrl` renders the designed state, not a broken image**;
  - a failed proof upload keeps the QR, the file and the phone number;
  - a **login gate** renders instead of firing a request for a guest;
  - the logout dialog does its work **inside itself** and closes even if teardown throws;
  - an error state is **scrollable** and its refresh control still works.

### 13.4 End-to-end (Playwright) — the three flows that must never break

Run these on every PR against a seeded staging environment.

**E2E-1 — Sign-up + mandatory email OTP.**

```
/signup → fill name/email/password/confirm, tick the Terms box → Create account
  assert: exactly one POST to sign-up ; NO cookie is set (token is null by design)
→ /verify-otp?purpose=signup
  assert: the email is shown in bold ; a code was requested exactly once
          (idempotent — a re-render must not re-request)
  assert: Resend is disabled for 30s ; a FAILED send starts NO cooldown
  paste a 6-digit code into the single input
  assert: it fans across all six boxes ; it auto-submits
→ the session cookie is set (httpOnly) ; the client never sees the token
→ the guard lands on /profile/preferences?onboarding=true  (NOT /home — no flash)
  save at least one interest → /home
```

**E2E-2 — Free enrolment.**

```
sign in → open a Rs. 0 course
  assert: the CTA reads "Enroll for free" (or "Enroll now" for a free course)
click it
  assert: ONE POST /enrollments/intent with { courseId, mode:"full", provider:"manual" }
  assert: the response has isFree:true, NO payment object, NO transaction
  assert: NO call to /settings/payment-qr and NO call to any /payments/* path
  assert: the success celebration shows
  assert: the course preview is re-fetched and the CTA becomes "Go to course"
  assert: the course appears in /my-learning
```

**E2E-3 — Paid manual checkout, including the interrupted-then-resumed case.**
The single most important test in the suite.

```
Part A — the happy path
  sign in → open a priced course → CTA → /checkout/42
  select the full course (or a bundle) ; the footer total matches transaction.amount
  Continue
    assert: ONE POST /enrollments/intent with provider:"manual"
    assert: the response has a transaction and NO payment object
    assert: ONE GET /settings/payment-qr ; the QR renders 1:1 on white
  type a phone number, attach a 300KB PNG
    assert: a local preview appears before submit
  Submit proof
    assert: ONE multipart POST to the proof route with exactly phoneNumber + file
    assert: a determinate progress indicator was shown
    assert: the page says the order is still pending and a human will review it
    assert: /orders shows the order as "Awaiting review"
  click "Check payment status"
    assert: GET /courses/42/preview is re-fetched
    assert: NO /payments/* call is made, ever, in the whole flow
  (seed the staging DB to approve it) → click "Check payment status" again
    assert: the CTA becomes "Go to course" and the classroom is reachable

Part B — interrupted, then resumed  (the 409 path)
  with a pending order already in place, reload /checkout/42 in a NEW context
    assert: ONE intent (409) → ONE ?status=pending lookup → ONE GET /transactions/:id
    assert: NO second intent call
    proof already uploaded?  → lands on "Payment under review", NO QR fetch
    proof not uploaded?      → lands on the upload form with the SAME transaction id
  close the tab mid-upload, reopen
    assert: the same order is recovered, not a new one

Part C — double-submit and rejection
  double-click Continue     → assert exactly ONE intent call
  (seed a rejection with adminRemarks) → reload the course page
    assert: the rejection reason is shown verbatim and "Try again" starts a FRESH intent
```

### 13.5 What not to test

No visual-regression suite in v1 (the design is not stable enough to be worth the
maintenance), no tests asserting the app's accidental Material radii, and no tests
against production.

---

## 14. Performance, security, deployment

### 14.1 Performance budget

**Recommendation.** Enforce in CI; fail the build on a regression.

| Metric | Budget | Where |
|---|---|---|
| First-load JS (course page) | **≤ 180 KB** gzipped | The most important page. Keep it a Server Component with one small client island (§8.2). |
| First-load JS (any page) | ≤ 250 KB gzipped | |
| LCP (course page, mobile, 4G) | ≤ 2.5 s | The hero thumbnail is the LCP element — preload it, `priority`, correct `sizes`. |
| CLS | ≤ 0.05 | Reserve every image box (`aspect-ratio`), size every skeleton to the **live** content height (§7.7), and never inject a banner above content after paint. |
| INP | ≤ 200 ms | The rails and the filter bar are the risk. |
| Total requests on the course page | ≤ 30 | |

Specific wins available here: the catalogue is ISR so the HTML is free; Inter and
Lora load from Google Fonts with `display: swap` and **real fallback stacks**
(`Inter, system-ui, …` / `Lora, Georgia, …`) — and only the **bundled weights**
(Inter 400/500/600/700/800, Lora 400/500/600/700); `next/image` handles the
thumbnails; the ad inventory is one cached request shared by every surface
(§4.4); and the notification SSE connection is one long request rather than a
poll.

### 14.2 Caching headers

| Asset / route | Header |
|---|---|
| Hashed static assets (`/_next/static/*`) | `public, max-age=31536000, immutable` |
| ISR pages | Next's own `s-maxage` / `stale-while-revalidate`; do not override |
| **Anything that reads the session cookie** | `Cache-Control: private, no-store` — and the BFF proxy sets `no-store` on every response by default |
| The SSE route | `no-cache, no-transform` + `X-Accel-Buffering: no` (§6.1) |
| A signed-URL redirect or proxy | `no-store`, always |
| Preview deployments | `X-Robots-Tag: noindex` on everything |

**The rule that prevents the worst possible bug:** a per-user response must never
reach a shared cache. Audit it by asserting that every route reading the cookie
emits `private, no-store`.

### 14.3 Content-Security-Policy

**Recommendation.** Start in report-only, then enforce. A nonce-based script policy
is worth the setup; Next supports it through middleware.

```
default-src 'self';
script-src  'self' 'nonce-<per-request>' 'strict-dynamic'
            https://accounts.google.com https://appleid.cdn-apple.com
            https://www.gstatic.com https://www.youtube.com;
style-src   'self' 'unsafe-inline' https://fonts.googleapis.com;
font-src    'self' https://fonts.gstatic.com;
img-src     'self' data: blob: https://res.cloudinary.com https://img.youtube.com
            https://lh3.googleusercontent.com <any other image CDN the API returns>;
media-src   'self' blob:;
connect-src 'self' https://fcmregistrations.googleapis.com
            https://firebaseinstallations.googleapis.com;
frame-src   https://www.youtube.com https://www.youtube-nocookie.com
            https://drive.google.com https://accounts.google.com
            https://appleid.apple.com;
form-action 'self';
frame-ancestors 'none';
base-uri    'self';
object-src  'none';
upgrade-insecure-requests;
```

Notes:

- **`data:` in `img-src` is required**, not sloppiness: an advertisement creative
  may legitimately be a `data:` URI (§14.4). `blob:` is required for the local
  upload preview.
- **`connect-src` does not need the API origin**, because the browser only ever
  talks to `'self'` (§3). That is a real security dividend of the BFF decision.
- Add nothing to `frame-src` beyond the video hosts. There is no reason for this
  site to embed anything else.
- `frame-ancestors 'none'` plus `X-Frame-Options: DENY`: nothing here should ever
  be framed, and clickjacking a checkout is a real attack.
- Also set `Referrer-Policy: strict-origin-when-cross-origin`,
  `X-Content-Type-Options: nosniff`, `Permissions-Policy` denying everything not
  used (`camera=(self)` only if you use `capture` on the proof input),
  and `Strict-Transport-Security` with a long max-age once you are confident.

### 14.4 The link-URL repair rules are a security boundary

**Documented, and this is the one part of the ad chapter to implement literally
rather than paraphrase.** Advertisements are third-party content and the admin
panel's link box takes free text — so the scheme is not taken on trust. On the web
the same string becomes an `href` or a `window.open` target, which makes the
allowlist **more** load-bearing than it was in a native app.

```ts
// A bare hostname, optionally with a path: `google.com`, `a.example/promo`.
// Requires a dot and an alphabetic last label, so `/uploads/x` and `1.5` don't qualify.
const BARE_HOST = /^[A-Za-z0-9][\w.-]*\.[A-Za-z]{2,}$/;

export function safeUrl(value: unknown, { allowData = false } = {}): string | null {
  if (typeof value !== 'string') return null;
  const trimmed = value.trim();
  if (!trimmed) return null;
  let scheme = '';
  try { scheme = new URL(trimmed).protocol.replace(':', '').toLowerCase(); } catch { /* relative */ }
  if (allowData && scheme === 'data') return trimmed;              // creative only
  if (!scheme) {
    const host = trimmed.split('/')[0];                            // judge on the host
    return BARE_HOST.test(host) ? `https://${trimmed}` : null;     // REPAIR
  }
  if (scheme !== 'http' && scheme !== 'https') return null;
  try { return new URL(trimmed).host ? trimmed : null; } catch { return null; }
}
```

| Input | link | creative | Why |
|---|---|---|---|
| `https://a.example` | `https://a.example` | same | absolute https |
| `http://a.example` | allowed | same | plain http is allowed |
| **`google.com`** | **`https://google.com`** | same | bare host, **repaired**. A live ad ships with exactly this. |
| `a.example/promo?x=1` | `https://a.example/promo?x=1` | same | repaired **whole**, path and query included |
| `nonsense` | `null` | `null` | no dot ⇒ not a host |
| `1.5` | `null` | `null` | last label `5` is not `[A-Za-z]{2,}` |
| `/uploads/x` | `null` | `null` | no host at all; repairing is guesswork |
| **`javascript:alert(1)`** | **`null`** | **`null`** | **this is the rule that saves you** |
| `intent://evil`, `file:///etc/passwd` | `null` | `null` | scheme not http(s) |
| `https://` | `null` | `null` | parses fine, empty host, goes nowhere |
| `data:image/png;base64,…` | **`null`** | **kept verbatim** | `allowData` differs |
| `   ` / `42` (a number) | `null` | `null` | |

Rules the web must add on top:

- **Outbound ad anchors carry `rel="noopener noreferrer nofollow"` and
  `target="_blank"`.** `nofollow` because it is paid placement.
- **`data:` creatives render only as an `<img src>`, never as a document target**,
  and the `allowData: false` half stays for links.
- **The repaired value is what you store, display and open.** Do not re-normalise
  it a second time on render — the host name shown to the user before the outbound
  click must be derived from the **same string** the button opens, or the label is
  a lie.
- **Paid placement is always labelled** with the word `Sponsored`. Non-negotiable.
- Extend the same allowlist to **banner** link URLs, which the app hands to the
  platform without it — a `javascript:` banner link is a stored-XSS vector.

The same discipline applies to every other place a server-supplied string becomes
a URL or HTML: sanitise `description`, `whatYouWillLearn`, `requirements`,
announcement bodies, lesson `content` and forum/chat bodies before rendering
(DOMPurify or a server-side sanitiser), keeping the app's rule that **a body which
flattens to blank hides its block**. Never `dangerouslySetInnerHTML` an
unsanitised payload.

### 14.5 Deployment

**Recommendation: Vercel**, with three caveats.

| Concern | Decision |
|---|---|
| Runtime | The proxy, the upload pass-through and the SSE route run on the **Node runtime**, not Edge: they need request-body streaming (`duplex: 'half'`), long-lived responses, and `cookies()` semantics that are simplest on Node. Pages can be Edge or Node. |
| **SSE and function duration** | A serverless function has a maximum duration, so a long-lived stream **will** be cut by the platform. That is expected and handled by reconnect + reconcile (§6.1) — but do not log it as an error, and if reconnect churn becomes visible in the numbers, move **that one route** to a long-running Node host. |
| Regions | Put the functions in the region closest to `api.coursefisher.com`. Every client call is a hop through your server, so the server↔API latency is on the critical path for every interaction. **Measure this before launch**; it is the main cost of the BFF decision, and region choice is the main lever. |
| Preview environments | One per PR, pointed at **staging**, with `X-Robots-Tag: noindex` and a distinct `NEXT_PUBLIC_ENV`. Never point a preview at production data with a real payment path. |
| Secrets | Vercel environment variables, scoped per environment. `SENTRY_AUTH_TOKEN` is CI-only. |
| Rate limiting | The BFF is the natural chokepoint, and it needs one — it holds a credential. **Per-IP and per-session limits on the mutating routes**, tighter on the ones the API itself throttles: `send-verification-otp` (**3 per 60 s** upstream), the sign-in route, the proof upload, and `POST /refunds`. Use Vercel's firewall or an Upstash/Redis token bucket. Surface a `429` as a `server` failure carrying the server's message; the default UI shows **no** retry button on a 429, which is right, but **a resend button with its own visible cooldown is better** wherever one exists. |
| Cache invalidation | An on-demand revalidation webhook (guarded by `REVALIDATE_SECRET`) so publishing a course busts its ISR page instead of waiting out the window. Optional; the 10-minute window is acceptable without it. |

### 14.6 Error monitoring

The app boots inside a guarded zone with **four error sinks** so that every error
is captured in one place. Reproduce the discipline, not the mechanism:

| App sink | Web equivalent |
|---|---|
| Framework error handler | React error boundaries + `app/error.tsx` and `app/global-error.tsx` |
| Platform dispatcher handler | `window.onerror` |
| Guarded zone (async errors) | `window.onunhandledrejection` |
| State-container observer | A TanStack `QueryCache` `onError` hook, plus a store middleware |
| (server) | Sentry's Next.js server + edge integrations, wired in `instrumentation.ts` |

Four rules from the app's reporter that are worth copying exactly:

1. **Log to the console first and unconditionally**, before any upload, so a crash
   is never lost to a reporting failure.
2. **Return immediately in development.** Dev crashes are already on screen in
   front of you, and uploading them buries the real ones under noise.
3. **Never let the reporter throw** — the caller is usually an error handler, and a
   throw there replaces the original crash with a confusing second one.
4. **Log tokens by length only**, never by value.

Plus two web additions: **upload source maps** (so a minified stack is readable)
and **scrub the payload** — Sentry must never receive a cookie header, an
`Authorization` header, a signed URL, an OTP, a password or a phone number. Set
`sendDefaultPii: false` and add a `beforeSend` scrubber, and remember that the
**checkout** is exactly where the most sensitive strings live.

Also worth a dashboard, because these are the failures that are otherwise silent:
intent 409 rate, proof-upload failure rate, `paymentQrImageUrl` empty responses,
SSE reconnect rate, and the count of orders sitting in `Awaiting review` older
than the review SLA.

---

## 15. Phased delivery plan

**Recommendation.** Six milestones, ordered so that **something sellable exists as
early as possible**. Checkout needs a session and a course page, so M3 is the
earliest honest "we can take money" point — and everything before it is scoped to
get there fast rather than to be complete.

Each milestone has a **demoable outcome** stated as something a stakeholder can
watch happen in a browser.

### M0 — Foundations (no user-visible feature)

- Repo, TypeScript strict, Tailwind with chapter 11's tokens and type scale
  imported verbatim; `tokens.css`; the component primitives (Button, Card, Dialog,
  Drawer, TextField, Toast, Skeleton, ErrorView, SectionErrorView, EmptyView,
  LoginGate, Image).
- `apiFetch`, the nine-variant `Failure` union and its mapper, `Result<T>`, the
  tolerant list/envelope parsers, the query-key module, TanStack provider.
- The BFF: the generic `/api/cf/[...path]` proxy with its **path allowlist**, the
  same-origin check, and `set-auth-token` capture.
- `money.ts`, `dates.ts`, `duration.ts`, `safe-url.ts` — ported verbatim, with
  their unit tests. **These tests are the milestone's proof.**
- Sentry, CI (lint, typecheck, unit, bundle budget), a preview deployment.

**Demo:** a page that lists courses from the live API, a deliberately broken call
rendering the correct error state with a working retry, and a green test run whose
names read like the traps they pin.

### M1 — The public catalogue, server-rendered and indexable

- `/` landing page, `/explore`, `/categories/:slug`, `/search`,
  `/courses/:id/:slug`, `/courses/:courseId/reviews`, `/instructors/:id/:slug`.
- `CourseCard`, `CourseRail` (self-measuring, **no fixed height**), rating chip,
  price tag, bestseller badge, class-time pill, duration text — with the documented
  "hide the row when the data is absent" behaviour throughout.
- `generateMetadata`, canonical + 301s to the slug, OG/Twitter, JSON-LD
  (`Course`/`Offer`/`BreadcrumbList`, `AggregateRating` **only** when
  `ratingsCount > 0`), `sitemap.xml`, `robots.txt`, real 404/500.
- Responsive shell: header nav at ≥1024, tab bar with **visible labels** below 768.
- Skeletons sized to **live** heights; reduced-motion honoured globally.

**Demo:** paste a course URL into a Slack/WhatsApp message and watch it unfurl
with the right title, description and thumbnail; run Lighthouse on the course page
and show the SEO and performance scores; view source and show the content is in the
HTML.

### M2 — Accounts

- Sign-up + **mandatory email OTP**, sign-in, Google (GIS) and Apple (Apple JS +
  the Services ID work), password reset by OTP, change password with the **six-step
  token resolution**, sign-out with push-unregister-first ordering.
- The cookie session, the session store's two axes, server-side session resolution
  in the root layout (no flash), `visibilitychange` revalidation, the middleware
  guard with `?next=`.
- Profile, edit profile (phone + bio only; name/email read-only), learning
  preferences including the one-time post-sign-up prompt, the account-deletion
  link-out to `dashboard.coursefisher.com/delete-account` (**that exact page, never
  the root**).
- The five login-gate panels with their exact copy; guest-as-anonymous everywhere.

**Demo:** sign up with a real inbox, receive the code, land on the preferences
prompt, save interests, reach Home; then change the password and stay signed in;
then sign out and confirm the cookie is gone and the push token is unregistered.
Open DevTools and show the session token is **not** readable from JavaScript.

### M3 — **Sellable.** Manual bank-QR checkout, orders, free enrolment

The milestone the project exists for.

- `/checkout/:courseId`: plan cards (full course vs bundles, owned bundles shown as
  owned and unselectable), the grouped payment-method list, the coupon field, the
  running total, the CTA.
- The free short-circuit, handled first.
- `POST /enrollments/intent` with `provider: "manual"` → QR → proof upload
  (pass-through route, type allowlist, 10 MB cap, local preview, determinate
  progress, retry without losing the QR) → "under review".
- **The complete `409` recovery path**, with its five acceptance cases, including
  the second-device case and the proactive pending-order lookup.
- `Check payment status` via `GET /courses/:id/preview` → `myEnrollmentStatus`.
  **No payment endpoint is polled.**
- `/orders` and `/orders/:id` with real pagination, the ledger, the bills-and-proof
  block with re-fetched signed URLs, and the invoice PDF link.
- Rejection surfaced with `adminRemarks` + a fresh-intent retry.
- E2E-2 and E2E-3 green.

**Demo:** buy a real course end to end on a phone — scan the QR, pay, upload the
screenshot, see "under review"; a staff member approves in the dashboard; click
"Check payment status" and watch the course unlock. Then kill the tab mid-flow and
show that reopening recovers the same order rather than 409-ing.

### M4 — The learner's own surfaces

- My Learning (enrolment cards, progress, filters), Wishlist (the optimistic heart
  with its temporary-negative-id swap and rollback, the 2-up grid), the classroom
  read path: modules, notes, resources, announcements, the inline and full-screen
  video players (YouTube IFrame API, Drive `/preview`, everything else external),
  progress, assignment submissions (**notes-only**), the section/lesson sub-pages
  with real entrances.
- Rating a finished enrolment, and the write-review flow (including handling the
  duplicate-review `400`/`409` gracefully — there is no way to ask "have I already
  reviewed this?", so a duplicate is a **normal outcome**, not an exception).
- Certificates: whatever exists (chapter 07 §14) rather than the app's
  "coming soon" toast.

**Demo:** a student who bought in M3 opens the classroom, watches a recorded
class, downloads a resource, submits an assignment, and rates the course.

### M5 — Notifications, live updates, refunds

- The notification list with its filter bar and sheet, date-group headers, the
  bell + badge, read/read-all with optimistic clamping, the settings screen's four
  switches (**send only the switch that moved**), the `/notifications/:id`
  permalink, filter state in the URL.
- **SSE** via the pass-through route: the frame contract, the 1/2/5/10/30s backoff,
  the **resubscribe → reconcile** latch, reconnect on visibility and `online`, and
  the "only act on a foreground push when the stream is down" rule.
- **The payment payoff:** a `transaction_completed` arrival re-reads
  `myEnrollmentStatus` and flips the course to owned, with a slow poll as the
  stream-down fallback.
- The refund request flow: the policy checklist, the sheet, the status card, the
  `refundChecked` gating.
- Web push **if** the Firebase Web app and VAPID key have been created by now;
  otherwise carry it to M6 — it is the one item in the plan blocked on someone
  else's console access.

**Demo:** two browsers side by side — approve a payment in the admin dashboard and
watch the student's tab update itself with no refresh.

### M6 — Community, polish, hardening

- Forum (list, thread, create, the reply tree, votes with rollback, accepted
  answers, edit/delete, report) and course chat (20-second poll while open,
  pause/resume, the read marker, the composer's failure-restore).
- Advertisements and banners with the **URL-repair boundary**, the `Sponsored`
  label, the 10-minute window, and the render-nothing-on-failure rule.
- Accessibility audit against §9 (axe in CI plus a manual keyboard and screen-reader
  pass), performance audit against §14.1, CSP moved from report-only to enforcing,
  rate limits tuned, the operational dashboard from §14.6.
- `/terms`, `/privacy`, `/refund-policy`, `/help`, the share controls, and web push
  if it slipped.

**Demo:** a full keyboard-only walkthrough of sign-up → course → checkout, and a
Lighthouse/axe report with no critical findings.

### Sequencing notes

- **M0–M3 is the critical path to revenue.** Resist adding anything to M1 or M2
  that is not required to reach a buyable course page with a signed-in user.
- **M5's SSE work is what makes M3's waiting state tolerable.** If M5 slips, ship
  the slow-poll fallback in M3 so the student is not refreshing manually.
- **Two items depend on someone outside the web team** and should be started at M0
  even though they land later: the **Firebase Web app + VAPID key** (§6.2) and the
  **Apple Services ID domain/return-URL registration** (§3.6). Both are console
  work with an approval chain.
- Every milestone ends with its tests green and a preview deployment a stakeholder
  can click.

---

## 16. Compliance note

The website may sell course access freely — Apple's guidelines bind apps
distributed through the App Store, not a merchant's own website. The **iOS app**,
however, must not link to, advertise, or otherwise steer users toward that web
checkout without Apple's **External Purchase Link Entitlement**: guideline
3.1.3(a) treats the steer itself as the violation. That is precisely why the
repo's own unavailable-purchase message reads only *"This course isn't available
for enrolment in the app right now."* and why its test asserts the string mentions
no website, browser, URL or dashboard. Keep the two surfaces independent: the
website sells, the iOS app stays silent about it, and any future change to that
arrangement starts with obtaining the entitlement rather than with editing the
copy. (Google Play is unaffected by guideline 3.1.1 but has its own Payments policy
requiring Play Billing for in-app digital purchases; that decision is open on the
Android side and does not affect this build.)

---

## 17. Blockers — what the backend must answer

Ranked. **P0 blocks the build or a milestone; P1 removes a workaround.** Nothing
about eSewa appears here, because nothing in this build depends on it (§5.14).

> **Id namespace.** These are **`W1`–`W18`**, local to this chapter, and they are
> *not* the same series as the `B1`–`B9` blockers in
> `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` (Backend Requests & Open
> Questions) §1. **That chapter is the consolidated, forwardable owner of every
> backend ask in the brief** — it collects these plus every gap and `UNVERIFIED`
> item from all twelve domain chapters, with a `curl` probe for each. This table
> is the subset that blocks *the engineering plan in this chapter*, phrased
> against the sections here. When you raise one with the backend, cite it as
> "`90` §17 W4", never as a bare "B4".

| # | Priority | Question | Blocks | Why it matters |
|---|---|---|---|---|
| **W1** | **P0** | **What is the full CORS configuration** — allowed origins, methods, request headers, `credentials`? | The first request a browser makes | Nothing in the repo observes it, because a native client is not subject to CORS. **The BFF design in §3 makes this a non-blocker for ordinary API calls** (the browser only talks to our own origin) — which is the main reason to choose it. Still needed if anything is ever called directly. |
| **W2** | **P0** | **Bearer token or session cookie?** Does the API send `Access-Control-Expose-Headers: set-auth-token`? Does it set a session cookie, and is that cookie usable cross-site (`SameSite`, `Secure`, `Domain`)? | Auth architecture | `docs/payment_api.md` says cookie; the app uses a bearer header. Both appear supported. **Flag the discrepancy rather than picking silently.** A usable cross-site cookie would simplify SSE; the BFF works either way. |
| **W3** | **P0** | **Is `GET /courses/:id/preview` callable with no token?** | §8.1 rendering plan, §8.2 | The whole SEO strategy rests on server-rendering the anonymous course page. The app always calls it either with a session or as a guest with no token, but the anonymous case **has not been verified against the live API**. |
| **W4** | **P0** | **`GET /transactions` or `GET /transactions/my`?** And does **`?courseId=`** exist and filter exactly on the course? | §5.8 recovery, §5.11 orders | The app calls `/transactions` with `status` and `courseId`; `docs/student_api.md` documents `/transactions/my` and lists only `status`. The 409 recovery path — the main path, not an edge case — depends on the pending-status query, and the by-course lookup is how every payment notification resolves. |
| **W5** | **P0** | **The proof upload's real limits:** accepted MIME types, maximum file size, and whether a PDF is allowed. Is it rate limited? | §5.6 | The app's copy says "Image, max 10MB" and **enforces nothing**. We will validate conservatively client-side, but a server limit we do not know about becomes a mid-payment failure for a student who has already paid. |
| **W6** | **P0** | **Does a second `POST /transactions/:id/payment-proof` replace the first, or error?** | §5.6 retry, §5.12 | Determines whether the site can offer "replace my screenshot" before review, and whether an upload retry after a timeout is safe. |
| **W7** | **P1** | **Is a notification emitted when a manual payment is approved?** (`transaction_completed`, or anything.) | §5.7, §6.1 | Today the only signal is `myEnrollmentStatus` changing on the next course fetch. With a notification, the student's tab updates itself; without one, we fall back to a slow poll. Build both paths; this decides which one runs. |
| **W8** | **P1** | **`GET /transactions/:id/invoice` — does it exist for a `manual` order, or only for gateway payments?** And does the backend email a receipt or invoice? | §5.11 | The app never calls it, so it has never been exercised. A printable receipt is exactly what a website is for. |
| **W9** | **P1** | **`PATCH /students/me` needs `name`** (or `/api/auth/sign-in/social` must accept one). Also: is there any avatar upload? And does `PATCH` treat `""` as "clear this field"? | Profile editing | **There is currently no way for a user to change their display name**, and an Apple sign-in often leaves them named after a private relay email. The web can hold Apple's one-shot name and send it the moment either endpoint accepts it. |
| **W10** | **P1** | **Publish the `category` → `type` membership** for `commerce`, `content`, `account`, `review`. | §6.1 live merge | The client cannot evaluate a category filter locally, so a category-filtered notification list **must drop live arrivals** until its next reconcile. It is the only correctness hole in the live-merge logic. |
| **W11** | **P1** | **Does the FCM sender target web registration tokens, and does it filter recipients by `platform`?** Is there a per-user device-token cap? | Web push (M5/M6) | `platform: "web"` is accepted by the registration endpoint, but nothing proves the send path reaches a web token. A browser mints one token per profile, so a user can hold several. |
| **W12** | **P1** | **A coupon validation endpoint**, or a `discountAmount` echo before payment. | Checkout UX | There is no way to show a discount before committing, and an invalid code surfaces only as whatever `intent` returns. |
| **W13** | **P0 (product owner, not backend)** | **What is the manual-payment review SLA?** How long, and during what hours? | §5.7 copy | The student's first question after uploading. **`UNVERIFIED` — do not invent a number.** An unmet promise here generates support load. |
| **W14** | **P1** | **Are course thumbnail URLs absolute, stable and unsigned?** What are their dimensions? | §8.3 OG images | A signed or short-lived thumbnail URL in an `og:image` is a broken unfurl. |
| **W15** | **P1** | **How should an assignment file be uploaded?** A direct multipart endpoint, or a signed-upload contract for Cloudinary? | §10.4 | `POST /module-assignments/:id/submissions` takes `files: [{ url, name?, cloudinaryPublicId? }]` — i.e. the client must upload out of band, and nothing documents how. Ship notes-only until this is answered. |
| **W16** | **P1** | **Which header does the i18n plugin read** for `en` / `ne` error messages? | §11 | One line in the BFF once it is known. |
| **W17** | **P1** | Undocumented endpoints the build depends on: **`GET /settings/payment-qr`** (path, the `paymentQrImageUrl` key, auth requirement, and whether there will ever be more than one QR), **`POST /transactions/:id/payment-proof`** (vs the documented `POST …/receipt` — which is canonical?), **`GET /refunds`** and **`GET /refunds/:id`**, **`GET /notifications/filters`**, **`?category=`** on the notifications list. | Contract tests (§13.2) | Each is called by the app and absent from `docs/student_api.md`. Confirm them and document them, or the contract suite is guessing. |
| **W18** | **P2** | Nice-to-haves that each delete a workaround: **`myReview`** on the course preview (closes the "is my unpublished review already there?" hole); **`id`/`name`/`image`** on `GET /instructors/:id` (today the response carries none, so it must be *merged onto* a seed and a deep link shows a name with no photo); **`startHour`/`endHour`** and **`durationValue`/`durationUnit`** on the **list** endpoints, not just detail; **`lessons[]`** (or `lessonsCount`) embedded in `sections[]`; a **single-transaction-for-a-course** endpoint; a **`transactionId` filter on `/refunds`**; `transactionId` always echoed on `POST /refunds`; a **`total`** on paginated responses; `id:` fields on SSE frames (for `Last-Event-ID` resume); **`DELETE /students/me`**. | — | All documented in the sibling chapters. None blocks this build. |
