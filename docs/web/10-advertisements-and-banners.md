# Advertisements, Banners and Promo Carousels

**Scope.** This chapter specifies every promotional surface in Course Fisher: the paid
**advertisement** inventory (`GET /advertisements`, `GET /advertisements/:id`) that
renders on Home and on course detail, the advertisement's own detail page
(`/advertisements/:id`), the separate editorial **banner** inventory
(`GET /banners`, `GET /banners/:id`) that renders only on Home, and the shared
paging/auto-advance/dots carousel shell both of them sit inside. It covers the
complete field tables with every accepted JSON alias, the tolerant enum normaliser,
the URL-repair-and-rejection rules (a security boundary — quoted verbatim), the
whole-inventory fetch loop with its page cap and two caches, the 10-minute freshness
window and per-screen throttling, the client-side placement/course targeting that
exists because three of the server's own query parameters are unusable, the exact
slot map on both surfaces, every user-visible copy string, and the pixel/spacing/colour
values. **Course detail** itself, **Home composition**, **course modules** and
**checkout** are peers of this chapter and are only cross-referenced —
see `03-catalog-home-explore-search.md`, `04-course-detail-and-curriculum.md`,
`05-enrollment-payments-transactions-refunds.md`,
`06-classroom-learn-modules-quizzes.md` and `01-architecture-and-api-foundation.md`.
Everything needed to rebuild these surfaces on the web is restated here in full; file
paths appear only in parentheses as provenance. Anything the repository does not
answer is marked `UNVERIFIED`.

**Checkout relevance.** Nothing in this chapter sells anything. The only commercial
path an ad can take is `courseId` → the course-detail page, whose CTA is specified in
`05-enrollment-payments-transactions-refunds.md` (on the web: manual bank-QR
checkout). No advertisement, banner or promo carousel ever links into a checkout
route, a payment intent, or a gateway redirect, and the web build must not invent one.

## Contents

1. Two inventories, three concepts that are not each other
2. Endpoint inventory
3. `GET /advertisements` — request, response, and every query parameter
4. `GET /advertisements/:id`
5. `GET /banners` and `GET /banners/:id`
6. The three server-side traps — do **not** optimise these back into query params
7. `AdvertisementModel` — complete field table and parse rules
8. The tolerant normaliser — `screen`, `placement`, `type`
9. URL repair and rejection — the security boundary
10. `AdvertisementPage` — envelope parsing and row-level fault isolation
11. The inventory cache — fetch loop, page cap, two caches, freshness, throttling
12. Selection — `adsFor(screen, courseId, placement)`
13. State machines
14. The slot map — every placement on every surface
15. `AdvertisementStrip` — render rules, and the deliberate absence of skeleton and retry
16. `AdvertisementCard` — anatomy, pixels, and the Sponsored disclosure
17. The advertisement detail page — `/advertisements/:id`
18. Banners — `BannerModel` and `BannerCarousel`
19. `PromoCarousel` — the shared paging shell
20. Permissions, gating and guest behaviour
21. Design tokens used by this chapter
22. Copy string inventory
23. Logging and observability
24. Web adaptation notes
25. Traps checklist — do not "fix" these
26. Backend gaps
27. Test coverage that pins this down

---

## 1. Two inventories, three concepts that are not each other

Three unrelated things in this codebase are all called some variation of "ad" or
"banner". Conflating any two of them produces a wrong build.

| Concept | Source | Where it renders | Paid? | Owned by this chapter? |
|---|---|---|---|---|
| **Advertisement** | `GET /advertisements` | Home (3 slots) + course detail (3 slots), plus its own page `/advertisements/:id` | Yes — always labelled `Sponsored` | **Yes** |
| **Banner** | `GET /banners` | Home only, one carousel | No — editorial, never labelled | **Yes** |
| **`ModuleType.ad`** | a `type: "ad"` row inside a course's `/modules` feed | course detail + learn screen, as a `ModuleSlotCard` | No | **No** — see `06-classroom-learn-modules-quizzes.md` |

`ModuleType.ad` is a *course-module slot card* — one entry in the same feed that
carries a cohort's live classes (`lib/feature/home/models/course_module_model.dart`:
`'ad' => ModuleType.ad`, label `'Ad'`, badge `'AD'`, icon `storefront_rounded`, CTA
label `'Learn more'` where other slot types read `'Open'`). It has nothing to do with
`GET /advertisements` and must not be fed from it.

**Advertisements vs banners, concretely:**

