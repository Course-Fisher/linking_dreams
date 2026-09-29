# App Shell, Navigation & Global Behaviour

## Scope

This chapter specifies **everything that is true on every screen**: the complete
route table with a proposed public web URL for each entry, the redirect guard
that decides who may be where, the five-tab shell and how its state survives tab
switches, the single scaffold wrapper that owns safe area / screen padding /
pull-to-refresh / back handling, the app-bar and chrome variants, the
notification bell, the always-present customer-care button, the external
link-outs (instructor sign-up, account deletion), the in-app browser and video
player, the global feedback vocabulary (snackbars, dialogs, empty / error /
login-gate views), the app-version footer, the launch sequence from cold start to
Home, and where a tapped push notification lands.

It is the frame the other chapters hang inside. If a sibling chapter says "show
a snackbar", "gate this for guests", "push the course-detail route" or "this
screen has no app bar", the exact mechanics are here.

Everything below is derived from the Flutter app's source. File paths appear only
as provenance in parentheses; the behaviour, field names, copy strings, numbers
and durations are restated in full so this chapter stands alone. Where the repo
does not answer a question it is marked **UNVERIFIED** rather than guessed.

Siblings you will need: `01-architecture-and-api-foundation.md` (HTTP client,
token storage, the `Failure` taxonomy whose strings this chapter renders, DI
lifetimes), `02-auth-and-account.md` (the session state machine that drives the
redirect guard, guest mode, the Profile menu in full),
`03-catalog-home-explore-search.md` (Home, Explore, Search — the first three
tabs), `04-course-detail-and-curriculum.md` (course detail, its custom header,
its share stub), `05-enrollment-payments-transactions-refunds.md` (checkout, the
transaction routes, and the web-only checkout page this chapter recommends),
`06-classroom-learn-modules-quizzes.md` (the course player reached by the `learn`
route), `07-my-learning-wishlist-certificates.md` (tabs three and four), and the
notifications chapter (the inbox, the SSE feed and the unread count this
chapter's bell renders).

## Contents

1. What the shell is made of
2. The complete route table, with proposed web URLs
3. Route parameters: path, query, and the `extra` seed objects
4. Routes that exist but nothing opens
5. The redirect guard, in full
6. The launch sequence: cold start → Home
7. Guest mode across the shell
8. The bottom navigation shell
9. The floating nav pill: geometry, motion, interaction
10. `BaseScaffoldWrapper` — the screen shell contract
11. Back handling and the two-step exit
12. App bars and screen chrome variants
13. The notification bell and its badge
14. The customer-care button and its sheet
15. Link-outs: become an instructor, delete account, external URLs
16. The in-app browser (`/webview`)
17. The video player (`/video`)
18. Global feedback: snackbars, dialogs, gates, empty and error states
19. The app-version footer and the version string
20. Deep linking and where a push tap lands
21. The route observer
22. The error / 404 route
23. "Coming soon" placeholders
24. Permissions and gating matrix
25. Design tokens used by the shell
26. Copy index — every user-visible string the shell owns
27. Traps checklist — do not "fix" these
28. Backend gaps
29. **Web-only recommendations** (landing page, SEO, share URLs, 404, sessions)
30. UNVERIFIED items

---

## 1. What the shell is made of

Five pieces, in the order the widget tree builds them:

| Layer | What it is | Responsibility |
|---|---|---|
| `bootstrap()` | A `runZonedGuarded` wrapper (`lib/core/bootstrap.dart`) | Installs `FlutterError.onError`, `PlatformDispatcher.onError`, the zone handler and `Bloc.observer`, all reporting to `CrashlyticsErrorReporter`. Every uncaught error in the app funnels through here. |
| `App` | Root widget (`lib/config/app.dart`) | `ScreenUtilInit` → `MaterialApp.router`. Owns theme, the forced light mode, and the app-wide tap-to-dismiss-keyboard gesture. |
| `AppRouter.router` | One `GoRouter` (`lib/config/router/app_router.dart`) | 29 top-level routes + one `StatefulShellRoute.indexedStack` with 5 branches, one global `redirect`, one `errorBuilder`, one shared `RouteObserver`. |
| `MainNavigationScreen` | The shell builder (`lib/feature/navigation/presentation/screens/main_navigation_screen.dart`) | Provides three app-wide cubits, hosts the floating tab pill, claims the Android back gesture, and listens for push taps. |
| `BaseScaffoldWrapper` | Per-screen shell (`lib/config/feature_custom_widgets/base_scaffold_wrapper.dart`) | Safe area, the app's **only** source of horizontal screen padding, pull-to-refresh, back handling, and the customer-care floating button. |

There is no separate "layout" or "template" abstraction. A screen is
`BaseScaffoldWrapper(appBar: …, body: …)` and nothing else.

---

## 2. The complete route table, with proposed web URLs

`AppRoutes` (`lib/config/router/app_routes.dart`) holds a `name` and a `path`
constant per route; every navigation in the app goes through
`context.pushNamed(AppRoutes.x, …)` / `context.goNamed(…)` rather than a literal
path. The names below are the exact string values — they are what
`pushNamed`/`goNamed` take, and they are worth preserving on the web as route
identifiers even where the URL changes.

The app's paths are already URL-shaped, so the default recommendation is **keep
them verbatim**. The "Web URL" column only diverges where the app path would make
a bad public URL, and column "Why" says what is wrong with it.

> **This table is the *app's* route inventory.** It is complete for the app, and
> therefore **not** complete for the website: the site needs routes the app has no
> counterpart for at all — most importantly **`/checkout/:courseId`**, the page
> that actually takes money, plus the legal, help and marketing pages. Those are
> listed in **§29.7 "What the web must add that the app has no route for"**, and
> checkout itself is specified in full in
> `05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments) §7 and
> §19. Do not treat §2 as the sitemap.

### 2.1 Unauthenticated / launch

| Name | App path | Renders | Auth | `extra` | Proposed web URL | Why |
|---|---|---|---|---|---|---|
| `splash` | `/` | `SplashScreen` | any (see §5) | — | **`/` = marketing landing page** (web-only, §29) | A splash screen has no web analogue; `/` is the most valuable URL the site owns and must not be a spinner. Signed-in visitors to `/` get the dashboard (or a redirect to `/home`). |
| `onboarding` | `/onboarding` | `OnboardingScreen` | signed-out, not guest | — | `/onboarding` | Keep the path, but **do not make it a blocking gate on the web** — see §29.2. |
| `login` | `/login` | `LoginScreen` | signed-out or guest | — | `/login` | Keep. |
| `signup` | `/signup` | `SignupScreen` | signed-out or guest | — | `/signup` | Keep. Note `dashboard.coursefisher.com/signup` is the *instructor* sign-up and a different thing (§15). |
| `forgot-password` | `/forgot-password` | `ForgotPasswordScreen` | signed-out or guest | — | `/forgot-password` | Keep. |
| `otp-verification` | `/verify-otp` | `OtpVerificationScreen` | signed-out or guest | **required** `OtpVerificationArgs` | `/verify-otp` **+ state, not `extra`** | `extra` cannot survive a browser reload. See §3.3. |
| `reset-password` | `/reset-password` | `ResetPasswordScreen` | signed-out or guest | **required** `ResetPasswordArgs` | `/reset-password` **+ state, not `extra`, and never the OTP in the URL** | The args include the OTP, which is a credential. See §3.3. |

### 2.2 The five tabs (branches of the shell)

| Index | Name | App path | Renders | Auth | Proposed web URL |
|---|---|---|---|---|---|
| 0 | `home` | `/home` | `HomeScreen` | any (guest included) | `/home` |
| 1 | `explore` | `/explore` | `ExploreScreen` | any (guest included) | `/explore` |
| 2 | `my-learning` | `/my-learning` | `MyLearningScreen` | session required; guest sees the gate | `/my-learning` |
| 3 | `wishlist` | `/wishlist` | `WishlistScreen` | session required; guest sees the gate | `/wishlist` |
| 4 | `profile` | `/profile` | `ProfileScreen` | session required; guest sees the gate | `/profile` |

### 2.3 Catalogue and course

| Name | App path | Renders | Auth | `extra` | Proposed web URL | Why |
|---|---|---|---|---|---|---|
| `search` | `/search` | `SearchScreen` | any | optional `SearchArgs` | **`/search?q=…&categoryId=…`** | The app passes the query and category via `extra`, so a search is not linkable. On the web both belong in the query string — searches must be shareable and (for popular terms) indexable. |
| `course-detail` | `/courses/:id` | `CourseDetailScreen` | any (guest included) | — | **`/courses/:id/:slug`**, canonical, with `/courses/:id` 301-ing to it | The single most valuable indexable page on the site. `:id` is required (the API is id-addressed); the slug is decoration for humans and search engines. |
| `learn` | `/courses/:courseId/learn` | `LearnScreen` | session + enrolment | optional `String` course title | `/courses/:courseId/learn` | Keep. `noindex`. |
| `course-chat` | `/courses/:courseId/chat` | `ChatScreen` | session + enrolment | optional `String` course title | `/courses/:courseId/chat` | Keep. `noindex`. |
| `course-forum` | `/courses/:courseId/forum` | `ForumScreen` | session + enrolment | optional `String` course title | `/courses/:courseId/forum` | Keep. `noindex`. |
| `forum-thread` | `/forum/threads/:id` | `ForumThreadScreen` | session + enrolment | optional `ForumThreadModel` seed | **`/courses/:courseId/forum/threads/:id`**, with `/forum/threads/:id` kept as a redirect | The flat path drops the course, which is exactly why a `forum_thread` notification target with no id has to fall back to the course (§20.4). A nested URL carries the context the app has to reconstruct. |
| `course-sections` | `/courses/:courseId/sections` | `SectionsScreen` | session + enrolment | — | `/courses/:courseId/sections` | Keep. **Nothing in the app opens this** (§4). |
| `section-detail` | `/courses/:courseId/sections/:sectionId` | `SectionDetailScreen` | session + enrolment | — | `/courses/:courseId/sections/:sectionId` | Keep. |
| `lesson-detail` | `/sections/:sectionId/lessons/:lessonId` | `LessonDetailScreen` | session + enrolment | — | **`/courses/:courseId/sections/:sectionId/lessons/:lessonId`** | The app path has no course in it, so a lesson URL cannot render breadcrumbs, cannot be checked against the viewer's enrolments without an extra fetch, and cannot be walked back up. Add the course. |
| `course-reviews` | `/courses/:courseId/reviews` | `ReviewsScreen` | any (see `04`) | — | `/courses/:courseId/reviews` | Keep. Indexable; `?rating=n` variants should be `noindex` (thin, near-duplicate pages). |
| `course-announcements` | `/courses/:courseId/announcements` | `AnnouncementsScreen` | session + enrolment | — | `/courses/:courseId/announcements` | Keep. **Nothing in the app opens this** (§4). |
| `course-resources` | `/courses/:courseId/resources` | `ResourcesScreen` | session + enrolment | — | `/courses/:courseId/resources` | Keep. **Nothing in the app opens this** (§4). |
| `instructor` | `/instructors/:id` | `InstructorProfileScreen` | any | optional `InstructorModel` seed | **`/instructors/:id/:slug`**, canonical | Indexable author page; the slug helps. Note `:id` here is a **String**, not an int. |

### 2.4 Promotions

| Name | App path | Renders | Auth | `extra` | Proposed web URL | Why |
|---|---|---|---|---|---|---|
| `advertisement-detail` | `/advertisements/:id` | `AdvertisementDetailScreen` | **public — no session** | optional `AdvertisementModel` seed | **`/promo/:id`** (or `/offers/:id`), `noindex` | Two problems with the app path as a public URL. First, `/advertisements/*` is the shape consumer ad-blocker filter lists match on — a real page at that path will be cosmetically hidden or network-blocked for a large slice of visitors, and the advertiser paid for it. Second, it has no SEO value and should not be in the index at all. Keep the API path as-is; change only the browser URL. |

### 2.5 Account, settings, orders, notifications

All of these are **top-level routes, not children of the `/profile` shell
branch**. Opening any of them covers the whole tab shell — the nav pill is gone
while they are on screen. That is deliberate: they are focused tasks, not a tab.

| Name | App path | Renders | Auth | `extra` | Proposed web URL | Why |
|---|---|---|---|---|---|---|
| `edit-profile` | `/profile/edit` | `EditProfileScreen`, wrapped in `BlocProvider<ProfileCubit>.value(locator<ProfileCubit>()..ensureLoaded())` | session | — | `/profile/edit` | Keep. |
| `preferences` | `/profile/preferences` | `PreferencesScreen(onboarding: query['onboarding'] == 'true')`, same `ProfileCubit` wrapper | session | — | `/profile/preferences` | Keep, including `?onboarding=true`. |
| `change-password` | `/profile/change-password` | `ChangePasswordScreen` | **session required** — deliberately *not* an auth-flow path (§5.3) | — | `/profile/change-password` | Keep. |
| `notifications` | `/notifications` | `NotificationsScreen`, wrapped in `BlocProvider<NotificationCubit>.value(locator<NotificationCubit>())` | session; guest sees the gate | — | `/notifications` | Keep. This is the **inbox**. |
| `notification-settings` | `/profile/notifications` | `NotificationSettingsScreen` | session | — | **`/settings/notifications`** | `/notifications` (inbox) and `/profile/notifications` (switches) are one word apart and mean opposite things. Users mistype it, support articles link the wrong one, and analytics conflate them. Rename the settings page. |
| `transactions-list` | `/transactions` | `TransactionsListScreen` | session; guest sees the gate | — | **`/orders`**, with `/transactions` 301-ing | "Transactions" is internal vocabulary; the UI already calls this screen **"My Transactions"** but customers look for orders/receipts. Optional — parity is also defensible. |
| `transaction-detail` | `/transactions/:id` | `TransactionDetailScreen(transactionId: id, courseId: query['courseId'])` | session | — | **`/orders/:id`** | As above. |
| `transaction-for-course` | `/transactions/course/:courseId` | `TransactionDetailScreen(courseId: courseId)` — the same screen, addressed by course | session | — | **`/orders?courseId=42`** resolving server-side to a 302 → `/orders/:id` | This is a *lookup*, not a resource: the screen's whole job is to find the order for a course. A path that is really a query reads as a resource that does not exist. Keep the app route name so notification deep links keep working. |

### 2.6 Utility routes

| Name | App path | Renders | Auth | `extra` | Proposed web URL | Why |
|---|---|---|---|---|---|---|
| `web-view` | `/webview` | `WebViewScreen(url: args.url, title: args.title)` | **any auth state — explicitly exempted by the guard** | **required** `WebViewArgs` | **drop the route** | An in-app browser inside a browser is a frame around a frame. On the web, link out with `target="_blank" rel="noopener"`. |
| `video-player` | `/video` | `VideoPlayerScreen(url: args.url, title: args.title)` | **any auth state — explicitly exempted by the guard** | **required** `VideoPlayerArgs` | **drop the route**; play inline or in a modal | The URL rides in `extra` specifically so it cannot be deep-linked (§3.3). A web route taking an arbitrary media URL in the query is an open redirect / embedding hazard. If a standalone page is ever wanted, address it by lesson or module id and resolve the URL server-side. |

### 2.7 Declaration order matters

go_router matches in declaration order. Two pairs are only safe because of
segment counts, and the code says so explicitly:

- `/transactions` (0 extra segments), `/transactions/:id` (1), and
  `/transactions/course/:courseId` (2) can never collide.
- `/courses/:courseId/sections` and `/courses/:courseId/sections/:sectionId`
  likewise.

Every top-level route is declared **before** the `StatefulShellRoute`, so
`/profile/edit` is matched by the top-level route and not treated as a child of
the `/profile` branch. Preserve that precedence on the web: a router that matches
`/profile/*` to the profile tab first would swallow four routes.

---

## 3. Route parameters: path, query, and the `extra` seed objects

### 3.1 Path parameters

Every numeric id is parsed with `int.tryParse` and a failure renders the error
screen (§22) — the route does **not** 404 at the router level, it renders a page
titled "Not found" inside the app.

| Route | Parameter | Parsing | On failure |
|---|---|---|---|
| `/advertisements/:id` | `id` | `int.tryParse` | `_RouteErrorScreen` |
| `/courses/:id` | `id` | `int.tryParse` | `_RouteErrorScreen` |
| `/courses/:courseId/…` (learn, chat, forum, sections, reviews, announcements, resources) | `courseId` | `int.tryParse` | `_RouteErrorScreen` |
| `/courses/:courseId/sections/:sectionId` | both | `int.tryParse` each | `_RouteErrorScreen` if **either** is null |
| `/sections/:sectionId/lessons/:lessonId` | both | `int.tryParse` each | `_RouteErrorScreen` if either is null |
| `/forum/threads/:id` | `id` | `int.tryParse` | `_RouteErrorScreen` |
| `/instructors/:id` | `id` | **kept as `String`**; only checked `!= null && isNotEmpty` | `_RouteErrorScreen` |
| `/transactions/:id` | `id` | `int.tryParse` | `_RouteErrorScreen` |
| `/transactions/course/:courseId` | `courseId` | `int.tryParse` | `_RouteErrorScreen` |

Instructor ids are strings because the backend's instructor identifier is not an
integer. Do not coerce it.

### 3.2 Query parameters

| Route | Parameter | Accepted values | Behaviour on junk |
|---|---|---|---|
| `/courses/:courseId/learn` | `moduleId` | `int.tryParse` | null → open the first playable module instead of a named one. Comes from a notification deep link (`linkingdreams://module/88?courseId=12`). |
| `/courses/:courseId/reviews` | `rating` | `int.tryParse`, then **kept only if `1 <= rating <= 5`** | ignored (treated as no filter). Deliberate: "the filter is a convenience, not the route", so `?rating=banana` must not error. |
| `/profile/preferences` | `onboarding` | the **exact string** `'true'` | anything else → edit mode, not onboarding mode |
| `/transactions/:id` | `courseId` | `int.tryParse` | null → the screen trusts the path id alone. When present it is a cross-check: the screen verifies the fetched order belongs to that course and recovers the right one if not (§20.4). |

`/profile/preferences?onboarding=true` is important to the guard: the redirect
compares `state.matchedLocation`, which is the **path without the query**, so
this location equals `/profile/preferences` and the guard does not loop (§5.2).

### 3.3 `extra` payloads

go_router's `extra` is an arbitrary Dart object handed to the route builder. It
is **not** part of the URL and **not** serialised — so on Flutter web it is lost
on reload, and it is always lost on a cold deep link. The app uses it in two
distinct ways, and the web must treat them differently.

**Required `extra` — the route cannot render without it.** Each builder
type-checks and falls through to `_RouteErrorScreen` on a mismatch:

| Route | Type | Fields | Why it is not in the path |
|---|---|---|---|
| `/verify-otp` | `OtpVerificationArgs` | `String email`, `OtpPurpose purpose` (`signup` \| `passwordReset`) | "Passed via GoRouter `extra` so the email never appears in the URL." |
| `/reset-password` | `ResetPasswordArgs` | `String email`, `String otp` | The OTP is a single-use credential; it must not be in a URL, a history entry or a `Referer` header. |
| `/webview` | `WebViewArgs` | `String url`, `String? title` | "The URL never rides in the path so it can't be deep-linked into unexpectedly." |
| `/video` | `VideoPlayerArgs` | `String url`, `String title` | Same reason. |

**Web translation.** These four are the only routes that are *broken* by a
reload, and two of them are being dropped anyway (§2.6). For the OTP pair:

- Carry `purpose` in the query (`/verify-otp?purpose=signup`) — it is not
  sensitive and it drives all the on-screen copy.
- Keep `email` and `otp` in `sessionStorage` (or a server-side flow token), never
  in the URL.
- If the state is missing on mount (a reload, a pasted link, a new tab), do
  **not** render an empty form: redirect to `/signup` (purpose `signup`) or
  `/forgot-password` (purpose `passwordReset`) so the user restarts the step that
  mints the code. That mirrors the app, where the route is simply unreachable
  without its args.

`OtpPurpose` drives three strings (`lib/feature/auth/models/otp_args.dart`) —
reproduced here because the web needs the same two modes:

| `purpose` | Screen title | Lead sentence (the bolded email follows it) | Primary button |
|---|---|---|---|
| `signup` | `Verify your email` | `Enter the 6-digit code we sent to confirm your account at` | `Verify` |
| `passwordReset` | `Verify it's you` | `Enter the 6-digit code we just sent to` | `Continue` |

**Optional `extra` — a seed for instant paint.** The route works without it; the
object just lets the page draw before its fetch lands. Every one of these must be
optional on the web too, because a shared link never has a seed:

| Route | Type | What it is for |
|---|---|---|
| `/search` | `SearchArgs { String? query, int? categoryId }` | Pre-fills the search field / category filter. Move to the query string on the web (§2.3). |
| `/advertisements/:id` | `AdvertisementModel` | `GET /advertisements/:id` returns the **identical object** to the list item, so the page has everything before the request goes out — the seed makes the page paint with zero loading state. |
| `/courses/:courseId/learn`, `/chat`, `/forum` | `String` (the course title) | So the app bar reads the course's name before any data loads. Falls back to a generic title when absent. |
| `/forum/threads/:id` | `ForumThreadModel` | Renders the thread's title/body/vote count instantly while replies load. |
| `/instructors/:id` | `InstructorModel` | **Load-bearing, not just cosmetic.** `GET /instructors/:id` returns no `id`, `name` or `image` at all, so the response is *merged onto* the seed rather than replacing it; without a seed the name falls back to `courses[0].teacher` and there is no photo. See §28. |

---

## 4. Routes that exist but nothing opens

Four routes are fully wired — path, name, builder, screen — and have **no caller
anywhere in the app**. They are reachable only by typing the URL or following a
deep link. Do not assume they are dead; they are finished screens with no
entrance.

| Route | Screen | Status |
|---|---|---|
| `/courses/:courseId/sections` | `SectionsScreen` | No `pushNamed` anywhere. The curriculum is read on course detail instead. |
| `/courses/:courseId/announcements` | `AnnouncementsScreen` | The only navigation to it is **commented out** in `course_detail_screen.dart` (an "Explore" card block that was disabled). |
| `/courses/:courseId/resources` | `ResourcesScreen` | Same commented-out block. |
| `/webview` | `WebViewScreen` | No caller: "Become an instructor" was moved to the **external** browser (§15). The route, the screen and the guard exemption all remain. |

`/courses/:courseId/reviews` **is** reachable — from course detail's "See all
reviews" button and from each bar of the rating histogram (which passes
`?rating=n`).

**For the web:** build the three course sub-pages and give them entrances. A
course you are enrolled in should link to its announcements and resources from
the player and from the course page; a sections index is a natural
curriculum-overview URL. They are already specified in `04` and `06`.

---

## 5. The redirect guard, in full

One global `redirect` on the `GoRouter` decides, before every navigation, whether
the requested location is allowed. It is split in two on purpose
(`lib/config/router/app_router.dart`):

- `AppRouter._redirect(context, state)` — gathers inputs, does the one `await`.
- `AppRouter.resolveRedirect({...})` — a **pure function** of those inputs,
  marked `@visibleForTesting`. It was extracted because "two regressions hid in
  here precisely because it could only be exercised by running the whole app".

Build the web guard the same way: a pure function over a plain record, unit
tested against the matrix in §5.4, called by a thin router hook.

### 5.1 The inputs

| Input | Source | Notes |
|---|---|---|
| `location` | `state.matchedLocation` | **Path only, no query string.** |
| `onboardingLoaded` | `OnboardingGate.loaded` | Has the persisted "tour finished" flag been read yet? |
| `onboardingCompleted` | `OnboardingGate.completed` | |
| `isGuest` | `AuthCubit.state.isGuest` (`status == AuthStatus.guest`) | Chose "Skip" on Login. |
| `isAuthenticated` | `AuthCubit.state.isAuthenticated` | |
| `sessionResolved` | `AuthCubit.state.isResolved` (`status != AuthStatus.unknown`) | |
| `hasToken` | `await AuthService.readToken()` non-null **and** non-empty | The only `await` on the path off the splash screen. |
| `preferencesPending` | `PreferencesPromptGate.pending` | Set once, in-session, right after a sign-up OTP authenticates. |

The token read is wrapped in `try/catch`: any throw is logged as
`Redirect token read FAILED: $e` (logger name `AUTH`) and **treated as "no
token"**. The reason is stated in the code: if the redirect future completed with
an error, "the router would sit on splash with nothing rendered to explain it".
The storage layer also caps the read with its own timeout.

### 5.2 The decision, in order

```
onSplash      = location == '/'
onOnboarding  = location == '/onboarding'
onAuthFlow    = location ∈ {'/login', '/signup', '/forgot-password',
                            '/verify-otp', '/reset-password'}

1.  if !onboardingLoaded            → onSplash ? stay : go '/'
2.  if location ∈ {'/webview', '/video'} → stay        // any auth state
3.  if isGuest                      → (onSplash || onOnboarding) ? go '/home' : stay
4.  signedIn = sessionResolved ? isAuthenticated : hasToken
5.  if signedIn:
        if preferencesPending && location != '/profile/preferences'
                                    → go '/profile/preferences?onboarding=true'
        else                        → (onSplash || onOnboarding || onAuthFlow)
                                        ? go '/home' : stay
6.  if !onboardingCompleted         → onOnboarding ? stay : go '/onboarding'
7.                                  → onAuthFlow ? stay : go '/login'
```

Line by line, and why each line is there:

**1 — hold on splash until the onboarding flag is known.** Everything is
redirected to `/` while `onboardingLoaded` is false, "so a returning user never
sees a flash of the tour they already finished". The gate guarantees `loaded`
eventually flips true even if storage throws or hangs (§6.3), so this cannot
strand the app.

**2 — the in-app browser and the video player are exempt in every auth state.**
Checked *before* the auth branches. The webview is opened from Login by a
signed-out user and from Profile by a signed-in one; the video player must play
free-preview lectures for guests. (The webview half is currently moot — nothing
opens that route — but the exemption is still live.)

**3 — a guest may go anywhere except splash and onboarding.** Guests are pushed
to `/home` from those two and otherwise left alone. They never reach the
preferences prompt (line 5) and never reach the "send to login" fallback (line
7), so nobody who deliberately chose to browse without an account can be
stranded on a login screen.

**4 — which session does the router trust: the cubit, or the token on disk?**
The stored token is used **only until the cubit has answered**. This is the
single most load-bearing line in the guard, and the code documents the bug that
produced it:

> Reading `hasToken` unconditionally is what caused the reported bug. Every
> screen gates its content on the *cubit* (`AuthState.isAuthenticated`), while
> this gated app access on the *token*, so any drift between the two — a token
> still on disk after a sign-out whose delete failed, or a session the cubit
> rejected without the storage wipe landing — put the app in a state where the
> tabs all showed the "Log in" gate but `/login` itself was an auth-flow path
> with `hasToken` true, and so bounced straight back to `/home`. Tapping Log in
> could never reach the login screen.

Reproduce this exactly. On the web the equivalent drift is a stale token in
`localStorage` after a failed logout, and the same deadlock follows: every page
shows a gate and `/login` bounces to `/home`. **Trust the resolved session state,
not the stored credential, the moment the session check has answered.**

**5 — the one-time preferences prompt, and the signed-in landing.** A signed-in
user with `preferencesPending` is dragged to `/profile/preferences?onboarding=true`
from *anywhere*. Because the comparison is against `matchedLocation`, the
redirect target's own location matches and there is no loop. Once the gate is
cleared (the screen's "Save & exit", or a successful save), the user lands on
Home. Otherwise a signed-in user is bounced off splash, onboarding and the whole
auth flow to `/home`, and left alone everywhere else.

**6 — first run.** A signed-out non-guest who has not finished the tour is sent
to `/onboarding` from everywhere else.

**7 — signed out, tour done: the auth flow is the only place they belong.** They
move freely between Login, Sign up, Forgot password, OTP and Reset password, and
are sent to `/login` from **anywhere else**. The code is explicit that "anywhere
else" is not just splash and onboarding:

> it's also every in-app screen they can be sitting on when the session ends —
> the Profile tab they just logged out from, or whatever screen a 401 expired the
> session under. Those used to return null, which left the user parked inside the
> tab shell in a signed-out state, staring at a login gate that the guard was
> supposed to have moved them past.

### 5.3 The change-password exception

`/profile/change-password` is deliberately **not** in the auth-flow set, and the
constant carries the reason:

> Signed-in password change (Profile → Account). Deliberately *not* one of
> `authFlowPaths`: it needs a live session, and the guard sends a signed-out user
> to login the moment the change ends this device's session.

So: a signed-out user at `/profile/change-password` is sent to `/login` (line 7),
and — critically — if changing the password invalidates this device's session,
the guard notices on the next refresh and moves the user to Login rather than
leaving them on a form that can no longer submit. Keep that property on the web.

### 5.4 Re-evaluation: when does the guard run again?

`refreshListenable` is `Listenable.merge([...])` of three sources
(`lib/config/router/app_router.dart`), and any notification re-runs the redirect
for the current location:

| Source | Notifies when |
|---|---|
| `GoRouterRefreshStream(locator<AuthCubit>().stream)` | **Every** `AuthCubit` emission — sign-in, sign-out, guest, a `get-session` result, a 401-driven expiry. |
| `locator<OnboardingGate>()` | The persisted flag has been read (`loaded → true`), or the tour was completed. |
| `locator<PreferencesPromptGate>()` | `request()` after sign-up, `clear()` when the preferences screen exits. |

`GoRouterRefreshStream` (`lib/config/router/go_router_refresh_stream.dart`) is a
15-line `ChangeNotifier` that **calls `notifyListeners()` in its constructor**
before subscribing, then notifies on every event from
`stream.asBroadcastStream()`. The constructor call matters: it forces one
evaluation at router construction time rather than waiting for the first
emission.

**Web equivalent.** Subscribe the router guard to the auth store and to both
gates, and re-run the guard on every change — not only on navigation. A
sign-out that happens while the user sits on `/wishlist` must move them, and a
401 from a background fetch must too.

### 5.5 What the guard does *not* do

- It never checks **enrolment**. `/courses/12/learn` is allowed for any signed-in
  user; the screen itself handles "you are not enrolled". Keep that split — the
  router should not need to know the catalogue.
- It never checks **guest vs. content**. Guests reach `/my-learning`,
  `/wishlist`, `/profile`, `/notifications` and `/transactions`; each of those
  screens renders a login gate in its body (§18.4). Deliberate: the tab bar keeps
  all five slots for everyone, so the app never looks different depending on who
  you are.
- It never blocks `/courses/:id` for anyone. Course detail is public.

---

## 6. The launch sequence: cold start → Home

### 6.1 `main()` (`lib/main.dart`), in order

1. `bootstrap(builder)` installs the error plumbing (`FlutterError.onError`,
   `PlatformDispatcher.onError`, `runZonedGuarded`) reporting to
   `CrashlyticsErrorReporter`, then `runApp(await builder())`.
2. `AppConfig.init()` — `baseUrl` `https://api.coursefisher.com`, `connectTimeout`
   **3 minutes**, `receiveTimeout` **3 minutes**, `enableLogging = kDebugMode`,
   `isProduction = kReleaseMode`.
3. `Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform)`, then
   `FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler)`.
   Both inside one `try`; a failure logs `Firebase init failed, push disabled: $e`
   (name `NOTIFY`) and is **non-fatal** — notifications fall back to the in-app
   SSE feed. The background handler is registered here, before `runApp`, because
   FlutterFire spawns a separate isolate that re-runs `main` and finds the entry
   point only if registration sits on the path to `runApp`.
4. `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)`.
5. `AppInfo.load()` — read once, up front (§19).
6. Debug only: `DebugTools.init(...)`.
7. `setupLocator(appInfo: appInfo)` — registers `AppInfo` as a singleton, then
   fires **unawaited** `locator<AuthCubit>().bootstrap()` and
   **unawaited** `locator<OnboardingGate>().load()`.
8. `return const App()`.

### 6.2 `App` (`lib/config/app.dart`)

`initState` calls `locator<AuthCubit>().refreshSession()`. The comment is a
warning worth carrying over: launch itself must **not** re-read the session here,
because `AuthCubit.bootstrap()` (started in the locator) already reads the stored
token and calls `get-session` on every launch; calling it from here too raced
bootstrap. `refreshSession` from `initState` is there for the **resume** case — a
session can die while the app is backgrounded.

`build` returns:

```
ScreenUtilInit(designSize: Size(375, 812), minTextAdapt: true, splitScreenMode: true)
  → MaterialApp.router(
      title: 'Course Fisher',
      debugShowCheckedModeBanner: false,
      theme: lightTheme(context),
      darkTheme: darkTheme(context),
      themeMode: ThemeMode.light,          // FORCED
      routerConfig: AppRouter.router,
      builder: (context, child) => DismissKeyboardOnTap(child: child)
                                   // + DebugToolsHost in debug only
    )
```

Two app-wide behaviours live here:

- **Light mode is forced.** `themeMode: ThemeMode.light`, with the reason in the
  code: "the dark palette hasn't been rebranded yet, so we don't want the OS dark
  setting to show it." A `darkTheme` exists but is unreachable. **The web should
  ship light-only to match**, or invest in a real dark palette — a
  `prefers-color-scheme` implementation on top of the un-rebranded dark tokens
  would not match the app.
- **`DismissKeyboardOnTap`** — a `GestureDetector` with
  `HitTestBehavior.translucent` whose `onTap` unfocuses
  `FocusManager.instance.primaryFocus`. It sits *above* the `Navigator`, so it
  covers every route, dialog and bottom sheet in one place. `translucent` lets
  the tap continue to whatever is under it, and the gesture arena resolves in
  favour of the innermost recognizer — so buttons and rows keep working and only
  taps on inert space dismiss the keyboard. Drags and scrolls never trigger it.
  **No web equivalent needed** (browsers have no soft keyboard to trap), but the
  underlying rule does transfer: a click on inert space should blur the focused
  field.

### 6.3 The splash screen and the two gates

`SplashScreen` (`lib/feature/auth/presentation/screens/splash_screen.dart`) is a
plain `Scaffold` — **not** a `BaseScaffoldWrapper`, so no screen padding and no
customer-care button. Centred column, `mainAxisSize: min`:

| Element | Spec |
|---|---|
| Logo tile | `76.w × 76.w`, `color: primary`, `borderRadius: 22.r`, shadow `primary @ α0.30, blur 24, offset (0, 12)` |
| Logo glyph | `Icons.play_lesson_rounded`, `onPrimary`, `38.sp` |
| Gap | `24.h` |
| Wordmark | `'Course Fisher'`, `titleLarge`, `w800`, `letterSpacing -0.3`, `onSurface` |
| Gap | `28.h` |
| Spinner | `24.w × 24.w` `CircularProgressIndicator`, `strokeWidth 2.4`, `primary` |

`OnboardingGate` (`lib/feature/onboarding/onboarding_gate.dart`) is a
`ChangeNotifier` with `loaded` and `completed`. `load()` reads the persisted flag
with a **5-second** hard deadline (`_loadTimeout`); any throw is logged as
`OnboardingGate.load FAILED: $e` (name `ONBOARDING`) and resolves to
`completed = false`. Either way `_loaded = true` is set and listeners are
notified, so the router always leaves the splash. `complete()` sets `_completed`
and notifies **immediately**, then persists in the background — a snappy
transition that does not wait on storage.

`SecureOnboardingStore` (`lib/feature/onboarding/data/onboarding_store.dart`)
stores key `onboarding_completed` with value `'true'` in `flutter_secure_storage`,
memoised in `_cached`, behind its own **3-second** `_readTimeout`. Two details
that shaped it:

- The read is deadline-capped, not just try/caught, because the Android
  Keystore / EncryptedSharedPreferences channel can *block* rather than throw
  when its keyset is unreadable, and a try/catch cannot rescue that.
- It uses its **own** Android preferences file so the token store's `clearAll()`
  (fired on explicit sign-out) cannot wipe the flag — a returning signed-out
  student is not dragged back through onboarding. On iOS the keychain is app-wide,
  so a full sign-out there *does* re-show the tour, which is accepted.

`PreferencesPromptGate` (`lib/feature/profile/cubit/preferences_prompt_gate.dart`)
is a two-method `ChangeNotifier` (`request()` / `clear()`) around one bool. It is
**deliberately not persisted**: "it only lives for the session in which the
account was created — which is exactly 'once, after sign-up'. Logging in later
never re-triggers it." `request()` is called from `OtpVerificationCubit` the
moment a new account is authenticated; `clear()` from
`PreferencesScreen._finish()`, which both save and "Save & exit" call, after
which it `goNamed(AppRoutes.home)`.

In onboarding mode the preferences screen also makes the **system back gesture
act like "Save & exit"** (`onPopInvokedWithResult: (_, _) => _finish()`), and
shows a back arrow plus a `Save & exit` text action in the app bar. Without that
the gate would re-capture the user on the next redirect.

### 6.4 The observable launch matrix

| Stored state | What the user sees |
|---|---|
| First install, nothing stored | Splash (while the flag reads) → `/onboarding` |
| Tour done, no token | Splash → `/login` |
| Tour done, valid token | Splash → `/home`. The cubit emits `authenticated` with the *cached* user and `sync: refreshing` before `get-session` returns, so Home paints immediately. |
| Tour done, token present but rejected by `get-session` | Splash → `/home` briefly (line 4 trusts the token while `sessionResolved` is false) → the cubit resolves `unauthenticated` → the refresh listener re-runs the guard → `/login` |
| Guest from a previous run | Guest status is **in-memory only**; a relaunch is "tour done, no token" → `/login` |
| Storage wedged (Keystore hang) | Splash for ≤3 s, then treated as "tour not completed" → `/onboarding` |

**Web translation.** There is no splash screen on the web — there is a first
paint. Render the marketing landing page (or the app shell skeleton) immediately
and resolve the session in parallel; never show a full-screen spinner at `/`.
The one thing to keep is the *ordering guarantee*: do not render an
authenticated-only layout before the session check has answered, and do not
render a "signed out" header either — render a neutral one, then swap. The app's
equivalent of that neutral state is exactly why `AuthStatus.unknown` exists.

---

## 7. Guest mode across the shell

`AuthStatus` has four values (`lib/feature/auth/cubit/auth_state.dart`):
`unknown`, `authenticated`, `unauthenticated`, `guest`. `guest` is "a 'skipped
login' session: the user browses the app without an account (login is optional)",
entered from the Login screen's floating **"Skip"** pill via
`AuthCubit.continueAsGuest()`, which emits
`AuthState(status: guest, sync: idle)`.

What a guest gets:

| Surface | Guest experience |
|---|---|
| All five tabs | **Visible and tappable.** The nav pill is identical for everyone. |
| Home | Fully rendered. Welcome header reads `Welcome back` (no name). The **notification bell is absent entirely** (§13). |
| Explore | Fully rendered. |
| Search, course detail, instructor profile, `/advertisements/:id` | Fully rendered. |
| My Learning | `LoginRequiredView` — "Start learning" / "Log in to enroll in courses and track your progress here." |
| Wishlist | `LoginRequiredView` — "Save your favourites" / "Log in to add courses to your wishlist and pick up where you left off." |
| Profile | `LoginRequiredView` — "Your profile" / "Log in to manage your account, preferences and certificates." |
| Notifications | `LoginRequiredView` — "Stay in the loop" / "Log in to get course announcements, payment updates and Q&A replies." |
| My Transactions | `LoginRequiredView` — "Track your payments" / "Log in to see every order and its payment status." |
| Wishlist heart on a card | Tapping it calls `promptLogin(context, message: 'Log in to save courses')` — a snackbar, then Login after 1 s. |
| Enrol CTA on course detail | `promptLogin(context, message: 'Log in to enroll in this course')` |
| App-wide data fetches | `WishlistCubit.ensureLoaded()`, `NotificationCubit.ensureLoaded()` are **no-ops for guests** (each gates its call on the auth state). `HomeCubit` and `AdvertisementCubit` load normally — ads are public. |

A guest cannot be redirected anywhere except off `/` and `/onboarding`, and a
guest never sees the post-sign-up preferences prompt.

**Web translation.** This is the model to keep: a public site where the same
navigation is present for everyone and gated surfaces explain themselves with a
designed panel and a "Log in" button rather than a 401 or a bounce. The web adds
one case the app does not have — a **crawler**, which is a guest that never logs
in. Every gate must therefore render server-side without an error and without
leaking gated data, and gated routes must be `noindex` (§29.3).

---

## 8. The bottom navigation shell

One `StatefulShellRoute.indexedStack` with five `StatefulShellBranch`es, each
holding exactly one `GoRoute`, built by `MainNavigationScreen`.

### 8.1 The tabs

| Index | Route name | Path | Inactive icon | Active icon | Semantics label | Visible label |
|---|---|---|---|---|---|---|
| 0 | `home` | `/home` | `Icons.home_outlined` | `Icons.home_rounded` | `Home` | **none** |
| 1 | `explore` | `/explore` | `Icons.explore_outlined` | `Icons.explore_rounded` | `Explore` | **none** |
| 2 | `my-learning` | `/my-learning` | `Icons.play_circle_outline_rounded` | `Icons.play_circle_rounded` | `My Learning` | **none** |
| 3 | `wishlist` | `/wishlist` | `Icons.favorite_border_rounded` | `Icons.favorite_rounded` | `Wishlist` | **none** |
| 4 | `profile` | `/profile` | `Icons.account_circle_outlined` | `Icons.account_circle_rounded` | `Profile` | **none** |

The bar is **icon-only**; the labels exist solely as `Semantics(label:)` for
screen readers. There is **no badge on any tab** — the only count anywhere in the
shell is the unread badge on the Home header's notification bell (§13).

### 8.2 Selection

```dart
onSelect: (index) => navigationShell.goBranch(
  index,
  initialLocation: index == navigationShell.currentIndex,
)
```

`initialLocation: true` when the tapped tab is already active means **re-tapping
the current tab resets that branch to its root**, popping anything pushed inside
it. Tapping a different tab preserves that branch's stack.

### 8.3 State preservation

`indexedStack` keeps every branch's `Navigator` alive and mounted, so each tab
retains its scroll position, its form state and its pushed pages across
switching. Nothing is rebuilt on return.

On top of that, three cubits are provided **above** the branches so tabs share
data instead of refetching (`MainNavigationScreen.build`):

| Cubit | DI lifetime | Warmed with | Why it lives here |
|---|---|---|---|
| `WishlistCubit` | lazy singleton | `ensureLoaded()` | The heart state on every course card, everywhere in the app, comes from one store. No-op for guests. |
| `HomeCubit` | **lazy singleton** | `ensureLoaded()` | Home and Explore read the same dashboard payload — categories are fetched **once**. |
| `NotificationCubit` | lazy singleton | `ensureLoaded()` | Opens the notification session: first page, unread count, the SSE feed and this device's FCM registration. No-op for guests. |
| `AdvertisementCubit` | lazy singleton | `ensureLoaded()` (not provided to the tree) | The promo inventory warms here so ads are ready before Home asks. `AdvertisementStrip` binds to the singleton directly via its `bloc:` argument, so it needs no provider. |

**A trap the code calls out:** `MainNavigationScreen.build` re-runs on **every
router refresh** (any `AuthCubit` emission, any gate change). Therefore every
cubit here must be a singleton and every warm-up call must be idempotent — a
`registerFactory` cubit would restart its fetch on every refresh. `ensureLoaded`
exists precisely so the call is cheap to repeat; a plain `load()` here would
storm the API.

Also mounted at this level:

- `BlocListener<WishlistCubit, WishlistState>` with
  `listenWhen: previous.feedbackId != current.feedbackId` → shows
  `context.showSnackBar(state.feedback!, isError: true)`. Wishlist failures
  therefore surface as a snackbar **from anywhere in the shell**, including from a
  heart tapped on a course card three screens deep. (The `feedbackId` counter is
  what makes the same message fire twice in a row.)
- `_PushTapListener` (§20.5).
- `PopScope(canPop: false, …)` claiming the Android back gesture (§11.2).
- `Scaffold(extendBody: true, body: navigationShell, bottomNavigationBar: _FloatingNavBar(...))`.

### 8.4 Web translation

Two layouts, one route set, same five destinations in the same order.

**≥1024 px — a sticky header.** Left: the Course Fisher wordmark, linking `/`.
Then the primary nav: **Explore**, **My Learning**, **Wishlist**. A search field
(routing to `/search?q=…`) occupies the centre or sits right of the nav. Right:
the notification bell with its badge (§13), then an avatar menu containing the
Profile items (Edit profile, Learning preferences, My Transactions, Notification
settings, Become an instructor, Log out) — the Profile *tab* becomes a menu, not
a nav link, because a desktop header with five equal links plus an avatar reads
as two competing navigations. Mark the active destination with the brand pink and
`aria-current="page"`.

**<768 px — keep a bottom tab bar**, same five slots, same order, same icons.
Two changes for the web:

- **Add visible labels.** The app can afford icon-only because its users learn
  the bar over many sessions; a first-time web visitor cannot. Icon-only tabs
  also give you nothing to satisfy WCAG 2.5.3 (Label in Name) with.
- **Drop the glass lens** (§9). It is a touch-drag affordance with no mouse or
  keyboard equivalent, it needs `backdrop-filter` on a moving element, and the
  haptics that make it feel good do not exist. Keep the frosted pill and the
  filled-pink active icon; that is the recognisable part.

**State preservation.** The app's `indexedStack` behaviour has no free web
equivalent: a route change unmounts the previous view. Two things are worth
replicating, and only two — restore **scroll position** per destination
(`history.state`, or a scroll cache keyed by pathname), and keep the **shared
stores** (wishlist, notifications, dashboard) in app-level state so switching
destinations does not refetch. Do not attempt to keep five route trees mounted;
the cost is not worth it, and the app's reason (native tab expectations) does not
apply.

**Re-tap resets the tab.** Clicking the active nav item should scroll to top and
clear in-page filters — the web analogue of `initialLocation: true`.

---

## 9. The floating nav pill: geometry, motion, interaction

Reproduced in full because it is the app's most distinctive piece of chrome. If
the web build keeps a mobile tab bar, this is the target look
(`_FloatingNavBar`, `_NavItem`, `_GlassLens`, `_LensRimPainter`).

### 9.1 Geometry

| Property | Value |
|---|---|
| Wrapper | `SafeArea(top: false)` |
| Outer padding | `EdgeInsets.fromLTRB(20, 0, 20, 16)` — that is `spacingMd + spacingXs` on the sides, `spacingMd` at the bottom |
| Bar height | `60` |
| Inner padding | `6` on all sides (`spacingXs + 2`) — the icon row and lens track sit inside it |
| Corner radius | `100` (a stadium) |
| Fill | `colors.surface` at **α 0.82** |
| Backdrop | `ImageFilter.blur(sigmaX: 20, sigmaY: 20)` — the content scrolling behind is frosted |
| Border | `1 px`, `colors.outlineVariant` |
| Shadow | `colors.onSurface @ α0.12`, `blurRadius 28`, `offset (0, 10)` — drawn on a `DecoratedBox` **outside** the `ClipRRect` so it is not clipped away |
| Icon size | `25` |
| Active icon colour | `colors.primary` (brand pink) |
| Inactive icon colour | `colors.onSurfaceVariant` |
| Icon swap | `AnimatedSwitcher`, `200 ms`, in `Curves.easeOutBack`, out `Curves.easeIn`, fade + scale, keyed `ValueKey<bool>(selected)` |

The five slots are `Expanded` children of a `Row`, so each is one fifth of the
inner width.

### 9.2 The glass lens

A translucent capsule that **exists only while a finger is on the bar**. At rest
the bar is a plain frosted pill with one pink icon.

| Property | Value |
|---|---|
| Size | `70 × 60` — deliberately **wider than one slot**, so it overlaps its neighbours through the glass |
| Corner radius | `32` (set it to `30` for a full capsule) |
| Vertical overflow | `7 px` past the bar's top **and** bottom edges (`Positioned(top: -7, bottom: -7)`, `Stack(clipBehavior: Clip.none)`) |
| Appear / disappear | `AnimatedOpacity` `0 ↔ 1`, `180 ms`, `Curves.easeOut` |
| Travel | `AnimatedAlign`, `300 ms`, `Curves.easeOutCubic` — but `Duration.zero` **while dragging** so it tracks the finger exactly, and only animates the snap on release |
| Lift | `AnimatedScale` `1.0 → 1.15`, `220 ms`, `Curves.easeOutBack` |
| Refraction | `BackdropFilter(blur 2.5)` **only while lifted**; at rest the glass is perfectly clear and cheap |
| Sheen | `LinearGradient` topLeft→bottomRight, `rgba(255,255,255,0.40)` → `0.05` → `0.28` |
| Rim | stroke `2.2`, `MaskFilter.blur(normal, 1.2)`, `SweepGradient`: white α0.95 → `primary` α0.30 → white α0.70 → `Colors.lightBlueAccent` α0.30 → white α0.95 |
| Inner glow | stroke `5`, `MaskFilter.blur(normal, 4)`, white α0.30, on the rim rect deflated by `4` |
| Carried icon | the hovered tab's **filled** icon, size `25`, `colors.primary`, drawn **above** the blur so it stays crisp; the in-row copy is `Opacity(0)` (keeping its layout slot) |

### 9.3 Interaction

Picked up by **either** a horizontal drag or a long press; plain taps fall
through to the per-item detectors:

- `onHorizontalDragStart` / `onLongPressStart` → `HapticFeedback.lightImpact()`,
  then position the lens.
- `onHorizontalDragUpdate` / `onLongPressMoveUpdate` → map the finger's local `dx`
  to a continuous slot position:
  `pos = clamp((dx - 6) / ((width - 12) / 5) - 0.5, 0, 4)`. Each time
  `pos.round()` changes, `HapticFeedback.selectionClick()`.
- `onHorizontalDragEnd` / `onLongPressEnd` / `onHorizontalDragCancel` → snap to
  the nearest slot and `onSelect(target)` **only if it differs** from the current
  index.
- A plain tap on a slot → `HapticFeedback.selectionClick()` then `onSelect(index)`.

`MediaQuery.disableAnimations` (the OS reduce-motion setting) zeroes the opacity,
travel and lift durations.

**On the web:** none of this survives translation, and that is fine — see §8.4.

---

## 10. `BaseScaffoldWrapper` — the screen shell contract

Every screen in the app is wrapped in this (exceptions listed in §12.2). It is
the app's answer to "what does a page look like".

### 10.1 Parameters

| Parameter | Default | Effect |
|---|---|---|
| `body` | required | The page content. |
| `hPadding` | `16` (`AppSize.appSize16.w`) | **The app's single source of horizontal screen padding.** Applied as `Padding(EdgeInsets.symmetric(horizontal: …))` inside the `SafeArea`. Screens must never add their own left/right screen padding. |
| `appBar` | `null` | Passed straight to `Scaffold.appBar`. |
| `backgroundColor` | `colors.surface` | |
| `floatingActionButton` | **the customer-care button** | See §10.3 — omitting this does **not** mean "no FAB". |
| `bottomSheet`, `bottomNavigationBar`, `persistentButtons` | `null` | Passed through (`persistentButtons` → `persistentFooterButtons`). |
| `onPullToRefresh` | `null` | When non-null, the whole scaffold is wrapped in a `RefreshIndicator`. |
| `canPop` | `null` | Overrides the computed value (§11.1). |
| `onPopInvokedWithResult` | `null` | A custom back handler; its presence changes `canPop` (§11.1). |
| `extendBehindNavBar` | `false` | `SafeArea(bottom: !extendBehindNavBar)`. Tab roots set it `true` so content shows through around the floating pill; pushed routes leave it `false` so they keep the bottom safe area for CTAs. |
| `isScreenScrollable` | `false` | **Declared but never read. Inert.** |
| `bottompadding` | `null` | **Declared but never read. Inert.** |

Those last two are a real trap: several screens pass `isScreenScrollable: true`
and it does nothing. Do not build a web API that implies it works.

### 10.2 The `Scaffold` it produces

```
extendBody: true
resizeToAvoidBottomInset: true
backgroundColor: backgroundColor ?? colors.surface
body: SafeArea(
        bottom: !extendBehindNavBar,
        child: Padding(horizontal: hPadding ?? 16, child: body),
      )
```

`extendBehindNavBar: true` comes with an obligation the wrapper cannot enforce:
the screen's own scrollable must add `MediaQuery.paddingOf(context).bottom` to
its bottom padding so the last items can scroll clear of the floating pill.
Explore does exactly that (`padding: EdgeInsets.only(bottom: spacingMd + MediaQuery.paddingOf(context).bottom)`).

The five tab roots — Home, Explore, My Learning, Wishlist, Profile — are the only
screens passing `extendBehindNavBar: true`.

Two screens override `hPadding: 0` because their content is full-bleed rows:
the **notifications list** and the **transactions list**. Both then apply their
own padding per row.

### 10.3 The always-there floating button

```dart
floatingActionButton: floatingActionButton ?? Padding(
  padding: EdgeInsets.only(
    bottom: 0 + MediaQuery.of(context).padding.bottom,
    right: 10,
  ),
  child: const CustomerCareFab(),
)
```

So **every screen using the default gets the customer-care button** (§14). The
bottom offset is the device's bottom safe-area inset, not a fixed number, because
"a fixed offset alone lets the FAB touch the nav bar on devices with a taller
inset".

Only two screens replace it, and therefore have **no** customer-care button:

| Screen | Its FAB |
|---|---|
| `LearnScreen` (`/courses/:courseId/learn`) | `_LearnActionsFab` — the speed-dial to Forum and Chat |
| `ForumScreen` (`/courses/:courseId/forum`) | `FloatingActionButton.extended` — new thread |

### 10.4 Pull-to-refresh

`onPullToRefresh` wraps the scaffold in a `RefreshIndicator`. The 17 screens that
use it, and what a pull does:

| Screen | Pull triggers |
|---|---|
| Home | `Future.wait([HomeCubit.loadDashboard(), AdvertisementCubit.load()])` — a pull refreshes the **promo inventory** alongside the dashboard, because the ad cubit otherwise loads only once per session |
| Explore | `HomeCubit.loadDashboard()` (the same shared dataset) |
| Search | `SearchCubit.retry` |
| Instructor profile | `retry` |
| Course sections / section detail / lesson detail / reviews / announcements / resources | `retry` |
| Notifications | `NotificationCubit.refresh` |
| My Learning | `MyLearningCubit.load` |
| Profile | `ProfileCubit.load` |
| Wishlist | `WishlistCubit.load` |
| Transactions list | `refresh` |
| Transaction detail | `refresh` |
| Advertisement detail | `load(id)` |

**Empty and error states stay pullable.** `PremiumEmptyView` (and everything
built on it, including the login gate) wraps its content in `ScrollableStateBody`
(`lib/config/feature_custom_widgets/scrollable_state_body.dart`): a
`SingleChildScrollView` with `AlwaysScrollableScrollPhysics` and a
`ConstrainedBox(minHeight: constraints.maxHeight)` around a `Center`. Without it
"a non-scrolling body swallows the pull gesture entirely — meaning
pull-to-refresh silently stops working in exactly the states where a user reaches
for it." When the height is unbounded it degrades to a plain `Center` rather than
throwing on an infinite constraint.

**Web translation.** Replace the gesture with an explicit **Refresh** control in
each page's header (and keep the underlying `refresh()` calls identical). On
touch viewports, pull-to-refresh can be added, but it must not fight the
browser's own overscroll — and the `overscroll-behavior` / scroll-anchoring
interactions make it a per-page decision, not a global one. The non-negotiable
part is the *rule the app learned*: an empty or error state must still offer a
way to retry, because that is exactly when a user reaches for one.

### 10.5 Web translation of the wrapper

The wrapper's real contract is "one place owns the page frame". Build the same
thing:

- One layout component owns the header, the footer, the content gutters and the
  max content width. No page sets its own horizontal padding.
- The app's 16 px gutter is a 375 px-wide decision. On the web use a responsive
  gutter (16 / 24 / 32 at small / medium / large) plus a **max content width** —
  ~1200 px for mixed content, ~720 px for prose-heavy pages (course description,
  announcements). Do **not** scale spacing by viewport width the way ScreenUtil
  does: `.w`/`.h`/`.sp` divide by a 375 px baseline, so a 1440 px browser would
  render 16 px padding as 61 px and 25 px icons as 96 px.
- Keep the two full-bleed exceptions (notifications, orders) as full-width lists
  inside the container.

---

## 11. Back handling and the two-step exit

### 11.1 Per-screen (`BaseScaffoldWrapper`)

```dart
final isRoot = !context.canPop();
final hasCustomBackHandler = onPopInvokedWithResult != null;
final effectiveCanPop = canPop ?? (!isRoot && !hasCustomBackHandler);
```

`PopScope.onPopInvokedWithResult` then runs, in order:

1. `if (didPop) return;` — the pop already happened; nothing to do.
2. **Keyboard first.** If `MediaQuery.viewInsets.bottom > 0`, unfocus
   `FocusManager.instance.primaryFocus` and return. The first back press closes
   the keyboard and nothing else.
3. If there is a custom handler, call `onPopInvokedWithResult(false, result)`.
4. If `isRoot`, call `ExitConfirmation.handleBack(context)`.

The only custom handler in the app is the preferences screen's onboarding mode
(§6.3).

### 11.2 The shell claims the gesture

`MainNavigationScreen` wraps the shell in
`PopScope(canPop: false, onPopInvokedWithResult: … ExitConfirmation.handleBack)`.
The comment explains why it must be there even though tab screens have their own
handling:

> Android reads "does the app handle back?" off the *root* navigator's top route,
> and that route is this shell — the tab screens' own back handling lives one
> navigator deeper, where the platform can't see it. Without this the system takes
> the gesture for itself and closes the app before Flutter is ever asked.

The press still reaches the tab screen first (go_router pops the innermost
navigator first), so the shell's callback is the fallback for any tab not wrapped
in a `BaseScaffoldWrapper`. Two smoke tests pin this from both sides: with the
`PopScope` the framework reports `setFrameworkHandlesBack = true`; without it,
`false`.

### 11.3 `ExitConfirmation`

`lib/core/utils/exit_confirmation.dart`. Static state, `window = Duration(seconds: 2)`.

`handleBack(context)`:

1. `StatefulNavigationShell.maybeOf(context)`; if non-null and
   `currentIndex != 0` → `shell.goBranch(0)`, clear the armed timestamp, return
   `false`. **Back from any tab but Home walks to Home first**, "the way Android
   users expect", and only from Home does leaving the app come up at all.
2. If a press is armed and within 2 seconds → clear it, `SystemNavigator.pop()`,
   return `true`.
3. Otherwise arm it, show `context.showSnackBar('Press back again to exit', duration: window)`,
   return `false`.

The armed flag is **static rather than per-screen** on purpose: the tabs are an
`IndexedStack`, so "pressing back on Home and again on Home is the same gesture
repeated, whichever widget happens to receive it". The snackbar's duration is the
`window` itself — "the prompt lives exactly as long as the offer it describes".
`reset()` is `@visibleForTesting`.

Pinned by four tests: the shell claims the gesture; without it the platform is
told the opposite; back on another tab returns to Home without the snackbar and
without closing; back on Home warns then exits on the second press; and an
expired offer asks again rather than exiting.

### 11.4 Web translation

There is no "close the app", so **none of §11.3 transfers** — a browser Back
button leaving your site is normal and must not be intercepted. Three things do
transfer:

- **Close the overlay first.** Escape and Back should dismiss an open modal,
  sheet or dropdown before navigating. Push a history entry when opening a modal
  so Back closes it; that is the web analogue of step 2/3 above.
- **Guard unsaved work.** Where the app blocks a pop mid-operation (the logout
  dialog sets `canPop: !_signingOut`), the web should use a `beforeunload` /
  router-block prompt on forms with unsaved input and during an in-flight
  irreversible action.
- **Tab reset semantics.** Back from a deep page inside a section should land on
  that section's root, not jump across sections — achievable by pushing real
  history entries for in-section navigation.

---

## 12. App bars and screen chrome variants

### 12.1 The theme

`AppBarTheme` (`lib/config/theme/app_theme_layouts.dart`) — applied to all 31
`AppBar` instances:

| Property | Value |
|---|---|
| `elevation` | `0` |
| `scrolledUnderElevation` | `0` (no shadow or tint appears on scroll) |
| `backgroundColor` | `colorScheme.surface` |
| `surfaceTintColor` | `colorScheme.surface` |
| `foregroundColor` | `colorScheme.onSurface` |
| `centerTitle` | `false` (titles are left-aligned) |
| `iconTheme` | `colorScheme.onSurface` (the leading/back icon) |
| `actionsIconTheme` | `colorScheme.onSurfaceVariant` (**actions are one step quieter than the back arrow**) |
| `titleTextStyle` | `textTheme.titleLarge` + `onSurface` + `FontWeight.w700` |

### 12.2 The variants

| Variant | Used by | Shape |
|---|---|---|
| **No app bar** | All five tab roots | The header is part of the body — Home's welcome cluster, Explore's search entry, and so on. There is no back affordance because there is nothing to go back to. |
| **Title only** | Most pushed routes | `AppBar(title: Text('…'))`. Back arrow supplied by Flutter. |
| **Title + actions** | Notifications ("mark all read" action, gated on `hasUnread`/`isMarkingAll`), Preferences (onboarding mode: back arrow + `Save & exit`) | |
| **Custom collapsing header** | Course detail | A bespoke sliver header with translucent `_GlassButton` actions — receipt (`Icons.receipt_long_outlined`, signed-in only), share (`Icons.share_outlined`), and the wishlist heart. See `04`. |
| **Overlay chrome on black** | `VideoPlayerScreen` | `extendBodyBehindAppBar: true`, `AppBar(backgroundColor: Colors.black.withValues(alpha: 0.35), foregroundColor: Colors.white, elevation 0, scrolledUnderElevation 0, systemOverlayStyle: light)`, title `titleSmall` `w700` white. |
| **Browser chrome** | `WebViewScreen` | Close (`Icons.close_rounded`) as the leading, page title, "Open in browser" action, and a 3 px progress bar as `AppBar.bottom`. |
| **None at all** | `SplashScreen` | Plain `Scaffold`, no wrapper. |

`SplashScreen`, `WebViewScreen` and `VideoPlayerScreen` use a bare `Scaffold`
rather than `BaseScaffoldWrapper` — so none of them has screen padding or the
customer-care button, which is correct for all three.

### 12.3 Web translation

The app's chrome is a per-screen app bar; the web's is one persistent header
(§8.4) plus a per-page title block. Map it like this:

- **Tab roots** → the page's own `<h1>` block inside the content column; the
  header provides the navigation.
- **Pushed routes with a title** → a breadcrumb + `<h1>`. A back *button* is
  redundant on the web (the browser has one) except on flows where the user
  arrived by an action rather than a link — checkout steps, the OTP screen.
- **Actions** → keep them visually quieter than primary navigation, mirroring
  `actionsIconTheme` being `onSurfaceVariant`.
- **Course detail's collapsing header** → a hero block; do not try to
  sticky-collapse it. See `04`.

---

## 13. The notification bell and its badge

`NotificationBell` (`lib/feature/notification/presentation/widgets/notification_bell.dart`).

**It appears in exactly one place: the Home dashboard header** — the trailing
element of the welcome row, after the greeting and "Edit occupation and
interests" link (`home_dashboard_view.dart`). It is **not** on Explore, My
Learning, Wishlist or Profile, and there is no app bar to host it on those
screens.

### 13.1 Wiring

Both cubits are read **off the locator, not the widget tree** — deliberately, so
the widget is "droppable into any header without the host having to provide
anything", and because both are app-wide singletons anyway. Rebuilds are kept
narrow by two `buildWhen`s:

```
BlocBuilder<AuthCubit, AuthState>(bloc: locator<AuthCubit>(),
    buildWhen: (p, c) => p.isAuthenticated != c.isAuthenticated)
  → auth.isAuthenticated ? _Bell() : SizedBox.shrink()

_Bell: BlocBuilder<NotificationCubit, NotificationState>(bloc: locator<NotificationCubit>(),
    buildWhen: (p, c) => p.unreadCount != c.unreadCount)
```

So an SSE arrival bumps the badge and rebuilds nothing else. **Hidden entirely
for guests and signed-out users** — not disabled, not zeroed: absent.

### 13.2 Appearance

| Element | Spec |
|---|---|
| Button | `IconButton` with `backgroundColor: colors.surfaceContainerLow`, `shape: CircleBorder()` |
| Icon | `Icons.notifications_rounded` when `unread > 0`, else `Icons.notifications_none_rounded`; colour `colors.onSurface` |
| Badge position | `Stack(clipBehavior: Clip.none)`, `Positioned(top: -4, right: -6)` |
| Badge label | `'$unread'`, or **`'99+'`** once `unread > 99` ("so the badge can't outgrow the bell") |
| Badge box | `padding: h 5 / v 1`, `constraints: minWidth 18`, `alignment: center`, `color: colors.primary`, `borderRadius: 100`, `border: colors.surface @ 1.5` — the surface-coloured ring keeps the badge legible against the bell glyph it overlaps |
| Badge text | `labelSmall` + `onPrimary` + `w800` + `fontSize 10` + `height 1.3` |
| Semantics | `'Notifications'` when zero, `'Notifications, $unread unread'` otherwise; `button: true` |
| Tap | `context.pushNamed(AppRoutes.notifications)` → `/notifications`, pushed **on top of** whatever tab is showing (the route lives outside the shell) |

### 13.3 Web translation

Put the bell in the **persistent header**, not on one page — a web user expects
their inbox reachable from everywhere, and the app's placement is a consequence
of having no app bar on Home rather than a design intent. Keep everything else:
hide it for signed-out visitors, cap at `99+`, ring the badge in the surface
colour, and expose the same accessible name (`aria-label="Notifications, 3 unread"`,
plus `aria-live="polite"` on the count so a screen reader hears an arrival).
Route to `/notifications`.

---

## 14. The customer-care button and its sheet

`CustomerCareFab` (`lib/config/feature_custom_widgets/customer_care_fab.dart`).
Present on **every screen** that uses `BaseScaffoldWrapper` without overriding
`floatingActionButton` (§10.3) — including, notably, the login gates and every
error state.

### 14.1 The button

| Property | Value |
|---|---|
| Size | `52 × 52`, `BoxShape.circle` |
| Fill | `LinearGradient` topLeft→bottomRight: `colors.primary` → `Color.alphaBlend(black @ α0.18, colors.primary)` |
| Shadows | `primary @ α0.45, blur 20, spread 2, offset (0, 6)` **and** `primary @ α0.20, blur 36, spread 6, offset (0, 10)` |
| Glyph | `Icons.headset_mic_rounded`, white, `24` |
| Idle motion | `AnimationController(1600 ms)..repeat(reverse: true)`, `Tween(1.0 → 1.08)` on `Curves.easeInOut`, driving a `ScaleTransition` — it breathes continuously |
| Tap | `HapticFeedback.mediumImpact()` then the sheet |

Note: the pulse does **not** consult `MediaQuery.disableAnimations`, unlike
`FadeSlideIn` / `AnimatedContentSwitcher` / the nav lens. An always-animating
element is exactly what reduce-motion is for. **On the web, do not loop this
animation under `prefers-reduced-motion: reduce`** — and consider not looping it
at all, since a perpetually pulsing button in a browser tab reads as an ad.

### 14.2 The sheet

`showModalBottomSheet(backgroundColor: colorScheme.surface, shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))), isScrollControlled: true)`.

`_CareSheet`: `SafeArea(bottom: false)`, horizontal padding `24` (`spacingLg`),
`Column(mainAxisSize: min)`:

| Element | Spec |
|---|---|
| Top gap | `24` — **no drag handle is drawn here**; the theme's `showDragHandle: true` already draws one above this content, "and a second read as two" |
| Medallion | `56 × 56` circle, same primary gradient, shadow `primary @ α0.3, blur 16, offset (0, 6)`, `Icons.headset_mic_rounded` white `26` |
| Gap | `16` |
| Title | **`Customer Care`** — `titleLarge`, `w800`, `letterSpacing -0.4` |
| Gap | `6` |
| Subtitle | **`We're here to help you`** — `bodyMedium`, `onSurfaceVariant` |
| Gap | `24` |
| Tile 1 | `Icons.phone_in_talk_rounded`, label **`Call us`**, subtitle **`9705478100`**, gradient `#4CAF50 → #2E7D32` |
| Gap | `16` |
| Tile 2 | `Icons.chat_rounded`, label **`WhatsApp`**, subtitle **`9705478100`**, gradient `#25D366 → #128C7E` |
| Gap | `16` |
| Bottom clearance | `SizedBox(height: viewInsets.bottom + MediaQuery.padding.bottom + 10)` — keyboard inset + safe area + nav-pill clearance |

`_CareTile` anatomy: `Material` + `InkWell`, radius `16`; container
`colors.surfaceContainerLow`, radius `16`, border `colors.outlineVariant @ α0.5`
`1 px`, padding `h 16 / v 14`. Leading `48 × 48` gradient tile, radius `14`,
shadow `gradient.first @ α0.4, blur 12, offset (0, 4)`, icon white `22`. Then
`16`, then the label (`titleSmall` `w700`) over the subtitle (`bodySmall`
`onSurfaceVariant`) with a `2 px` gap. Trailing `32 × 32` circle,
`colors.surfaceContainerHigh`, `Icons.arrow_forward_ios_rounded`
`onSurfaceVariant` `14`. Tap fires `HapticFeedback.selectionClick()` first.

### 14.3 What the tiles do

Both pop the sheet **first**, then launch:

| Tile | Destination | Launch mode |
|---|---|---|
| Call us | `tel:9705478100` | `canLaunchUrl` then `launchUrl(uri)` — platform default |
| WhatsApp | `https://wa.me/9705478100` | `canLaunchUrl` then `launchUrl(uri, mode: LaunchMode.externalApplication)` |

**There is no email option.** The sheet has exactly two channels: phone and
WhatsApp. Do not invent a third for the web.

`_kPhoneNumber = '9705478100'` is a single private constant used for the `tel:`
URI, the `wa.me` URL, and both tiles' subtitle text.

**Two things to fix on the web, flagged rather than copied:**

1. `wa.me` requires a **full international number with country code and no
   leading zero or `+`**. `9705478100` is a local Nepali mobile number with no
   `977` prefix, so `https://wa.me/9705478100` will be interpreted as some other
   country's number rather than this one. The web build should use
   `https://wa.me/9779705478100` (and display `+977 9705478100`). Whether the
   app's link actually resolves on a real device is **UNVERIFIED** — it is not
   exercised by any test — but the `wa.me` format requirement is not in doubt.
2. Neither URI is normalised or validated at the call site; `canLaunchUrl`
   returning false simply means nothing happens, with **no error message to the
   user**. On the web, render the number as text next to the link so a failed
   handler still leaves something the visitor can use.

### 14.4 Web translation

A floating help button bottom-right on every page, opening a small dialog with
the same two channels. Render the number as a real `tel:` link and the WhatsApp
option as a normal link with `target="_blank" rel="noopener"`, and **show the
number as selectable text** — desktop browsers frequently have no `tel:` handler.
Keep the copy verbatim: **Customer Care**, **We're here to help you**,
**Call us**, **WhatsApp**.

---

## 15. Link-outs: become an instructor, delete account, external URLs

### 15.1 `openExternalUrl` — the one launcher

`lib/core/utils/url_launcher_util.dart`. Every outbound link in the app goes
through this:

```dart
Future<bool> openExternalUrl(String? rawUrl) async {
  final value = rawUrl?.trim() ?? '';
  if (value.isEmpty) return false;
  final normalized = value.contains('://') ? value : 'https://$value';
  final uri = Uri.tryParse(normalized);
  if (uri == null) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (e, s) {
    AppLogger.e('openExternalUrl failed for "$rawUrl"', error: e, stackTrace: s);
    return false;
  }
}
```

Rules, exactly:

- Trimmed; empty → `false`.
- **Scheme-less input is promoted to `https://`** (`example.com` →
  `https://example.com`). The test is a naive `contains('://')`.
- Unparseable → `false`.
- Always `LaunchMode.externalApplication` — leaves the app, never an in-app tab.
- Never throws; returns `false` so the caller can show a message.

**This helper does not whitelist schemes.** Anything already carrying `://`
(`intent://`, `ftp://`) is passed to the platform as-is. The *ad* link sanitiser
is a separate, stricter layer that runs before this one (see the advertisements
material in `03`): it promotes a bare hostname to `https://`, allows `data:` for
a creative only, and **drops** everything else without an `http`/`https` scheme —
relative paths, `javascript:`, `intent://`. Keep both layers on the web: a
permissive opener and a strict sanitiser on any URL that came from the backend.

Android needs a `<queries><intent><action VIEW/><data android:scheme="https"/></intent></queries>`
declaration in the manifest for this to work at all on API 30+; it is present.

### 15.2 Become an instructor

`openInstructorSignup(context)` (`lib/core/utils/instructor_signup.dart`):

```dart
final opened = await openExternalUrl(AppConstants.instructorSignupUrl);
if (!opened && context.mounted) {
  context.showSnackBar("Couldn't open the signup page", isError: true);
}
```

`AppConstants.instructorSignupUrl = 'https://dashboard.coursefisher.com/signup'`.

**Two entry points:**

| Where | Widget | Copy |
|---|---|---|
| Login screen, directly under the "Log in" button (`12.h` below it), above the "or continue with" divider | full-width `OutlinedButton.icon`, height `52.h`, icon `Icons.cast_for_education_outlined` size `20`, side `colors.outlineVariant` width `1.4`, radius `AppConstants.radius.r`, foreground `onSurface`, textStyle `titleSmall` `w700` | label **`Become an instructor`** |
| Profile → **Teaching** section | `ProfileMenuTile`, icon `Icons.cast_for_education_outlined` | title **`Become an instructor`**, subtitle **`Create courses and start earning`** |

**It deliberately opens the system browser, not the in-app WebView**, and the
reason is recorded at the call site:

> signup ends in an email verification link and, for Google signup, a
> Play-Services consent screen — both of which leave the WebView (or are refused
> by Google inside one), stranding the user on a dead page. The system browser
> also carries any dashboard session the user already has.

Note the doc comments on `AppConstants.instructorSignupUrl` and on
`_BecomeInstructorButton` both still say "in-app WebView" — **stale**; the code
path is external. That staleness is why `/webview` is now orphaned (§4).

**Web translation.** Trivial and better: a normal link to
`https://dashboard.coursefisher.com/signup` with `target="_blank" rel="noopener"`.
Keep both placements (a secondary CTA under the login form, and a Teaching row in
the account menu) and keep the copy verbatim. Google's embedded-webview refusal
does not apply, but the cross-domain session argument still does — do not proxy
or iframe the dashboard.

### 15.3 Delete account

`openDeleteAccount(context)` (`lib/core/utils/delete_account.dart`). Reached from
Profile → Account → Delete account.

**The dialog** — `showDialog` **directly**, not `CustomDialog.show`, because the
button callbacks need the *dialog's* context to pop; closing over the caller's
context pops go_router's page instead and throws "You have popped the last page
off of the stack".

| Field | Value |
|---|---|
| `icon` | `Icons.delete_forever_rounded` |
| `iconColor` | `colors.error` |
| `title` | **`Delete your account?`** |
| `description` | **`This permanently removes your account and personal data, including your enrolments, progress and certificates. It cannot be undone.`** then a blank line, then **`You'll finish on our website — we email you a confirmation link to prove it's really you.`** |
| `primaryButtonText` | **`Continue`** |
| `secondaryButtonText` | **`Cancel`** |

A barrier tap returns `null`, "which is a cancel like any other" — only an
explicit `true` proceeds.

**Then**, and only after the dialog has closed (so the browser hand-off never
races the pop), `openExternalUrl(AppConstants.deleteAccountUrl)` where
`deleteAccountUrl = 'https://dashboard.coursefisher.com/delete-account'`. On
failure: `context.showSnackBar("Couldn't open the deletion page", isError: true)`.

**Why it is not done in-app**, verbatim from the code:

- There is **no `DELETE /students/me`** — `docs/student_api.md` exposes only `GET`
  and `PATCH`.
- The web flow confirms ownership by emailing a link, "which is a stronger check
  than a bearer token on an already-unlocked phone".
- Apple guideline 5.1.1(v) requires the option to be initiated **inside the app**
  and, where it finishes on the web, to link "directly to the page where they can
  complete the process" — not a site root. Google additionally requires the same
  page to be reachable from a browser without the app installed, which it is.
  **That is why the constant must stay this exact URL.**
- "A logout that wipes local storage does not satisfy either: the account,
  enrolments, posts and reviews all survive it."
- The confirmation is not ceremony: "the tap leaves the app for a browser, and an
  unexplained hand-off to a page titled 'Delete my account' is alarming in a way
  that costs support tickets."

**Web translation.** The web *is* the destination, so the site should host the
real deletion flow (or link to the dashboard's). Keep the confirmation dialog and
its copy; drop the "You'll finish on our website" sentence if the flow completes
in place. Store-guideline wording does not bind the website, but the
email-confirmation step is a genuinely better ownership check than a session
cookie and should be kept. Pinned by `test/delete_account_test.dart`.

---

## 16. The in-app browser (`/webview`)

`WebViewScreen` (`lib/feature/webview/presentation/screens/web_view_screen.dart`).
Currently orphaned (§4) but fully built, and the guard exempts `/webview` in every
auth state.

### 16.1 Configuration

| Setting | Value / behaviour |
|---|---|
| URL normalisation | `widget.url.contains('://') ? url : 'https://$url'` |
| JavaScript | `JavaScriptMode.unrestricted` |
| Background | `Colors.white` |
| User agent | **the platform's native WebView UA, deliberately not spoofed** — "the site's backend validates request origin/UA, so a spoofed UA can trip a 403" |
| Console capture | `setOnConsoleMessage`: every `JavaScriptLogLevel.error` is stored as `_errorDetail` and logged `WebView console: …` — "the usual smoking gun for a blank SPA" |
| Load timeout | `30 seconds` (`_loadTimeout`), re-armed on every `onPageStarted` |

### 16.2 The load state machine

| Event | Effect |
|---|---|
| `onProgress(p)` | `_progress = p / 100` |
| `onPageStarted(url)` | record `_currentUrl = url`, re-arm the watchdog, `_loading = true`, `_hasError = false` |
| `onPageFinished` | cancel the watchdog, `_loading = false` |
| `onWebResourceError(e)` | log `WebView resource error [${e.errorCode}] mainFrame=${e.isForMainFrame}: ${e.description}`; **fail only if `e.isForMainFrame == true`**, with detail `'${description} (code ${errorCode})'` — "sub-resource errors (a font, an analytics beacon) shouldn't trip the error screen" |
| `onHttpError(e)` | log `WebView HTTP error: $status $uri`; **fail only if `status >= 400 && uri == _currentUrl`**. Android fires this for *every* resource, "a background API call returning 403 (e.g. an unauthenticated `get-session`) is normal and must NOT blank the page" |
| Watchdog fires while `_loading` | fail with `'Timed out after 30s'` |
| `_fail(detail)` | `_hasError = true`, `_loading = false`, `_errorDetail ??= detail` — **the first detail wins**, so a captured console error out-ranks the generic timeout string |
| `_reload()` | clear `_errorDetail`, `_hasError = false`, `_loading = true`, re-arm, `loadRequest(_url)` |

### 16.3 Chrome

Plain `Scaffold` (`backgroundColor: colors.surface`), so no screen padding and no
customer-care button.

| Element | Spec |
|---|---|
| Leading | `IconButton(Icons.close_rounded)` → `context.pop()` — a **close**, not a back arrow |
| Title | `widget.title ?? 'Course Fisher'`, `maxLines: 1`, `TextOverflow.ellipsis` |
| Action | `IconButton(Icons.open_in_new_rounded)`, tooltip **`Open in browser`** → `openExternalUrl(_url)` |
| `AppBar.bottom` | shown only while `_loading && !_hasError`: `PreferredSize(Size.fromHeight(3))` wrapping `LinearProgressIndicator(value: _progress == 0 ? null : _progress, minHeight: 3, backgroundColor: colors.outlineVariant @ α0.4)` — **indeterminate until the first progress event** |
| Body | `SafeArea(top: false)` containing `_WebViewError` or `WebViewWidget` |

`_WebViewError`, centred, padding `24`:

| Element | Spec |
|---|---|
| Icon | `Icons.wifi_off_rounded`, `56`, `onSurfaceVariant` |
| Gap | `16` |
| Title | **`Couldn't load the page`** — `titleLarge`, centred |
| Gap | `8` |
| Body | **`Check your connection and try again, or open it in your browser.`** — `bodyMedium`, `onSurfaceVariant`, centred |
| Detail (if any) | `labelSmall`, `onSurfaceVariant @ α0.7`, centred, `maxLines: 3`, ellipsis — "so a blank page is diagnosable from a screenshot" |
| Gap | `24` |
| Primary | `FilledButton.icon(Icons.refresh_rounded, 'Try again')` → `_reload()` |
| Gap | `8` |
| Secondary | `TextButton.icon(Icons.open_in_new_rounded, 'Open in browser')` → `openExternalUrl(_url)` |

### 16.4 Web translation

**Drop the route and the screen.** Replace every would-be webview destination
with a plain link. The only piece worth carrying over is the *error copy and the
escape hatch pattern*: when an embedded third-party thing fails, offer "Try
again" plus a direct link, and show the technical detail small — that turns a
support screenshot into a diagnosis.

---

## 17. The video player (`/video`)

Global-behaviour view only; lecture playback itself is specified in `06`.

### 17.1 The dispatcher

`openVideoPlayer(context, url:, title:)`
(`lib/feature/webview/presentation/screens/video_player_screen.dart`) — "safe to
call with whatever `videoUrl` the backend sent":

| URL kind | Behaviour |
|---|---|
| YouTube (`isYouTubeLink`) | push `/video` with `VideoPlayerArgs`; in-app IFrame player |
| Google Drive (`isDriveLink`) | push `/video`; WebView of the Drive `/preview` URL |
| anything else | `openExternalUrl(url)`; on failure `context.showSnackBar("Couldn't open this video", isError: true)` — **no route is pushed** |

### 17.2 The screen

`AnnotatedRegion<SystemUiOverlayStyle>(SystemUiOverlayStyle.light, transparent
status bar, light icons)` over a black `Scaffold` with
`extendBodyBehindAppBar: true`.

| Element | Spec |
|---|---|
| App bar | `Colors.black @ α0.35`, `elevation 0`, `scrolledUnderElevation 0`, `foregroundColor: Colors.white` |
| Leading | `IconButton(Icons.close_rounded)`, tooltip **`Close`** → `context.pop()` |
| Title | `widget.title`, `titleSmall` + white + `w700`, `maxLines 1`, ellipsis |
| Action | `IconButton(Icons.open_in_new_rounded)`, tooltip **`Open in YouTube`** (YouTube) or **`Open in Google Drive`** (Drive) → `openExternalUrl(widget.url)` |
| Drive progress | while the Drive WebView loads: `PreferredSize(3)` + `LinearProgressIndicator(value: progress == 0 ? null : progress, minHeight 3, backgroundColor: Colors.white12, color: Colors.white)` |
| YouTube body | `YoutubePlayer(aspectRatio: 16 / 9)`; controller `autoPlay: true`, `showControls: true`, `showFullscreenButton: true`, **`strictRelatedVideos: true`** ("keep recommendations tied to this channel rather than the open web"), `enableCaption: false` |
| Drive body | `SafeArea(top: false)` + `WebViewWidget` (JS unrestricted, black background) |
| Fallback | `_PlayerError`: `Icons.videocam_off_rounded` `48` `white70`; **`This video couldn't be played here`** (`titleSmall`, white, centred); `FilledButton.icon(Icons.open_in_new_rounded, 'Open externally')` |

**The route is guest-accessible by design** — one of only two paths the redirect
guard exempts in every auth state, "free-preview lectures must play for guests
too".

### 17.3 Web translation

Play inline or in a modal; do not create a route that accepts a media URL. Keep
the behavioural rules: YouTube embedded with related videos restricted to the
channel, Drive via its `/preview` embed, anything else opened in a new tab with a
failure message, and a visible "Open in YouTube / Open in Google Drive" escape
hatch. Free previews stay playable for signed-out visitors.

---

## 18. Global feedback: snackbars, dialogs, gates, empty and error states

### 18.1 Snackbars — the primary API

`context.showSnackBar` (`lib/core/extensions/context_extension.dart`):

```dart
void showSnackBar(String message, {bool isError = false, Duration? duration}) {
  ScaffoldMessenger.of(this)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      backgroundColor: isError ? colors.error : null,   // null = theme default
      behavior: SnackBarBehavior.floating,
      duration: duration ?? const Duration(seconds: 4),
    ));
}
```

- Always **floating**, always **replaces** any snackbar already showing.
- Default duration **4 s**; the exit prompt overrides it to 2 s to match its
  offer window.
- `isError: true` paints the background `colorScheme.error`. There is no success
  variant, no icon, no action button.

`context.showSnackBarThen(message, {required action, isError, delay = 1s})` —
shows the snackbar, waits, then runs `action` **only if still mounted**. Its
docstring is the rule: "Use this instead of firing a snackbar and navigating in
the same frame — otherwise the snackbar is lost behind the new screen." Used by
`promptLogin`.

`context.showFailureSnackBar(failure)` → `showSnackBar(failure.displayMessage, isError: true)`.

### 18.2 The legacy snackbar with an action

`showCustomSnackbar(...)` (`lib/config/feature_custom_widgets/custom_show_snackbar.dart`)
is a **second, different** implementation, and it is the only way to get an action
button. Four live call sites, all in checkout:

| Property | Value |
|---|---|
| Shape | `RoundedRectangleBorder(radius: borderRadius ?? 4)` |
| Background | `backgroundColor ?? colors.onSurface` |
| Behaviour | `SnackBarBehavior.floating` |
| Duration | `3 s` default |
| Body | `Row`: `Expanded(Text(messageTitle, style: bodyMedium + (textColor ?? onInverseSurface) + w600))`, then an optional `TextButton(trailingLabel, style: labelLarge + (trailingColor ?? inversePrimary) + w600)` |
| Dismiss existing | `removeCurrentSnackBar()` (immediate, no exit animation) |

Call sites (course detail and the learn screen, `_onCheckoutChanged`):

| Checkout status | Message | Action |
|---|---|---|
| `paymentPending` | `checkout.message ?? 'Payment is still processing.'` | **`Check again`** → `CheckoutCubit.confirmPayment()` |
| `paymentFailed` | `checkout.message ?? 'Payment failed.'` | **`Retry`** → `CheckoutCubit.retryPayment()` |

**Both of these belong to the app's eSewa checkout, and the website has no use
for either.** They drive the gateway status poll and the `initiate` retry, and
the website ships manual bank-QR checkout — where there is nothing to poll and a
rejected order is retried with a fresh `POST /enrollments/intent`. The manual
flow's own messages are plain, action-less confirmations
(`Payment proof submitted! An admin will review it shortly.`) plus an inline
"under review" state on the order page. So the web needs **one** snackbar
implementation with an optional action, not because checkout demands it, but for
the other cases listed in §18.1 — and the checkout rows above should not be
translated. See `05-enrollment-payments-transactions-refunds.md` (Enrolment &
Payments) §7 and §19.6.

(Note: the repo's `CLAUDE.md` lists `custom_show_snackbar` as if it *were*
`context.showSnackBar`. They are two separate implementations with different
colours, radii and durations. Verified in the source.)

### 18.3 Failure presentation

`Failure` (`lib/core/error/failure.dart`) is a sealed union; `FailureX`
(`lib/core/extensions/failure_extension.dart`) maps each variant to an icon and a
title, and `displayMessage` supplies the body. A backend-supplied `message`
always overrides the default (and `ServerFailure` has **no** default — it renders
the server's string as-is).

| Variant | Icon | Title | Default `displayMessage` |
|---|---|---|---|
| `NetworkFailure` | `wifi_off_rounded` | `No connection` | `No internet connection. Please check your network.` |
| `TimeoutFailure` | `timer_off_rounded` | `Timed out` | `The request timed out. Please try again.` |
| `UnauthorizedFailure` | `lock_outline_rounded` | `Session expired` | `Your session has expired. Please sign in again.` |
| `NotFoundFailure` | `search_off_rounded` | `Not found` | `We couldn't find what you were looking for.` |
| `ValidationFailure` | `rule_rounded` | `Check your input` | `Please correct the highlighted fields.` |
| `CacheFailure` | `sd_card_alert_outlined` | `Storage error` | `Couldn't read locally stored data.` |
| `CancelledFailure` | `cancel_outlined` | `Cancelled` | `Request cancelled.` |
| `ServerFailure` | `error_outline_rounded` | `Server error` | (the server's `message`, no fallback) |
| `UnknownFailure` | `error_outline_rounded` | `Something went wrong` | `Something went wrong. Please try again.` |

`context.showFailureDialog(failure)` renders a plain `AlertDialog`:
`icon: Icon(failure.icon, color: colors.error)`, `title: Text(failure.title)`,
`content: Text(failure.displayMessage)`, one `TextButton('OK')` that pops.

`failure.errorFor(field)` returns the first validation error for a named field —
built for `InputDecoration(errorText: …)`. `failure.isRetryable` is true for
network, timeout, unknown, and `ServerFailure` with `statusCode >= 500`; use it
to decide whether to offer a retry.

### 18.4 The login gate

`LoginRequiredView` (`lib/config/feature_custom_widgets/login_required.dart`):

```dart
LoginRequiredView({
  String title = 'Sign in to continue',
  required String message,
  IconData icon = Icons.lock_outline_rounded,
})
```

It renders a `PremiumEmptyView` with `actionLabel: 'Log in'` and
`onAction: () => context.goNamed(AppRoutes.login)`.

**`go`, not `push`, and this is load-bearing:**

> the auth flow is redirect-driven. Pushing login onto the shell leaves it
> stranded on top after sign-in (the guard swaps the underlying route to /home but
> can't pop an imperative page). Replacing the stack lets the redirect cleanly
> move login → home on success.

The web equivalent is `replace`, not `push` — a signed-in user must not be able
to press Back into the login form.

All five instances, with their exact copy:

| Screen | `icon` | `title` | `message` |
|---|---|---|---|
| My Learning | `school_outlined` | `Start learning` | `Log in to enroll in courses and track your progress here.` |
| Wishlist | `favorite_border_rounded` | `Save your favourites` | `Log in to add courses to your wishlist and pick up where you left off.` |
| Profile | `person_outline_rounded` | `Your profile` | `Log in to manage your account, preferences and certificates.` |
| Notifications | `notifications_none_rounded` | `Stay in the loop` | `Log in to get course announcements, payment updates and Q&A replies.` |
| My Transactions | `receipt_long_outlined` | `Track your payments` | `Log in to see every order and its payment status.` |

The three tab gates use `BaseScaffoldWrapper(extendBehindNavBar: true, body: LoginRequiredView(...))`
with **no app bar**; Notifications and Transactions keep their app bar
(`AppBar(title: Text('Notifications'))` / `Text('My Transactions')`) above the
gate.

`promptLogin(context, {String message = 'Log in to continue'})` — for gated
*actions* rather than gated screens: `showSnackBarThen(message, action: () => context.goNamed(AppRoutes.login))`,
i.e. a snackbar, a 1-second beat, then Login. Two call sites: the enrol CTA on
course detail (`'Log in to enroll in this course'`) and the wishlist heart
(`'Log in to save courses'`).

### 18.5 `PremiumEmptyView`

The base for every empty state and the login gate
(`lib/config/feature_custom_widgets/premium_empty_view.dart`). Wrapped in
`ScrollableStateBody` (§10.4), padding `32` (`spacingXl`),
`Column(mainAxisSize: min)`:

| Element | Spec |
|---|---|
| Medallion | `96 × 96` circle, `LinearGradient` topLeft→bottomRight `primary @ α0.18` → `primary @ α0.06` |
| Glyph | the given icon, `44`, `colors.primary` |
| Gap | `24` |
| Title | `titleMedium`, `w800`, centred |
| Gap (if message) | `8` |
| Message | `bodyMedium`, `onSurfaceVariant`, centred |
| Gap (if action) | `24` |
| Action | `FilledButton(actionLabel)` |

Siblings (`AppErrorView`, `SectionErrorView`) are specified where they are used;
the division of labour is: a full-screen failure gets `AppErrorView` + retry, a
single section that failed inside an otherwise-good screen gets `SectionErrorView`
+ its own retry, and **an advertisement strip that fails gets nothing at all** —
no skeleton, no retry, no error. "A missing course rail is the user's problem; a
missing ad is only the advertiser's."

### 18.6 Dialogs

`CustomDialog` (`lib/config/feature_custom_widgets/custom_dialog.dart`) — the
standard two-button confirm:

| Element | Spec |
|---|---|
| Shell | `Dialog`, `borderRadius: AppConstants.radius * 1.5` = **6**, `elevation 0`, `backgroundColor: colorScheme.surface`, padding `24` |
| Icon (optional) | circle tinted `(iconColor ?? primary) @ α0.1`, padding `16`, glyph `32` |
| Gap | `16` |
| Title | `headlineSmall`, bold, `onSurface`, centred |
| Gap | `8` |
| Description | `bodyMedium`, `onSurfaceVariant`, centred |
| `customContent` (optional) | after a `16` gap |
| Gap | `32` |
| Buttons | `Row`: `Expanded(CustomButton.outlined(secondary))` + `16` + `Expanded(CustomButton(primary))`. The secondary defaults to `Navigator.pop()` when no callback is given. |

`CustomDialog.show<T>(...)` is the convenience entry (`barrierDismissible: true`
by default) — **but use `showDialog` directly when the button callbacks must pop
the dialog**, as `openDeleteAccount` does (§15.3).

**The logout dialog** (`showLogoutConfirmation` in `profile_screen.dart`) is a
plain `AlertDialog`, not `CustomDialog`, because it has a busy state:

| Element | Spec |
|---|---|
| `PopScope` | `canPop: !_signingOut` — mid-sign-out this also blocks the barrier tap and the system back gesture, not just Cancel |
| Title | **`Log out?`** |
| Content | **`You can sign back in anytime.`**, or **`Signing you out of this device…`** while busy |
| Actions | `IntrinsicHeight(Row(crossAxisAlignment: stretch))` of `Expanded(TextButton('Cancel'))` + `16` + `Expanded(FilledButton('Log out'))` |
| Busy button | a `20 × 20` `CircularProgressIndicator(strokeWidth: 2.2, color: onPrimary)` replaces the label; `disabledBackgroundColor: primary @ α0.7`, `disabledForegroundColor: onPrimary` — "Disabled-while-busy would otherwise grey the button out, which reads as 'broken' rather than 'working'" |
| Teardown | `onConfirm` failures are logged (`Sign-out failed: …`, name `AUTH`), never rethrown; the dialog closes in a `finally` "even if the teardown threw: a dialog stranded over the login screen would be the worse failure" |

The `IntrinsicHeight` + `Expanded` construction is not decoration: the theme gives
`FilledButton` an infinite *minimum width* (`Size.fromHeight`), which an
`AlertDialog`'s `OverflowBar` can never fit alongside anything, so left alone it
stacks the buttons vertically. Pinned by `test/logout_dialog_test.dart`.

### 18.7 Loading overlays

There is **no global loading overlay and no route-level blocking spinner**.
Loading is always local:

- Screen-level: `AnimatedContentSwitcher` swaps a skeleton (`ShimmerBox`-built,
  mirroring the real layout) for the content, each state carrying a distinct
  `ValueKey`.
- Button-level: `CustomButton(isLoading: true)` and the logout dialog's spinner.
- Chrome-level: the 3 px `LinearProgressIndicator` under the WebView / video app
  bars.
- Launch-level: the splash screen's 24 px spinner — the one full-screen spinner
  in the app.

**Web translation.** Same discipline: skeletons that mirror the final layout
(they prevent the layout shift that a spinner guarantees), in-button spinners for
actions, a thin top progress bar for route transitions. No modal "please wait"
overlay.

### 18.8 Web translation of the feedback vocabulary

| App mechanism | Web |
|---|---|
| `context.showSnackBar(msg)` | A toast, bottom-centre on mobile / bottom-right on desktop, auto-dismissing after **4 s**, replacing any visible toast, in an `aria-live="polite"` region |
| `context.showSnackBar(msg, isError: true)` | The same toast on the error colour, `role="alert"` / `aria-live="assertive"` |
| `showCustomSnackbar(..., trailingLabel:)` | A toast with one action button; **do not auto-dismiss in under 5 s** when it carries an action — a 3 s window is not enough to read and click. Prefer an inline banner for `paymentPending` / `paymentFailed`, which is a state the user needs to keep seeing. |
| `showSnackBarThen(msg, action:)` | Show the toast, then navigate after ~1 s. Or better on the web: navigate immediately and carry the message to the destination (toasts survive a route change in the browser; a `SnackBar` does not survive a Flutter route push) |
| `showFailureDialog` | A modal alert with the same icon / title / message / **OK** |
| `LoginRequiredView` | A centred panel inside the page layout with the same icon, title, message and a **Log in** button that does a *replace* navigation and carries a `?next=` return path (an improvement the app lacks — after signing in it always lands on Home) |
| `PremiumEmptyView` | The same medallion + title + message + optional CTA |

---

## 19. The app-version footer and the version string

### 19.1 How the string is built

`AppInfo` (`lib/core/utils/app_info.dart`):

```dart
static Future<AppInfo> load() async {
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.isNotEmpty) {
      return AppInfo(version: info.version, buildNumber: info.buildNumber);
    }
  } catch (_) { /* MissingPluginException in tests, or a platform quirk */ }
  return AppInfo.fallback;
}

