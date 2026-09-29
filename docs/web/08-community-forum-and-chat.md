# Community — Course Forum and Course Chat

## Scope

This chapter specifies the app's **two social surfaces inside a course**, which
are separate features with separate APIs, separate models, separate cubits and
separate screens. Do not conflate them:

- **Course forum** (`lib/feature/forum/`) — a threaded, asynchronous board per
  course. Threads carry a *type* (Question / Discussion / Announcement), a
  title, a body, upvotes, replies, nested child replies, an "accepted answer"
  flag on question threads, and per-item reporting. Rooted at
  `GET|POST /courses/:courseId/forum/threads`.
- **Course chat** (`lib/feature/chat/`) — one flat, near-real-time message room
  per course cohort. Messages have a body, a sender, an optional quote-reply
  parent, edit and delete, and a per-user read marker. Rooted at
  `GET|POST /courses/:courseId/chat/messages`.

Both are **enrolled-student surfaces reached from the classroom**, not from the
catalogue. Both are additive to checkout: nothing here sells anything, no CTA
on either surface starts a payment, and neither screen is affected by the iOS
purchase gate. The website's manual bank-QR checkout (see
`05-enrollment-payments-transactions-refunds.md`) is upstream of both — a
student reaches the forum and the chat only after an approved enrolment gives
them the classroom.

Everything below is derived from the Flutter source, from the backend's own
feature guide (`lib/temp.md`), from `docs/notifications_mobile.md` /
`docs/notifications_backend_contract.md`, and from `store/play/BLOCKERS.md`.
File paths appear only as provenance in parentheses; every field name, wire
value, copy string, number and rule is restated in full so this page stands
alone. **`docs/student_api.md` documents none of this** — see §2 — so where the
repo cannot answer a question it is marked **UNVERIFIED** rather than guessed.

Siblings you will need:
`01-architecture-and-api-foundation.md` (the HTTP client, `Result<T>`, the
`Failure` taxonomy, the paginated envelope, DI lifetimes),
`02-auth-and-account.md` (the session, the guest mode, the router guard, the
`AuthUser.id` this chapter compares authorship against),
`04-course-detail-and-curriculum.md` (reviews — a *third*, unrelated
user-generated-content surface with its own reporting story),
`06-classroom-learn-modules-quizzes.md` (the classroom that is the only live
entry point to both surfaces), and
`09-notifications.md` (Notifications) (the `forum_reply` notification that routes
back into a thread, and the SSE infrastructure the chat deliberately does not
use).

## Contents

1. Two surfaces, not one — routes, entry points, ownership
2. Documentation status — why none of this is in `student_api.md`
3. Wire conventions shared by both surfaces
4. Endpoint inventory — forum
5. Endpoint inventory — chat
6. Forum endpoint reference — requests and responses
7. Forum enums — every value, wire spelling, label, icon and colour
8. `ForumThreadModel` — complete field table and alias precedence
9. `ForumPostModel` — complete field table and alias precedence
10. `ForumAuthor` — parsing, staff detection, display name, initials
11. Text and time formatting — `forumTimeAgo`, `stripHtml`
12. The forum list screen, top to bottom
13. `ForumListCubit` — state machine, filters, debounce, pagination, votes
14. The create-thread screen — form, validation, submit
15. The thread screen, top to bottom
16. `ForumThreadCubit` — load, seed, reply tree, votes, answers, edits, deletes
17. The reply-tree algorithm in full
18. Voting — wire semantics, optimistic update, rollback
19. Accepted answers — who, when, and the local invariant
20. Editing and deleting on the forum
21. The report sheet — reasons, copy, request, and what happens next
22. Chat endpoint reference — requests and responses
23. `ChatMessageModel` — complete field table and alias precedence
24. `ChatMemberModel` — field table, and the one thing it is used for
25. The chat screen, top to bottom
26. `ChatCubit` — state machine, polling, pause/resume, merge, read marker
27. Chat pagination — direction, ordering, and the trap
28. Unread counts and read receipts — what exists, what does not
29. The chat composer — modes, limits, send, failure restore
30. Bubble anatomy — own vs other, quote, meta row, tombstone
31. Notifications that land on these surfaces
32. Moderation and safety — both surfaces, and what a website must add
33. Permissions and gating matrix
34. Design tokens used by these surfaces
35. Copy index — every user-visible string
36. Traps checklist — do not "fix" these
37. Dead code and unused capability
38. Backend gaps
39. Recommendations for the web build
40. UNVERIFIED items

---

## 1. Two surfaces, not one — routes, entry points, ownership

### 1.1 Routes

| Surface | Route name | Route path | Screen widget | Route `extra` |
|---|---|---|---|---|
| Forum thread list | `course-forum` | `/courses/:courseId/forum` | `ForumScreen(courseId, courseTitle)` | `String` — the course title, for the app-bar subtitle |
| Forum thread detail | `forum-thread` | `/forum/threads/:id` | `ForumThreadScreen(threadId, seed)` | `ForumThreadModel` — a thread summary that renders instantly |
| Course chat room | `course-chat` | `/courses/:courseId/chat` | `ChatScreen(courseId, courseTitle)` | `String` — the course title, for the app-bar subtitle |

(`lib/config/router/app_routes.dart`, `lib/config/router/app_router.dart`.)

Path-parameter parsing is defensive in all three: `int.tryParse` on
`:courseId` / `:id`, and a non-numeric value renders `_RouteErrorScreen` — an
`AppBar` titled **"Not found"** over a centred `Text` of the router error, or
the literal string **"Page not found"** when there is no error object. It does
**not** redirect.

Note the forum thread route is **not nested under the course**:
`/forum/threads/:id` carries no `courseId`. That is deliberate — the server's
notification target vocabulary addresses a thread by its own id
(`linkingdreams://forum_thread/77?courseId=12`), and the thread detail endpoint
is likewise course-free (`GET /forum/threads/:threadId`). A thread opened from
a push therefore needs no course context at all. Keep the same shape on the
web: `/forum/threads/:id` as a first-class URL, not
`/courses/12/forum/threads/77`.

`extra` is **in-memory only** — it survives an in-app push but not a page
reload or a pasted URL. Both consumers treat it as an optimisation and work
without it:

- `ForumScreen`: `state.extra is String ? state.extra as String : null`. With
  no title the app bar shows only "Discussions".
- `ChatScreen`: same read. With no title the subtitle falls back to
  `"{n} members"`, then to the literal `"Discussion"`.
- `ForumThreadScreen`: `state.extra is ForumThreadModel ? … : null`. With no
  seed the screen shows a centred spinner until the fetch lands.

### 1.2 The only live entry point

Both surfaces are reached from **one control in the classroom**: a split
floating action pill at the bottom-right of the Learn screen
(`_LearnActionsFab`, `lib/feature/learn/presentation/screens/learn_screen.dart`).

It is a single `Material` — not two `FloatingActionButton`s — because the pair
reads as one control and because two FABs on one route collide on the default
hero tag. It takes colour, shape and elevation from
`FloatingActionButtonThemeData` so it still looks like the app's FAB, and it
sits `spacingMd` (16 px) above the screen's bottom edge so it does not crowd
the tab body's last row.

| Half | Icon | Tooltip | Navigates to |
|---|---|---|---|
| Left | `forum_outlined` | **"Discussions"** | `course-forum`, `pathParameters: {courseId}`, `extra: courseTitle` |
| Right | `chat_bubble_outline_rounded` | **"Course chat"** | `course-chat`, `pathParameters: {courseId}`, `extra: courseTitle` |

The two halves are separated by a 1 px × 24 px vertical rule at 24 % alpha of
the foreground colour, and each half is a square tap target of **56 px** — the
size of a standard FAB — so each is independently thumb-sized.

Both are pushed with `context.pushNamed(...)` (a push, not a replace), so
`context.pop()` from either returns to the classroom.

The FAB is rendered **unconditionally** on the Learn screen: it is a direct
child of the `Scaffold`, outside the `AnimatedContentSwitcher` that swaps
loading / failure / success, and it is not gated on enrolment, on purchase, or
on the load having succeeded. A student staring at the classroom's error state
can still open the forum.

### 1.3 Entry points that do *not* exist

- **No entry from course detail.** A "Ask the instructor" button pointing at
  `AppRoutes.courseForum` exists in
  `lib/feature/home/presentation/screens/course_detail_screen.dart.part` — but
  that file is orphaned, uncompiled dead code referenced by nothing (no `part`
  directive names it, and `.dart.part` is not a compiled extension). It ships
  in no build. See `06-classroom-learn-modules-quizzes.md` §1, which documents
  the same file. **Do not port that button from the file.**
- **No entry from My Learning, Home, Explore, Search or the profile.**
- **No global "my threads" or "my messages" inbox.** Both surfaces are
  per-course and are only ever reached through a course.
- **No unread badge anywhere in the app** for either surface. See §28.
- **No members screen.** `GET /courses/:courseId/chat/members` is called only
  to count rows for the app-bar subtitle (§24).

### 1.4 Dependency injection and lifetimes

(`lib/core/di/service_locator.dart`.)

| Registration | Lifetime | Note |
|---|---|---|
| `ChatService` → `ChatServiceImpl(ApiClient)` | `registerLazySingleton` | stateless Dio wrapper |
| `ChatCubit` | `registerFactory` | **new instance per chat screen**; owns a poll timer that must be cancelled on dispose |
| `ForumService` → `ForumServiceImpl(ApiClient)` | `registerLazySingleton` | stateless |
| `ForumListCubit` | `registerFactory` | new per forum screen; owns a search debounce timer |
| `ForumThreadCubit` | `registerFactory` | new per thread screen |

Every screen creates its cubit inside a `BlocProvider` and kicks the load in the
same expression, reading the signed-in user id straight out of the auth store:

```dart
// ForumScreen
final userId = locator<AuthCubit>().state.user?.id ?? '';
BlocProvider<ForumListCubit>(
  create: (_) => locator<ForumListCubit>()..load(courseId, currentUserId: userId),
  child: _ForumView(courseId: courseId, courseTitle: courseTitle),
);

// ForumThreadScreen
BlocProvider<ForumThreadCubit>(
  create: (_) => locator<ForumThreadCubit>()
    ..load(threadId, currentUserId: userId, seed: seed),
  child: const _ThreadDetailView(),
);

// ChatScreen
BlocProvider<ChatCubit>(
  create: (_) => locator<ChatCubit>()..load(courseId, currentUserId: userId),
  child: _ChatView(courseTitle: courseTitle),
);
```

`AuthUser.id` is a **string** (a Better Auth user id such as `"jR4JL9s0"`), not
an integer. It is read **once at mount** and frozen into cubit state as
`currentUserId`; a session change mid-screen is not observed. On the web, read
the id from the session store at mount and pass it down the same way — every
"is this mine?" decision in this chapter is a string comparison against it, and
`''` (guest, or an unresolved session) makes every ownership check fall back to
the server's flag or to `false` (§8.3).

### 1.5 One room per cohort

Per the backend's own feature guide (`lib/temp.md` §4): *"One room per course
cohort — everyone enrolled plus the instructor. There is no 1:1/DM chat."*
The same is true of the forum: one board per course, no cross-course board, no
direct messages, no private threads. Build no DM surface on the web — there is
no API for it.

---

## 2. Documentation status — why none of this is in `student_api.md`

This is the single most important framing fact for an implementer, and it is
easy to get wrong by trusting the wrong document.

**`docs/student_api.md` contains zero occurrences of the words "forum",
"chat" or "report".** Verified by exhaustive grep. Its "Learning" section
instead documents an entirely different, **older Q&A API** that the app does
not call anywhere:

```
GET    /courses/:courseId/questions
POST   /courses/:courseId/questions      { title (≤255), body, lessonId? }
GET    /questions/:id
PATCH  /questions/:id
DELETE /questions/:id
POST   /questions/:id/answers            { body }
PATCH  /answers/:id
DELETE /answers/:id
```

Grep the Flutter source for those paths and you find nothing: there is no
`QuestionService`, no `questions` constant in `ApiEndpoints`, no screen. That
legacy surface is covered in `06-classroom-learn-modules-quizzes.md` as
"not implemented". **The `/forum/*` family below replaced it.** The residue is
still visible in the notification vocabulary, which carries *both* a
`qa_question` target type and a `forum_thread` target type (§31).

Consequences for the web build:

1. **Every request and response shape in this chapter is reconstructed from the
   client**: from the service layer's request bodies and query parameters
   (`forum_service_impl.dart`, `chat_service_impl.dart`), and from what the
   model `fromJson` parsers accept. The server's OpenAPI tags are named in the
   service doc comments as **`Course forums`** and **`Course chat`** — ask the
   backend team for those two tags' schemas before you start, and diff them
   against this chapter.
2. **Both parsers are deliberately tolerant** because the shapes were
   undocumented when they were written. Each field lists every accepted key
   spelling, in precedence order, in §8, §9, §10, §23 and §24. Implement the
   same precedence: it is the only defence you have against a rename.
3. **Neither response envelope is trusted.** Both list endpoints are read
   through a helper that accepts either a bare JSON array or
   `{ "data": [ … ] }`, and every single-object endpoint through a helper that
   accepts either the bare object or `{ "data": { … } }`. See §3.3.
4. **`hasMore` is never read** on either surface. Pagination is inferred from
   page length. See §3.4.

The one *authoritative backend statement* about either surface is the feature
guide at `lib/temp.md` §4 and §6, quoted where relevant below. It is a
backend-authored document, and on three points it describes capability the app
does not use (SSE streaming, multipart attachments, cursor pagination). Those
are recorded as opportunities in §38 and §39, not as things the app does.

---

## 3. Wire conventions shared by both surfaces

### 3.1 Transport

| Property | Value |
|---|---|
| Base URL | `https://api.coursefisher.com` (`AppConfig.baseUrl`) |
| Auth | `Authorization: Bearer <session token>`, injected by the shared interceptor on every request; see `01-architecture-and-api-foundation.md` |
| Connect timeout | **3 minutes** (`Duration(minutes: 3)`) |
| Receive timeout | **3 minutes** |
| Request body | JSON (`Content-Type: application/json`) |
| Retries | **None** at the client level for either surface. Every failure is surfaced or swallowed per §13 / §26 |

Both surfaces are **session-only**. Neither service passes any "public" flag,
and neither screen has a guest path (§33).

### 3.2 Error shapes

Errors follow the platform convention (restated from
`01-architecture-and-api-foundation.md`):

```json
{ "statusCode": 403, "message": "You are not enrolled in this course", "error": "Forbidden" }
```

| Status | Meaning on these surfaces |
|---|---|
| `400` | Validation failed — e.g. an empty `body`, a `title` over 255 chars, an unknown `reason` |
| `401` | No session / expired token |
| `403` | Authenticated but not enrolled in the course, or editing someone else's content |
| `404` | Thread / post / message / course not found |
| `409` | Conflict — e.g. upvoting something already upvoted (**UNVERIFIED**, see §40) |
| `429` | Rate limited |

The client maps these into the shared `Failure` union, and the UI only ever
shows the mapped title + message:

| `Failure` variant | Title shown | Default message when the server sends none |
|---|---|---|
| `NetworkFailure` | **No connection** | "No internet connection. Please check your network." |
| `TimeoutFailure` | **Timed out** | "The request timed out. Please try again." |
| `UnauthorizedFailure` (401/403) | **Session expired** | "Your session has expired. Please sign in again." |
| `NotFoundFailure` (404) | **Not found** | "We couldn't find what you were looking for." |
| `ValidationFailure` (422) | **Check your input** | "Please correct the highlighted fields." |
| `ServerFailure` (other 4xx/5xx) | **Server error** | the server's `message`, verbatim |
| `UnknownFailure` | **Something went wrong** | "Something went wrong. Please try again." |

Note the consequence of the 401/403 mapping: a student who opens the forum for
a course they are **not enrolled in** sees a full-screen **"Session expired —
Your session has expired. Please sign in again."** with a **"Try again"**
button. That is wrong copy for the actual cause, and it is a real reachable
state because the classroom FAB is not enrolment-gated (§1.2). Fix it on the
web — see §39.

### 3.3 Envelope unwrapping

Every list call goes through one helper (`parseJsonList`,
`lib/core/network/json_list_parser.dart`):

```dart
List<T> parseJsonList<T>(dynamic json, T Function(Map<String, dynamic>) fromJson) {
  final list = json is List
      ? json
      : (json is Map<String, dynamic> ? json['data'] as List<dynamic>? : null) ?? const [];
  return list.map((e) => fromJson(e as Map<String, dynamic>)).toList();
}
```

So a bare `[ … ]` and a `{ "data": [ … ], "page": 1, "limit": 15, "hasMore": true }`
are both accepted, and **every sibling key of `data` is discarded** —
`page`, `limit`, `hasMore`, `total`, `meta` all go unread.

Every single-object call goes through a per-service `_unwrap` that is
byte-identical in both services:

```dart
static Map<String, dynamic> _unwrap(dynamic json) {
  if (json is Map<String, dynamic>) {
    final data = json['data'];
    return data is Map<String, dynamic> ? data : json;
  }
  return const {};
}
```

So `{ "id": 7, … }` and `{ "data": { "id": 7, … } }` are both accepted, and a
non-map response (a bare `true`, a string, `null`) yields an **empty map** —
which parses into a model with `id: 0` and every field at its default rather
than throwing. Watch for that: a thread or message rendered with `id: 0` and an
empty body is the signature of an unexpected response shape, not of empty
content.

Every mutation that returns nothing useful is parsed as `(_) => true`, meaning
**any 2xx is success and the response body is thrown away entirely**. That
applies to: thread delete, thread vote, thread report, post delete, post vote,
post report, chat message delete, and chat mark-read. The practical effect is
that the server's authoritative post-mutation state (a corrected vote count, a
moderation verdict, a tombstone timestamp) never reaches the client — the
client's own optimistic value stands until the next full fetch. See §18.

### 3.4 Pagination

Both list endpoints are page/limit paginated and both take the same two query
parameters. Neither reads `hasMore`; both infer it:

```dart
hasMore = returnedPage.length >= pageSize
```

| Surface | `limit` sent | Infers "more" when |
|---|---|---|
| Forum threads | **15** (`ForumListCubit._pageSize`) | a page returns ≥ 15 items |
| Chat messages | **30** (`ChatCubit._pageSize`) | a page returns ≥ 30 items |
| Chat members | **50** (service default, never overridden) | never — the count is `page1.length` and no second page is fetched |

The `>=` inference has one visible artefact: when the true total is an exact
multiple of the page size, the client believes one more page exists, renders a
trailing spinner row, fetches an empty page, and the spinner disappears. That
is correct behaviour, not a bug — but it costs one request and one frame of
spinner at the end of every exactly-full list. Prefer the envelope's `hasMore`
on the web (the backend does send it, per the platform pagination convention)
and keep the length inference only as a fallback.

The platform-wide caps still apply: `page` defaults to `1` and has a minimum of
`1`; `limit` defaults to `10` and is **capped at 100**.

---

## 4. Endpoint inventory — forum

All paths are relative to `https://api.coursefisher.com`. "Called?" means a
cubit or screen in the shipped app actually reaches it.

| # | Method | Path | Called? | Purpose |
|---|---|---|---|---|
| F1 | `GET` | `/courses/:courseId/forum/threads` | ✅ | One page of threads, filtered and sorted |
| F2 | `POST` | `/courses/:courseId/forum/threads` | ✅ | Create a thread |
| F3 | `GET` | `/forum/threads/:threadId` | ✅ | One thread **with its posts embedded** |
| F4 | `PATCH` | `/forum/threads/:threadId` | ❌ **implemented, never called** | Edit the caller's thread |
| F5 | `DELETE` | `/forum/threads/:threadId` | ✅ | Delete the caller's thread |
| F6 | `POST` | `/forum/threads/:threadId/vote` | ✅ | **Add** the caller's upvote |
| F7 | `DELETE` | `/forum/threads/:threadId/vote` | ✅ | **Remove** the caller's upvote |
| F8 | `POST` | `/forum/threads/:threadId/report` | ✅ | Report a thread |
| F9 | `POST` | `/forum/threads/:threadId/posts` | ✅ | Add a reply, optionally nested |
| F10 | `GET` | `/forum/threads/:threadId/posts` | ❌ **never called; existence UNVERIFIED** | Would page a thread's replies |
| F11 | `PATCH` | `/forum/posts/:postId` | ✅ | Edit a reply **and/or** mark it the accepted answer |
| F12 | `DELETE` | `/forum/posts/:postId` | ✅ | Delete a reply |
| F13 | `POST` | `/forum/posts/:postId/vote` | ✅ | **Add** the caller's upvote |
| F14 | `DELETE` | `/forum/posts/:postId/vote` | ✅ | **Remove** the caller's upvote |
| F15 | `POST` | `/forum/posts/:postId/report` | ✅ | Report a reply |

Two structural facts to absorb before writing any code:

- **Voting is not a value.** There is no `{ "value": 1 }` or `{ "vote": -1 }`
  body and no downvote anywhere in the product. `POST` means "I upvote this",
  `DELETE` means "I take it back". Both are sent with **no request body at
  all**, and both responses are discarded. The interface expresses this as a
  single method with a boolean:
  `Future<Result<bool>> voteThread(int threadId, {required bool up})` →
  `up ? post(path) : delete(path)`.
- **Replies are never fetched separately.** F3 returns the thread *and* its
  posts in one payload; the client builds the reply tree from that array and
  never pages replies. A thread with 400 replies arrives in one response. See
  §17 and §38.

Path helpers, verbatim (`lib/core/network/api_endpoints.dart`):

```dart
static String courseForumThreads(Object courseId) => '/courses/$courseId/forum/threads';
static String forumThread(Object threadId)        => '/forum/threads/$threadId';
static String forumThreadVote(Object threadId)    => '/forum/threads/$threadId/vote';
static String forumThreadReport(Object threadId)  => '/forum/threads/$threadId/report';
static String forumThreadPosts(Object threadId)   => '/forum/threads/$threadId/posts';
static String forumPost(Object postId)            => '/forum/posts/$postId';
static String forumPostVote(Object postId)        => '/forum/posts/$postId/vote';
static String forumPostReport(Object postId)      => '/forum/posts/$postId/report';
```

---

## 5. Endpoint inventory — chat

| # | Method | Path | Called? | Purpose |
|---|---|---|---|---|
| C1 | `GET` | `/courses/:courseId/chat/messages` | ✅ | One page of messages |
| C2 | `POST` | `/courses/:courseId/chat/messages` | ✅ | Send a message, optionally quoting a parent |
| C3 | `PATCH` | `/courses/:courseId/chat/messages/:messageId` | ✅ | Edit the body (author only) |
| C4 | `DELETE` | `/courses/:courseId/chat/messages/:messageId` | ✅ | Delete (author only) |
| C5 | `POST` | `/courses/:courseId/chat/read` | ✅ | Advance this room's read marker |
| C6 | `GET` | `/courses/:courseId/chat/unread` | ❌ **implemented in the service, never called** | Unread count for one room |
| C7 | `GET` | `/courses/:courseId/chat/members` | ✅ | One page of room members |
| C8 | `GET` | `/chat/unread` | ❌ **a path constant only — no service method exists** | Unread across every room the caller is in |
| C9 | `GET` | `/courses/:courseId/chat/stream` | ❌ **not in the client at all** | **SSE** — per the backend guide, subscribe instead of polling |

Path helpers, verbatim:

```dart
static String courseChatMessages(Object courseId) => '/courses/$courseId/chat/messages';
static String courseChatMessage(Object courseId, Object messageId)
    => '/courses/$courseId/chat/messages/$messageId';
static String courseChatRead(Object courseId)     => '/courses/$courseId/chat/read';
static String courseChatUnread(Object courseId)   => '/courses/$courseId/chat/unread';
static String courseChatMembers(Object courseId)  => '/courses/$courseId/chat/members';
static const String chatUnread = '/chat/unread';
```

Note the `:courseId` in C3 and C4. A message is addressed **by course and id**,
not by id alone — unlike a forum post, which is addressed by bare
`/forum/posts/:postId`. The two families are not symmetric; do not normalise
them.

Three capabilities the backend advertises and the app does not use (verbatim
from `lib/temp.md` §4):

```
POST courses/:courseId/chat/messages      // send (multipart, up to 10 files)
GET  courses/:courseId/chat/stream        // ← SSE, subscribe instead of polling
GET  chat/unread                          // unread across every room the user is in
```

The guide's own verdict on the "chat isn't real-time" complaint: *"already
real-time, not a UI gap. The 'requires a refresh' complaint is almost certainly
the app polling instead of subscribing."* The app does in fact poll (§26). The
website should subscribe. See §39.

---

## 6. Forum endpoint reference — requests and responses

### F1 — `GET /courses/:courseId/forum/threads`

Sent by `ForumServiceImpl.fetchThreads`, called only by `ForumListCubit`.

```
GET /courses/19/forum/threads?page=1&limit=15&sort=latest&type=question&search=deploy
Authorization: Bearer <token>
```

Query parameters, exactly as built:

| Param | Type | Always sent? | Values | Notes |
|---|---|---|---|---|
| `page` | int | **yes** | `1`, `2`, … | 1-based |
| `limit` | int | **yes** | always `15` from this client | |
| `sort` | string | **yes** | `latest` \| `top` \| `unanswered` | default `latest`; never omitted |
| `type` | string | only when a type filter is active | `question` \| `discussion` \| `announcement` | **omitted entirely** for "All" — not sent as empty, not sent as `null` |
| `search` | string | only when non-empty after `.trim()` | free text | the trimmed value is sent, not the raw input |

The construction, verbatim — note Dart's null-aware map element `?value`, which
**drops the whole entry** when the value is null:

```dart
final trimmed = search?.trim();
queryParameters: {
  'page': page,
  'limit': limit,
  'sort': sort.apiValue,
  'type': ?type?.apiValue,                                     // dropped when null
  if (trimmed != null && trimmed.isNotEmpty) 'search': trimmed, // dropped when blank
}
```

**Parameters the endpoint's own doc comment claims but the client never
sends:** `section` and `lesson`
(`/// GET paginated threads (filter: type/sort/search/section/lesson)`).
`ForumService.fetchThreads` has no `sectionId` / `lessonId` arguments at all, so
whatever those filters do server-side is **UNVERIFIED**. The *thread model* does
parse `sectionId` and `lessonId` back (§8), and the *create* call can send them
(F2) — but no caller does. See §37.

Response — realistic, as the parser reads it:

```json
{
  "data": [
    {
      "id": 1,
      "type": "question",
      "title": "How do I deploy a Flutter app?",
      "body": "I finished the build section — what are the release steps?",
      "author": { "id": "jR4JL9s0", "name": "Asha Sharma", "image": null, "role": "student" },
      "voteCount": 3,
      "hasVoted": false,
      "replyCount": 2,
      "isAnswered": true,
      "isPinned": false,
      "isLocked": false,
      "sectionId": null,
      "lessonId": null,
      "createdAt": "2026-07-27T08:00:00.000Z",
      "editedAt": null,
      "isMine": true
    },
    {
      "id": 2,
      "type": "discussion",
      "title": "Best state management for beginners?",
      "body": "Cubit vs Riverpod — what did you settle on?",
      "author": { "id": "ins_1", "name": "Piyush Garg", "image": "https://…/piyush.jpg", "role": "instructor" },
      "voteCount": 5,
      "hasVoted": true,
      "replyCount": 0,
      "isAnswered": false,
      "isPinned": true,
      "isLocked": false,
      "createdAt": "2026-07-27T07:00:00.000Z"
    }
  ],
  "page": 1,
  "limit": 15,
  "hasMore": false
}
```