- Both render as a full-width 180px-tall image strip inside the same
  `PromoCarousel` shell, so they look like siblings on screen.
- An advertisement **always** carries a `Sponsored` tag; a banner never does. That tag
  is the only visual difference, and it is the thing that keeps paid placement honest.
- An advertisement tap goes to an **in-app interstitial page** first
  (`/advertisements/:id`), which names the outbound host before the user leaves. A
  banner tap goes **straight to the external browser**.
- An advertisement has placement/screen/course targeting. A banner has none — every
  banner shows on Home, in the order the server returned them.
- `/advertisements` is populated in production (one live ad as of 2026-09-21).
  **`/banners` is empty in practice** — every Home layout decision that involves the
  banner slot assumes it collapses. Build the banner carousel, but do not design the
  page around it being there.
- Advertisements are cached in an app-wide singleton with its own freshness window.
  Banners ride along inside the Home dashboard payload and have no separate cache.

**Both endpoints are public.** No `Authorization` header is required. Guests see
advertisements and banners exactly as signed-in users do, and the
`/advertisements/:id` route is reachable by guests
(`lib/config/router/app_routes.dart`: "An advertisement's own page. Public —
reachable by guests, like the ads themselves"). The app's request interceptor attaches
a bearer token when one happens to exist, but the endpoints do not need it
(`lib/core/network/api_interceptor.dart`).

---

## 2. Endpoint inventory

Base URL `https://api.coursefisher.com` (`lib/config/env/app_config.dart`). Connect
and receive timeouts are both **3 minutes**, app-wide — see
`01-architecture-and-api-foundation.md`.

| Method | Path | Auth | Called by | Called with |
|---|---|---|---|---|
| `GET` | `/advertisements` | none | `AdvertisementCubit.load()` — the unfiltered inventory | `page`, `limit` |
| `GET` | `/advertisements` | none | `AdvertisementCubit.loadForScreen(screen)` — one screen's slice | `page`, `limit`, `screen` |
| `GET` | `/advertisements/:id` | none | `AdvertisementDetailCubit.load(id)` | no query params |
| `GET` | `/banners` | none | `HomeService.fetchBanners()`, inside the Home dashboard load | **no query params at all** |
| `GET` | `/banners/:id` | none | **never called.** The path constant exists (`ApiEndpoints.banner(id)`) and has no caller anywhere in the app | — |

Path constants (`lib/core/network/api_endpoints.dart`):

```dart
static const String advertisements = '/advertisements';
static String advertisement(Object id) => '/advertisements/$id';
static const String banners = '/banners';
static String banner(Object id) => '/banners/$id';   // unused
```

---

## 3. `GET /advertisements` — request, response, and every query parameter

### 3.1 The parameters the server accepts

Recorded from live probing (`CLAUDE.md` §7b) and from the service interface
(`lib/feature/advertisement/services/advertisement_service.dart`):

```
GET /advertisements?page&limit&type&placement&screen&courseId&isPublished&search
```

| Param | Sent by the app? | Behaviour | Verdict |
|---|---|---|---|
| `page` | **Always** | 1-based page index | Use it |
| `limit` | **Always** (`100`) | page size; **server rejects anything above 100 with a `400`** | Clamp client-side to `1..100` |
| `screen` | **Only by course detail**, as `screen=course-detail` | **literal** string match against a free-form admin-written token | Additive only — trap 3 |
| `courseId` | **Never** | **exact** match; returns only ads pinned to that course and drops every global (`courseId: null`) ad | Never send — trap 1 |
| `isPublished` | **Never** | **no-op**: `true` and `false` return the same rows | Never send — trap 2 |
| `type` | **Never** | presumed to filter on the `type` field | `UNVERIFIED` — no caller, never probed |
| `placement` | **Never** | presumed to filter on the `placement` field | `UNVERIFIED` — no caller, never probed |
| `search` | **Never** | presumed free-text search | `UNVERIFIED` — no caller, never probed |

The service clamps and omits deliberately
(`lib/feature/advertisement/services/advertisement_service_impl.dart`):

```dart
queryParameters: {
  'page': page < 1 ? 1 : page,
  'limit': limit.clamp(1, 100),
  // Omitted when absent: `?screen=` with no value is a filter for the
  // empty string, which matches nothing.
  if (token != null && token.isNotEmpty) 'screen': token,
}
```

Two rules embedded there that the web build must copy:

1. **An empty string is a value, not an absent filter.** `?screen=` filters for the
   empty string and matches nothing. Omit the key entirely; do not send it blank.
   The token is `.trim()`ed first, and a token that trims to empty is treated as
   absent.
2. **`limit` is clamped, not trusted.** A caller asking for 200 would get a `400` and
   the whole promo section would read as a failure. Clamp to `1..100` and clamp
   `page` up to `1`.

### 3.2 The real recorded response

This is the **verbatim** body of `GET https://api.coursefisher.com/advertisements?limit=3`,
captured 2026-09-21 and checked into the test suite as the only contract that exists
(`test/advertisement_model_test.dart`; the OpenAPI spec declares this response as a
bare `object` with no schema):

```json
{
  "data": [
    {
      "id": 1,
      "title": "Graphic Design with ai",
      "type": "banner",
      "placement": "top",
      "screen": "home",
      "courseId": null,
      "imageUrl": "https://cdn.coursefisher.com/coursefisher/public/advertisements/246658fd-e41c-4d86-b8bc-b711583c3174-graphics-design-with-ai-1.png",
      "linkUrl": "https://www.knowlary.com/",
      "metadata": null
    }
  ],
  "page": 1,
  "limit": 3,
  "hasMore": false
}
```

Notes on the envelope:

- **There is no `total`.** "How many advertisements exist" is answerable only by
  paging until `hasMore` is false. Do not build a count display, a "showing X of Y",
  or a page-number pager.
- `limit` echoes the request (`3` here because the probe sent `limit=3`), not a server
  default.
- `hasMore` is the only pagination signal. It is read **strictly**:
  `map['hasMore'] == true`. The string `"true"` reads as `false`.
- A **bare JSON array** is also tolerated in place of the envelope, because the rest
  of this API is inconsistent about which it sends. A bare array is treated as
  `hasMore: false`.

### 3.3 The realistic multi-row / multi-page example

```json
{
  "data": [
    { "id": 1,  "title": "Graphic Design with ai", "type": "banner", "placement": "top",    "screen": "home",          "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/1.png", "linkUrl": "https://www.knowlary.com/", "metadata": null },
    { "id": 2,  "title": "Bottom of home",         "type": "banner", "placement": "bottom", "screen": "home",          "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/2.png", "linkUrl": "google.com",                "metadata": null },
    { "id": 3,  "title": "Every course promo",     "type": "banner", "placement": "top",    "screen": "course_detail", "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/3.png", "linkUrl": null,                        "metadata": null },
    { "id": 4,  "title": "Course one only",        "type": "banner", "placement": "top",    "screen": "course_detail", "courseId": 1,    "imageUrl": "https://cdn.coursefisher.com/ads/4.png", "linkUrl": null,                        "metadata": null },
    { "id": 12, "title": "Design bundle",          "type": "card",   "placement": "inline", "screen": "Course Detail", "courseId": 11,   "imageUrl": "https://cdn.coursefisher.com/ads/12.png", "linkUrl": "https://a.example/promo",   "metadata": { "description": "Two courses, one price", "cta": "Enrol now" } }
  ],
  "page": 1,
  "limit": 100,
  "hasMore": false
}
```

Every oddity above is real and handled: `"screen": "course_detail"` and
`"screen": "Course Detail"` both normalise to the same screen; `"linkUrl": "google.com"`
is repaired to `https://google.com`; `"metadata"` is free-form and read defensively.

---

## 4. `GET /advertisements/:id`

**Returns the identical object a list row carries.** There is no richer detail
payload — no description field, no creative variants, no advertiser record, no
impression counters.

```
GET /advertisements/1
```

```json
{
  "id": 1,
  "title": "Graphic Design with ai",
  "type": "banner",
  "placement": "top",
  "screen": "home",
  "courseId": null,
  "imageUrl": "https://cdn.coursefisher.com/coursefisher/public/advertisements/246658fd-e41c-4d86-b8bc-b711583c3174-graphics-design-with-ai-1.png",
  "linkUrl": "https://www.knowlary.com/",
  "metadata": null
}
```

The response is a **bare object** today. The client unwraps a `{ "data": … }`
envelope defensively in case the endpoint ever gains the one the list endpoint
already uses (`advertisement_service_impl.dart`):

```dart
final map = json is Map ? Map<String, dynamic>.from(json) : null;
final body = map?['data'] ?? map;
return AdvertisementModel.fromJson(Map<String, dynamic>.from(body as Map));
```

Because the payload is identical to the row the user tapped, **the detail page is
seeded from the tapped row and paints before the request goes out**. See §17.

A `404` (or any failure) with no seed is a real error state; with a seed it is
swallowed and the seeded ad stays on screen. See §13.2.

---

## 5. `GET /banners` and `GET /banners/:id`

`GET /banners` — "List active banners" (`docs/student_api.md` §4). Documented query
params: `search`, `category`, plus pagination. **The app sends none of them.**

The request the app actually makes:

```
GET /banners
```

The response is parsed by the shared list parser, which accepts either a bare array
or a `{ "data": [...] }` wrapper (`lib/core/network/json_list_parser.dart`):

```json
{
  "data": [
    {
      "id": 1,
      "title": "Monsoon skills sale",
      "image": "https://cdn.coursefisher.com/banners/1.png",
      "link": "https://coursefisher.com/sale"
    }
  ]
}
```

or

```json
[
  { "id": 1, "title": "Monsoon skills sale", "imageUrl": "https://cdn.coursefisher.com/banners/1.png", "url": "https://coursefisher.com/sale" }
]
```

**In production this endpoint returns an empty list.** That is load-bearing for the
Home layout: the banner slot collapses to nothing on every real session, so the gap
around it must live *inside* the rendering branch (see §14.1) or it is drawn over
nothing on every load. `CLAUDE.md` §3b records this as a shipped bug that was fixed
and is now covered by a test.

`GET /banners/:id` — documented as "Single banner". The path constant
`ApiEndpoints.banner(id)` exists and **has no caller**. Its response shape is
`UNVERIFIED`; the web build has no reason to call it either.

`UNVERIFIED`: whether `GET /banners` wraps in `{ data, page, limit, hasMore }` like
`/advertisements`, whether it honours `search`/`category`, and what its true field
names are. The client guesses at three aliases per field (§18.1) precisely because
nobody has seen a populated response.

---

## 6. The three server-side traps — do **not** optimise these back into query params

This is the single most important section in this chapter. The server exposes three
filters that look exactly like the ones a promo system needs, and **all three are
wrong**. The app therefore fetches the *whole inventory* and does the matching in
memory. A web implementer reading `?courseId=`, `?screen=` and `?isPublished=` in the
API surface will "improve" the client by pushing the work server-side and will ship
paid placements that are invisible. Every one of these has already happened in this
codebase and been fixed.

### Trap 1 — `?courseId=` is an exact match, so it drops every global ad

Asking `GET /advertisements?courseId=42` returns **only** the ads whose `courseId` is
exactly `42`. Every ad with `courseId: null` — which is to say every ad meant to run
on *all* course pages — is filtered out. That is the exact opposite of what a course
page needs.

**The parameter is never sent.** Pinned-vs-global is decided client-side in
`AdvertisementModel.targets` (§12.2).

**And `courseId` means two different things depending on the screen.** This is the
subtle half, and getting it wrong produced an ad that was published, paid for, and
displayed nowhere at all:

- **On course detail**, `courseId` is a **filter**. `null` = show on every course;
  set = show only on that course.
- **On every other screen**, `courseId` is only the ad's **destination** — the value
  the ad's detail page turns into a "View course" button. It must **not** gate whether
  the ad appears.

A home ad promoting course 12 (`screen: "home"`, `courseId: 12`) used to match
nothing anywhere: `12 == null` failed on Home, and the screen check failed on course
12's own page. Pinned by `test/advertisement_model_test.dart` — "on Home a courseId is
a destination, not a filter".

### Trap 2 — `?isPublished=` is a no-op

The server accepts `isPublished=true` and `isPublished=false` and **returns the same
rows for both** (verified live). Sending it implies a guarantee that is not there.
**The parameter is never sent.** There is no client-side substitute either: an
unpublished ad, if such a row is returned, is indistinguishable from a published one.

### Trap 3 — `?screen=` is a literal match on a free-form admin token

`screen` is typed as a free-form string server-side and written free-form by the admin
panel. The query matches it **literally**. Verified live: `screen=course-detail`
returns the course-detail ads, while `screen=course_detail` and `screen=courseDetail`
return `[]`.

So the token the client sends is necessarily a *guess* at today's spelling
(`AdScreenQuery.queryToken`: `home` → `'home'`, `courseDetail` → `'course-detail'`,
`unknown` → `null`, which means "never query"). A token spelled differently tomorrow
comes back empty.

**Therefore a filtered response is only ever *added to* the unfiltered inventory,
never trusted alone.** The client:

- fetches the whole inventory with no `screen` filter, and matches `screen`
  client-side through a **tolerant normaliser** that strips `_`, `-` and whitespace
  and lowercases (§8), so `course_detail`, `courseDetail`, `Course-Detail` and
  `COURSE DETAIL` all match;
- *additionally* asks `?screen=course-detail` on course pages, purely to pick up rows
  published after the inventory was cached;
- merges both, de-duplicating by `id`, with the targeted rows first.

A missed guess costs nothing — the inventory still carries the ad. Trusting the
filtered response alone would silently drop every row an admin spelled differently.
Pinned by `test/advertisement_cubit_test.dart` — "the targeted slice is merged with the
inventory, not swapped in", and by `test/premium_smoke_test.dart` — "course detail asks
the server for that course, and still shows the rows the filter misses".

### The consequence

`AdvertisementCubit` fetches the **entire inventory** (paged, hard-capped at 3 pages)
into an app-wide lazy singleton, and both Home and every course-detail page select
from it in memory via `AdvertisementState.adsFor(screen, courseId:, placement:)`.
There is no server-side narrowing at all except the additive `screen` probe.

---

## 7. `AdvertisementModel` — complete field table and parse rules

Source: `lib/feature/advertisement/models/advertisement_model.dart`.

**Every field beyond `id` is optional.** The parser **never throws** — every field is
read through a helper that returns `null` on the wrong type rather than casting. This
is not defensive paranoia: a single `"screen": 1` used to throw mid-parse, and because
the parser runs inside the HTTP client's `try/catch`, **one malformed row turned the
entire inventory into a failure** and every ad in the app vanished.

### 7.1 Field table

| Wire key(s) accepted | Model field | Type | Nullable | Coercion | What the UI does when absent |
|---|---|---|---|---|---|
| `id` | `id` | `int` | no (falls back to `0`) | `int`, any `num` → `toInt()`, or a numeric `String` (trimmed) via `int.tryParse`; anything else → `0` | `id <= 0` makes the ad **not renderable** — it is dropped from the inventory entirely and logged. It would route to `/advertisements/0`, a guaranteed 404, and every such ad would collide on the same route |
| `title` | `title` | `String` | no (falls back to `''`) | `String` only, `.trim()`ed; non-String → `''` | Empty title ⇒ no scrim, no overlay text on the card; the creative shows bare. Empty title **and** no image ⇒ not renderable, dropped. On the detail page the headline block is omitted |
| `screen` | `screen` + `rawScreen` | `AdScreen` enum + original `String?` | enum never null (`unknown`) | `String` only → normaliser (§8); non-String → `unknown` with `rawScreen: null` | `unknown` ⇒ the ad is **placed nowhere**. It stays in the inventory (and is counted) but no strip selects it |
| `placement` | `placement` + `rawPlacement` | `AdPlacement` enum + original `String?` | enum never null (`unknown`) | as above | `unknown` **ranks with `inline`** — the middle of the page is the least surprising home for something unplaceable — so the ad still draws in the inline slot |
| `type` | `type` + `rawType` | `AdType` enum + original `String?` | enum never null (`unknown`) | as above | **Nothing.** `type` is parsed and never read by any widget (verified: no reference to `AdType` outside the model file). Everything renders as an image unit |
| `courseId`, `course_id` | `courseId` | `int?` | yes | same int coercion as `id`; unparseable → `null` | On course detail, `null` = global (shows on every course). Elsewhere, `null` just means the ad has no in-app destination |
| `imageUrl`, `image`, `banner` | `imageUrl` | `String?` | yes | first non-null of the three keys, then through `_safeUrl(allowData: true)` (§9) | The card draws `_CreativeFallback`: a pink brand-gradient panel with the title centred on it. The detail page draws `_ImageFallback`: a grey box with a `campaign_outlined` icon |
| `linkUrl`, `link`, `url` | `linkUrl` | `String?` | yes | first non-null of the three keys, then through `_safeUrl()` — **`data:` not allowed** | With no `courseId` either, the detail page shows the literal text `This promotion has no link.` instead of a button |
| `metadata` | `metadata` | `Map<String, dynamic>?` | yes | must be a `Map`; non-`String` keys are dropped; an empty result becomes `null` | `description` and `ctaLabel` are null ⇒ the detail page shows no description paragraph and uses the default CTA labels |

**Alias precedence is `??` on the raw values, so a key present-but-`null` falls through
to the next alias.** `{"imageUrl": null, "image": "https://…"}` reads the `image` key.

### 7.2 Derived getters

| Getter | Definition | Used for |
|---|---|---|
| `isRenderable` | `id > 0 && ((imageUrl?.trim().isNotEmpty ?? false) \|\| title.trim().isNotEmpty)` | Filter applied **once**, in the cubit, not in every widget. An entry with no image and no title renders as an empty grey box, which is worse than no ad |
| `hasImage` | `imageUrl?.trim().isNotEmpty ?? false` | Gates the title scrim on the card — a title over the *fallback* panel would be drawn twice |
| `hasDestination` | `courseId != null \|\| (linkUrl?.trim().isNotEmpty ?? false)` | Whether tapping through leads anywhere beyond the ad's own page |
| `description` | `metaString(['description', 'body', 'subtitle', 'caption'])` | The detail page's paragraph. **The endpoint itself carries no description field** — this is the only source |
| `ctaLabel` | `metaString(['ctaLabel', 'cta', 'buttonText'])` | Overrides the button label on the detail page |
| `metaString(keys)` | first key in `keys` whose `metadata` value `is String` and is non-blank after `.trim()`; returns the trimmed value | both of the above |

`metadata` is **null on every advertisement in production today**, so `description`
and `ctaLabel` never populate in practice. The shape is the admin panel's business;
read it defensively and never require it.

### 7.3 Parse helpers, exactly

```dart
String? _stringOrNull(Object? value) => value is String ? value : null;

int? _intOrNull(Object? value) => switch (value) {
  final int i    => i,
  final num n    => n.toInt(),
  final String s => int.tryParse(s.trim()),
  _              => null,
};

Map<String, dynamic>? _metadataOrNull(Object? value) {
  if (value is! Map) return null;
  final out = <String, dynamic>{};
  for (final entry in value.entries) {
    final key = entry.key;
    if (key is String) out[key] = entry.value;
  }
  return out.isEmpty ? null : out;
}
```

`_metadataOrNull` exists because `Map<String, dynamic>.from(...)` **throws** on a
non-String key, and a cached or re-spread body gives `Map<dynamic, dynamic>`. One
numeric key in one ad's metadata would otherwise take the whole inventory down.
Pinned: "metadata with non-String keys parses instead of throwing".

**Ids arrive as both numbers and numeric strings elsewhere in this API**, so neither
is assumed. `{"id": "7", "courseId": "42"}` parses to `7` and `42`.

### 7.4 Full constructor signature

```dart
AdvertisementModel({
  required int id,
  required String title,
  required AdScreen screen,
  required AdPlacement placement,
  required AdType type,
  String? rawScreen,
  String? rawPlacement,
  String? rawType,
  int? courseId,
  String? imageUrl,
  String? linkUrl,
  Map<String, dynamic>? metadata,
})
```

`rawScreen` / `rawPlacement` / `rawType` preserve the server's original spellings. They
are **parsed but currently read by nothing** (verified). Keep them anyway on the web:
they are the only way to show something truthful about a value that did not map, and
the only way to debug an admin's typo without a server query.

---

## 8. The tolerant normaliser — `screen`, `placement`, `type`

All three enums come from free-form server strings written by an admin panel. One
normaliser feeds all three:

```dart
String _normalise(String? raw) =>
    (raw ?? '').toLowerCase().replaceAll(RegExp(r'[\s_\-]'), '');
```

**Lowercase, then delete every whitespace character, underscore and hyphen, anywhere
in the string.** So `course_detail`, `courseDetail`, `Course-Detail`, `COURSE DETAIL`
and `course detail` all normalise to `coursedetail` and compare equal.

### 8.1 `AdScreen` — every recognised value

```dart
enum AdScreen { home, courseDetail, unknown }
```

| Normalised input | Result | Raw spellings that reach it (non-exhaustive) |
|---|---|---|
| `home`, `homescreen`, `dashboard` | `AdScreen.home` | `home`, `HOME`, `Home Screen`, `home_screen`, `dashboard` |
| `coursedetail`, `course`, `coursedetails`, `coursepage` | `AdScreen.courseDetail` | `course-detail`, `course_detail`, `courseDetail`, `COURSE DETAIL`, `course`, `coursedetails`, `coursePage` |
| anything else, including a non-String value | `AdScreen.unknown` | `checkout`, `profile`, `1`, `null`, `""` |

**`unknown` is placed nowhere, not guessed.** `targets()` returns `false` for both
real screens, so such an ad never draws. It is still kept in the inventory (and its
`rawScreen` preserved) so it is visible in a debug dump rather than silently erased.

`queryToken` — the inverse, used for the additive `?screen=` probe:

| `AdScreen` | `queryToken` |
|---|---|
| `home` | `'home'` |
| `courseDetail` | `'course-detail'` |
| `unknown` | `null` — **never queried** |

Note the asymmetry: only **one** spelling can be sent, while **many** are accepted.
That asymmetry *is* trap 3.

### 8.2 `AdPlacement` — every recognised value

```dart
enum AdPlacement { top, inline, bottom, unknown }
```

| Normalised input | Result | Slot rank |
|---|---|---|
| `top`, `header`, `hero` | `AdPlacement.top` | 0 |
| `inline`, `middle`, `mid`, `body` | `AdPlacement.inline` | 1 |
| `bottom`, `footer` | `AdPlacement.bottom` | 2 |
| anything else (`sidebar`, `overlay`, …) | `AdPlacement.unknown` | **1** — ranks with `inline` |

`unknown` deliberately ranks with `inline` so a token nobody anticipated still draws
somewhere sensible instead of vanishing. Because `adsFor` matches placement
**exactly** when a slot asks for one, an `unknown`-placement ad is only picked up by
the `inline` slot.

Only `"top"` has been seen live.

### 8.3 `AdType` — every recognised value

```dart
enum AdType { banner, card, video, popup, unknown }
```

| Normalised input | Result |
|---|---|
| `banner` | `AdType.banner` |
| `card` | `AdType.card` |
| `video` | `AdType.video` |
| `popup`, `interstitial`, `modal` | `AdType.popup` |
| anything else | `AdType.unknown` |

**`type` changes nothing today.** Every advertisement renders as an image unit
regardless of type, and no widget reads the field. `unknown` is a
forward-compatibility hatch, **not a reason to hide the ad**. A `video` ad renders as
its still `imageUrl`; a `popup` ad renders inline in a strip, not as a modal.

On the web: parse it, store it, do not branch on it. If you later want a real video or
interstitial treatment, that is new product behaviour, not a port.

---

## 9. URL repair and rejection — the security boundary

Advertisements are **third-party content**. The admin panel's link box takes free text.
The scheme is therefore not taken on trust. This is the one part of the chapter to
implement literally rather than paraphrase.

```dart
/// A bare hostname, optionally with a path: `google.com`, `a.example/promo`.
/// Requires a dot and an alphabetic last label, so `/uploads/x` (no host) and
/// `1.5` don't qualify.
final RegExp _bareHost = RegExp(r'^[A-Za-z0-9][\w.-]*\.[A-Za-z]{2,}$');

String? _safeUrl(Object? value, {bool allowData = false}) {
  if (value is! String) return null;
  final trimmed = value.trim();
  if (trimmed.isEmpty) return null;

  final uri = Uri.tryParse(trimmed);
  if (uri == null) return null;
  final scheme = uri.scheme.toLowerCase();
  if (allowData && scheme == 'data') return trimmed;
  if (scheme.isEmpty) {
    // Split on the first `/` so `google.com/promo` is judged on its host.
    final host = trimmed.split('/').first;
    return _bareHost.hasMatch(host) ? 'https://$trimmed' : null;
  }
  if (scheme != 'http' && scheme != 'https') return null;
  // `https://` with nothing after it parses fine and goes nowhere.
  return uri.host.isEmpty ? null : trimmed;
}
```

### 9.1 The rules, in order

1. Not a `String` → `null`.
2. `.trim()`; empty → `null`.
3. Unparseable as a URI → `null`.
4. **`data:` is allowed for a creative and never for a link.** `imageUrl` is parsed
   with `allowData: true`; `linkUrl` is not. A `data:` creative is returned **as-is,
   untouched**, and the image renderer decodes base64 from it.
5. **Scheme-less input is repaired if and only if it is a bare hostname.** Split the
   trimmed string on the first `/` and test the left part against `_bareHost`. On a
   match, return `'https://' + trimmed` (the *whole* original, path and query
   included). On no match, `null`.
6. Any scheme other than `http` or `https` → `null`.
7. `http`/`https` with an empty host → `null`. Otherwise return the **original trimmed
   string**, not a re-serialised URI.

### 9.2 Behaviour table — every case the tests pin

| Input | `linkUrl` result | `imageUrl` result | Why |
|---|---|---|---|
| `https://a.example` | `https://a.example` | same | absolute https |
| `http://a.example` | `http://a.example` | same | plain http is allowed |
| `google.com` | **`https://google.com`** | same | bare host, **repaired**. A live ad ships with exactly this |
| `a.example/promo?x=1` | **`https://a.example/promo?x=1`** | same | bare host + path, repaired whole |
| `cdn.example.com/a.png` | `https://cdn.example.com/a.png` | same | creatives repair identically |
| `nonsense` | `null` | `null` | no dot ⇒ not a host |
| `1.5` | `null` | `null` | last label `5` is not `[A-Za-z]{2,}` |
| `/uploads/x` | `null` | `null` | no host at all. Repairing is guesswork, and the launcher would build the nonsense `https:///uploads/x` |
| `javascript:alert(1)` | `null` | `null` | scheme not http(s) |
| `intent://evil` | `null` | `null` | scheme not http(s) |
| `file:///etc/passwd` | `null` | `null` | scheme not http(s) |
| `https://` | `null` | `null` | parses fine, empty host, goes nowhere |
| `data:image/png;base64,iVBORw0KGgo=` | **`null`** | **kept verbatim** | `allowData` differs |
| `   ` (blank) | `null` | `null` | blank ⇒ null, so `hasImage`/`hasDestination` stay honest |
| `42` (a number, not a string) | `null` | `null` | not a `String` |