static AppInfo get fallback {
  final parts = AppConstants.appVersion.split('+');   // '1.0.2+7'
  return AppInfo(version: parts.first,
                 buildNumber: parts.length > 1 ? parts[1] : '');
}
```

Two derived strings:

| Getter | Rule | Today |
|---|---|---|
| `versionWithBuild` | `buildNumber.isEmpty ? version : '$version ($buildNumber)'` | `1.0.2 (7)` |
| `pubspecVersion` | `buildNumber.isEmpty ? version : '$version+$buildNumber'` | `1.0.2+7` |

`AppConstants.appVersion = '1.0.2+7'` is a **fallback only** — the version users
see comes from the platform package. It is registered once as a locator
singleton in `setupLocator` (loaded in `main` before `runApp`), so every consumer
reads `locator<AppInfo>()` with no async.

`test/app_version_test.dart` is the link that keeps the fallback honest: it reads
`pubspec.yaml`, finds the line starting `version:`, and asserts
`AppConstants.appVersion` equals it, failing with

> pubspec.yaml says "X" but AppConstants.appVersion says "Y". Bump both, or the
> app will show the wrong version to users and in crash reports.

A second test asserts the round-trip: `'${info.version}+${info.buildNumber}' == AppConstants.appVersion`,
`info.pubspecVersion == AppConstants.appVersion`, and
`info.versionWithBuild == '${info.version} (${info.buildNumber})'`.

### 19.2 Where it is shown

**Two places, both on Profile.**

`AppVersionFooter` (`lib/feature/profile/presentation/widgets/app_version_footer.dart`)
— the last item in the Profile list, a tappable centred block:

| Element | Spec |
|---|---|
| Tap target | `InkWell`, radius `AppConstants.radius + 4` = `8`, padding `h 24 / v 16` |
| Icon | `_AppIcon(size: 44)` — a white rounded square, radius `size * 0.22`, border `outlineVariant @ α0.6`, containing `AppAssets.appIcon` at `BoxFit.cover`, decoded at `size × devicePixelRatio` (the source is 1024²), with an `errorBuilder` falling back to `Icons.school_rounded` at `size * 0.55` in `primary` |
| Gap | `10` (`spacingSm + 2`) |
| Name | `'Course Fisher'`, `labelLarge`, `w700`, `onSurface` |
| Gap | `2` |
| Version | `'Version 1.0.2 (7)'`, `labelSmall`, `onSurfaceVariant`, **`FontFeature.tabularFigures()`** so the digits do not jitter |
| Tap | `showAboutDialog(applicationName: 'Course Fisher', applicationVersion: 'Version 1.0.2 (7)', applicationIcon: _AppIcon(size: 36))` |

**Profile → Settings → About** — a `ProfileMenuTile`, icon
`Icons.info_outline_rounded`, title **`About`**, subtitle
**`Version 1.0.2 (7)`**, tapping which opens the same `showAboutDialog` (without
the icon argument).

### 19.3 Web translation

Put the version in the site footer and — more usefully — in an `X-App-Version`
request header or a build meta tag so support can read it from a HAR. Keep the
`major.minor.patch (build)` format so app and web reports are comparable, keep
tabular figures, and keep a single source of truth with a test that fails when it
drifts from the package manifest. That test is worth copying verbatim in spirit:
a hand-maintained version constant silently goes stale on the first release
nobody thinks about.

---

## 20. Deep linking and where a push tap lands

### 20.1 The URL scheme

| Fact | Value |
|---|---|
| Canonical scheme | **`linkingdreams`** — no underscore |
| Also accepted when parsing | `linking_dreams` (legacy; the docs spelled it both ways) |
| Registered on iOS | `linkingdreams` **only** (`ios/Runner/Info.plist` → `CFBundleURLTypes` → `CFBundleURLSchemes`). App Store Connect rejects an upload whose scheme carries an underscore (RFC 1738). |
| Registered on Android | **both** (`AndroidManifest.xml` VIEW intent-filter with `BROWSABLE`), "to keep links the backend already minted working" |
| Example | `linkingdreams://module/88?courseId=12` |