A bare array is equally acceptable. `page`, `limit` and `hasMore` are parsed by
nothing.

### F2 — `POST /courses/:courseId/forum/threads`

```
POST /courses/19/forum/threads
Content-Type: application/json

{ "type": "question", "title": "How do I deploy a Flutter app?", "body": "I finished the build section — what are the release steps?" }
```

Body, exactly as built:

| Field | Type | Sent? | Notes |
|---|---|---|---|
| `type` | string | **always** | `question` \| `discussion` \| `announcement` |
| `title` | string | **always** | already `.trim()`ed by the compose screen; UI caps at 255 chars |
| `body` | string | **always** | already `.trim()`ed; no UI length cap |
| `sectionId` | int | **never by any caller** | the service accepts it and drops it when null |
| `lessonId` | int | **never by any caller** | same |

```dart
data: {
  'type': type.apiValue,
  'title': title,
  'body': body,
  'sectionId': ?sectionId,   // dropped when null
  'lessonId': ?lessonId,     // dropped when null
}
```

Response: the created thread, bare or under `data`. Only these fields are then
used, and everything absent takes its model default:

```json
{ "id": 99, "type": "question", "title": "How do I deploy a Flutter app?",
  "body": "…", "author": { "id": "jR4JL9s0", "name": "Asha Sharma" },
  "createdAt": "2026-07-27T09:00:00.000Z" }
```

The client **prepends this object to the top of the current list, unsorted**,
without refetching — so a brand-new thread appears first even under
`sort=top`. See §13.6.

Note that a thread whose `id` is missing from the response parses to `id: 0`,
and the screen then pushes `/forum/threads/0`. Have the server always echo the
id.

### F3 — `GET /forum/threads/:threadId`

```
GET /forum/threads/1
```

No query parameters. This is the only call that returns posts.

```json
{
  "id": 1,
  "type": "question",
  "title": "How do I deploy a Flutter app?",
  "body": "I finished the build section — what are the release steps?",
  "author": { "id": "jR4JL9s0", "name": "Asha Sharma" },
  "voteCount": 3,
  "hasVoted": false,
  "replyCount": 2,
  "isAnswered": true,
  "isPinned": false,
  "isLocked": false,
  "createdAt": "2026-07-27T08:00:00.000Z",
  "editedAt": null,
  "posts": [
    {
      "id": 10,
      "body": "Run flutter build apk --release, then sign it.",
      "author": { "id": "ins_1", "name": "Piyush Garg", "role": "instructor" },
      "parentId": null,
      "isAnswer": true,
      "voteCount": 4,
      "hasVoted": false,
      "createdAt": "2026-07-27T08:10:00.000Z",
      "editedAt": null,
      "isDeleted": false
    },
    {
      "id": 11,
      "body": "That worked, thank you!",
      "author": { "id": "jR4JL9s0", "name": "Asha Sharma" },
      "parentId": 10,
      "isAnswer": false,
      "voteCount": 0,
      "createdAt": "2026-07-27T08:20:00.000Z"
    }
  ]
}
```

The posts array is read from **`posts`, then `replies`, then `comments`** — the
first of those that is a JSON list wins, and any element that is not a JSON
object is silently skipped (`whereType<Map<String, dynamic>>()`). Absent or
non-list → an empty reply list, which renders the "No replies yet" state even
on a thread whose `replyCount` says otherwise (§15.4).

### F4 — `PATCH /forum/threads/:threadId` *(implemented, never called)*

```
PATCH /forum/threads/1
{ "title": "…", "body": "…", "type": "discussion" }
```

All three fields are optional and each is dropped when null
(`{'title': ?title, 'body': ?body, 'type': ?type?.apiValue}`). Response: the
updated thread, bare or under `data`.

**Nothing in the app calls this.** The thread overflow menu offers *Delete* or
*Report* and no *Edit* (§15.5), and the only editing affordance on the whole
forum is for **replies** (F11). A thread author therefore cannot fix a typo in
their own question — they can only delete and repost. The web build should wire
this up; the endpoint is already there and the request shape is settled. See
§39.

### F5 — `DELETE /forum/threads/:threadId`

No body. Response ignored; **any 2xx is treated as success**. The thread screen
pops on success; the list screen refetches page 1 when the pop returns (§13.7).

### F6 / F7 — `POST` and `DELETE /forum/threads/:threadId/vote`

**No request body on either.** Response ignored. See §18.

### F8 — `POST /forum/threads/:threadId/report`

```
POST /forum/threads/1/report
{ "reason": "off_topic", "details": "This is a course-support question, not a discussion." }
```

| Field | Type | Sent? | Values |
|---|---|---|---|
| `reason` | string | **always** | `spam` \| `abuse` \| `off_topic` \| `other` |
| `details` | string | only when the free-text box is non-empty after trim | ≤ 1000 chars (UI cap) |

`{'reason': reason.apiValue, 'details': ?details}` — `details` is dropped when
null. The screen passes `null` explicitly when the trimmed text is empty, so an
empty string is never sent. Response ignored; any 2xx → the success snackbar
(§21).

### F9 — `POST /forum/threads/:threadId/posts`

```
POST /forum/threads/1/posts
{ "body": "That worked, thank you!", "parentId": 10 }
```

| Field | Type | Sent? | Notes |
|---|---|---|---|
| `body` | string | **always** | already trimmed; empty is refused client-side before the call |
| `parentId` | int | only for a nested reply | dropped when null → a top-level reply |

Response: the created post, bare or under `data`. The client appends it to the
flat post list, rebuilds the tree, and **increments the thread's `replyCount`
locally by 1** (§16.3).

### F10 — `GET /forum/threads/:threadId/posts` *(never called)*

The path helper exists and its doc comment marks the verb with a question mark
(`/// GET? / POST — a thread's replies`). No client code calls it and no
document confirms it exists. **UNVERIFIED.** If it does exist and it paginates,
it is the fix for §38's "a thread returns all its replies in one payload"
problem.

### F11 — `PATCH /forum/posts/:postId`

One endpoint, two jobs, and the client uses it for both — never together:

```
PATCH /forum/posts/50
{ "body": "Corrected: flutter build appbundle --release" }     // edit (author)

PATCH /forum/posts/10
{ "isAnswer": true }                                            // accept (thread author)
```

`{'body': ?body, 'isAnswer': ?isAnswer}` — each dropped when null.

| Caller | Sends | Who may |
|---|---|---|
| `ForumThreadCubit.submitReply` while `editingPost != null` | `body` only | the post's author |
| `ForumThreadCubit.toggleAnswer` | `isAnswer` only (`true` to accept, `false` to un-accept) | the **thread's** author, on a **question** thread, on a **top-level** reply |

Response: the updated post. On the edit path the client reads **only
`data.body`** from it and merges that into the existing post, discarding
everything else the server returned (including any `editedAt` the server set) —
so the "edited" marker does not appear until the next full thread fetch. On the
accept path the response is not read at all; only `result.isSuccess` is
checked.

### F12 — `DELETE /forum/posts/:postId`

No body. Response ignored. On success the client turns the post into a local
tombstone (`isDeleted: true`, `body: ''`) rather than removing the row (§20).

### F13 / F14 — `POST` and `DELETE /forum/posts/:postId/vote`

No body. Response ignored. Identical semantics to F6/F7.

### F15 — `POST /forum/posts/:postId/report`

Identical body and handling to F8.

---

## 7. Forum enums — every value, wire spelling, label, icon and colour

Three enums, all in `lib/feature/forum/models/forum_enums.dart`.

### 7.1 `ForumThreadType`

The kind of thread. Drives the badge, the compose-form selector, and the `type`
query filter.

| Enum | Wire value (`apiValue`) | UI label (detail / badge) | UI label (filter chip) | Icon | Badge colour |
|---|---|---|---|---|---|
| `question` | `question` | **Question** | **Questions** | `help_outline_rounded` | `colors.primary` — brand pink `#E91E64` |
| `discussion` | `discussion` | **Discussion** | **Discussions** | `forum_outlined` | `colors.onSurfaceVariant` — grey `#6A6F73` |
| `announcement` | `announcement` | **Announcement** | **Announcements** | `campaign_outlined` | `AppColors.ratingText` — amber `#B4690E` |

`apiValue` is simply `name`, so the wire spellings are the lowercase enum names.

**Parsing is lossy and defaults to `discussion`:**

```dart
static ForumThreadType fromJson(Object? raw) => switch (raw?.toString().toLowerCase()) {
  'question'     => ForumThreadType.question,
  'announcement' => ForumThreadType.announcement,
  _              => ForumThreadType.discussion,   // ← null, '', 'QUESTION '.trim() failure, anything unknown
};
```

So `null`, `""`, a typo, and a future fourth type all render as **Discussion**.
Note the `.toLowerCase()`: `"Question"` and `"QUESTION"` both parse correctly,
but whitespace is *not* trimmed — `" question"` becomes a Discussion. Match this
exactly on the web, including the default, or a thread the server calls
something new will render with the wrong badge instead of crashing.

The compose screen's default selection is **`question`**, not `discussion`
(`ForumThreadType _type = ForumThreadType.question;`).

The badge widget (`ForumTypeBadge`) renders a pill: background =
`colorFor(type)` at **12 % alpha**, corner radius `AppConstants.radius` (**4
px**), and a row of `[icon, gap, label]`.

| | padding (h / v) | icon size | gap | text style |
|---|---|---|---|---|
| `compact: true` (list card) | 6 / 1 | 12 | 3 | `labelSmall` (11 px, w600) → overridden to **w700**, coloured |
| `compact: false` (thread header) | 8 / 3 | 14 | 5 | `labelMedium` (12 px, w600) → overridden to **w700**, coloured |

### 7.2 `ForumSort`

Server-side ordering for the list. Sent as `?sort=`.

| Enum | Wire value | Menu label |
|---|---|---|
| `latest` | `latest` | **Latest** |
| `top` | `top` | **Top** |
| `unanswered` | `unanswered` | **Unanswered** |

Default is `latest`, and `sort` is **always** sent — there is no "no sort"
state.

Two things to be careful about:

- **"Unanswered" is a `sort`, not a filter.** It is sent as `sort=unanswered`
  on the same parameter as `latest` and `top`, so whether the server *filters
  out* answered threads or merely *ranks them last* is **UNVERIFIED**. The
  client does nothing client-side either way: whatever comes back is shown.
- It combines freely with `type`. `type=announcement&sort=unanswered` is a
  reachable, meaningless-looking request that the UI permits, because the type
  chips and the sort menu are independent controls.

### 7.3 `ForumReportReason`

The reason attached to a report. **These four strings are the complete
moderation vocabulary of the entire app** — quote them exactly.

| Enum | Wire value (`apiValue`) | Radio label shown to the user |
|---|---|---|
| `spam` | `spam` | **Spam** |
| `abuse` | `abuse` | **Abuse or harassment** |
| `offTopic` | **`off_topic`** | **Off topic** |
| `other` | `other` | **Something else** |

Note the one irregular mapping: `offTopic` serialises to **snake_case
`off_topic`**, while the other three are the bare enum name:

```dart
String get apiValue => switch (this) {
  ForumReportReason.offTopic => 'off_topic',
  _ => name,
};
```

There is no "I don't like it", no "copyright", no "self-harm", no per-reason
follow-up question. The optional free-text `details` field (≤ 1000 chars) is
the only place a reporter can say anything else.

---

## 8. `ForumThreadModel` — complete field table and alias precedence

`lib/feature/forum/models/forum_thread_model.dart`. Hand-written `fromJson`,
deliberately tolerant because the response shape is undocumented. Every field
below is optional except `id`, which defaults to `0`.

### 8.1 Field table

| Field | Dart type | Default when absent | Accepted JSON keys, **in precedence order** |
|---|---|---|---|
| `id` | `int` | `0` | `id` |
| `title` | `String` | `''` | `title` → `subject` |
| `body` | `String` | `''` | `body` → `content` → `description` |
| `type` | `ForumThreadType` | `discussion` | `type` (see §7.1) |
| `author` | `ForumAuthor` | empty author | see §10 |
| `voteCount` | `int` | `0` | `voteCount` → `upvotes` → `votes` → `score` |
| `hasVoted` | `bool` | `false` | **true if *any* of** `hasVoted`, `hasUpvoted`, `isUpvoted`, `voted` `== true` |
| `replyCount` | `int` | `0` | `replyCount` → `postsCount` → `postCount` → `repliesCount` → `answersCount` → **`posts.length` when the embedded array is non-empty** → `0` |
| `isAnswered` | `bool` | `false` | **true if any of** `isAnswered`, `isResolved`, `hasAcceptedAnswer`, `answered` `== true` |
| `isPinned` | `bool` | `false` | **true if any of** `isPinned`, `pinned` `== true` |
| `isLocked` | `bool` | `false` | **true if any of** `isLocked`, `locked` `== true` |
| `sectionId` | `int?` | `null` | `sectionId` |
| `lessonId` | `int?` | `null` | `lessonId` |
| `createdAt` | `DateTime?` | `null` | `createdAt` |
| `editedAt` | `DateTime?` | `null` | see §8.2 |
| `isMineFlag` | `bool?` | `null` | `isMine` → `mine` → `isOwn` → `isAuthor` (**only a real `bool` counts**, see §8.3) |
| `posts` | `List<ForumPostModel>` | `[]` | `posts` → `replies` → `comments`; only on F3 |

Scalar coercion rules, applied uniformly:

- **int**: a real `int` passes through; any other `num` is `.toInt()`-truncated;
  a `String` goes through `int.tryParse` (so `"42"` works, `"42.0"` does
  **not** and yields `null` → the field's default).
- **string**: `v.toString()`, and an **empty string is treated as absent** so
  the next alias in the chain is tried. `"0"` and `"false"` are non-empty and
  therefore *present*.
- **bool** (for `isMineFlag` only): `v is bool ? v : null` — a string
  `"true"` is **not** accepted and falls through to the next alias.
- **DateTime**: `v is String ? DateTime.tryParse(v) : null` — so a numeric
  epoch is **not** accepted, and an unparseable string yields `null` rather
  than throwing. Times are parsed as-is and converted with `.toLocal()` only
  at render time.

### 8.2 The `editedAt` rule

This one is not a plain alias chain and it matters:

```dart
editedAt: (json['isEdited'] == true || json['edited'] == true)
    ? (_date(json['editedAt']) ?? _date(json['updatedAt']))
    : _date(json['editedAt']),
```

- When the server sends an explicit `isEdited: true` or `edited: true`, the
  timestamp is taken from `editedAt` and **falls back to `updatedAt`**.
- When it sends neither flag, **`updatedAt` is ignored entirely** and only a
  literal `editedAt` counts.

The reason is that `updatedAt` on most rows changes for reasons that are not
edits (a vote, a reply count bump), so treating it as an edit marker would mark
every popular thread "edited". `isEdited` derives as `editedAt != null`.

The thread screen never renders an "edited" marker, so on threads this field is
parsed and unused. It *is* rendered on chat messages (§30.4).

### 8.3 Ownership — `isMineFlag`, and the fallback

```dart
bool isMine(ForumThreadModel t) =>
    t.isMineFlag ?? (t.author.id.isNotEmpty && t.author.id == currentUserId);
```

(`ForumListState.isMine`; `ForumThreadState.isMyThread` is the same expression.)

Precedence:

1. If the server sent a real boolean in `isMine` / `mine` / `isOwn` /
   `isAuthor`, **that wins outright** — including a server `false` on content
   the id comparison would call mine.
2. Otherwise compare `author.id` against the signed-in user's id, **string
   equality**, and require the author id to be non-empty.

Two consequences:

- An author object with **no `id`** (see §10 — the endpoint is free to omit it)
  makes every ownership check `false`: the student sees *Report* instead of
  *Edit* / *Delete* on their own content, and cannot accept an answer on their
  own question. Ask the backend to always send `isMine` — one boolean removes
  the whole comparison and the whole failure mode.
- `currentUserId` is `''` for a guest or an unresolved session, and `''` never
  equals a non-empty author id, so the fallback is safe rather than
  accidentally matching everything.

### 8.4 `copyWith` — which fields are mutable client-side

`ForumThreadModel.copyWith` accepts exactly: `title`, `body`, `type`,
`voteCount`, `hasVoted`, `replyCount`, `isAnswered`, `editedAt`, `posts`.
Everything else (`id`, `author`, `isPinned`, `isLocked`, `sectionId`,
`lessonId`, `createdAt`, `isMineFlag`) is carried through unchanged and **cannot
be changed locally**. That is the full list of optimistic mutations the client
is allowed to make to a thread.

### 8.5 Derived getters

| Getter | Definition |
|---|---|
| `isEdited` | `editedAt != null` |
| `isQuestion` | `type == ForumThreadType.question` |

### 8.6 Fields parsed but never displayed

| Field | Status |
|---|---|
| `isLocked` | Parsed from `isLocked` / `locked`. **Never read by any widget.** The reply composer is rendered unconditionally, so a locked thread still shows "Write a reply…" and still lets the student hit send — the `POST` presumably 403s and the student gets the generic **"Could not post reply"**. A real bug; see §36 and §39. |
| `isPinned` | Rendered as a bare `push_pin_rounded` glyph (13 px, `onSurfaceVariant`) in the thread card's badge row **only on the list**. It does **not** appear on the thread detail header, and it does **not** affect ordering — pinned threads are not floated client-side, so pinning only works if the server honours it in `sort`. |
| `sectionId`, `lessonId` | Parsed, never read, never sent by any caller. |
| `editedAt` / `isEdited` | Parsed, never rendered on a thread. |

---

## 9. `ForumPostModel` — complete field table and alias precedence

`lib/feature/forum/models/forum_post_model.dart`. A reply within a thread.

| Field | Dart type | Default | Accepted JSON keys, in precedence order |
|---|---|---|---|
| `id` | `int` | `0` | `id` |
| `body` | `String` | `''` | `body` → `content` → `message` |
| `author` | `ForumAuthor` | empty | see §10 |
| `parentId` | `int?` | `null` | `parentId` → `replyToId` |
| `isAnswer` | `bool` | `false` | **true if any of** `isAnswer`, `isAccepted`, `accepted` `== true` |
| `voteCount` | `int` | `0` | `voteCount` → `upvotes` → `votes` → `score` |
| `hasVoted` | `bool` | `false` | **true if any of** `hasVoted`, `hasUpvoted`, `isUpvoted`, `voted` `== true` |
| `createdAt` | `DateTime?` | `null` | `createdAt` |
| `editedAt` | `DateTime?` | `null` | same `isEdited`/`edited` → `editedAt` ?? `updatedAt` rule as §8.2 |
| `isDeleted` | `bool` | `false` | **true if** `isDeleted == true` **or** `deletedAt != null` (any non-null value, including `""` or `0`) |
| `isMineFlag` | `bool?` | `null` | `isMine` → `mine` → `isOwn` → `isAuthor` |
| `replies` | `List<ForumPostModel>` | `[]` | **never parsed from JSON** — built client-side by grouping on `parentId` (§17) |

Derived getters: `isEdited` = `editedAt != null`; `isReply` = `parentId != null`.

`copyWith` accepts: `body`, `isAnswer`, `voteCount`, `hasVoted`, `editedAt`,
`isDeleted`, `replies`. `id`, `author`, `parentId`, `createdAt` and
`isMineFlag` are immutable locally.

Two notes:

- **`replies` is never read from the payload.** Even if the server nests
  children inside each post, the client will not see them; it only reads the
  flat array at `thread.posts` and re-derives the tree. If the server does nest,
  flatten server-side or the grandchildren vanish.
- `isDeleted` renders a tombstone rather than removing the row (§20.3), and a
  deleted post **still occupies a slot in the tree, still sorts, and still
  carries its children**.

---

## 10. `ForumAuthor` — parsing, staff detection, display name, initials

`lib/feature/forum/models/forum_author.dart`. Used for both threads and posts,
parsed out of the **parent** object rather than being its own node — so the same
factory reads a nested user object *or* flat sibling fields.

```dart
factory ForumAuthor.fromParent(Map<String, dynamic> json) {
  final nested = _mapOf(json['author'])
      ?? _mapOf(json['user'])
      ?? _mapOf(json['student'])
      ?? _mapOf(json['createdBy']);
  …
}
```

| Field | Type | Default | Precedence |
|---|---|---|---|
| `id` | `String` | `''` | `nested.id` → `authorId` → `userId` → `''` |
| `name` | `String` | `''` | `nested.name` → `nested.fullName` → `authorName` → `''` |
| `image` | `String?` | `null` | `nested.image` → `nested.avatarUrl` → `nested.avatar` → `nested.photo` → `null` |
| `role` | `String?` | `null` | `nested.role` → `nested.accountType` → `authorRole` → `null` |

The nested object is looked for under **four** keys in order: `author`, `user`,
`student`, `createdBy`. The first one that is a JSON map wins; a `null` or a
non-map (a bare id string under `author`) is skipped and the next is tried, then
the flat fields. `id` is stringified from whatever type arrives, so an integer
user id becomes `"42"` — which then compares correctly against a stringified
`AuthUser.id`.

Empty strings count as absent at every step, so `{"author": {"name": ""}}` plus
`{"authorName": "Asha"}` yields `"Asha"`.

### 10.1 Staff detection

```dart
bool get isStaff {
  final r = role?.toLowerCase() ?? '';
  return r.contains('instructor') || r.contains('teacher')
      || r.contains('admin') || r.contains('owner') || r.contains('staff');
}
```

Five **substring** matches, case-insensitive. So `"INSTRUCTOR"`,
`"course_instructor"`, `"co-teacher"`, `"superadmin"` and `"staff_member"` all
count. A role the server spells any other way (`"tutor"`, `"mentor"`,
`"faculty"`, `"ta"`) does **not**. Reproduce the list verbatim — and if you add
to it, add to the chat copy in §23 too, which duplicates the same five
substrings independently.

`isStaff` renders a **`verified_rounded` glyph in brand pink** next to the name
— 14 px on the thread header and post tile, 13 px on the list card. There is no
text label on the forum (the chat uses a text pill instead; §30.2).

### 10.2 Display name and initials

| Getter | Rule |
|---|---|
| `displayName` | `name.isNotEmpty ? name : 'Member'` — the literal fallback string is **"Member"** |
| `initials` | Split `name.trim()` on `\s+`, drop empties, take the **first two** parts, take `part[0].toUpperCase()` from each, join. Empty → **`'?'`** |

So `"Asha Sharma"` → `"AS"`; `"asha"` → `"A"`; `"Asha  Kumari  Sharma"` →
`"AK"` (first two only); `""` → `"?"`. Note `initials` reads the **raw
`name`**, not `displayName`, so a nameless author gets `"?"` and not `"M"`.

### 10.3 The avatar

`ForumAvatar` (`forum_avatar.dart`), a circle of a caller-supplied `size`:

- **With an image** (`image != null && image.isNotEmpty`): the shared
  `AdaptiveImage` with `shape: BoxShape.circle`, `fit: BoxFit.cover`, and the
  platform's standard 200 ms fade-in, placeholder and error fallback.
- **Without**: a solid circle filled with a **name-derived tint**, containing
  the uppercase initials in white, `labelMedium` weight 700, at
  **`fontSize: size * 0.36`**.

The tint is deterministic per person so the same student is always the same
colour:

```dart
final palette = [colors.primary, colors.tertiary, colors.secondary, AppColors.ratingText];
final hash = name.codeUnits.fold<int>(0, (a, b) => a + b);
return palette[hash % palette.length];
```

In the shipped light theme that palette is
`#E91E64` (pink) · `#685C4F` (warm neutral) · `#000000` (black) ·
`#B4690E` (amber). The hash is a **sum of code units**, so it is an anagram
hash — "Asha" and "Ahsa" get the same colour. That is fine for the purpose and
worth copying verbatim so the web and the app agree on a person's colour.

Sizes used: **30 px** thread header · **28 px** post tile · **22 px** list-card
meta row.

---

## 11. Text and time formatting — `forumTimeAgo`, `stripHtml`

### 11.1 `forumTimeAgo` — the forum's relative clock

`lib/feature/forum/presentation/widgets/forum_time.dart`, complete:

```dart
String forumTimeAgo(DateTime? dt) {
  if (dt == null) return '';
  final now = DateTime.now();
  final diff = now.difference(dt.toLocal());
  if (diff.inSeconds < 45) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes}m';
  if (diff.inHours   < 24) return '${diff.inHours}h';
  if (diff.inDays    <  7) return '${diff.inDays}d';
  return DateFormat.MMMd().format(dt.toLocal());
}
```

| Age | Output | Example |
|---|---|---|
| `null` | `''` (empty — the label renders as nothing) | |
| < 45 s | **`just now`** | |
| < 60 min | `{minutes}m` | `5m` |
| < 24 h | `{hours}h` | `3h` |
| < 7 days | `{days}d` | `2d` |
| ≥ 7 days | localised **month + day**, no year | `Jul 27` |

Exact boundary behaviour to copy:

- The thresholds are **truncated integer** differences. 45–59 s renders `0m`
  (a real, reachable output). 90 s renders `1m`. 3 h 59 m renders `3h`.
- A **future** timestamp (clock skew, or a server that stamps ahead) produces a
  negative difference: `diff.inSeconds < 45` is true, so it renders **"just
  now"**. Never a negative number.
- ≥ 7 days drops the year entirely, so a thread from last year reads `Jul 27`
  with no way to tell it apart from this July. Consider adding the year past
  365 days on the web; it is a strict improvement and nothing depends on the
  current output.
- Everything is converted with `.toLocal()` first, so the rendered value is in
  the **viewer's** timezone.

This function is used in exactly three places, all forum: the thread-detail
header, the post tile, and the list card's meta row (where it is prefixed by a
hard-coded `'  ·  '` — two spaces, a middle dot, two spaces).

The chat uses **different** formatting entirely (§30.4): a wall-clock `h:mm AM`
per bubble plus a full `MMMM d, y` date divider. Do not unify them.

### 11.2 `stripHtml` — rendering a body that might be HTML

The course API returns rich text as HTML, and the app has no HTML renderer, so
thread and post bodies are passed through `stripHtml`
(`lib/core/utils/html_text.dart`) before display. Applied to:

- the thread body in the detail header,
- the thread body preview on the list card,
- every post body in the post tile.

**Not** applied to: chat message bodies (rendered raw), the quoted-reply preview
in a chat bubble, the composer prefill when editing, or the clipboard payload
(`Copy` copies the **raw** `post.body` / `message.body`, markup and all).

The algorithm:

1. If the string contains no `<`, unescape entities and `.trim()`; return.
2. Replace every closing block tag or `<br>` with `\n`. The pattern is
   `</(p|div|li|h1..h6|tr)\s*>|<br\s*/?>`, case-insensitive.