### 9.3 Why a bare host is repaired rather than rejected

Rejecting `"google.com"` left a real, published, paid promo on screen telling the user
**"This promotion has no link."** A bare hostname is unambiguous, and promoting it to
`https://` is strictly safer than the `http` an unqualified domain would otherwise
imply. Everything else stays rejected, because everything else is a guess.

### 9.4 What the web build must add

`_safeUrl` was written for a native app whose only outbound action is "hand this URL to
the OS browser". On the web, the same string becomes an `href` or a
`window.open` target, so the same allowlist becomes **more** load-bearing, not less:

- Apply the identical allowlist. `javascript:` in an `href` is a stored-XSS vector; the
  rule that saves you is exactly rule 6.
- Outbound anchors must carry `rel="noopener noreferrer nofollow"` and
  `target="_blank"`. `nofollow` because it is paid placement.
- `data:` creatives: render only as an `<img src>`, never as a document target, and
  keep the `allowData: false` half for links.
- The repaired value is what you store and display. Do not re-normalise it a second
  time on render — the host name shown to the user (§17.4) must be derived from the
  same string the button opens.
- Consider a Content-Security-Policy `img-src` that permits the ad CDN and `data:`, so
  a hostile creative URL cannot become a beacon to an arbitrary host. `UNVERIFIED`:
  the app has no CSP equivalent, so there is no existing policy to port.