### 20.2 Flutter's own deep-link handling is turned OFF, deliberately

`AndroidManifest.xml` sets `flutter_deeplinking_enabled = false` **explicitly**,
"so the framework default can't change it under us". The reason:

> It would feed an incoming `linkingdreams://` intent to go_router as an initial
> route, but it forwards only the path and query — and in a custom-scheme URL the
> target type lives in the *authority* (`linkingdreams://module/88` → host
> `module`), so go_router would receive `/88` and land on the error screen.

The OS still launches the app via the VIEW filter; **routing is done by
`NotificationDeepLink`**, not by the router's URL parser. A web build has no
equivalent problem — its URLs *are* paths — but the lesson transfers: do not
hand a custom-scheme URL to a path router.

### 20.3 What is *not* configured

- **No App Links / Universal Links.** There is no `autoVerify` `https` intent
  filter on Android and no `com.apple.developer.associated-domains` entitlement
  in `ios/Runner/Runner.entitlements` (which contains only
  `com.apple.developer.applesignin` and `aps-environment`). So
  `https://coursefisher.com/courses/12` **does not open the app** — it opens a
  browser.
- Consequence for the web build: **the website is the only thing that can honour
  a shared `https` course link today.** That is an argument for getting the URL
  structure in §2 right, and for adding App Links / Universal Links later so the
  same URL can hand off to the app. See §29.4.