3. Strip every remaining tag with `<[^>]*>`.
4. Unescape entities.
5. Trim each line, rejoin with `\n`, collapse runs of 3+ newlines to exactly
   two, trim the whole.

Entities decoded — **this exact set and no more**:
`&nbsp;` → space, `&amp;` → `&`, `&lt;` → `<`, `&gt;` → `>`, `&quot;` → `"`,
`&#39;` → `'`, `&rsquo;` → `’`, `&mdash;` → `—`. A numeric entity such as
`&#8212;` survives as literal text.

On the web you will probably render sanitised HTML instead of stripping it —
that is an upgrade, and the right one. But **sanitise**: these bodies are
arbitrary student input, the app's own protection is that it strips all markup,
and a naive `innerHTML` on this data is a stored-XSS hole across an entire
cohort. Allow a small tag set (`p`, `br`, `strong`, `em`, `ul`/`ol`/`li`,
`code`, `pre`, `a` with `rel="nofollow noopener"` and a scheme allowlist) and
drop everything else.

---

## 12. The forum list screen, top to bottom

`ForumScreen` → `_ForumView` (`forum_screen.dart`). Note it is a **bare
`Scaffold`**, not the app's `BaseScaffoldWrapper` — so it has **no screen-level
horizontal padding**, and every row inside supplies its own 16 px.

### 12.1 App bar

- `backgroundColor: colors.surface` (`#FFFFFF`), `elevation: 0`,
  `scrolledUnderElevation: 0.5` — a hairline appears as content scrolls under.
- Leading: `arrow_back_rounded` → `context.pop()`.
- `titleSpacing: 0` — the title column starts hard against the back button.
- Title: a two-line `Column`, cross-axis start:
  - **"Discussions"** — `titleSmall` (14 px) overridden to weight **700**.
  - The course title, **only when `courseTitle?.trim().isNotEmpty == true`** —
    `labelSmall` (11 px, w600) in `onSurfaceVariant`, `maxLines: 1`, ellipsised.
- No actions.

### 12.2 Filter bar (`ForumFilterBar`) — sticky, never scrolls away

A `Container` on `colors.surface` with padding `16 / 8 / 16 / 8`
(L/T/R/B), containing two rows stacked with an 8 px gap. It sits **outside** the
scroll view as a direct child of the body `Column`, so it is permanently
visible, and is followed by a `Divider(height: 0.5, color: outlineVariant)`.

**Row 1 — search field.** A `TextField` whose controller is seeded from
`cubit.state.search` at `initState` (so the text survives a rebuild):

| Property | Value |
|---|---|
| `hintText` | **"Search discussions"** |
| `prefixIcon` | `search_rounded`, 20 px |
| `suffixIcon` | nothing while empty; a `close_rounded` (18 px) `IconButton` once there is text, which clears the controller **and** calls `applySearch('')` |
| `filled` / `fillColor` | true / `surfaceContainerHighest` (`#E3E3E3`) |
| `isDense` | true |
| `contentPadding` | vertical **10** (`spacingSm + 2`), no horizontal override |
| borders | `kPillFieldBorder` for all three states: radius `AppConstants.radius * 4` = **16 px**, `BorderSide.none` — focus reads as a fill, never a ring |
| `textInputAction` | `search` |
| `style` | `bodyMedium` (14 px) |
| `onChanged` | `cubit.applySearch` — debounced 350 ms (§13.4) |

**Row 2 — type chips + sort.** A `Row` of an `Expanded` horizontally-scrolling
chip strip and a fixed sort button, rebuilt only when `type` or `sort` changes
(`buildWhen: (p, c) => p.type != c.type || p.sort != c.sort`).

Chips, in this order — **four**, because "All" is synthetic:

| Chip | Selected when | Action |
|---|---|---|
| **All** | `state.type == null` | `cubit.setType(null)` |
| **Questions** | `state.type == question` | `cubit.setType(question)` |
| **Discussions** | `state.type == discussion` | `cubit.setType(discussion)` |
| **Announcements** | `state.type == announcement` | `cubit.setType(announcement)` |

Chip anatomy (`_TypeChip`): a `Material` + `InkWell`, radius
`AppConstants.radius * 4` = **16 px**, padding `16 / 8`, right margin 8 px,
`labelMedium` (12 px) forced to weight **700**. Selected → fill
`colors.primary` (pink) with `onPrimary` (white) text; unselected → fill
`surfaceContainerHighest` with `onSurfaceVariant` text. There is **no icon** on
the filter chips (unlike the badge).

Sort control (`_SortButton`): a `PopupMenuButton<ForumSort>` with
`initialValue: sort`, `tooltip: 'Sort'`,
`position: PopupMenuPosition.under`. Its trigger is a row of
`swap_vert_rounded` (18 px, `onSurface`), a 2 px gap, and the **current**
sort's label in `labelMedium` weight 700 — so the button reads "Latest" /
"Top" / "Unanswered". The menu lists all three labels.

### 12.3 Compose FAB

`FloatingActionButton.extended`, `backgroundColor: colors.primary`,
`foregroundColor: colors.onPrimary`, icon `add_rounded`, label **"Ask"**.

The label is always "Ask", even though the compose form defaults to Question
and can create a Discussion or Announcement. Do not derive it from state.

### 12.4 Body — the three states

The body is `Column([ForumFilterBar, Divider, Expanded(BlocBuilder)])`, and the
builder is a plain `switch` on `state.status`:

| Status | What renders |
|---|---|
| `loading` | `_ForumSkeleton` — **no pull-to-refresh**, no error affordance |
| `failure` | `RefreshIndicator(onRefresh: refresh)` wrapping `AppErrorView(failure, onRetry: retry)` — so *both* a drag and a button retry |
| `success` | `_ThreadList` |

**`_ForumSkeleton`** — a non-lazy-looking `ListView.builder` of exactly **6**
identical rows. Each row has padding `16` horizontal / `16` vertical and is a
`Row` (cross-axis start) of:

- a `ShimmerBox` **40 × 44** (standing in for the vote rail),
- a 16 px gap,
- an `Expanded` column of `ShimmerBox`es: **90 × 16**, gap 8, **∞ × 16**, gap 4,
  **200 × 14**, gap 8, **140 × 12**.

`ShimmerBox` pulses on a 1200 ms repeating controller between
`surfaceContainerHigh` (`#E9E9E9`) and that colour blended with `onSurface` at
5 % alpha. The skeleton mirrors the real card's geometry so the swap does not
jump.

**`AppErrorView`** — inside a `ScrollableStateBody` (a
`SingleChildScrollView` with `AlwaysScrollableScrollPhysics` and a
`minHeight: constraints.maxHeight` box, so the `RefreshIndicator` has something
to drag even though the content is short). Centred column, 24 px padding:
the failure's icon at **56 px** in `colors.error`, 16 px gap, the failure title
in `titleLarge` (18 px w700), 8 px gap, the message in `bodyMedium` in
`onSurfaceVariant`, 24 px gap, a `FilledButton.icon` with `refresh_rounded` and
the label **"Try again"**.

### 12.5 `_ThreadList` — populated

`RefreshIndicator(onRefresh: cubit.refresh)` wrapping a `Stack` of:

1. A `NotificationListener<ScrollNotification>` around a `ListView.builder`.
   The listener fires `cubit.loadMore()` whenever
   `metrics.pixels >= metrics.maxScrollExtent - 300` and always returns
   `false` (so the notification keeps bubbling). Note this fires on **every**
   scroll notification in the trigger zone, not once — `loadMore()` is
   self-guarding (§13.5).
2. The `ListView.builder`: `physics: AlwaysScrollableScrollPhysics` (so
   pull-to-refresh works even when the list is short),
   `padding: EdgeInsets.only(bottom: 96)` — clearance for the extended FAB —
   and `itemCount: threads.length + (hasMore ? 1 : 0)`.
   - The extra trailing item is a 16 px-padded, centred **22 × 22**
     `CircularProgressIndicator(strokeWidth: 2)`.
   - Every other index is a `ThreadCard`.
3. **When `state.isReloadingFilter`**, a `LinearProgressIndicator(minHeight: 2)`
   pinned across the very top of the `Stack` (`top/left/right: 0`). The old
   list stays fully visible and interactive underneath — a filter change never
   flashes a skeleton.

### 12.6 `_ThreadList` — empty

When `state.threads.isEmpty`, a `RefreshIndicator` wrapping a plain `ListView`
(again `AlwaysScrollableScrollPhysics`) of two children: a spacer of
**12 % of `MediaQuery.size.height`**, then a `PremiumEmptyView`.

The copy is **search-aware**:

| Condition | Title | Message |
|---|---|---|
| `state.search.isEmpty` | **"No discussions yet"** | **"Be the first to start a discussion or ask a question."** |
| `state.search.isNotEmpty` | **"No matching discussions"** | **"Try a different search or filter."** |

Icon: `forum_outlined` in both cases. `PremiumEmptyView` draws a 96 px circle
with a top-left→bottom-right gradient from `primary` at 18 % to `primary` at
6 %, the icon inside at 44 px in `primary`, then 24 px, the title in
`titleMedium` (15 px) forced to weight **800**, then 8 px and the message in
`bodyMedium` in `onSurfaceVariant`, all centred with 32 px padding. No action
button is passed, so none renders.

Note the empty state is keyed off `search` only — an active **type** or **sort**
filter with no results still shows "No discussions yet / Be the first…", which
is misleading. Worth fixing on the web: key the copy off "any filter active",
not just search.

### 12.7 `ThreadCard` anatomy

`thread_card.dart`. A `Material` on `colors.surface` + `InkWell`, wrapping a
`Container` with a **bottom** border only
(`BorderSide(color: outlineVariant, width: 0.5)`) and padding `16` horizontal /
`16` vertical. There is **no card elevation, no outline, no corner radius** —
rows are separated by hairlines, Udemy-style.

Layout is a `Row`, cross-axis **start**:

**Left — the vote rail.** A `VoteControl` in its default **vertical** axis (see
§18.4). Tapping it votes; it does **not** open the thread.

**16 px gap.**

**Right — `Expanded` column**, cross-axis start:

1. A `Wrap` (`spacing: 8`, `runSpacing: 4`, cross-axis centre) of:
   `ForumTypeBadge(compact: true)`, then `ForumAnsweredBadge(compact: true)`
   **only if `isAnswered`**, then a bare `push_pin_rounded` (13 px,
   `onSurfaceVariant`) **only if `isPinned`**. A `Wrap` rather than a `Row` so
   three badges reflow instead of overflowing on a narrow screen.
2. 4 px gap.
3. **Title** — `titleSmall` (14 px) forced to weight **700**, `height: 1.3`,
   `maxLines: 2`, ellipsised.
4. **Body preview** — rendered **only when `body.trim()` is non-empty**, after a
   3 px gap: `stripHtml(body)` in `bodySmall` (13 px) in `onSurfaceVariant`,
   `height: 1.35`, `maxLines: 2`, ellipsised. A bodyless thread draws nothing
   here and no gap (the gap lives inside the conditional block — the app's
   standing rule about collapsible sections owning their own spacing).
5. 8 px gap.
6. **Meta row** — a `Row` of:
   `ForumAvatar(size: 22)` · 8 px · the author's `displayName`
   (`labelSmall` 11 px forced to **w600**, `onSurfaceVariant`, `maxLines: 1`,
   ellipsised, inside a `Flexible`) · the pink `verified_rounded` (13 px)
   **only if `isStaff`**, preceded by a 4 px gap · the literal
   `'  ·  ' + forumTimeAgo(createdAt)` in the same meta style · a `Spacer()` ·
   `mode_comment_outlined` (14 px, `onSurfaceVariant`) · 4 px ·
   `replyCount` as a bare integer.

The reply count is never pluralised or suffixed here — it is a glyph and a
number.

### 12.8 Tapping a card

```dart
onTap: () async {
  await context.pushNamed(AppRoutes.forumThread,
      pathParameters: {'id': '${thread.id}'}, extra: thread);
  if (context.mounted) cubit.refresh();   // ← unconditional refetch of page 1
}
```

The thread summary rides along as `extra` so the detail screen paints
instantly. On return the list **always refetches page 1** — regardless of
whether anything changed. That is the mechanism by which votes, new replies and
deletions made on the detail screen show up in the list.

Two costs to be aware of, and one to fix on the web:

- Every back-navigation from a thread is one `GET /courses/:id/forum/threads`,
  even on a pure read.
- The refetch **resets pagination to page 1**. A student who scrolled to page 4,
  opened a thread and came back is returned to 15 threads and must page again.
  Worse, their scroll offset is preserved by the `ListView` while the content
  shrinks. On the web, prefer merging the returned/updated thread into the
  existing list in place. The cubit already has the method for it —
  `mergeThread(thread, {removed})` — and **nothing calls it** (§37).

---

## 13. `ForumListCubit` — state machine, filters, debounce, pagination, votes

`lib/feature/forum/cubit/forum_list_cubit.dart` + `forum_list_state.dart`.

### 13.1 State

```dart
enum ForumListStatus { loading, success, failure }
```

| Field | Type | Initial | Meaning |
|---|---|---|---|
| `status` | `ForumListStatus` | `loading` | the three-way screen state |
| `threads` | `List<ForumThreadModel>` | `[]` | the accumulated pages for the current filter set |
| `failure` | `Failure?` | `null` | populated on a cold-load failure only |
| `currentUserId` | `String` | `''` | frozen at mount |
| `type` | `ForumThreadType?` | `null` | **`null` means "All"** |
| `sort` | `ForumSort` | `latest` | |
| `search` | `String` | `''` | the **raw** input, not trimmed |
| `isLoadingMore` | `bool` | `false` | a next-page fetch is in flight |
| `hasMore` | `bool` | `false` | inferred, see §3.4 |
| `isReloadingFilter` | `bool` | `false` | a filter/sort/search change is refetching page 1 |

Private, outside the state: `_courseId`, `_page` (the highest page
successfully loaded), `_searchDebounce` (a `Timer?`).

`copyWith` needs an explicit `clearType: true` flag to move `type` back to
`null`, because `type ?? this.type` cannot express "set to null". **`failure`
has no such flag**, so once set it is never cleared — harmless only because
`status` is what the UI switches on.

### 13.2 Cold load

```
load(courseId, currentUserId)
  → emit(ForumListState(status: loading, currentUserId: …))   // a FRESH state, not copyWith
  → _fetchFirstPage()
```

Note `load` emits a brand-new `ForumListState`, discarding any previous filters
— so re-entering the screen always starts at All / Latest / no search.

`_fetchFirstPage()` with no flags:

| Result | Emission |
|---|---|
| `Success(data)` | `_page = 1`; `status: success`, `threads: data`, `hasMore: data.length >= 15`, `isReloadingFilter: false` |
| `ResultFailure(f)` | if `status` is already `success` → only `isReloadingFilter: false` (**the existing list is kept and no error is shown**); otherwise → `status: failure`, `failure: f` |

That branch is the whole error policy: **a cold load can hard-fail; a refresh or
a filter change can never destroy a list that is already on screen.** A failed
filter change is *silent* — the progress bar disappears and the old, now
wrongly-labelled list stays. Consider a toast on the web.

`retry()` is `_fetchFirstPage()`. `refresh()` is
`_fetchFirstPage(isRefresh: true)` — and **`isRefresh` is read by nothing**; the
parameter is declared and unused, so refresh and retry are literally the same
operation (§37).

### 13.3 Filter changes

```dart
void setType(ForumThreadType? type) {
  if (type == state.type) return;                       // no-op on re-tap
  emit(type == null ? state.copyWith(clearType: true) : state.copyWith(type: type));
  _fetchFirstPage(isFilter: true);
}

void setSort(ForumSort sort) {
  if (sort == state.sort) return;                       // no-op on re-tap
  emit(state.copyWith(sort: sort));
  _fetchFirstPage(isFilter: true);
}
```

Both are **immediate** (no debounce) and both are idempotent on re-selection.
`isFilter: true` emits `isReloadingFilter: true` first, which draws the 2 px
top progress bar over the retained list.

### 13.4 Search — 350 ms debounce

```dart
void applySearch(String value) {
  emit(state.copyWith(search: value));                  // ← state updates on EVERY keystroke
  _searchDebounce?.cancel();
  _searchDebounce = Timer(const Duration(milliseconds: 350),
      () => _fetchFirstPage(isFilter: true));
}
```

- `state.search` is updated **synchronously per keystroke**, so the empty-state
  copy switches to the "No matching discussions" variant immediately, before
  any request.
- Only the **fetch** is debounced, at exactly **350 ms** after the last
  keystroke. Each keystroke cancels the pending timer.
- The stored value is the **raw** input including whitespace; the trim happens
  in the service (§6/F1). So typing a single space sets `search: " "`,
  `search.isNotEmpty` is true (switching the empty copy), and the request omits
  `search` entirely. An inconsistency worth smoothing on the web: trim before
  storing.
- The timer is cancelled in `close()`.
- There is **no in-flight cancellation**: two rapid-fire filter changes issue
  two requests and the **last response to arrive wins**, not the last request
  sent. On a slow connection a stale page can land on top of a fresh one. Use
  an abort controller / request generation counter on the web.

### 13.5 Pagination

```dart
Future<void> loadMore() async {
  if (state.isLoadingMore || !state.hasMore || state.status != ForumListStatus.success) return;
  safeEmit(state.copyWith(isLoadingMore: true));
  final result = await _fetch(_page + 1);
  if (isClosed) return;
  switch (result) {
    case Success(:final data):
      _page += 1;
      safeEmit(state.copyWith(
        threads: [...state.threads, ...data],
        hasMore: data.length >= _pageSize,
        isLoadingMore: false,
      ));
    case ResultFailure():
      safeEmit(state.copyWith(isLoadingMore: false));   // silent; hasMore unchanged
  }
}
```

- Triple-guarded, which is what makes the "fires on every scroll notification"
  trigger safe.
- `_page` advances **only on success**, so a failed page N+1 can be retried by
  scrolling again.
- A failure is **silent** — no snackbar, no inline error, the spinner simply
  disappears and reappears on the next scroll into the trigger zone.
- Appended pages are **not de-duplicated by id**. If the server's ordering
  shifts between requests (a new thread arrives under `sort=latest`), the same
  thread can appear twice in the list. De-dupe by id on the web.
- The new page is appended **without re-sorting** — the client trusts the
  server's order completely and never sorts threads itself.

### 13.6 Creating a thread

```dart
Future<ForumThreadModel?> createThread({required type, required title, required body}) async {
  final result = await _service.createThread(_courseId, type: type, title: title, body: body);
  if (isClosed) return null;
  return result.when(
    success: (thread) { safeEmit(state.copyWith(threads: [thread, ...state.threads])); return thread; },
    failure: (_) => null,
  );
}
```

- **Not optimistic.** Nothing appears until the server answers with the row.
- On success the thread is **prepended**, ignoring the active `sort` and any
  active `type` filter — so creating a Discussion while the "Questions" chip is
  selected puts a Discussion at the top of a Questions list until the next
  refetch. Acceptable (it is the user's own action, and it is about to be
  refetched when they return from the thread), but do not call it correct.
- The return value is the signal for the compose screen: non-null → pop with
  the thread; null → show **"Could not create thread"**. The specific failure is
  discarded, so a 400 validation error and a dropped connection produce
  identical copy. Surface `failure.displayMessage` on the web.

### 13.7 Optimistic thread vote

```dart
Future<void> toggleVote(ForumThreadModel thread) async {
  final up = !thread.hasVoted;
  _replaceThread(_applyVote(thread, up));               // 1. paint immediately
  final result = await _service.voteThread(thread.id, up: up);
  if (isClosed) return;
  if (result.isFailure) _replaceThread(thread);         // 2. revert to the exact prior object
}

ForumThreadModel _applyVote(ForumThreadModel t, bool up) => t.copyWith(
  hasVoted: up,
  voteCount: (t.voteCount + (up ? 1 : -1)).clamp(0, 1 << 31),
);
```

- The count is **clamped to `[0, 2147483647]`**, so un-voting a thread the
  server reports at 0 cannot go negative.
- Rollback restores the **captured object**, not a recomputed value — so a
  failure is a clean revert even if the count was already odd.
- `_replaceThread` rebuilds the whole list with the one row swapped by id:
  `[for (final t in threads) if (t.id == thread.id) thread else t]`.
- **No snackbar on a failed vote.** The pill silently snaps back. That is a
  deliberate choice for a low-stakes action; keep it, but make the snap-back
  animate so it is noticeable.

### 13.8 Teardown

`close()` cancels `_searchDebounce` and calls `super.close()`. Every post-await
emission uses `safeEmit`, which no-ops when the cubit is closed — the standard
guard against emit-after-close when the user navigates away mid-request.

---

## 14. The create-thread screen — form, validation, submit

`CreateThreadScreen` (`create_thread_screen.dart`). A `StatefulWidget` with
purely local form state; the only thing it reads from the cubit is
`createThread`.

### 14.1 How it is presented — and why that matters

```dart
final cubit = context.read<ForumListCubit>();
final thread = await Navigator.of(context).push<ForumThreadModel>(
  MaterialPageRoute(builder: (_) => BlocProvider<ForumListCubit>.value(
    value: cubit, child: const CreateThreadScreen())),
);
if (thread != null && context.mounted) {
  context.pushNamed(AppRoutes.forumThread,
      pathParameters: {'id': '${thread.id}'}, extra: thread);
}
```

Three deliberate details:

- It is a **raw `Navigator.push`, not a go_router route.** The compose form has
  **no URL of its own.** On the web give it one (`/courses/:id/forum/new`) so it
  is linkable and reloadable — but preserve the behaviour below.
- The **existing `ForumListCubit` is passed down by value**, so the created
  thread lands in the same list instance the user came from and is prepended
  without a refetch.
- The route is typed `push<ForumThreadModel>`, i.e. it **pops with the created
  thread**, and the caller then immediately pushes the thread detail. So the
  flow is: list → compose → (pop) → thread detail. Back from the thread detail
  lands on the **list**, not on the compose form — the compose route is gone.

### 14.2 Local state

| Variable | Initial |
|---|---|
| `_type` | **`ForumThreadType.question`** |
| `_title` | empty `TextEditingController` |
| `_body` | empty `TextEditingController` |
| `_submitting` | `false` |

Both controllers are disposed in `dispose()`. Both fields call
`onChanged: (_) => setState(() {})` purely to re-evaluate `_valid` and repaint
the Post button — there is no per-field error display anywhere.

### 14.3 Chrome