---

## 10. `AdvertisementPage` — envelope parsing and row-level fault isolation

Source: `lib/feature/advertisement/models/advertisement_page.dart`.

```dart
class AdvertisementPage {
  final List<AdvertisementModel> items;
  final int page;      // default 1
  final int limit;     // default 0
  final bool hasMore;  // default false
  static const AdvertisementPage empty = AdvertisementPage(items: []);
}
```

Parse rules:

| Input | Result |
|---|---|
| a JSON **List** | `items` from the list, `page: 1`, `limit: 0`, `hasMore: false` |
| a JSON **Map** | `items` from `data` if `data is List`, else `[]`; `page` = int-coerced `page` or `1`; `limit` = int-coerced `limit` or `0`; `hasMore` = `map['hasMore'] == true` (strict) |
| anything else (`null`, a String, a number) | `AdvertisementPage.empty` |
| `{ "data": null }` | empty items, not a crash |

`page` and `limit` are coerced with the same int/num/numeric-string switch as the
model's ids.

### 10.1 Row-level fault isolation — two guards, neither redundant

```dart
for (final entry in raw) {
  if (entry is! Map) continue;                    // guard 1
  try {
    out.add(AdvertisementModel.fromJson(_stringKeyed(entry)));
  } catch (e) {                                   // guard 2
    AppLogger.e('Skipped an unparseable advertisement', error: e, name: 'ADS');
  }
}
```

- **Guard 1** catches a row that is not an object at all (`"not an object"`, `42`).
- **Guard 2** catches a row that *is* an object but holds a surprise.
- `_stringKeyed` rebuilds the map keeping only `String` keys, because
  `Map<String, dynamic>.from` throws on a non-String key.

Without guard 2, one odd row made the HTTP layer return a failure and **the whole
inventory vanished**. That is the bug `test/advertisement_model_test.dart` calls "one
wrong-typed field costs that row, not the whole inventory".

**Web rule: parse each row in its own `try`. One bad ad costs that ad, never the
section.** The same rule does *not* currently hold for banners — see §18.1, which is a
gap to fix rather than a pattern to copy.