- Also present in the manifest: a `FLUTTER_NOTIFICATION_CLICK` intent-filter, so
  `firebase_messaging` can route a notification **tap** into Dart
  (`onMessageOpenedApp` / `getInitialMessage`) rather than just opening Home.
  Push taps do **not** travel through the URL scheme — FCM hands `data.deepLink`
  straight to Dart.

### 20.4 The target → route map

`NotificationDeepLink` (`lib/feature/notification/presentation/notification_deep_link.dart`)
is "the **only** place the app decides where a notification goes", and it
switches on **`target.type`** — never on the notification's own `type` or
`relatedId`, because the backend already owns that mapping and it is not
guessable (`quiz_passed` lands on a course; `transaction_initiated` lands on a
transaction).

Navigation goes through `AppRouter.router` directly, not a `BuildContext`, so the
same call works from a widget tap *and* from a push tap that arrives before any
notification screen is mounted.

| `target.type` | Destination | Fallback when it cannot resolve |
|---|---|---|
| `course` | `course-detail`, `id = target.id ?? target.courseId` | `null` (no navigation) if both are null |
| `module` | `learn`, `courseId`, plus `?moduleId=target.id` when present | `null` if `courseId` is null |
| `assignment` | `learn`, `courseId` | `null` if `courseId` is null |
| `lesson` | `learn`, `courseId` — a lesson target carries no section id and `lesson-detail` needs one, so the player is as close as the app can get | `null` if `courseId` is null |
| `forum_thread` | `forum-thread`, `id` | the course (`course-detail` with `courseId`) when `id` is null |
| `profile` | `profile` — **as a tab (`go`, not `push`)**; needs no id | — |
| `qa_question` | the course (no Q&A screen exists yet) | `null` if no `courseId` |
| `certificate` | the course, else the **`my-learning` tab** | — |
| `transaction` | `transaction-detail`, `id` = the order id | the course when `id` is null |
| `unknown` | the course | `null` if no `courseId` |