- `Scaffold` on `colors.surface`.
- `AppBar`: `elevation: 0`, `scrolledUnderElevation: 0` (**no** scroll shadow,
  unlike the list screen's 0.5), leading `close_rounded` → `Navigator.pop()`
  with **no value** (so the caller's `thread` is null and nothing is pushed),
  title **"New post"** in `titleSmall` forced to weight 700.
- **No confirm-on-discard.** Closing with a half-written thread loses it
  silently. Add a guard on the web.

### 14.4 Form body

A `ListView` with 16 px padding all round:

1. **Label "Type"** — `labelLarge` (14 px) forced to weight 700.
2. 8 px gap.
3. **`_TypeSelector`** — a `Row` of three `Expanded` options in
   `ForumThreadType.values` order (Question, Discussion, Announcement), each
   followed by an 8 px right gap except the last.

   Each `_TypeOption` is a `Material` + `InkWell` + bordered `Container`, radius
   `AppConstants.radius * 2` = **8 px**, padding `16` vertical / `8` horizontal,
   containing a centred column of the type's icon (**20 px**), a 4 px gap, and
   the type's label in `labelMedium` (12 px) forced to weight 700.

   | | fill | border | icon + text colour |
   |---|---|---|---|
   | selected | the type's accent at **12 %** alpha | the accent, **1.5 px** | the accent |
   | unselected | `colors.surface` | `outlineVariant`, **1 px** | `onSurfaceVariant` |

   The accent is `ForumTypeBadge.colorFor(context, type)` — the same three
   colours as the badge (§7.1), so the selector and the resulting badge agree.

4. 24 px gap.
5. **Title field** — a `TextField`:
   - `maxLength: 255` with `counterText: ''` (the cap is enforced but the
     counter is hidden — the user is silently blocked at 255).
   - `textCapitalization: sentences`.
   - `style`: `titleSmall` forced to weight 700 — you type in bold.
   - **`hintText` depends on the selected type**:
     `question` → **"What's your question?"** (with a typographic apostrophe,
     `’`); any other type → **"Give it a clear title"**.
   - `filled`, `fillColor: surfaceContainerHighest`, and all three borders set
     to a radius-8 (`radius * 2`), borderless `OutlineInputBorder`.
6. 16 px gap.
7. **Body field** — a `TextField`:
   - `minLines: 5`, `maxLines: 12` (grows, then scrolls internally).
   - **No `maxLength`.** The body is uncapped client-side.
   - `textCapitalization: sentences`, `style: bodyMedium`,
     `alignLabelWithHint: true`, same fill and borderless radius-8 borders.
   - `hintText`: **"Add the details…"** (a real ellipsis character).

### 14.5 Footer and validation

```dart
bottomNavigationBar: KeyboardAwareFooter(
  showTopBorder: true,
  child: CustomButton(text: 'Post', isLoading: _submitting, onPressed: _valid ? _submit : null),
)
```

`KeyboardAwareFooter` exists because of a shipped bug: a bare
`bottomNavigationBar` is pinned to the **physical** bottom of the scaffold and
ends up *underneath* the software keyboard — which made "Post" untappable
exactly when the form was filled in. The footer wraps its child in
`Padding(bottom: MediaQuery.viewInsetsOf(context).bottom)`, tracking the
keyboard frame by frame, over a `DecoratedBox` on `colors.surface` with a
top `BorderSide(outlineVariant)`, and a `SafeArea(top: false, minimum:
EdgeInsets.all(16))` inside.

**Validation — the complete rule, and it is the only one:**

```dart
bool get _valid => _title.text.trim().isNotEmpty && _body.text.trim().isNotEmpty;
```

| Rule | Enforced? | How |
|---|---|---|
| Title non-empty after trim | ✅ | disables the Post button |
| Body non-empty after trim | ✅ | disables the Post button |
| Title ≤ 255 chars | ✅ | `maxLength` on the field (hard input cap, hidden counter) |
| Body length | ❌ | no cap at all |
| Minimum length | ❌ | a one-character title and body post fine |
| Per-field error text | ❌ | none anywhere; the button is the only feedback |
| Profanity / spam / link checks | ❌ | none |

`CustomButton` is full-width by default with a fixed height of **52 px**, corner
radius `AppConstants.radius` (4 px), label in weight 600 at 16 px. Disabled
filled state = `primary` at **50 % alpha** (so it still looks pink, just
faded). `isLoading: true` swaps the label for a 20 px
`CircularProgressIndicator(strokeWidth: 2)` in `onPrimary` plus an 8 px gap, and
also disables the press.

### 14.6 Submit

```dart
Future<void> _submit() async {
  if (!_valid || _submitting) return;                    // re-entrancy guard
  setState(() => _submitting = true);
  final thread = await context.read<ForumListCubit>().createThread(
    type: _type, title: _title.text.trim(), body: _body.text.trim());
  if (!mounted) return;
  setState(() => _submitting = false);
  if (thread != null) {
    Navigator.of(context).pop(thread);
  } else {
    context.showSnackBar('Could not create thread', isError: true);
  }
}
```

- Values are `.trim()`ed at the call site, so leading/trailing whitespace never
  reaches the server.
- On failure the form **stays open with its content intact** so the user can
  retry — good behaviour, keep it.
- The snackbar is the shared helper: it hides any current snackbar first, then
  shows a **floating** `SnackBar` for **4 seconds**, with
  `backgroundColor: colors.error` (`#B3261E`) when `isError: true`.

---

## 15. The thread screen, top to bottom

`ForumThreadScreen` → `_ThreadDetailView` (`forum_thread_screen.dart`). Again a
bare `Scaffold`, not `BaseScaffoldWrapper`.

### 15.1 App bar

- `colors.surface`, `elevation: 0`, `scrolledUnderElevation: 0.5`.
- Leading `arrow_back_rounded` → `context.pop()`.
- Title: the literal **"Thread"**, `titleSmall` forced to weight 700. **The
  thread's own title is never in the app bar** — it is in the scrolling header,
  so it scrolls away with no sticky context. Worth improving on the web.
- Actions: `_ThreadOverflow` (§15.5).

### 15.2 Body states

```dart
switch (state.status) {
  loading → const Center(child: CircularProgressIndicator())     // a bare spinner, no skeleton
  failure → RefreshIndicator(onRefresh: retry, child: AppErrorView(failure, onRetry: retry))
  success → Column([Expanded(RefreshIndicator(onRefresh: retry, child: _Content)),
                    const ForumReplyComposer()])
}
```

Two things:

- The loading state is a **centred spinner**, not a skeleton — unlike the list
  screen. With a `seed` it is skipped entirely (§16.2).
- **The `RefreshIndicator` wraps the thread content only, not the composer** —
  verbatim from the source comment: *"a drag while typing a reply shouldn't
  reload the thread out from under the draft."* Reproduce that boundary: the
  composer must not be inside the pull-to-refresh region.

Pull-to-refresh and the error button both call the same `retry()`, which is a
full `load(_threadId, currentUserId: state.currentUserId)` — **with no seed**,
so a refresh re-enters the loading state and shows the bare spinner if the
refetch is slow… except it does not, because `load` emits
`status: seed != null ? success : loading` and `retry` passes no seed, so a
refresh *does* flash the spinner over the whole thread. See §36.

### 15.3 `_Content` — the scroll view

A plain `ListView` (not `.builder` — every reply is built up front),
`physics: AlwaysScrollableScrollPhysics`,
`padding: EdgeInsets.only(bottom: 16)`, children in order:

1. **`_ThreadHeader`** (§15.4).
2. A **`Container(height: 8, color: surfaceContainerHighest)`** — a soft grey
   group separator between the question and the replies. The source calls it out
   as deliberately *"calmer than a hard rule"*.
3. A **reply-count header**, padded `16 / 16 / 16 / 8`, in `titleSmall` forced
   to weight **800**:
   - `state.posts.isEmpty` → the literal **"Replies"**
   - otherwise → **`"{thread.replyCount} reply"`** when `replyCount == 1`, else
     **`"{thread.replyCount} replies"`**.

   Note the mismatch: the *condition* tests the locally-built post tree while
   the *number* comes from `thread.replyCount`. A thread whose `replyCount` is 5
   but whose `posts` array is absent renders **"Replies"**; a thread with 3
   posts but `replyCount: 0` renders **"0 replies"** above three visible
   replies. Derive both from one source on the web.
4. **Either** the empty message **or** the post tiles:
   - Empty: a 32 px-padded, centred `Text` — **"No replies yet — be the first to
     respond."** (an em dash) in `bodyMedium` in `onSurfaceVariant`.
   - Populated: `for (final post in state.posts) ForumPostTile(post: post,
     callbacks: callbacks)` at depth 0; each tile recursively renders its own
     children (§17.4).

### 15.4 `_ThreadHeader`

A `Container` on `colors.surface`, padding `16 / 8 / 16 / 24` (L/T/R/B),
column cross-axis start:

1. A `Row` of `ForumTypeBadge(type)` (non-compact), an 8 px gap, and
   `ForumAnsweredBadge()` (non-compact) **only if `isAnswered``. Note the 8 px
   gap is a plain sibling and is drawn whether or not the answered badge
   follows — a small, harmless instance of the thing the app's own spacing rule
   warns about.
2. 8 px gap.
3. **Title** — `titleLarge` (18 px) forced to weight **800**, `height: 1.25`.
   No `maxLines`; it wraps fully.
4. 8 px gap.
5. **Author row** — `ForumAvatar(size: 30)` · 8 px · an `Expanded` row of:
   the `displayName` in `labelLarge` (14 px) forced to weight 700 (`Flexible`,
   one line, ellipsised) · the pink `verified_rounded` (14 px) after a 4 px gap
   **if `isStaff`** · an 8 px gap · `forumTimeAgo(createdAt)` in `labelSmall`
   in `onSurfaceVariant`.
6. **Body** — **only when `body.trim()` is non-empty**: a 16 px gap then
   `stripHtml(body)` in `bodyLarge` (15 px) with `height: 1.5`. No line clamp.
7. 16 px gap.
8. **`VoteControl(axis: Axis.horizontal)`** — the thread's own upvote, laid out
   as a wide pill rather than the list's vertical rail.

The header renders **no** pinned indicator, **no** locked indicator, **no**
edited marker and **no** reply-count.

### 15.5 `_ThreadOverflow` — the app-bar menu

A `PopupMenuButton<String>` with icon `more_vert_rounded`, rebuilt only when
`thread?.id` or `isMyThread` changes. It renders **nothing at all**
(`SizedBox.shrink()`) while `state.thread == null` — i.e. during a seedless
cold load.

**Exactly one item, chosen by ownership:**

| Condition | Item |
|---|---|
| `state.isMyThread` | **"Delete"** |
| otherwise | **"Report"** |

So the thread author can never report their own thread, and a non-author has no
other action. There is **no Edit** (F4 is unwired), **no Copy**, **no Share**,
**no Follow/Subscribe**, **no Lock**.

**Delete** flow:

1. `_confirm(context, title: 'Delete thread?', message: 'This removes the thread and all its replies.')`
   — an `AlertDialog` with a **"Cancel"** `TextButton` (returns false) and a
   **"Delete"** `TextButton` coloured `colors.error` (returns true). Dismissing
   by tapping outside returns `null`, coalesced to `false`.
2. On confirm, `cubit.deleteThread()`.
3. Success → `context.pop()` (back to the list, which then refetches page 1).
   Failure → snackbar **"Could not delete"** (error).

**Report** flow: `ReportSheet.show(context, subject: 'thread')` → §21.

---

## 16. `ForumThreadCubit` — load, seed, reply tree, votes, answers, edits, deletes

`lib/feature/forum/cubit/forum_thread_cubit.dart` + `forum_thread_state.dart`.

### 16.1 State

```dart
enum ForumThreadStatus { loading, success, failure }
```

| Field | Type | Initial | Meaning |
|---|---|---|---|
| `status` | `ForumThreadStatus` | `loading` | |
| `thread` | `ForumThreadModel?` | `null` | the seed, then the fetched thread |
| `posts` | `List<ForumPostModel>` | `[]` | **the two-level tree**, top-level posts each carrying `.replies` |
| `failure` | `Failure?` | `null` | |
| `currentUserId` | `String` | `''` | frozen at mount |
| `isPosting` | `bool` | `false` | a reply create **or** edit is in flight |
| `replyingTo` | `ForumPostModel?` | `null` | composer is in reply mode |
| `editingPost` | `ForumPostModel?` | `null` | composer is in edit mode |

Derived:

| Getter | Definition |
|---|---|
| `isMyThread` | `thread != null && (thread.isMineFlag ?? (author.id.isNotEmpty && author.id == currentUserId))` |
| `isMyPost(p)` | `p.isMineFlag ?? (p.author.id.isNotEmpty && p.author.id == currentUserId)` |
| `canAcceptAnswers` | **`isMyThread && thread.isQuestion`** — only the thread's author, and only on a `question` thread |

`copyWith` carries `clearReplyingTo` and `clearEditingPost` flags for the two
nullable composer slots. `failure` again has no clear flag.

### 16.2 Load, and the seed

```dart
Future<void> load(int threadId, {String currentUserId = '', ForumThreadModel? seed}) async {
  _threadId = threadId;
  emit(ForumThreadState(
    status: seed != null ? ForumThreadStatus.success : ForumThreadStatus.loading,
    thread: seed,
    currentUserId: currentUserId,
  ));

  final result = await _service.fetchThread(threadId);
  if (isClosed) return;
  switch (result) {
    case Success(:final data):
      safeEmit(state.copyWith(status: success, thread: data, posts: _buildTree(data.posts)));
    case ResultFailure(:final failure):
      if (state.thread != null) return;                  // keep the seed, show NOTHING
      safeEmit(state.copyWith(status: failure, failure: failure));
  }
}
```

The seed is the list's thread summary, arriving as route `extra`. With it, the
screen paints the full header **immediately** at `status: success` — badge,
title, author, body, vote count — with an empty reply list (so it briefly shows
"Replies" and "No replies yet — be the first to respond." even on a thread with
replies), then swaps in the real thread and its tree when the fetch lands.

**A failed fetch behind a seed is completely silent**: the `return` skips the
emission entirely, so the student sits on a stale header that says the thread
has no replies, with no error, no retry prompt, and a pull-to-refresh that is
the only way out. That is the single worst state on either surface. On the web,
show a dismissible inline banner ("Couldn't load replies — retry") over the
seeded header.

`retry()` = `load(_threadId, currentUserId: state.currentUserId)` — **seed
dropped**, so a retry or a pull-to-refresh returns to the bare spinner.

### 16.3 Posting a reply — and editing one, through the same door

`submitReply(String text)` is the composer's only entry point and it does three
different things:

```dart
final body = text.trim();
if (body.isEmpty || state.isPosting) return false;      // guard: blank, or already posting
final editing = state.editingPost;
safeEmit(state.copyWith(isPosting: true));

if (editing != null) {
  // ── EDIT path: PATCH /forum/posts/:id { body }
  final result = await _service.updatePost(editing.id, body: body);
  switch (result) {
    case Success(:final data):
      _applyPostChange(editing.id, (p) => p.copyWith(body: data.body));
      safeEmit(state.copyWith(isPosting: false, clearEditingPost: true));
      return true;
    case ResultFailure():
      safeEmit(state.copyWith(isPosting: false));       // edit mode STAYS ON
      return false;
  }
}

// ── CREATE path: POST /forum/threads/:id/posts { body, parentId? }
final result = await _service.createPost(_threadId, body: body, parentId: state.replyingTo?.id);
switch (result) {
  case Success(:final data):
    final flat = [..._flatten(state.posts), data];
    safeEmit(state.copyWith(
      posts: _buildTree(flat),
      thread: state.thread?.copyWith(replyCount: state.thread!.replyCount + 1),
      isPosting: false,
      clearReplyingTo: true,
    ));
    return true;
  case ResultFailure():
    safeEmit(state.copyWith(isPosting: false));         // reply target STAYS SET
    return false;
}
```

| Composer mode | Request | On success | On failure |
|---|---|---|---|
| neither set | `POST …/posts { body }` → top-level reply | append, rebuild tree, `replyCount + 1` | `isPosting: false`, returns `false` |
| `replyingTo` set | `POST …/posts { body, parentId }` → nested reply | same, and `clearReplyingTo` | reply target kept, so a retry stays nested |
| `editingPost` set | `PATCH /forum/posts/:id { body }` | merge **only `data.body`** into the existing post, `clearEditingPost` | edit mode kept, so a retry stays an edit |

Notes:

- **Not optimistic.** Neither path paints anything until the server answers.
  `isPosting` drives the send button's spinner (§15 / §19.2).
- The create path is the only place `replyCount` changes client-side, and it
  only ever goes **up** — deleting a reply does not decrement it (§20.3).
- `editingPost` and `replyingTo` are **mutually exclusive** by construction:
  `startReply` sets `replyingTo` and clears `editingPost`; `startEditPost` does
  the reverse; `cancelComposerAction` clears both.
- The edit path discards everything the server returned except `body`, so
  `editedAt` never arrives locally — consistent with the forum never rendering
  an "edited" marker anyway.

### 16.4 The helper that makes nesting work

```dart
void _applyPostChange(int id, ForumPostModel Function(ForumPostModel) change) {
  final flat = _flatten(state.posts).map((p) => p.id == id ? change(p) : p).toList();
  safeEmit(state.copyWith(posts: _buildTree(flat)));
}

static List<ForumPostModel> _flatten(List<ForumPostModel> tree) {
  final out = <ForumPostModel>[];
  for (final p in tree) { out.add(p); out.addAll(p.replies); }
  return out;
}
```

Every single-post mutation — vote, delete tombstone, edit body — goes through
`_applyPostChange`, which **flattens the tree, maps over the flat list, and
rebuilds the tree**. That is what lets one code path update a post whether it
sits at depth 0 or depth 1.

Two consequences to know about:

- `_flatten` only descends **one level** (`p.replies`, never
  `p.replies[i].replies`). That is safe only because `_buildTree` guarantees a
  two-level tree (§17).
- Because the tree is rebuilt, **every mutation re-sorts the top level**. Voting
  a reply up can make it jump above its siblings mid-tap (§17.3). That is
  visible and slightly disorienting; on the web, consider sorting once on load
  and holding the order stable until the next fetch.

---

## 17. The reply-tree algorithm in full

`ForumThreadCubit._buildTree(List<ForumPostModel> flat)` — the whole of the
forum's nesting behaviour. Reproduce it exactly or replies will move.

### 17.1 Inputs and output

Input: the **flat** array from `thread.posts` (or a flattened-plus-one array
after a create). Output: a list of **top-level posts only**, each carrying its
direct children in `.replies`. The tree is always **exactly two levels deep**.

### 17.2 Grouping — and how deep nesting is collapsed

```dart
final byId = {for (final p in flat) p.id: p};
final topLevel = <ForumPostModel>[];
final childrenOf = <int, List<ForumPostModel>>{};

int? topAncestor(ForumPostModel p) {
  var current = p;
  var guard = 0;
  while (current.parentId != null && guard++ < 20) {
    final parent = byId[current.parentId];
    if (parent == null) break;
    if (parent.parentId == null) return parent.id;   // found the depth-0 ancestor
    current = parent;
  }
  return current.parentId;
}

for (final p in flat) {
  if (p.parentId == null) topLevel.add(p);
  else (childrenOf[topAncestor(p) ?? p.parentId!] ??= []).add(p);
}
```

- A post with `parentId == null` is top-level.
- Any other post is **re-anchored to its nearest depth-0 ancestor**, so a
  reply-to-a-reply-to-a-reply is rendered as a direct child of the original
  top-level post. **Depth 2+ is flattened into depth 1.** There is no
  indentation beyond one level and no "continue this thread" affordance.
- The walk is guarded at **20 hops**, so a `parentId` cycle cannot hang the
  client.
- **Orphans disappear.** If `parentId` names a post that is not in the array
  (deleted, or on another page), `byId[...]` is null, the loop `break`s, and
  `topAncestor` returns `current.parentId` — an id with no entry in `topLevel`.
  Its `childrenOf` bucket is therefore never read, and the post is **silently
  dropped from the render**. It still counts toward `replyCount` (which comes
  from the server), so a thread can legitimately show "5 replies" above three
  visible ones. If the server can return a reply whose parent it did not
  include, this is a data-loss bug in the UI — attach orphans to the top level
  on the web instead of dropping them.

### 17.3 Sorting — two different orders

```dart
// children of each top-level post: OLDEST FIRST
final kids = (childrenOf[p.id] ?? [])
  ..sort((a, b) => (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0)));

// top level: ANSWER FIRST → MOST VOTED → OLDEST
result.sort((a, b) {
  if (a.isAnswer != b.isAnswer) return a.isAnswer ? -1 : 1;
  if (a.voteCount != b.voteCount) return b.voteCount.compareTo(a.voteCount);
  return (a.createdAt ?? DateTime(0)).compareTo(b.createdAt ?? DateTime(0));
});
```

| Level | Order | Tie-break chain |
|---|---|---|
| Top-level replies | accepted answer, then highest votes, then oldest | `isAnswer` desc → `voteCount` desc → `createdAt` asc |
| Nested replies | strictly chronological, oldest first | `createdAt` asc |

Missing `createdAt` sorts as `DateTime(0)` — i.e. **first** (oldest) in both
orders. A batch of replies with no timestamps therefore clusters at the top of
the nested list and at the bottom of a votes tie.

Note the naming in the source is misleading — the child comparator is called
`byNewestReply` but sorts ascending, i.e. oldest first. The behaviour is what
matters.

`List.sort` in Dart is **not stable**, so two top-level replies with the same
`isAnswer`, the same `voteCount` and the same `createdAt` can swap places
between rebuilds. Use a stable sort on the web and add `id` as a final
tie-break; the app's own house rule elsewhere is exactly this ("a promo strip
that reshuffles between rebuilds is a visible bug").

### 17.4 Rendering the tree

`ForumPostTile` is recursive and takes a `depth` (0 at the top level):

```dart
Column(children: [
  Container(margin: EdgeInsets.only(left: depth * AppConstants.spacingLg), … the post …),
  for (final reply in post.replies)
    ForumPostTile(post: reply, callbacks: callbacks, depth: depth + 1),
])
```

So depth 1 is indented by `spacingLg` = **24 px**. Because `_buildTree`
guarantees two levels, the recursion terminates at depth 1 and the maximum
indent is 24 px.

`depth` gates two actions (§19, §20):

| | depth 0 | depth 1 |
|---|---|---|
| Vote | ✅ | ✅ |
| **Reply** | ✅ | ❌ (`canReply: depth == 0`) |
| **Accept answer** | ✅ if `canAcceptAnswers` | ❌ (`canAccept: canAcceptAnswers && depth == 0`) |
| Copy / Edit / Delete / Report | ✅ | ✅ |

That is the mechanism that keeps the tree two levels deep: you cannot reply to a
reply through the UI. A `parentId` pointing at a depth-1 post can still arrive
from elsewhere (the server, another client) and is handled by the re-anchoring
in §17.2.

### 17.5 `ForumPostTile` anatomy

Per post, a `Container` with `margin-left: depth * 24`, padding `16`
horizontal / `8` vertical, and — **only when `post.isAnswer`** — a background of
`AppColors.successColor` at **6 %** alpha plus a **3 px** left border in that
same green. In the shipped light theme the green is `#006C45`.

Inside, a column:

1. **Header row**: `ForumAvatar(size: 28)` · 8 px · `displayName` in
   `labelLarge` forced to weight 700 (`Flexible`, 1 line, ellipsised) · pink
   `verified_rounded` (14 px) after 4 px **if `isStaff`** · 8 px ·
   `forumTimeAgo(createdAt)` in `labelSmall` in `onSurfaceVariant` ·
   `Spacer()` · **`_AnswerChip`** if `isAnswer` — a row of
   `check_circle_rounded` (14 px) + 3 px + the literal **"Answer"** in
   `labelSmall` forced to weight 700, all in the success green.
2. 4 px gap.
3. A block indented **`left: 36`** (aligning body text under the name, past the
   28 px avatar + 8 px gap), containing:
   - **the body** — either the tombstone **"This reply was deleted"** in
     `bodySmall` in `onSurfaceVariant`, *italic*, when `post.isDeleted`; or
     `stripHtml(post.body)` in `bodyMedium` with `height: 1.4`;
   - **and, only when not deleted**, an 8 px gap then the action row.

A deleted reply therefore shows **no actions at all** — no vote, no reply, no
copy, no report — but it still occupies a row and still renders its children
beneath it.

### 17.6 The action row

A **`Wrap`** (`spacing: 4`, `runSpacing: 4`, cross-axis centre) — deliberately
not a `Row`, so the pill plus up to three actions reflow instead of
overflowing on a narrow screen. In order:

1. `VoteControl(axis: Axis.horizontal, compact: true)`.
2. **"Reply"** (`reply_rounded`) — only at depth 0. Calls
   `cubit.startReply(post)`.
3. **"Accept"** / **"Answer"** — only at depth 0 **and** when
   `canAcceptAnswers`. Icon and label flip with state:
   not accepted → `check_circle_outline_rounded` + **"Accept"** in
   `onSurfaceVariant`; accepted → `check_circle_rounded` + **"Answer"** in the
   success green. Calls `cubit.toggleAnswer(post)`.
4. `_OverflowMenu` (§20.1).

`_ActionButton` is a low-chrome `InkWell` (radius `radius * 2` = 8 px, padding
`8` horizontal / `6` vertical) over a row of a 15 px icon, a 4 px gap, and the
label in `labelMedium` (12 px) forced to weight 600, all in one colour.

---

## 18. Voting — wire semantics, optimistic update, rollback

### 18.1 The wire

There is **one kind of vote: an upvote**, and it is a toggle expressed as two
HTTP verbs on the same path.

| Action | Request | Body | Response |
|---|---|---|---|
| Cast an upvote | `POST /forum/threads/:id/vote` or `POST /forum/posts/:id/vote` | **none** | ignored; any 2xx = success |
| Retract it | `DELETE /forum/threads/:id/vote` or `DELETE /forum/posts/:id/vote` | **none** | ignored |

There is **no** downvote, **no** `value`/`direction`/`score` field, **no**
reaction set, and **no** way to read who voted. Do not invent any of it.

```dart
Future<Result<bool>> voteThread(int threadId, {required bool up}) {
  final path = ApiEndpoints.forumThreadVote(threadId);
  return up ? _apiClient.post<bool>(path, parser: (_) => true)
            : _apiClient.delete<bool>(path, parser: (_) => true);
}
```

Because the response is discarded, **the server's authoritative count never
reaches the client**. The optimistic ±1 stands until the next
`GET /courses/:id/forum/threads` (the list) or `GET /forum/threads/:id` (the
detail). If two students vote at the same moment, each sees their own +1 and
neither sees the other's until a refetch. That is acceptable for this product
and it is why the list refetches on back-navigation (§12.8). **On the web,
have the endpoint return `{ voteCount, hasVoted }` and adopt it** — it costs
the backend nothing and removes the whole class of drift.

### 18.2 Optimistic update — thread, on the list

Covered in §13.7. The count is clamped to `[0, 2^31-1]`; rollback restores the
captured object; there is no user-visible error.

### 18.3 Optimistic update — thread and post, on the detail screen

```dart
Future<void> toggleThreadVote() async {
  final thread = state.thread;
  if (thread == null) return;
  final up = !thread.hasVoted;
  safeEmit(state.copyWith(thread: _voted(thread, up)));
  final result = await _service.voteThread(thread.id, up: up);
  if (isClosed) return;
  if (result.isFailure) safeEmit(state.copyWith(thread: thread));   // revert
}

Future<void> togglePostVote(ForumPostModel post) async {
  final up = !post.hasVoted;
  _applyPostChange(post.id, (p) => p.copyWith(
    hasVoted: up, voteCount: (p.voteCount + (up ? 1 : -1)).clamp(0, 1 << 31)));
  final result = await _service.votePost(post.id, up: up);
  if (isClosed) return;
  if (result.isFailure) _applyPostChange(post.id, (_) => post);     // revert
}
```

Identical policy in all three places: paint immediately, clamp at 0, revert to
the captured object on failure, **never surface an error**.

One extra wrinkle on posts: because `_applyPostChange` rebuilds the tree, a
successful post vote **re-sorts the top level immediately** (§17.3) — the reply
you just upvoted can jump up the page under your finger, and a failed vote
jumps it back. Freeze the order during a vote on the web.

### 18.4 `VoteControl` — the pill

`vote_control.dart`. A `Material` + `InkWell` with radius
`AppConstants.radius * 3` = **12 px**.

| | not voted | voted |
|---|---|---|
| Foreground (icon + count) | `colors.onSurfaceVariant` (`#6A6F73`) | `colors.primary` (`#E91E64`) |
| Background | `colors.surfaceContainerHighest` (`#E3E3E3`) | `colors.primary` at **12 %** alpha |

Contents: `arrow_upward_rounded` at **18 px** (16 px when `compact`), then a
`SizedBox` of width 4 (horizontal axis) or 0 (vertical) and height 1, then the
raw integer count in `labelMedium` (12 px) forced to weight **700**.

| Variant | Axis | Padding (h / v) | Used by |
|---|---|---|---|
| default | vertical | 10 / 8 | the list card's left rail |
| `axis: horizontal` | horizontal | 10 / 8 | the thread-detail header |
| `axis: horizontal, compact: true` | horizontal | 8 / 4 | the post tile's action row |

There is no separate "voted" glyph — the same up-arrow fills pink. The count is
never abbreviated (no "1.2k"); a four-digit count widens the pill.

---

## 19. Accepted answers — who, when, and the local invariant

### 19.1 Permission

```dart
bool get canAcceptAnswers => isMyThread && (thread?.isQuestion ?? false);
```

Two conditions, **both** required:

1. The caller is the thread's author (§8.3 — the server's `isMine` wins, else a
   string id comparison).
2. The thread's `type` is `question`. A Discussion or an Announcement can never
   have an accepted answer through the UI, even for its author.

Plus a third from the render layer: the reply must be at **depth 0**
(`canAccept: callbacks.canAcceptAnswers && depth == 0`).

Nobody else can accept — not an instructor, not an admin. (Whether staff can
server-side is **UNVERIFIED**; the app never offers it.)

### 19.2 The request and the local reconciliation

```dart
Future<void> toggleAnswer(ForumPostModel post) async {
  final accept = !post.isAnswer;
  final result = await _service.updatePost(post.id, isAnswer: accept);
  if (isClosed) return;
  if (result.isFailure) return;                     // silent no-op, nothing painted
  final flat = _flatten(state.posts).map((p) =>
      p.id == post.id ? p.copyWith(isAnswer: accept)
                      : (accept && p.isAnswer ? p.copyWith(isAnswer: false) : p)).toList();
  safeEmit(state.copyWith(
    posts: _buildTree(flat),
    thread: state.thread?.copyWith(isAnswered: accept),
  ));
}
```

- Sends `PATCH /forum/posts/:id { "isAnswer": true | false }` — nothing else.
- **Not optimistic**: nothing changes until the server says OK, and a failure is
  **completely silent** (no snackbar, no revert needed since nothing moved).
- On success the client enforces the **one-answer-per-thread invariant
  locally**: the target post is set to `accept`, and *if accepting*, every other
  post that was `isAnswer` is cleared. Un-accepting clears only the target.
- The thread's `isAnswered` is flipped to match, which drives the green
  "Answered" badge in the header (and on the list, once it refetches).
- The tree is then rebuilt, so the new answer **jumps to the top** of the reply
  list (§17.3) and the old one drops back into vote order.

Whether the server enforces the same one-answer rule is **UNVERIFIED**. The
client assumes it does; if it does not, two accepted answers can coexist
server-side and the next fetch will show both green.

### 19.3 What "answered" looks like