Tab destinations are navigated with `goNamed`; everything else with `pushNamed`.
"Pushing one would stack a second copy of the whole shell on top of itself."

**The single type-driven override** — `transaction_completed`
(`_paymentDestination`). Its server target is the *course* by contract, but "your
payment went through" is a receipt, and the receipt screen is where a student
looks for it. The order id is **not in the payload** (`relatedId` is documented as
display-only and has been seen carrying the course id), so:

| Condition | Destination |
|---|---|
| `relatedId` absent, **or** equal to the course id | `transaction-for-course` with `courseId` — the screen finds the order |
| `relatedId` present and **different** from the course id | `transaction-detail` with `id = relatedId` **and** `?courseId=<course>` as the cross-check that catches it being something else entirely |

Either way the destination exists before the tap, so navigation stays synchronous
and the screen owns its loading and error states. If no order can be found the
screen offers the course — "so this can degrade, but not dead-end".

`canOpen(target)` and `openTarget(target)` are answered by the same `_resolve`,
"so the chevron on a list row can never promise a destination the tap won't
deliver". `describe(target, …)` returns a plain-English account of where a target
goes **or why it goes nowhere**, written for a long-press debug inspector and
phrased so it can be pasted straight to whoever owns the API — for example:

> `Cannot open: a "module" target needs a courseId. Those screens only exist
> inside a course, so there is nowhere to navigate. The API should append
> "?courseId=" to this deep link.`

`currentLocation` reads
`AppRouter.router.routerDelegate.currentConfiguration.uri.path` — **not**
`GoRouterState.of(context)`, because that gives the match for the *calling*
subtree, so asking from inside the tab shell reports the shell's branch even when
a top-level route is stacked on top of it.

### 20.5 Where a push tap lands

`_PushTapListener` lives **inside** `MainNavigationScreen`, so it is mounted for
the whole signed-in session. It covers all three delivery states:

| State | Path |
|---|---|
| Foreground tap | `NotificationCubit.onPushOpened` stream → `_handle` |
| Background tap | same stream |
| Tap that launched the app from **terminated** | parked on the cubit; drained in `initState` via `takePendingPushOpen()`, then handled in a **`addPostFrameCallback`** — "on a cold start the router is still settling its redirect, and pushing a route into that races the guard" |

`_handle(message)`:

1. `if (!mounted) return;`
2. `if (NotificationDeepLink.openPush(message.data)) return;` — resolved and
   navigated.
3. Otherwise, if `NotificationDeepLink.currentLocation == '/notifications'`,
   do nothing (the list is already on screen).
4. Otherwise `context.pushNamed(AppRoutes.notifications)`.

So a push with no usable destination lands on the **inbox**, which the cubit has
already re-fetched by the time this fires. And because the listener is inside the
shell, a tap can only be honoured once the user is *in* a tab — which the redirect
guard has by then guaranteed.