| Element | Where | Appearance |
|---|---|---|
| `ForumAnsweredBadge` | thread-detail header (non-compact), list card (compact) | success-green pill: fill at 12 % alpha, radius 4 px, `check_circle_rounded` + the literal **"Answered"** in weight 700 |
| Accepted-reply highlight | the post tile | background = success green at **6 %** alpha, plus a **3 px** left border in full green |
| `_AnswerChip` | the post tile's header row, far right | `check_circle_rounded` (14 px) + 3 px + **"Answer"** in `labelSmall` weight 700, green |
| Accept action | the post tile's action row, depth 0, author only | `check_circle_outline_rounded` + **"Accept"** (grey) ⇄ `check_circle_rounded` + **"Answer"** (green) |
| Sort effect | top-level reply order | accepted answer always first |

Success green: `AppColors.successColor(context)` → `#006C45` in the light theme
the app ships (the theme is forced to light).

---

## 20. Editing and deleting on the forum

### 20.1 The post overflow menu

`_OverflowMenu` — a `PopupMenuButton<String>` with icon `more_horiz_rounded`
(18 px, `onSurfaceVariant`) and `tooltip: 'More'`. Items depend on ownership:

| Item | Shown when | Action |
|---|---|---|
| **"Copy"** | **always** | `Clipboard.setData(ClipboardData(text: post.body))` then the snackbar **"Copied to clipboard"** (not an error) |
| **"Edit"** | `isMine(post)` | `cubit.startEditPost(post)` |
| **"Delete"** | `isMine(post)` | the confirm dialog, then `cubit.deletePost(post)` |
| **"Report"** | **NOT** `isMine(post)` | `ReportSheet.show(context, subject: 'reply')` |

So it is always *either* {Copy, Edit, Delete} *or* {Copy, Report} — never both
halves, and a student can never report their own reply.

Note **Copy copies the raw `post.body`**, not the `stripHtml`'d text the user is
looking at. If the body is HTML, the clipboard gets tags. Copy the rendered text
on the web.

### 20.2 Editing a reply

`startEditPost(post)` sets `editingPost` and clears `replyingTo`. The composer
listens for the change and, when `editingPost` becomes non-null:

```dart
_controller.text = state.editingPost!.body;                       // raw body, markup included
_controller.selection = TextSelection.collapsed(offset: _controller.text.length);
_focusNode.requestFocus();
```

— prefills with the **raw** body, puts the caret at the end, and opens the
keyboard. The `listenWhen` is `p.editingPost?.id != c.editingPost?.id`, so
re-selecting Edit on the **same** post does not re-prefill (and therefore does
not clobber an in-progress edit). Leaving edit mode does **not** clear the field
— the text stays and would be posted as a *new* reply if the user then hits
send. A real trap; clear the field on cancel on the web.

Submitting sends `PATCH /forum/posts/:id { body }` and merges only `data.body`
back (§16.3). There is no edit window, no "edited" marker on the forum, no
revision history.

### 20.3 Deleting a reply

```dart
Future<void> _confirmDeletePost(context, cubit, post) async {
  final ok = await _confirm(context, title: 'Delete reply?',
                            message: 'This reply will be removed.');
  if (!ok) return;
  final done = await cubit.deletePost(post);
  if (!done && context.mounted) context.showSnackBar('Could not delete reply', isError: true);
}

// cubit
Future<bool> deletePost(ForumPostModel post) async {
  final result = await _service.deletePost(post.id);
  if (isClosed) return false;
  if (result.isFailure) return false;
  _applyPostChange(post.id, (p) => p.copyWith(isDeleted: true, body: ''));
  return true;
}
```

- **Confirm first**: `AlertDialog` titled **"Delete reply?"**, body **"This
  reply will be removed."**, `Cancel` / `Delete` (the latter in `colors.error`).
  Dismiss-by-tap-outside counts as Cancel.
- On success the post becomes a **local tombstone**: `isDeleted: true` and
  `body: ''`. The row is **not removed** — it keeps its position, keeps its
  children, and renders "This reply was deleted" with no actions (§17.5).
- `thread.replyCount` is **not decremented**, so the header can read "3 replies"
  above two live replies and one tombstone. Arguably correct (the tombstone *is*
  a row) — just be deliberate about it.
- On failure: snackbar **"Could not delete reply"** and nothing changes.

### 20.4 Deleting a thread

Covered in §15.5. Note the asymmetry: a **reply** delete leaves a tombstone,
a **thread** delete pops the screen and the list refetches, so the thread simply
vanishes. And the cubit's `deleteThread()` neither emits nor notifies the list —
`ForumListCubit.mergeThread(thread, removed: true)` exists for exactly this and
is never called (§37).

### 20.5 What cannot be edited or deleted

| | Edit | Delete |
|---|---|---|
| Own thread | ❌ **no UI** (F4 unwired) | ✅ |
| Own reply | ✅ | ✅ (tombstone) |
| Someone else's thread | ❌ | ❌ |
| Someone else's reply | ❌ | ❌ |
| Own chat message | ✅ | ✅ (tombstone) |

---

## 21. The report sheet — reasons, copy, request, and what happens next

`ReportSheet` (`report_sheet.dart`) is the app's **only** user-reporting UI, and
it serves the forum only — thread and reply. There is no report affordance in
the chat, and none on course reviews. That gap is the subject of §32.

### 21.1 Presentation

```dart
static Future<(ForumReportReason, String)?> show(BuildContext context,
    {required String subject}) {
  return showModalBottomSheet<(ForumReportReason, String)>(
    context: context,
    isScrollControlled: true,
    backgroundColor: context.colors.surface,
    showDragHandle: true,
    builder: (_) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ReportSheet(subject: subject),
    ),
  );
}
```

A modal bottom sheet with the platform drag handle, `isScrollControlled` so it
can grow past half height, and a bottom pad equal to the keyboard inset so the
details field and the button clear the keyboard. It returns a **tuple** of
`(reason, detailsText)` — or `null` if dismissed.

`subject` is a **lowercase noun interpolated into the title**, and there are
exactly two call sites:

| Call site | `subject` | Title rendered |
|---|---|---|
| thread app-bar menu → Report | `'thread'` | **"Report thread"** |
| post overflow menu → Report | `'reply'` | **"Report reply"** |

### 21.2 Layout and copy

A `SafeArea(top: false)` around a `Padding` of `24 / 0 / 24 / 24`
(L/T/R/B — no top pad, the drag handle supplies it), column cross-axis start:

1. **Title** — `"Report {subject}"` in `titleMedium` (15 px) forced to weight
   **800**.
2. 8 px gap.
3. **A `RadioGroup<ForumReportReason>`** of four `RadioListTile`s, one per
   `ForumReportReason.values` in declaration order, each `dense: true` with
   `contentPadding: EdgeInsets.zero` and its label in `bodyMedium`:

   | Order | Label | Sent as |
   |---|---|---|
   | 1 | **Spam** | `spam` |
   | 2 | **Abuse or harassment** | `abuse` |
   | 3 | **Off topic** | `off_topic` |
   | 4 | **Something else** | `other` |

   **No reason is preselected** (`_reason` starts `null`).
4. 8 px gap.
5. **Details field** — a `TextField`, `maxLines: 3`, `maxLength: 1000` with
   `counterText: ''` (cap enforced, counter hidden), `style: bodyMedium`,
   `hintText: 'Add details (optional)'`, filled with
   `surfaceContainerHighest`, and all three borders a borderless
   `OutlineInputBorder` at radius `radius * 2` = **8 px**.
6. 16 px gap.
7. **`CustomButton(text: 'Submit report')`** — full width, 52 px,
   **disabled until a reason is chosen** (`onPressed: _reason == null ? null :
   …`). Pressing it pops the sheet with `(_reason!, _details.text.trim())`.

There is no cancel button; dismissal is by drag or scrim tap, which returns
`null`.

### 21.3 The request and the result copy

Both call sites do the same thing:

```dart
final result = await ReportSheet.show(context, subject: 'reply');   // or 'thread'
if (result == null || !context.mounted) return;
final ok = await cubit.reportPost(post, result.$1,
    details: result.$2.isEmpty ? null : result.$2);
if (context.mounted) {
  context.showSnackBar(ok ? 'Thanks — report submitted' : 'Could not submit report',
      isError: !ok);
}
```

| Outcome | Snackbar | Style |
|---|---|---|
| any 2xx | **"Thanks — report submitted"** (em dash) | normal |
| any failure | **"Could not submit report"** | error (red background) |

Request: `POST /forum/threads/:id/report` or `POST /forum/posts/:id/report`
with `{ "reason": "<wire>", "details": "<text>" }`, `details` omitted when the
trimmed text is empty. Response body ignored entirely.

### 21.4 What happens after — and what does not

- **Nothing changes on screen.** The reported thread or reply is not hidden, not
  greyed, not marked "reported", and not collapsed. Re-opening the overflow menu
  offers **Report** again, and there is no client-side record that the user
  already reported it — so duplicate reports are trivially easy to send. Whether
  the server de-duplicates is **UNVERIFIED**.
- **The reporter is not told the outcome.** There is no "we reviewed this"
  follow-up notification the student receives (see §31.3).
- **There is no "block user"**, no "mute thread", no "hide this" and no appeal
  path anywhere in the app.

---

## 22. Chat endpoint reference — requests and responses

### C1 — `GET /courses/:courseId/chat/messages`

```
GET /courses/19/chat/messages?page=1&limit=30
Authorization: Bearer <token>
```

| Param | Always sent? | Value |
|---|---|---|
| `page` | **yes** | `1` on load and on every poll; `_latestPage + 1` on "load older" |
| `limit` | **yes** | always `30` from this client |

No `since`, no `after`, no `cursor`, no `order` — see §27 for why that is a
problem.

```json
{
  "data": [
    {
      "id": 1,
      "body": "Welcome everyone to the course!",
      "sender": { "id": "ins_1", "name": "Piyush Garg", "image": "https://…/piyush.jpg", "role": "instructor" },
      "parentId": null,
      "createdAt": "2026-07-27T09:00:00.000Z",
      "editedAt": null,
      "isDeleted": false,
      "isMine": false
    },
    {
      "id": 2,
      "body": "Thanks, excited to get started!",
      "sender": { "id": "jR4JL9s0", "name": "Asha Sharma" },
      "parentId": 1,
      "parent": { "id": 1, "body": "Welcome everyone to the course!", "sender": { "name": "Piyush Garg" } },
      "createdAt": "2026-07-27T09:05:00.000Z",
      "isMine": true
    }
  ],
  "page": 1,
  "limit": 30,
  "hasMore": false
}
```

A bare array is equally acceptable. `hasMore` is not read.

### C2 — `POST /courses/:courseId/chat/messages`

```
POST /courses/19/chat/messages
Content-Type: application/json

{ "body": "Great, see you all in class", "parentId": 2 }
```

| Field | Sent? | Notes |
|---|---|---|
| `body` | **always** | trimmed; empty refused client-side |
| `parentId` | only in quote-reply mode | dropped when null |

`{'body': body, 'parentId': ?parentId}`.

Response: the created message, bare or under `data`. It is merged into the list
by id (§26.5) and becomes the read marker (§28).

**The backend also accepts multipart with up to 10 files on this endpoint**
(`lib/temp.md` §4: *"POST courses/:courseId/chat/messages // send (multipart, up
to 10 files)"*). **The app never sends multipart** — the composer has no
attachment button and `ChatMessageModel` has no attachment field, so an
attachment sent by another client would arrive and be invisible. The field
names, limits and response shape for attachments are **UNVERIFIED**. See §38.

### C3 — `PATCH /courses/:courseId/chat/messages/:messageId`

```
PATCH /courses/19/chat/messages/2
{ "body": "Thanks — really excited to get started!" }
```

`body` is the **only** field sent (`data: {'body': body}`) — always present,
never optional. Author-only per the backend guide.

Response: the updated message. Unlike the forum's edit path, the **whole parsed
object replaces the old one** by id in the merge (§26.5), so a server-set
`isEdited`/`editedAt` **does** take effect immediately and the bubble gains its
"edited ·" prefix without waiting for a poll.

### C4 — `DELETE /courses/:courseId/chat/messages/:messageId`

No body. Response ignored. On success the client sets `isDeleted: true` locally
(a tombstone, §26.4) without waiting for a poll.

### C5 — `POST /courses/:courseId/chat/read`

```
POST /courses/19/chat/read
{ "lastReadMessageId": 42 }
```

One field, always sent, always an int. Response ignored. Called fire-and-forget
— **the returned `Future` is never awaited and its failure is never observed**
(§28.2).

### C6 — `GET /courses/:courseId/chat/unread` *(never called)*

Implemented in the service with a deliberately tolerant parser, and called by
nothing:

```dart
static int _parseCount(dynamic json) {
  if (json is num) return json.toInt();                       // a bare 3
  if (json is Map<String, dynamic>) {
    final v = json['count'] ?? json['unread'] ?? json['unreadCount'];
    if (v is num) return v.toInt();                           // { count | unread | unreadCount }
    final meta = json['meta'];
    if (meta is Map && meta['total'] is num) return (meta['total'] as num).toInt();
  }
  return 0;                                                   // anything else
}
```

So four shapes are accepted — a bare number, `{ "count": n }`,
`{ "unread": n }`, `{ "unreadCount": n }`, or a paginated
`{ "meta": { "total": n } }` — and anything unrecognised yields **0**, never an
error. **Which one the server actually returns is UNVERIFIED.**

### C7 — `GET /courses/:courseId/chat/members`

```
GET /courses/19/chat/members?page=1&limit=50
```

Called **once per chat screen mount**, always page 1, always limit 50, and only
`data.length` is used.

```json
{ "data": [
    { "id": "jR4JL9s0", "name": "Asha Sharma", "image": null, "role": "student" },
    { "id": "ins_1", "name": "Piyush Garg", "image": "https://…/piyush.jpg", "role": "instructor" }
  ], "page": 1, "limit": 50, "hasMore": false }
```

### C8 — `GET /chat/unread` *(a path constant only)*

`ApiEndpoints.chatUnread = '/chat/unread'` exists. **No service method, no
model, no caller.** Per the backend guide it returns "unread across every room
the user is in" — the natural source for a badge on the classroom FAB or a
global indicator. Shape **UNVERIFIED**. See §28.3 and §39.

### C9 — `GET /courses/:courseId/chat/stream` *(SSE, not in the client)*

The backend guide documents it and even supplies the client snippet:

```dart
final request = http.Request('GET', Uri.parse('$baseUrl/courses/$courseId/chat/stream'))
  ..headers['Authorization'] = 'Bearer $token';
final response = await client.send(request);
response.stream.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
  if (line.startsWith('data:')) {
    final payload = jsonDecode(line.substring(5));
    // append to message list, bump unread badge
  }
});
```

So: a plain `text/event-stream` with `data:`-prefixed JSON lines, bearer auth in
the header. The **event payload shape is UNVERIFIED** — presumably the same
message object as C1, but nobody has parsed it. The app does not open this
stream; it polls C1 instead (§26.2). The website should subscribe — the app
already has SSE plumbing for notifications
(`GET /notifications/stream`, see `09-notifications.md` (Notifications)), so the
pattern is proven in this codebase, just not wired here.

---

## 23. `ChatMessageModel` — complete field table and alias precedence

`lib/feature/chat/models/chat_message_model.dart`. Same tolerance philosophy as
the forum models, with a slightly different alias set — note in particular that
a chat body accepts **four** key spellings and a forum body accepts three.

### 23.1 The nested lookups

```dart
final sender = _mapOf(json['sender'])
    ?? _mapOf(json['user'])
    ?? _mapOf(json['author'])
    ?? _mapOf(json['student'])
    ?? _mapOf(json['member']);                       // FIVE keys — 'member' is chat-only
final parent = _mapOf(json['parent']) ?? _mapOf(json['replyTo']);
final parentSender = parent == null ? null
    : (_mapOf(parent['sender']) ?? _mapOf(parent['user']) ?? _mapOf(parent['author']));
```

### 23.2 Field table

| Field | Type | Default | Accepted keys, in precedence order |
|---|---|---|---|
| `id` | `int` | `0` | `id` |
| `body` | `String` | `''` | `body` → `message` → `content` → `text` |
| `senderId` | `String` | `''` | `sender.id` → `senderId` → `userId` → `authorId` |
| `senderName` | `String` | `''` | `sender.name` → `sender.fullName` → `senderName` → `authorName` |
| `senderImage` | `String?` | `null` | `sender.image` → `sender.avatarUrl` → `sender.avatar` → `sender.photo` → `senderImage` |
| `senderRole` | `String?` | `null` | `sender.role` → `sender.accountType` → `senderRole` → **`role`** (a top-level key, unlike the forum) |
| `parentId` | `int?` | `null` | `parentId` → `replyToId` |
| `parentBody` | `String?` | `null` | `parent.body` → `parent.message` → `parent.content` (from `parent` or `replyTo`) |
| `parentSenderName` | `String?` | `null` | `parent.sender.name` (or `parent.user.name` / `parent.author.name`) → `parent.senderName` |
| `createdAt` | `DateTime?` | `null` | `createdAt` → **`sentAt`** |
| `editedAt` | `DateTime?` | `null` | same `isEdited`/`edited` → `editedAt` ?? `updatedAt` rule as §8.2 |
| `isDeleted` | `bool` | `false` | **true if any of** `isDeleted == true`, **`deleted == true`**, `deletedAt != null` |
| `isMineFlag` | `bool?` | `null` | `isMine` → `mine` → `isOwn` → `isAuthor` |

Differences from the forum models worth noting because they will bite a
shared-code approach:

- The sender node has a **fifth** key, `member`.
- `senderRole` falls back to a **top-level `role`**; `ForumAuthor.role` falls
  back to `authorRole` instead.
- `createdAt` accepts **`sentAt`**; the forum does not.
- `isDeleted` accepts **`deleted`**; `ForumPostModel.isDeleted` does not.
- Scalar coercion is identical (int via `int.tryParse` for strings, empty
  string = absent, `DateTime.tryParse` on strings only, bool must be a real
  bool).

### 23.3 Derived getters

| Getter | Definition |
|---|---|
| `isEdited` | `editedAt != null` |
| `isReply` | `parentId != null` |
| `isFromStaff` | `senderRole` lowercased **contains** any of `instructor`, `teacher`, `admin`, `owner`, `staff` — the same five substrings as `ForumAuthor.isStaff`, **duplicated independently** in this class |

### 23.4 `copyWith` — the three mutable fields

`ChatMessageModel.copyWith` accepts exactly **`body`, `editedAt`,
`isDeleted`**. Everything else — id, sender identity, parent quote, `createdAt`,
`isMineFlag` — is immutable locally. That is a tighter surface than the forum
post's, and it is the complete list of local mutations the chat is allowed.

### 23.5 `senderImage` is parsed and never rendered

There is **no avatar anywhere in the chat UI.** Grep confirms `senderImage` is
read in `fromJson`, stored, carried through `copyWith`, and displayed by
nothing: `chat_message_bubble.dart` contains no `AdaptiveImage`, no
`CircleAvatar`, no `Image`. The widget's own doc comment
(*"others left (neutral surface) with an avatar + name"*) is aspirational.

What *is* there in the avatar's place is a **36 px empty gutter**: a
`SizedBox(width: 36)` before other people's bubbles, and a matching
`padding: EdgeInsets.only(left: 36)` on the sender-name row. So the layout is
already reserving avatar space. On the web, **draw the avatar** — the data is
there, the space is there, and `ForumAvatar`'s initials-with-derived-tint
fallback (§10.3) is the obvious component to reuse so a person looks the same in
both surfaces.

### 23.6 The quoted-reply data problem

A quote-reply renders `parentBody` and `parentSenderName` — fields that come
from an **embedded `parent` / `replyTo` object** the server must include on each
message. There is **no separate lookup**: the client never fetches the parent by
`parentId`, and there is no client-side scan of the loaded list to find it. So:

- If the server sends `parentId` but no `parent` object, the bubble renders the
  quote block with **no name** and the literal fallback body **"Replied
  message"**.
- If the parent is older than the loaded window, that is still the outcome —
  correctly, since there is nothing to show.

On the web you have the loaded list in hand; fall back to looking `parentId` up
locally before showing "Replied message". And ask the backend to always embed at
least `{ id, body, sender: { name } }` for the parent.

---

## 24. `ChatMemberModel` — field table, and the one thing it is used for

`lib/feature/chat/models/chat_member_model.dart`, quoted almost in full because
it is short and its shape matters:

```dart
factory ChatMemberModel.fromJson(Map<String, dynamic> json) {
  final user = json['user'] is Map<String, dynamic> ? json['user'] as Map<String, dynamic>
             : json['student'] is Map<String, dynamic> ? json['student'] as Map<String, dynamic>
             : json;                                    // ← falls back to the row itself
  return ChatMemberModel(
    id:    (user['id'] ?? json['userId'] ?? '').toString(),
    name:  (user['name'] ?? user['fullName'] ?? '').toString(),
    image: (user['image'] ?? user['avatarUrl'] ?? user['avatar'])?.toString(),
    role:  (user['role'] ?? user['accountType'] ?? json['role'])?.toString(),
  );
}
```

| Field | Type | Default | Precedence |
|---|---|---|---|
| `id` | `String` | `''` | `user.id` → `userId` → `''` |
| `name` | `String` | `''` | `user.name` → `user.fullName` → `''` |
| `image` | `String?` | `null` | `user.image` → `user.avatarUrl` → `user.avatar` |
| `role` | `String?` | `null` | `user.role` → `user.accountType` → `role` |

`user` is `json['user']`, else `json['student']`, else **the row itself** — so a
flat member row (`{ "id": "u1", "name": "Asha" }`) and a wrapped one
(`{ "user": { … } }`) both parse. Note this parser is **less** careful than the
others: it uses `??` on raw values rather than an empty-string-is-absent helper,
so an explicit `"name": ""` stops the chain and yields `''` rather than trying
`fullName`.

### 24.1 It is used for exactly one number

```dart
Future<void> _loadMemberCount() async {
  final result = await _service.fetchMembers(_courseId);      // page 1, limit 50
  if (isClosed) return;
  if (result case Success(:final data)) {
    safeEmit(state.copyWith(memberCount: data.length));       // ← the ONLY use
  }
}
```

`name`, `image` and `role` are parsed and **never read**. There is no members
list screen, no roster, no presence, no "who's online".

Three real consequences:

1. **The count is capped at 50.** `limit` is never overridden and no second page
   is fetched, so a cohort of 120 shows **"50 members"**. That is a
   straightforward bug. On the web, read `total` from the envelope (or call with
   `limit=1` and read `total`) instead of counting rows.
2. It is fetched **once per screen mount**, fire-and-forget, after the first
   successful message load — not on poll, not on resume. A student joining
   mid-session does not change the number until the screen is reopened.
3. A failure is **silent**: `memberCount` stays `null` and the subtitle falls
   back (§25.1).

---

## 25. The chat screen, top to bottom

`ChatScreen` → `_ChatView` (`chat_screen.dart`). Bare `Scaffold` on
`colors.surface`.

### 25.1 App bar

- `elevation: 0`, `scrolledUnderElevation: 0` (**no** scroll shadow at all,
  unlike the forum screens), `titleSpacing: 0`.
- Leading `arrow_back_rounded` → `context.pop()`.
- Title: a two-line column:
  - **"Course chat"** in `titleSmall` forced to weight 700.
  - A subtitle in `labelSmall` in `onSurfaceVariant`, one line, ellipsised,
    with a **three-way fallback**:

    | Condition | Subtitle |
    |---|---|
    | `courseTitle?.trim().isNotEmpty == true` | the course title |
    | else if `memberCount != null` | **`"{n} members"`** |
    | else | the literal **"Discussion"** |

    Never pluralised — `1 members` is reachable.
- No actions. **No unread badge, no member avatars, no overflow menu, no "view
  members".**

The subtitle's `BlocBuilder` rebuilds when `memberCount` changes **or**, only
when `courseTitle == null`, when the message count changes — a narrow
`buildWhen` so the header does not rebuild on every poll.

### 25.2 Body states

```dart
switch (state.status) {
  loading → const Center(child: CircularProgressIndicator())
  failure → AppErrorView(failure: state.failure!, onRetry: context.read<ChatCubit>().retry)
  success → Column([Expanded(child: _MessageList(state: state)), const ChatComposer()])
}
```

- Loading is a bare centred spinner — **no skeleton** for the chat.
- **The failure state has no `RefreshIndicator`** (both forum screens do): the
  **"Try again"** button is the only way to recover. Intentional or not, it is
  the shipped behaviour.
- **There is no pull-to-refresh on the success state either.** The list is
  `reverse: true` and a downward drag at the bottom is the "scroll to newest"
  gesture, so a refresh gesture would fight it. Freshness comes from the poll
  (§26.2), and "load older" comes from scrolling up (§27).

### 25.3 Visibility-driven polling — the `RouteAware` + lifecycle wiring

`_ChatViewState` mixes in **both** `WidgetsBindingObserver` and `RouteAware`:

```dart
void initState()            { WidgetsBinding.instance.addObserver(this); }
void didChangeDependencies(){ final r = ModalRoute.of<void>(context);
                              if (r != null) AppRouter.routeObserver.subscribe(this, r); }
void dispose()              { WidgetsBinding.instance.removeObserver(this);
                              AppRouter.routeObserver.unsubscribe(this); }

void didChangeAppLifecycleState(AppLifecycleState s) {
  if (!mounted) return;
  s == AppLifecycleState.resumed ? cubit.resumePolling() : cubit.pausePolling();
}
void didPushNext() => cubit.pausePolling();     // another route covered us
void didPopNext()  => cubit.resumePolling();    // it went away
```

So the poll runs **only while the chat is the visible, foregrounded route**:

| Event | Effect |
|---|---|
| App backgrounded / inactive / paused / detached / hidden | `pausePolling()` |
| App resumed | `resumePolling()` — an **immediate** catch-up fetch, then the cadence resumes |
| Another route pushed over the chat | `pausePolling()` |
| That route popped, chat visible again | `resumePolling()` — immediate catch-up, then cadence |
| Chat screen popped | `BlocProvider` disposes the cubit → `close()` cancels the timer |

`AppRouter.routeObserver` is a shared
`RouteObserver<ModalRoute<void>>` registered in the router's `observers` list —
i.e. the chat needs a route observer installed app-wide to work. On the web the
equivalents are the Page Visibility API (`document.visibilityState`) for
background/foreground and a route-change subscription (or simply unmounting the
subscription with the component) for "covered by another route".

Note the source comments say "the 30s poll"; the constant is **20 s** (§26.2).
The comments are stale.

### 25.4 `_MessageList` — the reversed list

`_MessageList` is a `StatefulWidget` that receives `ChatState` as a **prop**
(not via `context.watch`), which is what lets `didUpdateWidget` compare message
counts across rebuilds.

Empty state, when `messages.isEmpty`:

`PremiumEmptyView(icon: forum_outlined, title: 'No messages yet', message:
'Start the conversation — say hello to your classmates.')` — same widget and
same geometry as the forum's empty state (§12.6), with an em dash in the
message. **No composer-focus prompt, no action button**, and the composer is
still below it.

Populated:

```dart
final reversed = messages.reversed.toList();       // index 0 = newest
ListView.builder(
  controller: _controller,
  reverse: true,                                   // index 0 renders at the BOTTOM
  padding: const EdgeInsets.symmetric(vertical: AppConstants.spacingSm),
  itemCount: reversed.length + (state.hasMoreOlder ? 1 : 0),
  …
)
```

`reverse: true` means **offset 0 is the bottom (newest)** and
`maxScrollExtent` is the top (oldest). Everything below follows from that:

- The **trailing item** (`index == reversed.length`) is the "loading older"
  spinner — a 16 px-padded, centred **20 × 20**
  `CircularProgressIndicator(strokeWidth: 2)` — and because the list is
  reversed it appears at the **top** of the screen, which is where "older" is.
  It renders whenever `hasMoreOlder` is true, **not** only while a fetch is in
  flight, so it sits there permanently as an affordance.
- Vertical padding is 8 px top and bottom; **no horizontal padding on the list**
  — each bubble supplies its own 8 px.

**"Load older" trigger:**

```dart
void _onScroll() {
  if (_controller.position.pixels >= _controller.position.maxScrollExtent - 200) {
    context.read<ChatCubit>().loadOlder();
  }
}
```

200 px from the top (i.e. from `maxScrollExtent` in a reversed list). Registered
in `initState` on a `ScrollController` disposed in `dispose`. Self-guarded in
the cubit (§27).

**Stick-to-bottom on new messages:**

```dart
void didUpdateWidget(covariant _MessageList old) {
  super.didUpdateWidget(old);
  final count = widget.state.messages.length;
  if (count > _lastCount && _controller.hasClients) {
    final atBottom = _controller.position.pixels <= 60;      // ← within 60px of newest
    if (atBottom) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_controller.hasClients) {
          _controller.animateTo(0, duration: const Duration(milliseconds: 250),
              curve: Curves.easeOut);
        }
      });
    }
  }
  _lastCount = count;
}
```

- Only when the count **grew**, and only when the user was already within
  **60 px** of the bottom. Someone reading history is never yanked down.
- The scroll is deferred to a post-frame callback so the new item is laid out
  first, then animated over **250 ms** with `Curves.easeOut`.
- `_lastCount` is seeded in `initState` from the initial message count.
- **There is no "jump to latest" button** and no "N new messages" pill for the
  case where the user *is* scrolled up. Add both on the web — this is the one
  piece of scroll UX the app is missing.
- An **edit** or a **delete** does not change the count, so neither scrolls the
  view. Correct.

**Grouping and date dividers:**

```dart
final older = index + 1 < reversed.length ? reversed[index + 1] : null;  // visually ABOVE
final showHeader = older == null
    || older.senderId != message.senderId
    || _isNewDay(older.createdAt, message.createdAt);

if (showHeader && _isNewDay(older?.createdAt, message.createdAt)) {
  return Column(children: [_DateDivider(date: message.createdAt), bubble]);
}
return bubble;
```

- `showHeader` is true for the **oldest loaded message**, for the **first
  message of a run by a new sender**, and for the **first message of a new
  day**. It is passed to the bubble, which uses it to show the sender-name row
  and to pick the top padding (§30.1).
- Sender runs are grouped by **`senderId` string equality**, so two messages
  from the same person with *empty* `senderId` group together — and two
  different nameless senders also group together. Rare, but real.
- `_isNewDay(a, b)`: `b == null` → **false**; `a == null` → **true**; otherwise
  compare `.toLocal()` year, month and day. So the oldest loaded message always
  gets a divider (unless it has no timestamp), and dividers are computed in the
  **viewer's local timezone**.
- The divider is a `Column` child above the bubble, and because `Column`
  defaults to `crossAxisAlignment: center`, the date label is **centred**.
  `_DateDivider` renders `SizedBox.shrink()` for a null date; otherwise a
  `Padding` of 8 px vertical around a `Text` of
  `DateFormat.yMMMMd().format(date.toLocal())` — e.g. **"July 27, 2026"** in
  `en_US` — in `labelSmall` (11 px) forced to weight 600, in
  `onSurfaceVariant`. **No rules, no pill, no "Today"/"Yesterday" relative
  labels.** Adding those two relative labels on the web is a cheap, obvious
  improvement.

### 25.5 Deleting from the list

```dart
final confirmed = await showDialog<bool>(… AlertDialog(
  title: const Text('Delete message?'),
  content: const Text('This message will be removed for everyone.'),
  actions: [ TextButton('Cancel' → false),
             TextButton('Delete' → true, style: TextStyle(color: context.colors.error)) ],
));
if (confirmed != true) return;
final ok = await cubit.deleteMessage(message);
if (!ok && context.mounted) context.showSnackBar('Could not delete message', isError: true);
```

Note the copy: **"This message will be removed for everyone."** — stronger than
the forum's "This reply will be removed.", and accurate.

---

## 26. `ChatCubit` — state machine, polling, pause/resume, merge, read marker

`lib/feature/chat/cubit/chat_cubit.dart` + `chat_state.dart`.

### 26.1 State

```dart
enum ChatStatus { loading, success, failure }
```

| Field | Type | Initial | Meaning |
|---|---|---|---|
| `status` | `ChatStatus` | `loading` | |
| `messages` | `List<ChatMessageModel>` | `[]` | **always sorted by ascending `id`** (oldest → newest) |
| `failure` | `Failure?` | `null` | |
| `currentUserId` | `String` | `''` | frozen at mount |
| `isSending` | `bool` | `false` | a send **or** an edit is in flight |
| `hasMoreOlder` | `bool` | `false` | inferred from page length |
| `isLoadingOlder` | `bool` | `false` | an older-page fetch is in flight |
| `replyingTo` | `ChatMessageModel?` | `null` | composer in quote-reply mode |
| `editing` | `ChatMessageModel?` | `null` | composer in edit mode |
| `memberCount` | `int?` | `null` | page-1 row count, capped at 50 (§24.1) |

Private: `_courseId`, `_latestPage` (highest older-page fetched, starts `1`),
`_pollTimer` (`Timer?`), `_polling` (a re-entrancy flag).

Constants: `_pageSize = 30`, **`_pollInterval = Duration(seconds: 20)`**.

`isMine(m)` = `m.isMineFlag ?? (m.senderId.isNotEmpty && m.senderId == currentUserId)`
— identical policy to the forum (§8.3).

`copyWith` carries `clearReplyingTo` and `clearEditing` flags for the two
composer slots.

### 26.2 Polling — the exact cadence, and the stale comments

**`_pollInterval` is 20 seconds.** It was 30 and was changed to 20 in a commit
titled *"optimize chat polling interval"*; **the doc comments in both
`chat_cubit.dart` and `chat_screen.dart` still say 30 s and are wrong.** Code
wins: **20 s**.

```dart
void _startPolling() { _pollTimer?.cancel(); _pollTimer = Timer.periodic(_pollInterval, (_) => _poll()); }

Future<void> _poll() async {
  if (_polling || isClosed) return;                  // re-entrancy + lifetime guard
  _polling = true;
  try {
    final result = await _service.fetchMessages(_courseId, limit: _pageSize);   // page 1
    if (isClosed) return;
    if (result case Success(:final data)) {
      final before = state.messages.length;
      final merged = _mergeMessages(data);
      safeEmit(state.copyWith(messages: merged));
      if (merged.length != before) _markReadLatest(merged);      // only when the COUNT changed
    }
  } finally { _polling = false; }
}
```

| Property | Value |
|---|---|
| Interval | **20 s**, `Timer.periodic` |
| Request | `GET /courses/:id/chat/messages?page=1&limit=30` — **the full latest page, every time** |
| Started | after the first successful `load` |
| Re-entrancy | `_polling` flag — a slow poll never stacks |
| Failure | **completely swallowed** — no state change, no error, no backoff, no retry counter |
| Read marker | advanced **only when the merged list's length changed** |

Two design consequences:

- **The poll is unconditional and un-narrowed.** It refetches 30 messages every
  20 seconds for as long as the screen is open, whether or not anything changed.
  There is no `If-None-Match`, no `since`, no `?after=`. That is 180
  requests/hour per open chat.
- The `merged.length != before` condition means an **edit or a delete arriving
  via poll does not advance the read marker** (the count is unchanged) — correct,
  and cheap.

The `finally { _polling = false; }` runs even on the `isClosed` early return, so
the flag can never stick.

### 26.3 Pause and resume

```dart
void pausePolling() { _pollTimer?.cancel(); _pollTimer = null; }

void resumePolling() {
  if (isClosed || state.status != ChatStatus.success) return;   // no-op before a successful load
  if (_pollTimer != null) return;                               // already running
  _poll();                                                      // immediate catch-up
  _startPolling();                                              // then the 20s cadence
}
```

- `pausePolling` is idempotent and safe to call any number of times.
- `resumePolling` is guarded twice: it does nothing before the first successful
  load (so resuming into a failure state does not start a poll over nothing),
  and nothing if a timer is already live (so a double lifecycle callback does
  not double-poll).
- Resume fires an **immediate** fetch before restarting the interval — that is
  what makes returning to the screen feel instant.
- `close()` cancels the timer. **This is load-bearing in tests**: the smoke test
  explicitly unmounts the screen (`await tester.pumpWidget(const SizedBox())`)
  so the provider disposes the cubit, because a pending periodic `Timer` fails
  the test at teardown.

### 26.4 Send, edit, delete

```dart
Future<bool> send(String text) async {
  final body = text.trim();
  if (body.isEmpty || state.isSending) return false;
  final editing = state.editing;
  safeEmit(state.copyWith(isSending: true));

  final result = editing != null
      ? await _service.updateMessage(_courseId, editing.id, body: body)
      : await _service.sendMessage(_courseId, body: body, parentId: state.replyingTo?.id);
  if (isClosed) return false;

  switch (result) {
    case Success(:final data):
      safeEmit(state.copyWith(messages: _mergeMessages([data]),
          isSending: false, clearReplyingTo: true, clearEditing: true));
      _markReadLatest(state.messages);
      return true;
    case ResultFailure():
      safeEmit(state.copyWith(isSending: false));    // both composer modes STAY SET
      return false;
  }
}
```

| Composer mode | Request |
|---|---|
| neither | `POST …/chat/messages { body }` |
| `replyingTo` set | `POST …/chat/messages { body, parentId }` |
| `editing` set | `PATCH …/chat/messages/:id { body }` — **`parentId` is never sent on an edit**, so you cannot change what a message quotes |

- **Not optimistic.** There is no pending/sent/failed bubble state: the message
  appears only when the server returns it. The only "in flight" signal is the
  send button's spinner. So the classic chat affordances — a greyed pending
  bubble, a clock icon, a retry chevron on a failed send — **do not exist**.
  §29.3 covers what happens instead.
- On success **both** composer modes are cleared, and the read marker is
  advanced to the new newest message.
- On failure both modes are **retained**, so hitting send again repeats the same
  operation (still a reply, still an edit).

```dart
Future<bool> deleteMessage(ChatMessageModel message) async {
  final result = await _service.deleteMessage(_courseId, message.id);
  if (isClosed) return false;
  if (result.isFailure) return false;
  final updated = state.messages
      .map((m) => m.id == message.id ? m.copyWith(isDeleted: true) : m).toList();
  safeEmit(state.copyWith(messages: updated, clearEditing: true));
  return true;
}
```

- Not optimistic; confirm-then-call-then-paint.
- On success the message becomes a **local tombstone** (`isDeleted: true`,
  **body retained in memory** — unlike the forum, which blanks it) and
  `clearEditing` fires so deleting the message you were editing exits edit mode.
  The retained body is never shown (the tombstone branch renders instead) but it
  *is* still what `Copy` would put on the clipboard — except long-press is
  disabled on a deleted bubble (§30.5), so it is unreachable. Fine, but do not
  rely on it.
- The row is **not removed** and the count does not change, so no scroll occurs.

### 26.5 Merge and sort — the ordering invariant

```dart
List<ChatMessageModel> _mergeMessages(List<ChatMessageModel> incoming) {
  final byId = {for (final m in state.messages) m.id: m};
  for (final m in incoming) { byId[m.id] = m; }        // incoming WINS on collision
  return _sortedById(byId.values);
}

static List<ChatMessageModel> _sortedById(Iterable<ChatMessageModel> items) =>
    items.toList()..sort((a, b) => a.id.compareTo(b.id));
```

- Keyed by `id`, and **the incoming copy always replaces the local one** — which
  is exactly what makes edits and remote deletes propagate through a poll.
- The result is **always sorted by ascending integer `id`**, never by
  `createdAt`. This is the load-bearing invariant of the whole chat: *the client
  does not care what order the server returns a page in.*
- It also means **message id is the ordering key**, so the server must issue
  monotonically increasing ids per room. If ids are not monotonic (a UUID, a
  sharded sequence), the chat renders out of order. Verify this with the backend
  before building — the app's assumption is baked in hard, and the backend's own
  guide corroborates it ("*chat pagination is cursor-based on message `id`*").
- **A local tombstone can be resurrected.** `deleteMessage` sets
  `isDeleted: true` locally; the next poll returns page 1, and if the server's
  copy still has `isDeleted: false` (replication lag, or a soft delete the read
  path does not reflect), the incoming copy wins and the message comes back
  until the following poll. Low probability, easy to reproduce with a slow read
  replica.

### 26.6 The read marker

```dart
void _markReadLatest(List<ChatMessageModel> messages) {
  if (messages.isEmpty) return;
  final lastId = messages.last.id;                 // highest id, because the list is id-sorted
  if (lastId > 0) _service.markRead(_courseId, lastId);   // ← NOT awaited
}
```

Called from exactly three places:

| Trigger | Note |
|---|---|
| after a successful initial `load` | marks the whole first page read |
| after a successful `send`/edit | marks your own newest message read |
| after a poll **whose merged length changed** | marks newly arrived messages read |

**Not** called on `loadOlder` (correct — older messages are already behind the
marker), and not called when a poll only brings edits or deletes.

Three properties to carry over deliberately:

- `lastId > 0` guards against the `id: 0` produced by an unexpected response
  shape (§3.3) — never POST a read marker of 0.
- The call is **fire-and-forget**: the `Future` is discarded, so a failed
  mark-read is never retried and never surfaced. The student's unread count on
  the server can silently drift.
- **Everything visible is marked read immediately.** There is no
  viewport-based read tracking ("mark read what actually scrolled into view"),
  so opening a room with 200 unread messages marks the newest 30 read and leaves
  the marker there.

### 26.7 `load` and `retry`

```dart
Future<void> load(int courseId, {String currentUserId = ''}) async {
  _courseId = courseId;
  emit(ChatState(status: ChatStatus.loading, currentUserId: currentUserId));  // FRESH state
  final result = await _service.fetchMessages(courseId, limit: _pageSize);    // page 1
  if (isClosed) return;
  switch (result) {
    case Success(:final data):
      final sorted = _sortedById(data);
      safeEmit(state.copyWith(status: success, messages: sorted,
          hasMoreOlder: data.length >= _pageSize));
      _markReadLatest(sorted);       // ┐
      _loadMemberCount();            // ├ three fire-and-forget follow-ups
      _startPolling();               // ┘
    case ResultFailure(:final failure):
      safeEmit(state.copyWith(status: failure, failure: failure));
  }
}

Future<void> retry() => load(_courseId, currentUserId: state.currentUserId);
```

Load order on a cold open: **one** request (page 1 of messages), then on success
**two** more in parallel (`POST …/chat/read`, `GET …/chat/members`) plus the
poll timer. A failure shows the full-screen error and starts **no** poll.

One latent bug: **`load` does not reset `_latestPage` to 1.** If `load` were
called twice on the same cubit instance after paging back through history,
"load older" would resume from a stale page number. It is unreachable today
(the cubit is a factory, one per screen; `retry` is only offered from the
failure state, which is only reachable *before* any older page was fetched; and
polls swallow failures so success never degrades to failure). Reset it anyway on
the web.

---

## 27. Chat pagination — direction, ordering, and the trap

### 27.1 What the client does

```dart
Future<void> loadOlder() async {
  if (state.isLoadingOlder || !state.hasMoreOlder) return;
  safeEmit(state.copyWith(isLoadingOlder: true));
  final result = await _service.fetchMessages(_courseId, page: _latestPage + 1, limit: _pageSize);
  if (isClosed) return;
  switch (result) {
    case Success(:final data):
      _latestPage += 1;
      safeEmit(state.copyWith(
        messages: _sortedById([...data, ...state.messages]),
        hasMoreOlder: data.length >= _pageSize,
        isLoadingOlder: false,
      ));
    case ResultFailure():
      safeEmit(state.copyWith(isLoadingOlder: false));    // silent; hasMoreOlder unchanged
  }
}
```

- Double-guarded, so the 200 px scroll trigger firing repeatedly is safe.
- `_latestPage` advances **only on success**, so a failed page can be retried by
  scrolling again.
- A failure is **silent** — the top spinner just stays there.
- The concatenation `[...data, ...state.messages]` is cosmetic: `_sortedById`
  re-sorts the whole thing by id, so the concat order does not matter.
- Pages are **not de-duplicated before the merge**, but they do not need to be:
  the sort-by-id path here builds a plain list, and duplicate ids from two pages
  would produce duplicate rows. (The `_mergeMessages` map-by-id path *does*
  de-dupe; `loadOlder` uses `_sortedById` directly instead. An inconsistency —
  use the map on the web.)

### 27.2 The assumption, stated plainly

**The client assumes `page=1` is the *newest* 30 messages and `page=N+1` is
older.** Nothing verifies it, and nothing in `docs/student_api.md` says it
(§2).

If the server actually returns **ascending, oldest-first** pages — the more
conventional REST default — then:

- The initial load shows the **oldest** 30 messages of the room, not the newest.
- The poll refetches those same 30 forever and never sees a new message.
- "Load older" fetches *newer* messages and prepends them (they sort correctly
  by id, so they appear at the bottom), and `hasMoreOlder` stays true until the
  true end.
- The read marker is set to the 30th-oldest message, wildly under-reporting what
  the student has seen.

That failure mode is **silent** — no error, no empty state, just a chat that
looks like it stopped in the past. It is the single highest-risk assumption in
this chapter. **Verify page direction against the live API before writing a line
of chat code.**

### 27.3 What the backend actually recommends

From `lib/temp.md` §6, verbatim:

> *Chat pagination is cursor-based on message `id`*, not `createdAt` — pass the
> last-seen `id` back as the cursor, don't re-fetch from the top.

So the backend describes a **cursor** API keyed on message id, and the client
sends **page/limit**. Either the endpoint supports both, or one of the two
documents is wrong. Unresolved, and recorded in §38/§40.

The recommended shape is also the right one for the web: pass the oldest loaded
id to page backwards, pass the newest loaded id to poll forwards (or, better,
subscribe to C9 and never poll). Get the parameter names from the backend — they
are not in this repo.

### 27.4 What the web should build instead

| Concern | App today | Web |
|---|---|---|
| Newest messages | poll page 1 every 20 s | **subscribe to `GET …/chat/stream`** (C9); poll only as a fallback |
| Older messages | `page=N+1`, prepend, re-sort by id | cursor on the oldest loaded id; keep the scroll anchor stable while prepending |
| Ordering | sort by ascending `id`, always | same — but confirm ids are monotonic per room |
| De-dupe | map-by-id on merge, plain concat on load-older | map-by-id everywhere |
| "More older" | `page.length >= 30` | the envelope's `hasMore`, or an empty cursor page |

---

## 28. Unread counts and read receipts — what exists, what does not

### 28.1 What the student sends

Exactly one thing: `POST /courses/:courseId/chat/read { "lastReadMessageId": n }`,
per §26.6. That is the entire read model from the client's side.

### 28.2 What the student never reads

| Capability | Endpoint | Status in the app |
|---|---|---|
| Unread count for this room | `GET /courses/:courseId/chat/unread` (C6) | **service method implemented with a 4-shape tolerant parser — called by nothing** |
| Unread count across all rooms | `GET /chat/unread` (C8) | **a path constant only; no service method, no model, no caller** |

So: **no badge on the classroom FAB, no badge on the course card in My
Learning, no badge in the bottom tab bar, no badge anywhere.** A student has no
way to know a course chat has new messages without opening it. (Push
notifications are the only out-of-band signal, and there is no
`chat_message` notification type — see §31.)

### 28.3 What does not exist at all

- **No read receipts on other people's view of your message.** No ticks, no
  "seen by", no per-message delivery state. `lastReadMessageId` is write-only
  from the client's perspective.
- **No typing indicators**, no presence, no "online now".
- **No reactions** on chat messages (and none on forum posts either — the forum
  has upvotes, the chat has nothing).
- **No pinned messages**, no threads-within-the-room (the quote-reply is
  decorative, not a thread), no search within a room.
- **No per-room mute** and no chat entry in the notification preferences.

### 28.4 What the web should build

In priority order, all of it enabled by endpoints that already exist:

1. **A global unread badge** from `GET /chat/unread` (C8), polled or
   SSE-pushed, surfaced on the classroom entry point and on the My Learning
   card. This is the single biggest functional gap on either surface.
2. **A per-room count** from `GET /courses/:id/chat/unread` (C6) for the
   in-course view. The tolerant parser in §22/C6 tells you exactly which four
   response shapes to accept.
3. **An "N new messages" divider** in the message list, positioned from the
   room's own `lastReadMessageId` — which means asking the backend to *return*
   the marker, since today it is write-only. See §38.
4. **Viewport-based read marking** rather than marking everything loaded as
   read.

---

## 29. The chat composer — modes, limits, send, failure restore

`ChatComposer` (`chat_composer.dart`). Pinned below the message list as a
sibling, **not** inside it and **not** inside the `RefreshIndicator` (there is
none on this screen).

### 29.1 Shell

A `Container` on `colors.surface` with a **top** border only
(`BorderSide(color: outlineVariant, width: 0.5)`), wrapping a
`SafeArea(top: false)` — so the composer clears the home indicator — around a
`Column(mainAxisSize: min)` of an optional context chip and the input row.

Note: the chat composer relies on the `Scaffold`'s default
`resizeToAvoidBottomInset` to ride the keyboard, whereas the create-thread
screen needed `KeyboardAwareFooter` because it used `bottomNavigationBar`
(§14.5). Different mechanisms, same goal.

### 29.2 Input row

Padding `8 / 4 / 8 / 8` (L/T/R/B), a `Row` with
`crossAxisAlignment: end` so the send button stays bottom-aligned as the field
grows:

`Expanded(TextField)` · 8 px gap · `_SendButton`.

The `TextField`:

| Property | Value |
|---|---|
| `minLines` / `maxLines` | **1 / 5** — grows to five lines, then scrolls internally |
| `maxLength` | **4000**, with `counterText: ''` (cap enforced, counter hidden) |
| `textCapitalization` | `sentences` |
| **`textInputAction`** | **`newline`** — so the on-screen Return key inserts a line break and **does not send**. Sending is the button only. |
| `hintText` | **"Message…"** (a real ellipsis), in `bodyMedium` in `onSurfaceVariant` |
| `style` | `bodyMedium` (14 px) |
| `filled` / `fillColor` | true / `surfaceContainerHighest` |
| `contentPadding` | 16 horizontal / **10** vertical (`spacingSm + 2`) |
| borders | a borderless `OutlineInputBorder` at radius `radius * 4` = **16 px** for all three states |

**No attachment button, no image picker, no emoji picker, no voice note, no
mention autocomplete, no markdown toolbar.** The backend accepts up to 10 files
per message (§22/C2) and the app offers no way to send one.

`_SendButton`: a **44 × 44** circular `Material` in `colors.primary` with an
`InkWell` (`customBorder: CircleBorder()`). Idle → `send_rounded` at 20 px in
`onPrimary`. While `state.isSending` → a 12 px-inset
`CircularProgressIndicator(strokeWidth: 2)` in `onPrimary`, **and the tap is
disabled** (`onTap: isSending ? null : onTap`).

The button is **never disabled for an empty field** — it is always tappable and
`_send` simply returns early on blank input. So there is no visual "nothing to
send" state.

### 29.3 Send, and the failure restore

```dart
Future<void> _send() async {
  final cubit = context.read<ChatCubit>();
  final text = _controller.text;
  if (text.trim().isEmpty) return;
  _controller.clear();                                    // 1. optimistic CLEAR
  final ok = await cubit.send(text);
  if (!ok && mounted) {
    _controller.text = text;                              // 2. restore the exact draft
    context.showSnackBar('Could not send message', isError: true);
  }
}
```

This is the app's whole send-failure story, and it is worth understanding
precisely because it is *not* the usual chat pattern:

- The **field is cleared immediately** — the only optimistic thing about the
  send. The message itself does not appear anywhere until the server answers.
- On failure the **exact original text (untrimmed) is put back in the field**
  and the student sees **"Could not send message"** in a red floating snackbar
  for 4 s. The retry is "press send again".
- **There is no failed-message bubble** in the list, no per-message retry
  affordance, no outbox, and nothing is queued. Close the screen with a failed
  send and the draft is gone.
- The caret position after restore is not set, so it lands wherever the platform
  puts it (typically the start). Set it to the end on the web.
- Because the whole operation is keyed on the controller and not on any state,
  **two rapid sends are prevented only by `state.isSending`** (the cubit's own
  guard) and by the disabled button.

The forum's reply composer (`forum_reply_composer.dart`) is the same widget
pattern with the same clear-then-restore behaviour and the copy **"Could not
post reply"**, a **"Write a reply…"** hint, and **no `maxLength`**. Its send
button is identical (44 × 44 pink circle, `send_rounded`, spinner while
`isPosting`).

### 29.4 Context chip — reply and edit modes

Rendered above the input row whenever `state.replyingTo != null ||
state.editing != null`. A `Container` padded `16 / 8 / 8 / 0` containing a
`Row`:

- An icon in `colors.primary`, 16 px: **`edit_rounded`** in edit mode,
  **`reply_rounded`** in reply mode.
- 8 px gap.
- An `Expanded` two-line column:
  - **Line 1** — `labelMedium` in `colors.primary`, weight 700:
    - edit → **"Editing message"**
    - reply → **`"Replying to {name}"`**, where `name` is the target's
      `senderName` or the literal **"message"** when empty — so the string can
      read *"Replying to message"*.
  - **Line 2** — the target's `body`, one line, ellipsised, in `bodySmall` in
    `onSurfaceVariant`. **Raw body, not stripped.**
- A compact `close_rounded` (18 px) `IconButton` → `cubit.cancelComposerAction()`.

The forum's equivalent chip is a **single** line (no body preview) with the copy
**"Editing your reply"** / **`"Replying to {displayName}"`** (which falls back to
"Member" via `displayName`, never to "message").

### 29.5 Edit prefill

```dart
listenWhen: (p, c) => p.editing?.id != c.editing?.id,
listener: (context, state) {
  if (state.editing != null) {
    _controller.text = state.editing!.body;
    _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    _focusNode.requestFocus();
  }
},
```

Identical to the forum's (§20.2), with the same two caveats:

- Re-entering edit mode on the **same** message does not re-prefill, so an
  in-progress edit is not clobbered.
- **Leaving edit mode does not clear the field.** Cancel an edit and the text
  stays; press send and it posts as a brand-new message. Clear on cancel on the
  web.