`NotificationDeepLink.openPush(data)` builds the target from the FCM `data` block
(`targetType`, `targetId`, `courseId`, `deepLink`), reads
`type = NotificationType.fromWire(data['type'])` and
`relatedId = int.tryParse(data['relatedId'])`, and logs the block verbatim first —
"a field the backend renamed, or an id that arrived as something other than a
string, shows up here and nowhere else". Every entry point returns a bool; `false`
means "fall back to the list".

### 20.6 Web translation

The web has no push-tap problem; it has a **link-arrival** problem, which is the
same shape:

- Build one `resolveDestination(target)` function mirroring §20.4 exactly, used
  by both the notification list's row links and by any `/n/:id` redirect
  endpoint. One mapping, two callers — never two copies.
- Notification rows should render as real `<a href>`s pointing at the resolved
  destination, so middle-click, copy-link and "open in new tab" all work. Only
  show the chevron / make the row clickable when the destination resolves — the
  app's `canOpen`/`openTarget` symmetry.
- A target with no destination should go to `/notifications`.
- **Browser Web Push** is worth considering later and is out of scope here; if
  added, the `data` block and the mapping above are reusable as-is.
- If the backend ever mints `https://` deep links instead of
  `linkingdreams://`, they should land on the URLs in §2 and the scheme becomes
  a legacy compatibility layer.

---

## 21. The route observer

`AppRouter.routeObserver` is a shared `RouteObserver<ModalRoute<void>>` registered
in `GoRouter(observers: [...])`, "so screens can react to being covered/revealed
by another route". In debug, `DebugTools.routeObserver` is added alongside it when
the debug deck is enabled.

**One consumer today:** `ChatScreen` mixes in `RouteAware`, subscribes in
`didChangeDependencies` (`AppRouter.routeObserver.subscribe(this, route)`) and
unsubscribes in `dispose`, so it **pauses its poll when it is not the top route**.

**Web translation.** The equivalents are the Page Visibility API
(`document.visibilityState`) for the tab being hidden and a route-change hook for
being navigated away from. Any polling or SSE connection should be suspended in
both cases; a chat poll left running in a background tab is the web version of
the bug this observer fixes.

Also note `debugLogDiagnostics: kDebugMode` on the router — go_router's own
logging, which prints every redirect and route change (ids and query strings
included) to the console. It is **off in release builds**. (The code comment next
to it claims it is left on in a shipped build; the value says otherwise. Do not
log route changes with ids in production on the web either.)

---

## 22. The error / 404 route

`_RouteErrorScreen` (`lib/config/router/app_router.dart`):

```dart
Scaffold(
  appBar: AppBar(title: const Text('Not found')),
  body: Center(child: Text(error?.toString() ?? 'Page not found')),
)
```

It is used in **two** situations:

1. `GoRouter.errorBuilder` — an unmatched location. `state.error` is rendered, so
   the user sees the raw exception string.
2. Returned by a route builder when a path parameter will not parse or a required
   `extra` is missing (§3.1, §3.3). In that case `error` is null and the body
   reads **`Page not found`**.

It is a bare `Scaffold` — no wrapper, so no screen padding, no customer-care
button, **and no way back except the system back gesture** (the `AppBar` gets an
automatic back arrow only when there is something to pop).

**Web translation — improve on this, do not copy it.**

- Serve a real HTTP **404** status for unknown paths (a soft 404 poisons the
  index) and a **500** page for server failures.
- Design the page: the brand mark, "We couldn't find that page", a search field,
  links to `/explore` and `/`, and the customer-care contact. Never print an
  exception string to a visitor.
- Keep one detail from the app: a malformed id (`/courses/abc`) and an unknown
  path (`/nonsense`) should land on the same page. Both are "that does not
  exist".
- Add the case the app cannot have: a **410 / redirect** for a course that was
  unpublished after being indexed.

---

## 23. "Coming soon" placeholders

`ComingSoonScreen` (`lib/feature/navigation/presentation/screens/coming_soon_screen.dart`)
exists — `BaseScaffoldWrapper` + `AppBar(title: Text(title))` + a centred
`Icon(icon, size: 56, color: onSurfaceVariant)`, a `16` gap and
`'$title is coming soon'` in `titleMedium` — but **has no call sites**. It is the
placeholder for an unbuilt tab, from before the five tabs were all real.

What is actually used is a snackbar: `_comingSoon(context, label)` →
`context.showSnackBar('$label is coming soon')`. Three live strings in the app:

| Trigger | Snackbar |
|---|---|
| Profile → Activity → **Certificates** | `Certificates is coming soon` |
| Profile → Settings → **Help & support** | `Help & support is coming soon` |
| Course detail → share button | `Sharing coming soon` |

**Web translation.** Do not ship "coming soon" rows. Two of the three are things
the website should actually do: **share** must work (§29.5), and **Help & support**
should be the customer-care contact that already exists (§14). Certificates are
specified in `07` — if they are not in scope, omit the row entirely rather than
advertising a dead end.

---

## 24. Permissions and gating matrix

"Session" means `AuthStatus.authenticated`. "Guest" means `AuthStatus.guest`.
"Signed out" means `unauthenticated` and not a guest.

| Route | Guest | Signed out | Session, no enrolment | Session, enrolled | Gate mechanism |
|---|---|---|---|---|---|
| `/` | → `/home` | → `/onboarding` or `/login` | → `/home` | → `/home` | redirect |
| `/onboarding` | → `/home` | renders (if tour not done) | → `/home` | → `/home` | redirect |
| `/login`, `/signup`, `/forgot-password`, `/verify-otp`, `/reset-password` | renders | renders | → `/home` | → `/home` | redirect |
| `/home`, `/explore` | renders | → `/login` | renders | renders | redirect |
| `/search`, `/courses/:id`, `/instructors/:id`, `/advertisements/:id` | renders | → `/login` | renders | renders | redirect |
| `/courses/:courseId/reviews` | renders | → `/login` | renders | renders | redirect |
| `/my-learning` | **login gate in body** | → `/login` | renders (empty state) | renders | screen-level `LoginRequiredView` |
| `/wishlist` | **login gate in body** | → `/login` | renders | renders | screen-level |
| `/profile` | **login gate in body** | → `/login` | renders | renders | screen-level |
| `/notifications` | **login gate in body** | → `/login` | renders | renders | screen-level |
| `/transactions`, `/transactions/:id`, `/transactions/course/:courseId` | gate (list) / **UNVERIFIED** (detail) | → `/login` | renders | renders | screen-level on the list; the detail screen's guest behaviour is not gated in the code read for this chapter |
| `/profile/edit`, `/profile/preferences`, `/profile/change-password`, `/profile/notifications` | reachable (no screen gate found) — **UNVERIFIED** | → `/login` | renders | renders | redirect only |
| `/courses/:courseId/learn`, `/chat`, `/forum`, `/forum/threads/:id`, `/sections…`, `/announcements`, `/resources` | reachable, screen handles it | → `/login` | screen handles "not enrolled" | renders | **screen-level, not router-level** — see `04` / `06` |
| `/webview`, `/video` | renders | **renders** (explicitly exempted) | renders | renders | none, by design |

Two rules worth restating because they are easy to get wrong:

1. **The router never checks enrolment.** Every course-content route is reachable
   by any signed-in user and the screen decides. Keep it that way — the router
   must not need the catalogue.
2. **A signed-out non-guest cannot reach any content route at all.** They are
   bounced to `/login` from everywhere outside the auth flow. This is the single
   biggest difference from the web, where every catalogue page must render for an
   anonymous visitor (§29.1).

### 24.1 Action-level gating

| Action | Guest | Signed out |
|---|---|---|
| Tap the wishlist heart | `promptLogin('Log in to save courses')` | unreachable (redirected) |
| Tap Enrol on course detail | `promptLogin('Log in to enroll in this course')` | unreachable |
| Buy anything **on iOS/macOS** | blocked on every auth state — `inAppPurchasesAvailable` is false on Apple platforms and the CTA reads **`This course isn't available for enrolment in the app right now.`** See `05`. **This is the reason the website exists.** | — |

---

## 25. Design tokens used by the shell

All from `AppConstants` (`lib/core/constants/app_constants.dart`) and the theme;
never literals in widgets.

| Token | Value | Where the shell uses it |
|---|---|---|
| `spacingXs` | `4` | nav pill inner inset (`+2` → 6), nav pill side padding (`+spacingMd` → 20) |
| `spacingSm` | `8` | gaps in the care sheet, error views |
| `spacingMd` | `16` | **the default screen gutter** (`hPadding`), care-tile gaps, nav pill bottom padding |
| `spacingLg` | `24` | care-sheet side padding, dialog padding, error-view padding |
| `spacingXl` | `32` | `PremiumEmptyView` padding, dialog button gap |
| `radius` | `4` | buttons, chips, cards, fields, badges. `radius * 1.5` = 6 for `CustomDialog`; `radius + 4` = 8 for the version footer's ink well |
| `radiusImage` | `0` | media corners (square, Udemy-style) |
| `appName` | `'Course Fisher'` | `MaterialApp.title`, splash wordmark, WebView fallback title, About dialog, version footer |
| `appVersion` | `'1.0.2+7'` | fallback only (§19) |
| `instructorSignupUrl` | `https://dashboard.coursefisher.com/signup` | §15.2 |
| `deleteAccountUrl` | `https://dashboard.coursefisher.com/delete-account` | §15.3 |

Chrome-specific magic numbers that are **not** tokens (they are local constants in
their widgets): nav bar height `60`, nav radius `100`, lens `70 × 60` radius `32`
overflow `7`, FAB `52`, care medallion `56`, care tile leading `48` radius `14`,
care sheet top radius `28`, badge `minWidth 18` radius `100` border `1.5`, empty
medallion `96`, splash logo `76` radius `22`.

Colour roles: `primary` (pink `#E91E64`) for active tabs, badges, the care
gradient and empty-state medallions; `onSurfaceVariant` for inactive icons,
meta text and app-bar *actions*; `onSurface` for app-bar titles and the back
arrow; `outlineVariant` for the nav pill border and hairlines;
`surfaceContainerLow` for the bell's button fill and care tiles;
`surfaceContainerHigh` for the care tile's trailing chevron circle; `error` for
error snackbars, the delete icon and failure dialogs.

---

## 26. Copy index — every user-visible string the shell owns

Reproduce these verbatim; they are the app's voice.

**Exit**
- `Press back again to exit`

**Customer care**
- `Customer Care`
- `We're here to help you`
- `Call us` / `9705478100`
- `WhatsApp` / `9705478100`

**Instructor**
- `Become an instructor`
- `Create courses and start earning`
- `Couldn't open the signup page`

**Delete account**
- `Delete your account?`
- `This permanently removes your account and personal data, including your enrolments, progress and certificates. It cannot be undone.`
- `You'll finish on our website — we email you a confirmation link to prove it's really you.`
- `Continue` / `Cancel`
- `Couldn't open the deletion page`

**Log out**
- `Log out?`
- `You can sign back in anytime.`
- `Signing you out of this device…`
- `Cancel` / `Log out`

**Login gates**
- `Sign in to continue` (default title)
- `Log in` (button)
- `Log in to continue` (default `promptLogin` message)
- `Log in to save courses`
- `Log in to enroll in this course`
- `Start learning` / `Log in to enroll in courses and track your progress here.`
- `Save your favourites` / `Log in to add courses to your wishlist and pick up where you left off.`
- `Your profile` / `Log in to manage your account, preferences and certificates.`
- `Stay in the loop` / `Log in to get course announcements, payment updates and Q&A replies.`
- `Track your payments` / `Log in to see every order and its payment status.`

**In-app browser**
- `Open in browser`
- `Couldn't load the page`
- `Check your connection and try again, or open it in your browser.`
- `Try again`

**Video player**
- `Close`
- `Open in YouTube` / `Open in Google Drive`
- `This video couldn't be played here`
- `Open externally`
- `Couldn't open this video`