---

## 30. Bubble anatomy — own vs other, quote, meta row, tombstone

`ChatMessageBubble` (`chat_message_bubble.dart`).

### 30.1 Outer geometry

```dart
Padding(
  padding: EdgeInsets.only(
    top: showHeader ? AppConstants.spacingSm : 2,      // 8px between runs, 2px within a run
    left: AppConstants.spacingSm, right: AppConstants.spacingSm),   // 8px each side
  child: Column(
    crossAxisAlignment: isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      if (showHeader && !isMine) _SenderRow(message: message),
      Row(
        mainAxisAlignment: isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) const SizedBox(width: 36),       // the empty avatar gutter
          Flexible(child: GestureDetector(
            onLongPress: message.isDeleted ? null : () => _showActions(context),
            child: _Bubble(message: message, isMine: isMine, colors: colors))),
        ],
      ),
    ],
  ),
)
```

| Property | Mine | Theirs |
|---|---|---|
| Alignment | right | left |
| Left gutter | none | **36 px** (reserved for an avatar that is never drawn, §23.5) |
| Sender name row | **never** | only when `showHeader` |
| Top padding | 8 px with header, **2 px** within a run | same |
| Horizontal insets | 8 px both sides | 8 px both sides |

The bubble is `Flexible`, so it grows to fit the text and wraps at the
available width; there is **no explicit max-width** (e.g. "70 % of the
viewport"). On a phone that is fine; **on a wide desktop viewport a long message
will stretch the full window width.** Add a max-width (60–70 ch) on the web.

### 30.2 Sender row (`_SenderRow`)

`Padding(left: 36, bottom: 2)` around a `Row` of:

- The name — `message.senderName` if non-empty, else the literal **"Member"** —
  in `labelMedium` (12 px) forced to weight **700**, in the default
  `onSurface` colour.
- **If `isFromStaff`** (§23.3): a 4 px gap then `_StaffBadge` — a pill with
  `colors.primary` at 12 % alpha, radius `AppConstants.radius` (4 px), padding
  6 horizontal / 1 vertical, containing the **literal text "Instructor"** in
  `labelSmall` forced to weight 700, in `colors.primary`.

Note the badge always says **"Instructor"**, even when the role is `admin`,
`owner` or `staff` — the five-substring match is wider than the label. The
forum instead uses a pink `verified_rounded` glyph with no text (§10.1). Two
different treatments for the same concept; pick one for the web (the text pill
is clearer) and consider deriving the label from the role.

There is **no timestamp in the sender row** — the time lives inside the bubble
(§30.4).

### 30.3 Bubble shell (`_Shell`) — the asymmetric corners

```dart
final radius = Radius.circular(AppConstants.radius * 3);       // 12px
BorderRadius.only(
  topLeft: radius, topRight: radius,
  bottomLeft:  Radius.circular(isMine ? radius.x : AppConstants.radius),   // 12 : 4
  bottomRight: Radius.circular(isMine ? AppConstants.radius : radius.x),   // 4  : 12
)
```

So both top corners are **12 px**, and the bottom corner **on the speaker's
side is 4 px** — a subtle tail. Mine: bottom-right 4 px. Theirs: bottom-left
4 px.

Padding: 16 horizontal / 8 vertical.

| | Fill | Text colour |
|---|---|---|
| Mine | `colors.primary` — brand pink `#E91E64` | `colors.onPrimary` — white |
| Theirs | `colors.surfaceContainerHighest` — `#E3E3E3` | `colors.onSurface` — `#1C1D1F` |
| Deleted (either) | `surfaceContainerHighest` at **50 %** alpha | `onSurfaceVariant` |

### 30.4 Bubble contents

A column, cross-axis start:

1. **`_QuotedReply`**, only when `message.isReply` (i.e. `parentId != null`) —
   §30.6.
2. **The body** — `message.body` in `bodyMedium` (14 px) with `height: 1.35`,
   in `fg`. **Rendered raw — `stripHtml` is *not* applied to chat messages**,
   unlike forum bodies. If a chat message contains HTML it renders as literal
   tags. (On the web that means the opposite risk: do **not** pass it to
   `innerHTML`.)
3. A 3 px gap.
4. **`_MetaRow`** — a `Row(mainAxisSize: min, mainAxisAlignment: end)` of:
   - **`"edited · "`** (with a trailing space) in `labelSmall`, **only when
     `message.isEdited`**;
   - the time — `DateFormat.jm().format(createdAt.toLocal())`, e.g.
     **"9:05 AM"** — or **`''`** when `createdAt` is null.

   Both in `labelSmall` (11 px, w600) at
   `(isMine ? onPrimary : onSurfaceVariant)` with **75 % alpha**. The meta row
   is right-aligned inside the bubble for **both** mine and theirs.

### 30.5 Deleted bubble

Replaces the whole content with a single row: `block_rounded` (14 px,
`onSurfaceVariant`), a 4 px gap, and the literal **"Message deleted"** in
`bodySmall` in `onSurfaceVariant`, **italic**. The shell fill drops to 50 %
alpha and keeps the same asymmetric corners.

**Long-press is disabled on a deleted bubble** (`onLongPress: message.isDeleted
? null : …`), so there is no way to copy or reply to a tombstone.

The forum's equivalent is the plain text **"This reply was deleted"** in
`bodySmall`, italic, `onSurfaceVariant`, with the action row suppressed.
Different strings; both italic.

### 30.6 Quoted reply (`_QuotedReply`)

A `Container` with `margin-bottom: 4`, padding 8 horizontal / 4 vertical,
radius `AppConstants.radius` (4 px), fill = the bubble's own foreground colour
at **12 %** alpha, and a **3 px left border** in that foreground at **50 %**
alpha. So on your own pink bubble the quote is a lighter pink block with a
white-ish rail; on a grey bubble it is a darker grey block.

Contents:

- The parent's sender name in `labelSmall` forced to weight 700, at 90 % alpha
  — **only when `parentSenderName` is non-empty**.
- The parent's body: `parentBody ?? 'Replied message'`, `maxLines: 2`,
  ellipsised, in `bodySmall` at 80 % alpha.

The quote is **not tappable** — there is no jump-to-original. Add that on the
web; you have the id and the list.

### 30.7 The long-press action sheet

`showModalBottomSheet` with `showDragHandle: true` on `colors.surface`, a
`SafeArea` around a `Column(mainAxisSize: min)` of `ListTile`s. Every tile pops
the sheet first, then acts.

| Tile | Leading icon | Shown when | Action |
|---|---|---|---|
| **"Reply"** | `reply_rounded` | `onReply != null` — i.e. **always**, on mine and theirs | `cubit.startReply(message)` |
| **"Copy"** | `copy_rounded` | **always** | `Clipboard.setData(ClipboardData(text: message.body))` then the snackbar **"Copied to clipboard"** |
| **"Edit"** | `edit_rounded` | `isMine && onEdit != null` | `cubit.startEdit(message)` |
| **"Delete"** | `delete_outline_rounded` in `colors.error` | `isMine && onDelete != null` | the confirm dialog (§25.5), then `cubit.deleteMessage` |

The "Delete" title text is also `colors.error`. `onEdit` and `onDelete` are
passed as `null` for other people's messages by the list
(`onEdit: isMine ? … : null`), so the ownership check is enforced twice.

**There is no "Report" tile.** Reporting does not exist in the chat at all — see
§32.

There is also **no reaction row**, no "Forward", no "Pin", no "Select multiple",
and no long-press on a deleted message.

---

## 31. Notifications that land on these surfaces

Full treatment of the notification system is in
`09-notifications.md` (Notifications); this section covers only what touches the
forum and the chat.

### 31.1 The one student-facing type: `forum_reply`

| Property | Value |
|---|---|
| `type` wire value | **`forum_reply`** |
| Fires when | *"Someone replied to the student's thread/post"* |
| `target.type` | **`forum_thread`** |
| `target.id` | **the thread id — REQUIRED** |
| `target.courseId` | the course id, as a fallback if the thread is ever unroutable |
| Gated by the preference | **`qaUpdates`** (shared with `qa_answer`) |
| In `NotificationType.studentFacing`? | **yes** |

Routing, from `NotificationDeepLink`:

```dart
case NotificationTargetType.forumThread:
  if (id == null) return _course(courseId);            // degrade to course detail
  return _Destination(AppRoutes.forumThread, pathParameters: {'id': '$id'});
```

So a `forum_reply` tap opens **`/forum/threads/:id`** with **no `extra` seed** —
the thread screen therefore shows the bare spinner and then the full thread. If
`target.id` is missing it degrades to the course detail page; if `courseId` is
missing too, the tap opens nothing.

In-app rows route **exclusively from the `target` object**. The `deepLink`
string is for the FCM consumer only. The push form is
`linkingdreams://forum_thread/77?courseId=12`, and both the modern
`linkingdreams` and the legacy `linking_dreams` scheme spellings are accepted by
the parser (the underscored form is not a valid URI scheme, so the prefix is
stripped by hand before parsing).

Visuals in the notification list for `forum_reply` /`forum_thread`:
icon `chat_bubble_outline_rounded`, accent `AppColors.ratingStar` (`#E59819`).
The server-supplied filter label is preferred; the client's fallback label,
derived from the wire value, is **"Forum reply"**.

### 31.2 `NotificationTargetType.forumThread` — the vocabulary entry

`forum_thread` is a first-class target type (`notification_target.dart`) and is
**not** in `needsCourseContext` — so unlike `module`, `lesson`, `assignment` and
`qa_question`, a thread target is routable **without** a `courseId`. That is
what makes `/forum/threads/:id` a course-free route (§1.1).

Note the backend's own screen-mapping table (`lib/temp.md`) lists a
**`chat`** target type — *"`chat` | Course chat"* — which the client's
`NotificationTargetType` enum **does not have**. An incoming `target.type:
"chat"` therefore parses to `unknown` and degrades to the course detail page
(or nothing without a `courseId`). If the backend ever fires a chat
notification, the app cannot open the chat room from it. **Add a `chat` target
to the web router** (`/courses/:courseId/chat`, needing course context) and ask
the backend to confirm whether it mints one.

### 31.3 The three moderation types — and who actually gets them

| `type` | In `studentFacing`? | Meaning |
|---|---|---|
| `forum_thread` | ❌ **instructor/admin only** | a new thread was posted on a course they own |
| `forum_reported` | ❌ **instructor/admin only** | someone reported content |
| **`forum_moderated`** | ❌ **instructor/admin only** | content was moderated |

All three parse (so a stray one renders with a proper label rather than
"unknown", and routes purely from its `target`), and all three are **excluded
from the student filter chips** so the sheet never offers a chip that can only
come back empty.

This matters because **`store/play/BLOCKERS.md` claims the reporting loop is
closed**:

> **UGC reporting** — the forum has `reportPost` wired to a report action, with a
> `forum_moderated` notification from the backend. Confirm chat and reviews have
> the same before submitting.

Verified against the code, that entry is **half right**:

| Claim | Verdict |
|---|---|
| "the forum has `reportPost` wired to a report action" | ✅ **true** — and `reportThread` too (§21) |
| "with a `forum_moderated` notification from the backend" | ⚠️ **the enum value exists**, but the app classifies it as **instructor/admin-only**, so a *reporting student* is not expected to receive it. Whether the backend ever sends it to a reporter is **UNVERIFIED** |
| "Confirm chat and reviews have the same" | ❌ **they do not.** The chat has **no report affordance at all**, and course reviews have none either (see `04-course-detail-and-curriculum.md`) |

That third line is an open store-compliance item, not a cleared one. See §32.

### 31.4 No chat notification type exists

There is no `chat_message`, `chat_mention` or `chat_reply` in
`NotificationType` — the full list of ~35 wire values contains none. So **a new
chat message generates no push and no in-app notification.** Combined with the
absent unread badge (§28), the *only* way a student learns about a chat message
is by opening the room.

That is the largest single functional gap across both surfaces, and it is worth
raising with the backend before the web build starts: either a `chat_message`
notification type (rate-limited / digested, or it will be a firehose), or at
minimum a working unread badge from `GET /chat/unread`.

---

## 32. Moderation and safety — both surfaces, and what a website must add

### 32.1 What exists today, exhaustively

| Capability | Forum thread | Forum reply | Chat message | Course review |
|---|---|---|---|---|
| Report | ✅ `POST /forum/threads/:id/report` | ✅ `POST /forum/posts/:id/report` | ❌ **none** | ❌ **none** |
| Reason vocabulary | Spam / Abuse or harassment / Off topic / Something else | same | — | — |
| Free-text details | ✅ optional, ≤ 1000 chars | ✅ | — | — |
| Delete own | ✅ (pops the screen) | ✅ (tombstone) | ✅ (tombstone) | ✅ (see doc 04) |
| Edit own | ❌ **endpoint exists, unwired** | ✅ | ✅ | ✅ |
| Block / mute a user | ❌ | ❌ | ❌ | ❌ |
| Hide / collapse reported content | ❌ | ❌ | ❌ | ❌ |
| Client-side record that you reported it | ❌ — you can report the same thing repeatedly | ❌ | — | — |
| Feedback to the reporter | ❌ (§31.3) | ❌ | — | — |
| Lock a thread (respected in UI) | ❌ — `isLocked` is parsed and ignored (§8.6) | — | — | — |
| Profanity / spam filtering, link stripping, rate limiting | ❌ none client-side | ❌ | ❌ | ❌ |
| Appeal path | ❌ | ❌ | ❌ | ❌ |

There is also **no moderator view** of any kind in the student app — moderation
happens in the admin dashboard, and the only student-visible half is the report
sheet and the (instructor-only) notification types.

### 32.2 What a public website must also provide

A website that hosts a cohort chat and a public-ish forum, and that **sells
courses**, carries obligations the app has partly ducked:

1. **Reporting on every UGC surface.** The chat needs it (an `abuse` message in
   a 120-person cohort is the realistic harm case, and the chat is the surface
   with no report path at all). Reviews need it. Reuse the exact four-reason
   vocabulary and the same optional 1000-char details field so the backend sees
   one shape — but the endpoints for chat and reviews **do not exist yet** and
   must be requested. See §38.
2. **Hide-on-report, locally at minimum.** After a report, collapse the item
   behind a "You reported this — show anyway" affordance and persist that
   locally per user. Reporting something and watching it sit there unchanged is
   the single worst part of the current experience.
3. **Respect `isLocked`.** The field is already on the wire. A locked thread
   must hide the reply composer and show a one-line explanation instead of
   letting the student type a reply that will 403. Same for a locked course
   chat, if the concept exists there (**UNVERIFIED**).
4. **Block/mute.** No endpoint exists. At minimum, a client-side mute list
   (hide this user's messages and replies for me) is buildable today from
   `senderId` / `author.id` and materially improves safety.
5. **Rate limiting visible in the UI.** The platform returns `429`; the app maps
   it to a generic `ServerFailure` with the server's message. On a chat composer
   that is the difference between "you're posting too fast, wait 30 s" and
   "Server error". Surface `429` distinctly.
6. **A code of conduct link** reachable from both surfaces, and from the report
   sheet.
7. **Server-side sanitisation is mandatory, not optional.** The app's accidental
   protection is that it strips all markup from forum bodies and renders chat
   bodies as plain text. A web build that renders either as HTML without a
   strict allowlist has a stored-XSS hole affecting every member of a cohort.
   See §11.2.
8. **An audit trail of what the student themselves posted**, so a "download my
   data" / deletion request can be honoured. Account deletion today completes on
   the web dashboard (`https://dashboard.coursefisher.com/delete-account`) and
   there is no `DELETE /students/me`; what happens to a deleted user's threads
   and messages is **UNVERIFIED**, and it is a question a reviewer will ask.
9. **Minor-safety posture.** The content rating and data-safety declarations for
   the stores assert the app has UGC with reporting; a website hosting the same
   UGC should state the same and back it up on every surface.

### 32.3 Store-compliance note

The BLOCKERS entry's instruction — *"Confirm chat and reviews have the same
before submitting"* — is **not satisfied** (§31.3). If the website is the
surface that sells (which is the whole point of the web build — the iOS app
cannot sell under guideline 3.1.1), then the website is also the surface most
likely to be examined for UGC handling. Close the chat and review reporting gap
there first.

---

## 33. Permissions and gating matrix

### 33.1 Session and enrolment

| Surface / action | Needs a session? | Needs enrolment? | Needs to be the author? | What a guest sees |
|---|---|---|---|---|
| Reach `/courses/:id/forum` | **yes** (no route guard, but every call 401s) | presumed yes, server-enforced | — | **the router bounces a signed-out non-guest to `/login`**; a *guest* reaches the screen and gets a full-screen **"Session expired"** error |
| Read threads | yes | presumed yes | — | as above |
| Search / filter / sort | yes | presumed yes | — | as above |
| Create a thread | yes | presumed yes | — | never reaches it |
| Read a thread + replies | yes | presumed yes | — | as above |
| Upvote a thread or reply | yes | presumed yes | no | — |
| Reply / nested reply | yes | presumed yes | no | — |
| Edit a reply | yes | presumed yes | **yes** (UI-gated on `isMine`) | — |
| Delete a reply | yes | presumed yes | **yes** | — |
| Edit a thread | — | — | — | **no UI at all** (§20.5) |
| Delete a thread | yes | presumed yes | **yes** | — |
| Accept an answer | yes | presumed yes | **yes, the *thread's* author**, on a `question`, at depth 0 | — |
| Report a thread or reply | yes | presumed yes | **must NOT be the author** (UI hides it) | — |
| Reach `/courses/:id/chat` | **yes** | presumed yes | — | same as the forum |
| Read messages | yes | presumed yes | — | as above |
| Send / quote-reply | yes | presumed yes | no | — |
| Edit a message | yes | presumed yes | **yes** | — |
| Delete a message | yes | presumed yes | **yes** | — |
| Report a message | — | — | — | **does not exist** |
| Load older messages | yes | presumed yes | — | — |

"Presumed yes, server-enforced" is honest: **no client-side enrolment check
exists on either surface.** Neither cubit consults `hasPurchased`,
`myEnrollmentStatus` or the enrolment list; neither screen renders a
`LoginRequired` gate or a "you must enrol" empty state. The only enforcement is
the API's response, which the client shows as **"Session expired"** (§3.2) —
wrong copy for a 403.

### 33.2 The router's part

`AppRouter.resolveRedirect` has **no special case for any of the three routes**.
They are ordinary app routes, so:

- **Signed in** → allowed through.
- **Guest** (explicitly chose "browse without an account") → **allowed through**,
  because the guest branch returns `null` (stay put) for everything that is not
  splash or onboarding. The guest then hits 401s and sees the error state.
- **Signed out, not a guest, onboarding complete** → redirected to
  `/login` from anywhere outside the auth flow, including these routes.
- The only routes with an explicit pre-auth allowance are the in-app WebView and
  the video player; neither of these is one.

### 33.3 What the web must do differently

| Problem | Fix |
|---|---|
| A guest can reach both surfaces and gets "Session expired" | Guard the routes: unauthenticated → the login gate with real copy; authenticated but not enrolled → an enrol prompt that links to the course page (and, on the web, to manual checkout) |
| A 403 renders as "Session expired … sign in again" | Map 403 separately: **"You need to be enrolled in this course to join the discussion."** with a link to the course |
| No enrolment check before showing the composer | Read the enrolment state the course page already has (`myEnrollmentStatus` on `GET /courses/:id/preview`, per doc 04) and render read-only or gated accordingly |
| `isLocked` ignored | Hide the composer, show "This thread is closed to new replies." |

---

## 34. Design tokens used by these surfaces

The app's theme is **forced to light**, so these are the values that actually
ship.

### 34.1 Colour

| Token | Light value | Used for |
|---|---|---|
| `primary` | **`#E91E64`** | Question badge, selected filter chip fill, voted pill fg/bg, FAB, send buttons, staff glyph/pill, context-chip icon and text, own chat bubble, empty-state icon and gradient |
| `onPrimary` | `#FFFFFF` | text/icon on all of the above |
| `surface` | `#FFFFFF` | every screen background, app bars, cards, composer, sheets |
| `onSurface` | `#1C1D1F` | titles, bodies, other people's bubble text |
| `onSurfaceVariant` | **`#6A6F73`** | all meta text, hints, Discussion badge, unvoted pill fg, tombstones, the pin glyph, date dividers |
| `surfaceContainerHighest` | **`#E3E3E3`** | every filled input, unselected chips, unvoted pill bg, other people's bubbles, the 8 px group separator on the thread screen |
| `surfaceContainerHigh` | `#E9E9E9` | shimmer base |
| `outlineVariant` | **`#D1D7DC`** | every hairline: card bottom borders, dividers, composer top borders, unselected type-option borders |
| `error` | `#B3261E` | destructive menu items and dialog buttons, error snackbar background, error-view icon |
| `tertiary` | `#685C4F` | avatar tint slot 2 |
| `secondary` | `#000000` | avatar tint slot 3 |
| `AppColors.ratingText` | **`#B4690E`** | Announcement badge, avatar tint slot 4 |
| `AppColors.ratingStar` | `#E59819` | the `forum_reply` notification accent |
| `AppColors.successColor` | **`#006C45`** | "Answered" badge, accepted-answer rail + tint, "Answer" chip, the accepted "Answer" action |

### 34.2 Spacing and radius

From `AppConstants`: `spacingXs 4` · `spacingSm 8` · `spacingMd 16` ·
`spacingLg 24` · `spacingXl 32`; `radius 4`; `radiusImage 0`.

**Every radius on these surfaces is a multiple of `radius`** — this is the app's
one rounding knob and nothing hardcodes a corner:

| Multiple | Value | Where |
|---|---|---|
| `radius` | **4** | type badges, answered badge, staff pill, quoted-reply block, buttons, the *speaker's* bottom bubble corner |
| `radius * 2` | **8** | compose-form fields and type options, report-details field, low-chrome action buttons |
| `radius * 3` | **12** | the vote pill, the three non-tail bubble corners |
| `radius * 4` | **16** | filter chips, the search field, both composer pills |

Bespoke pixel values worth copying exactly: the **36 px** chat avatar gutter and
sender-row indent · the post tile's **36 px** body indent · **24 px**
(`spacingLg`) nested-reply indent · the **8 px** grey group separator ·
**44 × 44** send buttons · **52 px** `CustomButton` height · **96 px** bottom
padding on the thread list (FAB clearance) · **56 px** FAB halves · **60 px**
stick-to-bottom threshold · **200 px** load-older trigger · **300 px**
load-more trigger · **2 px** filter progress bar · **0.5 px** hairlines ·
**3 px** accepted-answer and quoted-reply rails.

### 34.3 Type

Inter throughout (`AppNames.fontFamily`); Lora (`serifFontFamily`) is reserved
for `display*` and appears nowhere here. Sizes are `.sp` against a 375 × 812
design, i.e. **1:1 at 375 px wide**.

| Style | Size / weight | Used for |
|---|---|---|
| `titleLarge` | 18 / w700 → forced **w800** | the thread's own title; error-view titles |
| `titleMedium` | 15 / w700 → forced **w800** | the report sheet's title; empty-state titles |
| `titleSmall` | 14 / w600 → forced **w700** (or **w800** for the reply-count header) | app-bar titles, thread-card titles, the compose title field |
| `bodyLarge` | 15 / w400, height 1.4 → **1.5** | the thread's body on detail |
| `bodyMedium` | 14 / w400, height 1.4 → **1.35** / **1.4** | chat bubble text, post bodies, every input, empty-state messages, radio labels |
| `bodySmall` | 13 / w400, height 1.35 | thread-card body preview, tombstones, quoted-reply body, context-chip preview |
| `labelLarge` | 14 / w700 | author names on the thread header and post tile, the "Type" label |
| `labelMedium` | 12 / w600 → forced **w700** | filter chips, badges, vote counts, context chips, chat sender names, action-button labels |
| `labelSmall` | 11 / w600 (letter-spacing 0.2) | all timestamps and meta, date dividers, the staff pill, the "Answer" chip, list-card author lines |

### 34.4 Motion

| Animation | Duration / curve |
|---|---|
| Stick-to-bottom scroll (chat) | **250 ms**, `Curves.easeOut` |
| Shimmer pulse | **1200 ms**, repeating |
| `AdaptiveImage` fade-in (forum avatars) | **200 ms** |
| Search debounce | **350 ms** |
| Chat poll interval | **20 s** |
| Snackbar duration | **4 s**, floating |

Neither surface uses `FadeSlideIn` or `AnimatedContentSwitcher` — the app's
standard entrance/state-swap helpers. Both screens switch states with a bare
`switch` and no transition, which is a small inconsistency with the rest of the
app. Adding a cross-fade on the web is an improvement and breaks nothing.

---

## 35. Copy index — every user-visible string

Reproduce these exactly, including the em dashes (`—`), the typographic
apostrophe in "What's your question?" (`’`) and the real ellipsis characters
(`…`).

### 35.1 Forum — chrome and empty states

| String | Where |
|---|---|
| `Discussions` | forum app-bar title; also the "Discussions" filter chip and the left FAB half's tooltip |
| `Ask` | the compose FAB's label |
| `Search discussions` | search field hint |
| `All` · `Questions` · `Discussions` · `Announcements` | filter chips |
| `Latest` · `Top` · `Unanswered` | sort menu items and the sort button's label |
| `Sort` | the sort button's tooltip |
| `No discussions yet` | empty title, no search |
| `Be the first to start a discussion or ask a question.` | empty message, no search |
| `No matching discussions` | empty title, with search |
| `Try a different search or filter.` | empty message, with search |
| `Thread` | thread-detail app-bar title |
| `Replies` | reply-count header when the post tree is empty |
| `{n} reply` / `{n} replies` | reply-count header, from `thread.replyCount` |
| `No replies yet — be the first to respond.` | thread with no replies |
| `Write a reply…` | reply composer hint |
| `Member` | fallback author name (`ForumAuthor.displayName`) |
| `?` | fallback avatar initials |

### 35.2 Forum — badges and actions

| String | Where |
|---|---|
| `Question` · `Discussion` · `Announcement` | `ForumTypeBadge` and the compose type selector |
| `Answered` | the green badge on a resolved question |
| `Answer` | the accepted reply's chip; also the *accepted* state of the accept action |
| `Accept` | the *unaccepted* state of the accept action |
| `Reply` | the post action (depth 0 only) |
| `More` | the post overflow menu's tooltip |
| `Copy` · `Edit` · `Delete` · `Report` | post overflow items |
| `Delete` / `Report` | thread app-bar overflow items |
| `Editing your reply` | composer context chip, edit mode |
| `Replying to {name}` | composer context chip, reply mode |
| `Copied to clipboard` | snackbar after Copy |

### 35.3 Forum — compose

| String | Where |
|---|---|
| `New post` | compose app-bar title |
| `Type` | the type-selector label |
| `What’s your question?` | title hint when type = Question (typographic apostrophe) |
| `Give it a clear title` | title hint for Discussion / Announcement |
| `Add the details…` | body hint |
| `Post` | the submit button |
| `Could not create thread` | error snackbar |

### 35.4 Forum — dialogs, reports and errors

| String | Where |
|---|---|
| `Delete thread?` / `This removes the thread and all its replies.` | thread delete confirm |
| `Delete reply?` / `This reply will be removed.` | reply delete confirm |
| `Cancel` / `Delete` | both confirm dialogs (Delete in `colors.error`) |
| `This reply was deleted` | forum tombstone (italic) |
| `Could not delete` | thread delete failure |
| `Could not delete reply` | reply delete failure |
| `Could not post reply` | reply post/edit failure |
| `Report thread` / `Report reply` | report sheet title, by `subject` |
| `Spam` · `Abuse or harassment` · `Off topic` · `Something else` | the four report reasons |
| `Add details (optional)` | report details hint |
| `Submit report` | report submit button |
| `Thanks — report submitted` | report success snackbar |
| `Could not submit report` | report failure snackbar |

### 35.5 Chat

| String | Where |
|---|---|
| `Course chat` | app-bar title; also the right FAB half's tooltip |
| `{n} members` | app-bar subtitle when there is no course title (never pluralised) |
| `Discussion` | app-bar subtitle when there is neither a course title nor a member count |
| `No messages yet` | empty title |
| `Start the conversation — say hello to your classmates.` | empty message |
| `Message…` | composer hint |
| `Instructor` | the staff pill on a message (regardless of which staff role matched) |
| `Member` | fallback sender name |
| `edited · ` | meta-row prefix on an edited message (note the trailing space) |
| `Replied message` | quoted-reply fallback when `parentBody` is absent |
| `Message deleted` | chat tombstone (italic) |
| `Reply` · `Copy` · `Edit` · `Delete` | long-press sheet tiles |
| `Copied to clipboard` | snackbar after Copy |
| `Editing message` | composer context chip, edit mode |
| `Replying to {name}` / `Replying to message` | composer context chip, reply mode (the second when the sender name is empty) |
| `Delete message?` / `This message will be removed for everyone.` | delete confirm |
| `Cancel` / `Delete` | the delete confirm |
| `Could not send message` | send/edit failure snackbar |
| `Could not delete message` | delete failure snackbar |

### 35.6 Shared error-state copy

| String | Where |
|---|---|
| `Try again` | the `AppErrorView` retry button on all three screens |
| `No connection` / `No internet connection. Please check your network.` | network failure |
| `Timed out` / `The request timed out. Please try again.` | timeout |
| `Session expired` / `Your session has expired. Please sign in again.` | **401 and 403** — including "not enrolled" (§3.2) |
| `Not found` / `We couldn't find what you were looking for.` | 404 |
| `Server error` + the server's own `message` | other 4xx/5xx |
| `Something went wrong. Please try again.` | unknown |
| `Not found` / `Page not found` | the route-error screen for a non-numeric id |

---

## 36. Traps checklist — do not "fix" these

Every item here is deliberate, load-bearing, or a shipped behaviour whose
replacement must be a conscious decision rather than a tidy-up.

1. **Voting is POST/DELETE, not a value.** No body, no `value` field, no
   downvote. Sending `{"value": 1}` is not the API.
2. **Vote, report, delete and mark-read responses are discarded**
   (`parser: (_) => true`). Any 2xx is success. Do not start depending on their
   bodies without changing the contract deliberately (and do — see §39).
3. **`hasMore` from the envelope is never read.** Pagination is
   `page.length >= limit`. Switching to the envelope is an improvement; just
   know that the exactly-full-page artefact (one extra empty fetch) disappears
   when you do.
4. **Both list parsers accept a bare array *or* `{data: […]}`, and both
   single-object parsers accept a bare object *or* `{data: {…}}`.** Keep both
   paths; the shapes are undocumented and have moved before.
5. **A non-map response parses to an empty map**, producing `id: 0` and blank
   fields rather than an error. Guard against `id == 0` before routing.
6. **Chat messages are sorted by ascending integer `id`, never by
   `createdAt`.** This is the ordering invariant of the entire chat. Do not
   "improve" it to timestamp sorting — and do verify the server issues
   monotonic ids per room.
7. **The chat poll is 20 seconds, not 30.** The doc comments in the repo say 30
   and are stale.
8. **The poll must pause when the chat is not visible** — backgrounded *and*
   covered by another route — and must fire an immediate catch-up on resume.
   Removing the pause quietly triples the request volume for nobody's benefit.
9. **`resumePolling` is a no-op before the first successful load** and a no-op
   when a timer already exists. Both guards are needed; double lifecycle
   callbacks are normal.
10. **The forum thread screen's `RefreshIndicator` wraps the content only, not
    the composer.** A drag while typing must not reload the thread out from
    under the draft.
11. **The chat success state has no pull-to-refresh at all**, because a downward
    drag in a reversed list is the scroll-to-newest gesture.
12. **Stick-to-bottom only when the user was within 60 px of the bottom.** Never
    yank a reader of history down to a new message.
13. **Nesting is exactly two levels.** Replies to replies are re-anchored to the
    nearest depth-0 ancestor, and the UI refuses to create depth 2 (`canReply:
    depth == 0`). Do not add unbounded threading.
14. **The reply-tree walk is guarded at 20 hops** so a `parentId` cycle cannot
    hang the client. Keep the guard.
15. **Top-level replies sort answer-first → most-voted → oldest; nested replies
    sort oldest-first.** Two different orders, on purpose.
16. **`List.sort` is not stable in Dart** and the top-level comparator can tie.
    Use a stable sort and add `id` as a final tie-break — the app's own house
    rule elsewhere is that a list reshuffling between rebuilds is a visible bug.
17. **Only the thread's author, only on a `question`, only at depth 0** can
    accept an answer — and accepting clears any previous accepted answer
    locally.
18. **Deleting a reply or a message leaves a tombstone in place**, keeps its
    children, and does **not** decrement any count. Deleting a *thread* pops the
    screen instead.
19. **Long-press is disabled on a deleted chat bubble**, and a deleted forum
    reply shows no action row. A tombstone has no affordances.
20. **`editingPost` / `editing` and `replyingTo` are mutually exclusive** by
    construction. Entering one clears the other.
21. **Leaving edit mode does not clear the composer field.** The text stays and
    would post as new content. This one *is* a bug — fix it on the web, but know
    the app's behaviour so your fix is deliberate.
22. **A failed send clears the field first, then restores the exact original
    text** and shows a snackbar. There is no pending bubble, no outbox, no
    per-message retry.
23. **Search is debounced 350 ms but `state.search` updates per keystroke**, so
    the empty-state copy flips before any request fires. The stored value is
    untrimmed; the request is trimmed.
24. **There is no in-flight request cancellation** on the forum list. Two rapid
    filter changes race and the last *response* wins. Add a generation counter.
25. **A cold load can hard-fail; a refresh or filter change never destroys a
    list already on screen** — and a failed filter change is completely silent.
26. **A failed thread fetch behind a `seed` emits nothing at all**, leaving a
    stale header that claims the thread has no replies with no error and no
    retry prompt. The worst state on either surface; surface an inline banner.
27. **`retry()` on the thread screen drops the seed**, so pull-to-refresh
    flashes the bare spinner over the whole thread.
28. **Returning from a thread refetches page 1 of the list unconditionally**,
    resetting pagination. `mergeThread(...)` exists for the better behaviour and
    is never called.
29. **A newly created thread is prepended unsorted and unfiltered**, so it can
    appear at the top of a list whose filter excludes it.
30. **`isLocked` is parsed and ignored.** The composer renders on a locked
    thread and the send will 403 with generic copy. Respect it.
31. **`isMineFlag` wins over the id comparison, including a server `false`.** And
    an author object with no `id` makes every ownership check false.
32. **`isStaff` / `isFromStaff` is five case-insensitive *substring* matches**
    (`instructor`, `teacher`, `admin`, `owner`, `staff`), duplicated
    independently in `ForumAuthor` and `ChatMessageModel`. Keep the list in one
    place on the web.
33. **The chat's staff pill always reads "Instructor"**, whatever role matched.
34. **`stripHtml` is applied to forum bodies and *not* to chat bodies**, and
    `Copy` copies the **raw** body in both. If you render HTML on the web,
    sanitise with an allowlist — this is a stored-XSS surface.
35. **`forumTimeAgo` returns `''` for null, "just now" for anything under 45 s
    *including future timestamps*, and `0m` between 45 and 59 s.** It drops the
    year past 7 days.
36. **The chat uses different time formatting entirely** (`h:mm AM` per bubble,
    a centred `MMMM d, y` divider per day, both `.toLocal()`). Do not unify the
    two clocks.
37. **Date dividers are computed in the viewer's local timezone** and the oldest
    loaded message always gets one.
38. **Sender runs group on `senderId` string equality**, so two messages with
    empty sender ids group together.
39. **The member count is `page1.length` with `limit=50`**, so it saturates at
    "50 members". This is a bug — read `total` instead.
40. **`ChatMemberModel`'s `name`, `image` and `role` are parsed and never
    used**, and `ChatMessageModel.senderImage` is parsed and never rendered
    despite a 36 px gutter being reserved for it.
41. **Chat page direction is an unverified assumption** (page 1 = newest). If it
    is wrong, the chat silently shows the oldest 30 messages forever. Verify
    first.
42. **`loadOlder` concatenates without de-duplicating by id**, unlike
    `_mergeMessages`. Use the map everywhere.
43. **`load` does not reset `_latestPage`.** Unreachable today; reset it anyway.
44. **A local chat tombstone can be resurrected by the next poll** if the
    server's read path has not caught up.
45. **The read marker is fire-and-forget and marks everything loaded as read.**
    Failures are never retried or surfaced.
46. **The compose form is a raw `Navigator.push` with no URL**, pops with the
    created thread, and the caller then pushes the thread detail — so Back from
    the thread lands on the list, not the form.
47. **`isRefresh` on `ForumListCubit._fetchFirstPage` is declared and unused**,
    so `refresh()` and `retry()` are literally the same call.
48. **The `Return` key in the chat composer inserts a newline and does not
    send** (`textInputAction: newline`). On desktop web, Enter-to-send with
    Shift+Enter for a newline is the expected inversion — make it a deliberate
    choice, not an accident.
49. **The forum empty-state copy keys off `search` only**, so an active type or
    sort filter with no results still says "Be the first…".
50. **The reply-count header's condition and its number come from different
    sources** (`state.posts.isEmpty` vs `thread.replyCount`), so "Replies" and
    "0 replies" above visible replies are both reachable.
51. **Orphaned replies (a `parentId` not present in the payload) are silently
    dropped from the render** while still counting toward `replyCount`. Attach
    them to the top level instead.
52. **Neither surface uses `BaseScaffoldWrapper`**, so there is no screen-level
    horizontal padding — every row supplies its own 16 px.

---

## 37. Dead code and unused capability

An inventory, so the web build neither ports the dead parts nor re-invents the
live ones.

### 37.1 Endpoints implemented in the client but called by nobody

| Endpoint | Service method | Why it matters |
|---|---|---|
| `PATCH /forum/threads/:threadId` | `ForumService.updateThread` | **a thread cannot be edited in the app.** Wire it on the web — request shape is settled (§6/F4) |
| `GET /courses/:courseId/chat/unread` | `ChatService.unreadCount` | the per-room badge source. Parser already accepts four response shapes |

### 37.2 Endpoints with a path constant and nothing else

| Endpoint | Status |
|---|---|
| `GET /chat/unread` | `ApiEndpoints.chatUnread` exists; no service method, no model, no caller. The global-badge source |
| `GET /forum/threads/:threadId/posts` | path helper exists, verb marked `GET?` in its own comment, never called, existence **UNVERIFIED** |

### 37.3 Cubit methods declared and never called

| Method | Intended job |
|---|---|
| `ForumListCubit.mergeThread(thread, {removed})` | merge a thread edited/deleted on the detail screen back into the list in place, or drop it. **This is the fix for trap #28** and it is already written |

### 37.4 Parameters declared and never used

| Parameter | Note |
|---|---|
| `ForumListCubit._fetchFirstPage({bool isRefresh})` | read by nothing; `refresh()` ≡ `retry()` |
| `ForumService.fetchThreads(... )` — no `sectionId`/`lessonId` args at all | the endpoint's own comment advertises section/lesson filters that no caller can send |
| `ForumService.createThread(..., sectionId, lessonId)` | accepted by the service, never supplied by `ForumListCubit.createThread` — so no thread is ever pinned to a section or lesson |

### 37.5 Model fields parsed and never displayed

| Model | Field | Note |
|---|---|---|
| `ForumThreadModel` | `isLocked` | **read by no widget** — a real bug (trap #30) |
| `ForumThreadModel` | `sectionId`, `lessonId` | never read, never sent |
| `ForumThreadModel` | `editedAt` / `isEdited` | no "edited" marker on the forum |
| `ForumThreadModel` | `isPinned` | rendered as a bare glyph **on the list only**, never on detail, and never affects ordering |
| `ForumPostModel` | `editedAt` / `isEdited` | no marker |
| `ChatMessageModel` | `senderImage` | no avatar is ever drawn (§23.5) |
| `ChatMemberModel` | `name`, `image`, `role` | only `data.length` is used |

### 37.6 Backend capability the client ignores

| Capability | Source | Note |
|---|---|---|
| `GET /courses/:courseId/chat/stream` (SSE) | `lib/temp.md` §4, with a working client snippet | the app polls instead. **The single biggest architectural improvement available** |
| Multipart chat messages, **up to 10 files** | `lib/temp.md` §4 | no attachment UI and no model field; an attachment from another client is invisible |
| Cursor pagination on message `id` | `lib/temp.md` §6 | the app sends `page`/`limit` |
| `target.type: "chat"` | `lib/temp.md` screen-mapping table | absent from `NotificationTargetType`; would route to `unknown` |

### 37.7 Orphaned source

`lib/feature/home/presentation/screens/course_detail_screen.dart.part` — an
uncompiled, unreferenced file containing an "Ask the instructor" button that
pushes `AppRoutes.courseForum`. **Not in any build.** Also flagged in
`06-classroom-learn-modules-quizzes.md`. Do not port it.

---

## 38. Backend gaps

Ordered by how much they cost the product.

### 38.1 Neither surface is documented

`docs/student_api.md` has no forum, chat or report section; its Q&A section
documents a different, unused API (§2). **Ask for the `Course forums` and
`Course chat` OpenAPI tags** and diff them against §4–§6 and §22 before
building. Everything else in this section follows from that one gap.

### 38.2 Chat: no realtime in the client, and an unverified pagination contract

- **`GET …/chat/stream` exists and is unused.** The app polls page 1 every 20 s
  per open room. Confirm the event payload shape (presumably the message object
  from C1) and subscribe on the web.
- **Page direction is unverified.** The client assumes page 1 = newest. A
  conventional ascending API breaks the chat silently (§27.2). Confirm, or move
  to the cursor API the backend's own guide describes.
- **The backend describes cursor pagination on message `id`; the client sends
  `page`/`limit`.** Both cannot be the documented contract. Get the parameter
  names.
- **Ids must be monotonic per room**, because id is the sole ordering key
  (§26.5). Confirm.

### 38.3 Chat: unread is write-only

The client can `POST` a `lastReadMessageId` and can never read one back. There
is no `myLastReadMessageId` on any response, so the web cannot draw an
**"N new messages"** divider without guessing. **Ask for the room's own marker
on the message list response** — one integer closes it:

```jsonc
// GET /courses/:id/chat/messages → add:
"myLastReadMessageId": 37
```

Also: `GET /chat/unread` and `GET /courses/:id/chat/unread` need their response
shapes confirmed (the client's tolerant parser guesses at four).

### 38.4 Chat: no notification type

There is no `chat_message` / `chat_mention` in the ~35-value
`NotificationType` enum (§31.4), so a new message produces no push and no
in-app row. Combined with §38.3 that means **zero out-of-band signal** that a
course chat is active. Ask for a rate-limited or digested `chat_message` type,
and for a `chat` **target type** so a tap can open the room.

### 38.5 Chat: attachments are accepted and unreachable

The endpoint takes multipart with up to 10 files; no field names, size limits,
accepted MIME types or response shape are documented anywhere, and the model has
no field for them. Ask for the contract before building an uploader.

### 38.6 Forum: a thread returns all its replies in one payload

`GET /forum/threads/:id` embeds the full `posts` array and there is **no paged
replies endpoint the client trusts** (F10 is unverified). A popular thread is
one unbounded response, parsed and rendered in a non-lazy `ListView` that builds
every reply up front. Ask whether `GET /forum/threads/:id/posts` exists and
paginates; if it does, use it on the web and lazy-render.

### 38.7 Forum: votes do not return the truth

`POST`/`DELETE …/vote` return nothing the client reads, so the authoritative
count never arrives and concurrent voters drift until a refetch (§18.1). Ask for
`{ "voteCount": 12, "hasVoted": true }` on both verbs. Same for the accept-answer
`PATCH`, which should return the thread's `isAnswered` and the post's `isAnswer`.

### 38.8 Forum: ownership requires `isMine`

Without a server `isMine`/`mine`/`isOwn`/`isAuthor` boolean, ownership falls
back to comparing `author.id` — and an author object with **no `id`** disables
Edit, Delete and Accept on the student's own content (§8.3). This is exactly the
failure already documented for `GET /instructors/:id`, which returns no `id`,
`name` or `image` at all. **Ask for `isMine` on every thread and post** (and on
every chat message).

### 38.9 Forum: section and lesson scoping is half-built

`ForumThreadModel` parses `sectionId`/`lessonId`, `POST …/threads` accepts them,
the list endpoint's own comment advertises `section`/`lesson` filters — and no
caller sends any of it (§37.4). If the intent is "ask a question about *this
lesson*", the pieces exist and the contract needs confirming: are the query
parameters `sectionId`/`lessonId` or `section`/`lesson`?

### 38.10 Forum: `isLocked` has no UI contract

The field is on the wire and ignored. Confirm what a locked thread rejects
(replies only? votes too? reports?) and with what status code, so the web can
render the right thing instead of letting a student type into a dead composer.

### 38.11 Moderation: three endpoints missing, one loop unclosed

| Missing | Why |
|---|---|
| `POST /courses/:courseId/chat/messages/:id/report` | the chat has **no reporting at all** (§32) |
| `POST /courses/:courseId/reviews/:id/report` | reviews have none either |
| Any hide/mute/block endpoint | a reported item stays fully visible, and there is no way to mute a user |
| A reporter-facing outcome notification | `forum_moderated` exists but is classified instructor/admin-only; whether a reporter ever receives anything is **UNVERIFIED** (§31.3) |

Also unanswered: does the server **de-duplicate** repeat reports from the same
user on the same item? The client happily sends them.

### 38.12 Data lifecycle

There is no `DELETE /students/me` (deletion completes on the web dashboard), and
what happens to a deleted user's threads, replies and chat messages —
anonymised, tombstoned, hard-deleted — is **UNVERIFIED**. A web build that
hosts the same UGC should be able to answer that.

---

## 39. Recommendations for the web build

Ordered so that the first four are worth doing before anything else.

### 39.1 Subscribe, don't poll

Open `GET /courses/:courseId/chat/stream` (`text/event-stream`, bearer auth,
`data:`-prefixed JSON lines) and merge each event by `id` into the same
id-sorted list the app keeps. Keep the 20 s poll as a reconnect fallback with
exponential backoff, and keep the app's visibility rules: pause on
`document.visibilityState !== 'visible'`, resume with an immediate catch-up
fetch. This removes 180 requests/hour per open room and fixes the "requires a
refresh" complaint the backend guide names.

### 39.2 Build the unread story

1. Global badge from `GET /chat/unread` (C8) on the classroom entry point and
   the My Learning card.
2. Per-room count from `GET /courses/:id/chat/unread` (C6).
3. Ask for `myLastReadMessageId` on the message list (§38.3) and draw an
   **"N new messages"** divider.
4. Mark read from the **viewport**, not from "everything I loaded".

This is the single biggest functional gap on either surface.

### 39.3 Report everywhere, and act on it

Add reporting to **chat messages** and **course reviews** using the same four
reasons and the same optional 1000-char details, and locally collapse a reported
item behind a "You reported this — show anyway" control. Close the
`store/play/BLOCKERS.md` item properly (§32.3). Request the two missing
endpoints now, because the UI is cheap and the backend work is not.

### 39.4 Gate the surfaces honestly

Guard all three routes. Unauthenticated → the login gate with real copy.
Authenticated but not enrolled → an enrol prompt that links to the course page
and, on the web, straight into manual bank-QR checkout (see doc 05). Map **403
separately from 401** — *"You need to be enrolled in this course to join the
discussion."* — instead of the current "Session expired … sign in again."

### 39.5 Fix the honest bugs

| Bug | Fix |
|---|---|
| Member count saturates at 50 | read `total` from the envelope, or `limit=1` + `total` |
| `isLocked` ignored | hide the composer, explain why |
| Leaving edit mode leaves the draft in the field | clear on cancel |
| No thread editing | wire `PATCH /forum/threads/:id` (F4) — the request shape is settled |
| Back from a thread resets pagination | merge the updated thread in place (`mergeThread`'s job) |
| Chat avatar never drawn despite a 36 px gutter | draw it; reuse the forum's initials-with-derived-tint fallback |
| Orphaned replies silently dropped | attach them to the top level |
| Reply-count header disagrees with itself | derive condition and number from one source |
| Empty-state copy ignores type/sort filters | key it on "any filter active" |
| Unstable top-level reply sort | stable sort, `id` as the final tie-break |
| Racing filter requests | request-generation counter or `AbortController` |

### 39.6 Adopt the web's affordances

| Affordance | Note |
|---|---|
| **Real URLs for everything** | give the compose form `/courses/:id/forum/new`; keep `/forum/threads/:id` course-free so notification links work; make filters, sort and search **query parameters** so a filtered board is linkable and survives reload |
| **Enter to send, Shift+Enter for a newline** | the app deliberately does the opposite (`textInputAction: newline`) because a phone keyboard has no modifier. Invert it on desktop — deliberately |
| **Max bubble width** | the app's bubbles are `Flexible` with no cap; on a wide viewport clamp to ~60–70 ch |
| **"Jump to latest" + "N new messages"** pill | the app has neither; it only auto-scrolls when already within 60 px of the bottom |
| **Tappable quoted reply** | scroll to and flash the original; you have the id and the list |
| **Relative date dividers** | "Today" / "Yesterday" before falling back to `MMMM d, y` |
| **Year in old forum timestamps** | `forumTimeAgo` drops it past 7 days |
| **Optimistic send with a pending bubble** | a greyed bubble with a spinner, then a retry chevron on failure, instead of clearing the field and restoring it |
| **Keyboard-navigable menus and sheets**, focus management on the composer, `aria-live` on new messages | none of this exists in the app and all of it is expected on the web |
| **Lazy rendering / virtualisation** | both surfaces build every row up front (`ListView` not `.builder` on the thread screen; a `Row`-style non-lazy body for replies). Virtualise long threads and long rooms |

### 39.7 Keep these exactly

The behaviours that are right and easy to lose: id-ascending chat ordering ·
pause-on-invisible polling with an immediate catch-up on resume ·
refresh-never-destroys-a-visible-list · the 60 px stick-to-bottom threshold ·
the two-level reply tree with a 20-hop cycle guard · answer-first reply sorting ·
the four report reasons and their exact wire spellings (including `off_topic`) ·
tombstones instead of row removal · every alias-precedence chain in §8–§10 and
§23–§24 · the composer's clear-then-restore-on-failure draft handling ·
one room per cohort, no DMs.

---

## 40. UNVERIFIED items

Everything the repo cannot answer. Resolve each with the backend before relying
on it.

**Contract and documentation**

1. The `Course forums` and `Course chat` OpenAPI schemas — no copy exists in
   this repo. Every request/response in this chapter is reconstructed from the
   client.
2. Whether `GET /forum/threads/:threadId/posts` (F10) exists, and whether it
   paginates.
3. Whether the forum list endpoint accepts `section`/`lesson` (or
   `sectionId`/`lessonId`) filters, as its own path-helper comment claims.
4. Which query parameter names the chat's cursor pagination uses, if the backend
   guide's cursor description is correct.

**Chat semantics — highest risk first**

5. **Whether `page=1` of `GET …/chat/messages` is the *newest* 30 messages.**
   The client assumes yes; a conventional ascending API breaks the chat silently
   (§27.2). Verify this first.
6. Whether message ids are monotonically increasing per room. The entire
   ordering model depends on it.
7. The SSE event payload shape on `GET …/chat/stream`, and its event names /
   keep-alive behaviour.
8. The response shape of `GET /courses/:id/chat/unread` — the client accepts a
   bare number, `{count}`, `{unread}`, `{unreadCount}` or `{meta:{total}}`.
9. The response shape of `GET /chat/unread`, and whether it is keyed by course
   id.
10. Whether the server returns the caller's own `lastReadMessageId` anywhere.
11. The multipart contract for chat attachments: field names, the 10-file limit's
    enforcement, size and MIME restrictions, and how attachments appear on a
    message in the read path.
12. Whether a chat room can be locked or archived, and what that looks like on
    the wire.
13. Whether `PATCH`/`DELETE` on a chat message are time-limited (an edit
    window).
14. Whether the members endpoint's envelope carries `total` (needed to fix the
    50-member cap).
15. Whether `POST …/chat/read` validates that `lastReadMessageId` belongs to the
    room, and what it returns.

**Forum semantics**

16. What `sort=unanswered` does — filter answered threads out, or rank them last.
17. Whether the server enforces one accepted answer per thread (the client
    enforces it locally).
18. Whether staff (instructor/admin) can accept an answer. The app never offers
    it.
19. What a vote returns, and what happens on a duplicate `POST …/vote` or a
    `DELETE` with no existing vote — `200`, `409`, `404`?
20. Whether `isPinned` affects server-side ordering under any `sort` value. The
    client never floats pinned threads itself.
21. What a locked thread rejects (replies? votes? reports?) and with what status
    code.
22. Whether threads or posts can be reported more than once by the same user,
    and whether the server de-duplicates.
23. Whether `POST …/report` ever returns a body worth reading (a report id, a
    "already reported" signal).
24. Whether the server sends `isMine` (or `mine`/`isOwn`/`isAuthor`) on threads
    and posts today, or whether ownership genuinely depends on the id
    comparison.
25. Whether `author` objects always carry an `id` — the same omission already
    confirmed on `GET /instructors/:id`.
26. Whether `PATCH /forum/threads/:id` (F4) is author-only and which fields it
    accepts, since no client exercises it.

**Moderation and lifecycle**

27. Whether `forum_moderated` is ever delivered to the **reporting student**.
    The app classifies it instructor/admin-only.
28. Whether report endpoints exist for chat messages and course reviews. None
    are in the client.
29. Whether the backend mints a notification with `target.type: "chat"` — it is
    in the backend's screen-mapping table and absent from the client's enum.
30. What happens to a user's threads, replies and chat messages on account
    deletion.
31. Whether either surface is rate-limited, at what threshold, and what the
    `429` body says.
32. Whether a 403 body distinguishes "not enrolled" from "not the author" in a
    machine-readable way, so the web can pick the right copy.
33. Whether enrolment is actually required to *read* a course forum, or only to
    post. Nothing in the client checks either way.