**Notifications**
- `Notifications` (app-bar title and the bell's accessible name)
- `Notifications, N unread` (accessible name with a count)
- `99+` (badge cap)

**About / version**
- `Course Fisher`
- `About`
- `Version 1.0.2 (7)`

**Not found**
- `Not found` (app-bar title)
- `Page not found`

**Coming soon**
- `Certificates is coming soon`
- `Help & support is coming soon`
- `Sharing coming soon`

**Checkout toasts owned by the shell's snackbar layer**
- `Payment is still processing.` + action `Check again`
- `Payment failed.` + action `Retry`

**Failure strings** — see the table in §18.3.

---

## 27. Traps checklist — do not "fix" these

Each of these looks like a mistake and is not. Every one was verified against the
code for this chapter.

1. **The guard trusts the session store, not the stored token, once the session
   has resolved.** Reading the token unconditionally deadlocks the app: every
   gate shows "Log in" while `/login` bounces to `/home`. §5.2.
2. **`/webview` and `/video` are exempt from the auth guard in every state** —
   checked before the auth branches. Guests must be able to play free previews.
   §5.2.
3. **Guests are redirected off `/` and `/onboarding` and nowhere else.** They
   reach every gated screen and see a designed panel, not a bounce. §5.2, §7.
4. **`/profile/change-password` is deliberately not an auth-flow path.** It needs
   a live session, and the guard must move the user to Login the moment the change
   ends this device's session. §5.3.
5. **The preferences prompt compares `matchedLocation`, which excludes the query
   string** — that is why redirecting to `/profile/preferences?onboarding=true`
   does not loop. §5.2.
6. **`MainNavigationScreen.build` re-runs on every router refresh.** Its cubits
   must be singletons and the warm-up calls must be `ensureLoaded`, not `load`.
   §8.3.
7. **Re-tapping the active tab resets it** (`initialLocation: index == currentIndex`).
   §8.2.
8. **`BaseScaffoldWrapper.isScreenScrollable` and `bottompadding` are declared but
   never read.** Screens pass them and nothing happens. §10.1.
9. **Omitting `floatingActionButton` does not mean "no FAB"** — it means the
   customer-care button. Only the learn and forum screens replace it. §10.3.
10. **Empty and error states must stay scrollable** (`ScrollableStateBody`), or
    pull-to-refresh silently dies exactly where users reach for it. §10.4.
11. **The shell needs its own `PopScope` even though tab screens have one.**
    Android asks the *root* navigator's top route; without it the OS closes the app
    before Flutter is consulted. §11.2.
12. **`ExitConfirmation`'s armed flag is static, not per-screen** — the tabs are an
    `IndexedStack`, so the "second press" can arrive at a different widget. §11.3.
13. **Back from a non-Home tab goes to Home first**, and only Home offers to leave
    the app. §11.3.
14. **The first back press closes the keyboard and nothing else.** §11.1.
15. **The login gate navigates with `go`/replace, not `push`** — pushing strands
    the login page on top of the shell after sign-in. §18.4.
16. **`openDeleteAccount` uses `showDialog` directly, not `CustomDialog.show`**,
    because the callbacks must pop the dialog's own route — the caller's context
    pops go_router's page and throws. §15.3.
17. **The delete-account URL must stay that exact deep page**, not the dashboard
    root — Apple 5.1.1(v) requires a direct link, Google requires it reachable
    without the app. §15.3.
18. **Instructor sign-up opens the system browser, not the in-app WebView** —
    email verification links and Google's consent screen both break inside a
    WebView. The doc comments that still say "in-app WebView" are stale. §15.2.
19. **The WebView does not spoof its user agent** — the target validates UA and a
    spoof trips a 403. §16.1.
20. **The WebView fails only on main-frame errors**, and on HTTP errors only when
    the failing URL equals the document being navigated to. Android fires
    `onHttpError` for every sub-resource; a background 403 must not blank the page.
    §16.2.
21. **`_errorDetail ??= detail`** — the first captured detail (usually a JS console
    error) out-ranks the later generic timeout string. §16.2.
22. **`/advertisements/:id` is public — no session** — like the ads themselves.
    §2.4.
23. **Advertisement strips render nothing when empty, loading or failed.** The one
    section in the app with no skeleton and no retry. §18.5.
24. **The video URL rides in `extra` specifically so it cannot be deep-linked**,
    and so does the WebView URL. §3.3.
25. **Flutter's deep-link handling is off on purpose.** A custom-scheme URL puts
    the target type in the authority, so the framework would hand go_router
    `/88` and land on the error screen. §20.2.
26. **Notification routing switches on `target.type`, never on the notification's
    own `type`** — with exactly one documented exception
    (`transaction_completed` → the receipt). §20.4.
27. **`relatedId` is never trusted as an order id** when it equals the course id;
    the by-course route exists for that case. §20.4.
28. **`canOpen` and `openTarget` share one resolver**, so a row's chevron can never
    promise a destination the tap won't deliver. §20.4.
29. **A terminated-state push tap is handled in a post-frame callback**, because
    pushing a route while the router is still settling its first redirect races the
    guard. §20.5.
30. **`currentLocation` is read from the router delegate, not `GoRouterState.of(context)`** —
    inside the shell the latter reports the branch, not the route stacked on top.
    §20.4.
31. **There is no drag handle inside the care sheet** — the theme already draws
    one, and a second reads as two. §14.2.
32. **The FAB's bottom offset is the device's safe-area inset, not a constant** —
    a fixed offset lets it touch the nav bar on devices with a taller inset.
    §10.3.
33. **`showCustomSnackbar` and `context.showSnackBar` are two different
    implementations** with different colours, radii and durations. Only the former
    can carry an action. §18.1–18.2.
34. **The logout dialog's `IntrinsicHeight` + `Expanded` buttons are load-bearing** —
    the theme gives `FilledButton` an infinite minimum width, which an
    `AlertDialog`'s `OverflowBar` cannot fit, so it would stack them. §18.6.
35. **Light theme is forced** (`themeMode: ThemeMode.light`) because the dark
    palette has not been rebranded. §6.2.

---

## 28. Backend gaps

Gaps that affect the shell specifically. Everything else is in its own chapter.

| Gap | Effect on the shell | Ask |
|---|---|---|
| `GET /instructors/:id` returns **no `id`, `name` or `image`** (verified live: only `headline`, `bio`, `rating`, `reviewsCount`, `studentsCount`, `coursesCount`, `courses[]`) | The `/instructors/:id` route's `extra` seed is **load-bearing, not an optimisation**. The response is merged onto the seed (`InstructorModel.mergedWith`); swapping the model wholesale blanked the photo and name the instant the fetch landed. A deep link with no seed falls back to `courses[0].teacher` — a name, still no photo. **The web has no seed for a shared link at all.** | Send `id`, `name` and `image` on `GET /instructors/:id`. This is a blocker for a good public instructor page. |
| No notification **target** for several types, and course-nested targets that omit `courseId` | `module`, `assignment`, `lesson`, `qa_question`, `certificate` targets without a `courseId` resolve to **nothing**, and the tap does nothing. `describe()` is written to be pasted to the API owner verbatim. | Always append `courseId` to a deep link whose target lives inside a course. |
| No `relatedId` on a push, and `relatedId` documented as display-only | `transaction_completed` cannot be routed to an order id; the app routes by course and lets the screen find the order. | Send the **order id** on `transaction_completed` (as `target.id` with `type: transaction`, or as a dedicated field). That removes the only type-driven override in the routing table. |
| No `DELETE /students/me` (`docs/student_api.md` exposes only `GET` and `PATCH`) | Account deletion cannot be done in-app; it is a link-out to the dashboard. | Either add the endpoint or keep the web flow authoritative — but the **web** build should host a real deletion flow rather than a link to another link. |
| No App Links / Universal Links association | An `https://` course link cannot open the app; the website is the only thing that can honour a shared link. | Publish `/.well-known/assetlinks.json` and `/.well-known/apple-app-site-association`, and add the `autoVerify` intent filter + `associated-domains` entitlement, once the web URLs in §2 are live. |
| No server-side render / no metadata source for social unfurls | Not an app problem; a **web blocker**. The site needs a per-route source of `title`, `description` and an `og:image` — for courses, the existing `title`, `subtitle`/`shortDescription`/`headline` and thumbnail cover it (see `03`/`04`). | Confirm the thumbnail is a stable absolute URL suitable for `og:image` (≥1200×630 ideally), and that `GET /courses/:id/preview` is callable **unauthenticated** for SSR. **UNVERIFIED.** |
| Session transport for a browser | The app uses a bearer token in secure storage. A browser has no secure storage; `localStorage` is XSS-readable. | Confirm whether Better Auth's cookie session (httpOnly, Secure, `SameSite=Lax`) can be used from `app.coursefisher.com` against `api.coursefisher.com` with CORS `credentials: 'include'`. See §29.6. **UNVERIFIED.** |

---

## 29. Web-only recommendations

> **Everything in this section is a recommendation for the website, not a
> description of the app.** The app has no landing page, no metadata, no share
> URLs, no 404 design and no cookie handling. Do not read this section as
> documented behaviour.

### 29.1 The public/private split is the biggest change

The app redirects a signed-out non-guest to `/login` from **every** content
route. A website cannot do that: crawlers, social unfurls and word-of-mouth
links all arrive anonymous.

**Recommendation: treat every anonymous visitor as the app's `guest`.** That is
already a first-class state in the session model, it already has a designed
experience on every screen, and it already gates exactly the right things.
Concretely:

- No session → render the page in guest mode. Do **not** redirect.
- Guest-gated surfaces (`/my-learning`, `/wishlist`, `/profile`,
  `/notifications`, `/orders`) render the `LoginRequiredView` panel with the
  exact copy in §18.4, plus `?next=<path>` on the Log in link so the user returns
  where they were. (The app always lands on Home after sign-in — a real
  shortcoming worth fixing on the web rather than copying.)
- Guest-gated *actions* (wishlist heart, enrol) open the login page with `?next=`
  and the intent preserved, rather than a toast-then-navigate.

### 29.2 `/` — the marketing landing page

The app's `/` is a splash screen. The site's `/` is its most valuable URL.

Recommended content, using assets the API already provides (see `03`):

1. **Hero** — the serif headline treatment the app already uses on Home
   (`displaySmall`, Lora), a one-line value proposition, a search field posting to
   `/search?q=…`, and a primary CTA to `/explore`.
2. **Category grid** — from `GET /categories` (the same payload the Explore tab
   renders).
3. **Featured / recommended courses** — the same rails as Home. Note the featured
   rail has **no server-side filter**: fetch `/courses` and keep
   `isFeatured == true` client-side (or server-side in your SSR layer).
4. **How it works / trust** — live cohorts, instructors, certificates.
5. **"Become an instructor"** — the outbound CTA to
   `https://dashboard.coursefisher.com/signup` (§15.2).
6. **Footer** — legal links, the customer-care number, the app version.

Signed-in visitors at `/`: either render the dashboard in place or `302` to
`/home`. Pick one and be consistent — an authenticated user bouncing through a
marketing page is a bad first frame.

**Onboarding**: the app's blocking tour gate does not belong on the web. Keep
`/onboarding` as an *optional* page if the content is good, but never redirect
into it. The web's equivalent of "first-run orientation" is the landing page.

### 29.3 SEO metadata per route

Every route needs `title`, `meta description`, `link rel=canonical`, Open Graph +
Twitter tags, and an index directive. Recommended matrix:

| Route | `<title>` | Description source | Canonical | Index | JSON-LD |
|---|---|---|---|---|---|
| `/` | `Course Fisher — Live online courses in Nepal` | hand-written | `/` | **index** | `Organization`, `WebSite` (+ `SearchAction`) |
| `/explore` | `Explore courses — Course Fisher` | hand-written | `/explore` | **index** | `CollectionPage`, `BreadcrumbList` |
| `/explore` filtered by category | `{Category} courses — Course Fisher` | category name | the category URL | **index** | `CollectionPage` |
| `/search?q=…` | `"{q}" — search results` | — | `/search` (no query) | **noindex, follow** | — |
| `/courses/:id/:slug` | `{course.title} — Course Fisher` | `subtitle` / `shortDescription` / `headline`, truncated ~155 chars; fall back to the first sentence of `description` | the slug URL | **index** | `Course` + `Offer` (price `Rs.`, `priceCurrency: "NPR"`, availability) + `AggregateRating` **only when `ratingsCount > 0`** + `Provider` + `BreadcrumbList` |
| `/courses/:courseId/reviews` | `Reviews — {course.title}` | — | the reviews URL | **index** | `Course` with `review[]` |
| `/courses/:courseId/reviews?rating=n` | `{n}-star reviews — {course.title}` | — | the unfiltered reviews URL | **noindex, follow** | — |
| `/instructors/:id/:slug` | `{instructor.name} — Course Fisher` | `headline`, else the first line of `bio` | the slug URL | **index** | `Person` + `ItemList` of their courses |
| `/promo/:id` | `{ad.title}` | `ad.title` | — | **noindex, nofollow** | — |
| `/login`, `/signup`, `/forgot-password`, `/verify-otp`, `/reset-password` | `Log in — Course Fisher`, etc. | — | self | **noindex, follow** (login/signup may be indexed if you want them found; the OTP/reset pair must not be) | — |
| `/home`, `/my-learning`, `/wishlist`, `/profile*`, `/settings/*`, `/notifications`, `/orders*`, `/courses/*/learn`, `/chat`, `/forum*`, `/sections*`, `/announcements`, `/resources`, checkout | — | — | — | **noindex, nofollow** | — |

Rules that matter more than the table:

- **One canonical per course.** `/courses/12`, `/courses/12/old-slug` and
  `/courses/12/new-slug` must all `301` to the current slug, and every internal
  link must use it.
- **`AggregateRating` only with real ratings.** The live catalogue has courses
  with no ratings at all (a fact the app's card layout was tuned around);
  emitting a rating of 0 or a count of 0 is a structured-data error and can earn a
  manual action.
- **`Offer` must reflect what the site can actually sell.** Manual bank-QR
  checkout only; do not markup a price the user cannot pay. If a course is free
  (`Rs. 0`), say so.
- **`robots.txt`** should `Disallow: /search`, `/promo/`, and every gated prefix,
  and point at `/sitemap.xml`. Generate the sitemap from published courses,
  categories and instructors, with `lastmod` from the course's `updatedAt`
  (`updatedAt` / `lastUpdated` — see the field aliases in `04`).
- **Language.** Prices are in `Rs.` and the audience is Nepal; set
  `<html lang="en">` and `og:locale`. If Nepali copy ever ships, use `hreflang`
  rather than a separate domain.

### 29.4 Share URLs

The app's share button is a stub (`Sharing coming soon`), so **the website is the
first place a Course Fisher link can be created at all**. Get it right:

- The canonical course URL (§29.3) is the share URL. Nothing else.
- A **Share** control on course detail and the instructor page: `navigator.share()`
  where available, otherwise a "Copy link" button with a toast (`Link copied`).
- Open Graph on every shareable page — `og:title`, `og:description`,
  `og:image` (the course thumbnail, absolute URL), `og:url` (the canonical),
  `og:type` (`website`), plus `twitter:card = summary_large_image`.
- **No tracking parameters in the copied URL.** A `?utm_…` that ends up in a
  thousand shared links fragments your analytics and your canonical signals.
- Later: once App Links / Universal Links are configured (§28), the same URL
  opens the app for people who have it, which is the whole point of keeping the
  app's paths verbatim.

### 29.5 404 and error pages

See §22. Summary: real 404 and 500 statuses, a designed page with search plus
links to `/explore` and `/`, never an exception string, and the customer-care
contact on it.

### 29.6 Sessions and cookies

The app stores a bearer token in `flutter_secure_storage`. The browser has no
equivalent. Two viable designs, in order of preference:

**A. Cookie session (recommended).** The backend is NestJS + Better Auth, which is
cookie-native. Have it set an `httpOnly`, `Secure`, `SameSite=Lax` session cookie
on a parent domain shared by the site and the API, and send every request with
`credentials: 'include'` plus the appropriate CORS `Access-Control-Allow-Origin`
(explicit origin, never `*`) and `Access-Control-Allow-Credentials: true`. The
token never touches JavaScript, so an XSS cannot exfiltrate the session. Add CSRF
protection for state-changing requests (`SameSite=Lax` covers top-level
navigations but not all cross-site `POST`s — use a double-submit token or Better
Auth's own CSRF support). Whether this is available today is **UNVERIFIED**;
confirm with the backend before building B.

**B. In-memory access token + refresh cookie.** Keep the short-lived access token
in a module-scoped variable (never `localStorage`), and rely on an `httpOnly`
refresh cookie to re-mint it on load and on a 401. Survives a reload, does not
survive XSS exfiltration of long-term credentials, but is more moving parts.

**Do not** put a long-lived bearer token in `localStorage`. It is readable by any
injected script, including a compromised dependency, and the app's own design
intent (secure storage, not shared preferences) says the same thing.

Three behaviours to carry over from the app regardless of transport:

1. **Re-validate the session on return to the foreground.** The app calls
   `refreshSession()` from `App.initState` because "a session can die while the
   app is backgrounded". The web equivalent is a `visibilitychange` handler
   revalidating when the tab becomes visible again.
2. **A 401 must resolve the session as signed-out *everywhere*, atomically.** The
   app's hardest-won bug was drift between "the token on disk" and "the session
   the app believes in" (§5.2). On the web: on a 401, clear the client session
   state and the cookie in one step, then let the router guard move the user.
3. **Never let the presence of a credential decide access once the session check
   has answered.** §5.2.

Cookie consent: the session cookie is strictly necessary and needs no consent
banner. Anything analytical does — decide that before adding a tag manager, not
after.

### 29.7 What the web must add that the app has no route for

| Need | Why the app has nothing | Recommended route |
|---|---|---|
| **Checkout** | In the app, checkout is a bottom sheet on course detail — and on iOS/macOS it is blocked entirely (guideline 3.1.1). The website is the only place Course Fisher can sell. | `/checkout/:courseId` — a real, linkable, session-required page implementing manual bank-QR only: `POST /enrollments/intent` with `provider: "manual"`, the QR from `GET /settings/payment-qr`, the proof upload at `POST /transactions/:id/payment-proof` (multipart `phoneNumber` + `file`), then a "waiting for approval" state polled via `myEnrollmentStatus` on `GET /courses/:id/preview`. **Do not invent a gateway redirect route.** Full spec in `05`. |
| **Legal pages** | The app links none. | `/terms`, `/privacy`, `/refund-policy` — and the refund policy is a real document; see `05`. |
| **Help / support** | A "coming soon" snackbar. | `/help` or `/contact`, carrying the customer-care channels from §14. |
| **Marketing landing** | `/` is a splash screen. | `/` (§29.2). |
| **404 / 500** | An untitled exception page. | §29.5. |
| **`robots.txt` / `sitemap.xml`** | Not applicable to an app. | §29.3. |
| **`/.well-known/` association files** | Not configured. | §28, once URLs are stable. |

Two things the website must **not** duplicate:
`https://dashboard.coursefisher.com/signup` (instructor sign-up) and
`https://dashboard.coursefisher.com/delete-account` — both already exist on the
dashboard and both are store-compliance surfaces. Link to them.

---

## 30. UNVERIFIED items

1. **`https://wa.me/9705478100` has no country code.** `wa.me` requires a full
   international number; `9705478100` is a local Nepali mobile. Whether the link
   resolves to the right chat on a real device is not exercised by any test and
   was not verified. The web build should use `9779705478100`. §14.3.
2. **Guest behaviour on `/transactions/:id`, `/transactions/course/:courseId`,
   `/profile/edit`, `/profile/preferences`, `/profile/change-password` and
   `/profile/notifications`** is governed only by the redirect guard, which lets a
   *guest* through. No screen-level `LoginRequiredView` was found on those six.
   What a guest actually sees there (an error state? an empty form? a 401
   snackbar?) was not traced to a conclusion. §24.
3. **Whether `GET /courses/:id/preview` is callable unauthenticated** — required
   for server-side rendering of the public course page. The app always calls it
   with a session or as a guest with no token, but the anonymous case was not
   verified against the live API. §28.
4. **Whether Better Auth's cookie session works cross-origin from a browser
   against `api.coursefisher.com`** (CORS + `credentials: 'include'` +
   `SameSite`). §29.6.
5. **`og:image` suitability of the course thumbnail** — dimensions and whether the
   URL is absolute and stable. §28.
6. **`_RouteErrorScreen` back affordance.** It is a bare `Scaffold` with an
   `AppBar`; whether Flutter renders an automatic back arrow depends on whether
   anything is poppable, which depends on how the user arrived. Not traced for
   every arrival path.
7. **`setForegroundNotificationPresentationOptions` is never called**, so whether
   iOS suppresses foreground push banners is untested on a real device. Noted
   here because it affects what a user sees while the app is open; the
   notifications chapter owns it.
8. **The `ComingSoonScreen` widget has no call sites** in the code read for this
   chapter. If something references it dynamically, that was not found.
