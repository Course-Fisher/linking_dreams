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
2. Endpoint inventory — promotions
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

## 2. Endpoint inventory — promotions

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

### 3.3 The realistic multi-row example

```json
{
  "data": [
    { "id": 1,  "title": "Graphic Design with ai", "type": "banner", "placement": "top",    "screen": "home",          "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/1.png",  "linkUrl": "https://www.knowlary.com/", "metadata": null },
    { "id": 2,  "title": "Bottom of home",         "type": "banner", "placement": "bottom", "screen": "home",          "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/2.png",  "linkUrl": "google.com",                "metadata": null },
    { "id": 3,  "title": "Every course promo",     "type": "banner", "placement": "top",    "screen": "course_detail", "courseId": null, "imageUrl": "https://cdn.coursefisher.com/ads/3.png",  "linkUrl": null,                        "metadata": null },
    { "id": 4,  "title": "Course one only",        "type": "banner", "placement": "top",    "screen": "course_detail", "courseId": 1,    "imageUrl": "https://cdn.coursefisher.com/ads/4.png",  "linkUrl": null,                        "metadata": null },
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

---

## 11. The inventory cache — fetch loop, page cap, two caches, freshness, throttling

Source: `lib/feature/advertisement/cubit/advertisement_cubit.dart`. Registered as an
**app-wide lazy singleton** (`lib/core/di/service_locator.dart`) — Home and every
course-detail page read the same instance. The detail-page cubit is a **factory** (one
per page).

### 11.1 Constants

| Constant | Value | Why |
|---|---|---|
| `_pageSize` | `100` | the server's maximum; anything higher is a `400` |
| `_maxPages` | `3` | 300 ads is far beyond any realistic inventory, and the bound is what stops a backend stuck on `hasMore: true` from looping forever |
| `_maxAutoRetries` | `2` | `ensureLoaded` is called from render. Every course page the user opens is another render — without a bound, a backend that is down means one failed request per screen for the whole session |
| `freshFor` | `Duration(minutes: 10)` | how long a fetched inventory is trusted before the next screen that asks re-checks. **Applies per screen slice too** |

### 11.2 Two caches, two fetches

| Cache | Filled by | Key | What it holds |
|---|---|---|---|
| `state.ads` | `load()` — `GET /advertisements?page&limit`, **no `screen`** | — | the whole renderable inventory, in the order the server returned it |
| `state.screenAds` | `loadForScreen(screen)` — `GET /advertisements?page&limit&screen=<token>` | `AdScreen` | that screen's server-side answer. **Additive to `state.ads`, never a replacement** |

Home calls `ensureLoaded()`. A course page calls
`ensureLoadedForScreen(AdScreen.courseDetail)`, which runs **both** halves
concurrently (`Future.wait`). An entry in `screenAds` that is present **but empty**
means "asked, nothing under that token" — still worth remembering, so the page does
not ask again inside the window.

**An inventory refresh never discards the per-screen slices** (`_loaded` copies
`screenAds` forward). Pinned: "an inventory refresh does not discard the per-screen
slices".

### 11.3 `load()` — the unconditional inventory fetch

```
emit(status: loading)                   // synchronous, keeps existing ads
for page in 1..3:
  result = GET /advertisements?page=<page>&limit=100
  on Success(data):
     collected += data.items
     if !data.hasMore || data.items.isEmpty:
        emit(_loaded(collected)); return
  on Failure(f):
     if collected is not empty:         // partial haul is still worth showing
        emit(_loaded(collected)); return
     _lastAttempt = now()
     if state.ads is not empty:         // a failed REFRESH must not blank a live slot
        emit(status: success); return
     emit(status: failure, failure: f); return
emit(_loaded(collected))                // fell out of the loop at the page cap
```

`_loaded(ads)`:

```
_autoAttempts = 0          // a success re-arms the automatic retry budget
_lastAttempt  = now()
return AdvertisementState(
  status:    success,
  ads:       _renderable(ads),
  screenAds: <preserved unchanged>,
)
```

Four behaviours worth naming:

- **A partial haul wins over nothing.** Page 1 succeeds, page 2 fails ⇒ status
  `success` with page 1's ads. "Keeps the pages it did get when a later one fails".
- **A first-page failure is a real failure** — status `failure`, `failure` populated,
  `ads` empty. That still renders nothing on screen (§15), but it is the state the
  cubit reports.
- **A failed refresh over live ads is reported as `success`.** Pulling a promo off a
  screen mid-session over one dropped request is worse than showing it a few minutes
  longer. `_lastAttempt` is still stamped, so the failure does not turn into a
  request-per-rebuild.
- **`_loaded` constructs a fresh state**, which is how `failure` gets cleared —
  `copyWith` uses `failure: failure ?? this.failure` and therefore *cannot* clear it.

`_renderable(ads)`:

```
seen = {}; kept = []; dropped = 0
for ad in ads:
  if !ad.isRenderable: dropped++; continue
  if seen.add(ad.id): kept.add(ad)      // first occurrence wins => server order kept
if dropped > 0:
  log info 'Dropped <n> advertisement(s) with no id, image or title'  [ADS]
return kept
```

De-duplication by id matters because **paging is not transactional**: an ad inserted
while the client is between pages can arrive on both, and the same promo twice in one
carousel is a visible bug. Pinned: "the same ad on two pages is shown once".

### 11.4 `ensureLoaded()` — safe to call from render

```
if status == loading:  return                       // a load in flight is a no-op
if status == success:
   if !stale(_lastAttempt): return                  // fresh => free
   await load(); return                             // aged out => re-check
if _autoAttempts >= 2: return                       // gave up; only an explicit load() tries again
_autoAttempts++
await load()
```

`stale(at)` is `at == null || now().difference(at) >= freshFor` — so exactly 10
minutes counts as stale.

`_lastAttempt` records when the last attempt **finished, success or handled failure**.
Both count, so a backend that is down is retried on the same 10-minute schedule rather
than on every render.

Call sites of `ensureLoaded()`:

- the navigation shell's render, to warm the inventory before Home asks for it
  (`main_navigation_screen.dart`);
- every non-course-detail `AdvertisementStrip`'s render (`advertisement_strip.dart`).

### 11.5 `ensureLoadedForScreen(screen)` and `loadForScreen(screen)`

```
ensureLoadedForScreen(screen):
  await Future.wait([ ensureLoaded(), _ensureScreen(screen) ])

_ensureScreen(screen):
  if screen.queryToken == null:              return   // AdScreen.unknown is never queried
  if _screenLoading.contains(screen):        return   // the three slots share one request
  if !stale(_screenAttempt[screen]):         return
  await loadForScreen(screen)
```

`loadForScreen(screen)`:

```
token = screen.queryToken
if token == null || !_screenLoading.add(screen): return   // add() false => already in flight
try:
  collected = []; failed = false
  for page in 1..3:
    result = GET /advertisements?page=<page>&limit=100&screen=<token>
    done = true
    on Success(data):
       collected += data.items
       done = !data.hasMore || data.items.isEmpty
    on Failure(f):
       failed = collected.isEmpty
       log error 'Could not load ads for screen "<token>"' with f.displayMessage  [ADS]
    if done: break
  _screenAttempt[screen] = now()
  if isClosed: return
  if failed && screenAds already has this screen: return   // keep the previous slice
  emit(screenAds: { ...screenAds, screen: failed ? [] : _renderable(collected) })
finally:
  _screenLoading.remove(screen)
```

Three deliberate choices:

- **`loadForScreen` never touches `state.status`.** That field describes the *shared
  inventory*; flipping it to `loading` here would make every other screen's strip
  think its own data was in flight.
- **A failure is swallowed.** The screen still has the unfiltered inventory, and a
  missing ad is the advertiser's problem, not the student's — this is the one section in
  the app with no error state. The attempt is still stamped, so a down backend is
  retried on the `freshFor` schedule, not per rebuild.
- **A total failure keeps the previous slice** rather than replacing working ads with
  an empty list over one dropped request. A *partial* failure (page 2 fails after page
  1 succeeded) leaves `failed == false`, so the rows already collected are committed.

`loadForScreen` is also the **pull-to-refresh** entry point on course detail: it
bypasses the `freshFor` check entirely (it is `_ensureScreen` that checks staleness,
not `loadForScreen`), but it is still guarded by `_screenLoading` so a double-pull
cannot double-fetch.

### 11.6 Throttling in practice — most calls are no-ops, by design

| Situation | Requests made |
|---|---|
| One course page, three ad slots, all rendering in the same frame | **one** inventory request + **one** `?screen=course-detail` request. Pinned: "three slots on one page make one request each" |
| Five more course pages opened within 10 minutes | **zero.** They all ask the same question and get the same answer. Pinned: "more course pages inside the window cost nothing, after it re-asks" |
| A course page opened after the window expires | one of each, again — so a campaign that ended mid-session stops showing without costing a request per rebuild |
| Ten renders while the backend is down | **at most two** inventory requests. Pinned: "a persistent failure stops refetching on every build" |
| A refresh that fails while ads are on screen | the ads stay, status stays `success`, and the failed attempt resets the window so it does not hammer. Pinned: "a refresh that fails leaves the ads on screen" |
| Home pull-to-refresh | forces `load()` unconditionally — the escape hatch once `ensureLoaded` has given up |
| Course-detail pull-to-refresh | forces `loadForScreen(courseDetail)` — the **targeted** half only, not the inventory |

**A success re-arms the retry budget** (`_autoAttempts = 0` in `_loaded`), so a later
outage gets its own two attempts rather than inheriting an exhausted counter. Pinned:
"a success re-arms the automatic retries".

---

## 12. Selection — `adsFor(screen, courseId, placement)`

Source: `lib/feature/advertisement/cubit/advertisement_state.dart`. This is the whole
targeting engine, and it runs in memory on the merged inventory.

```dart
List<AdvertisementModel> adsFor(
  AdScreen screen, {
  int? courseId,
  AdPlacement? placement,
})
```

### 12.1 Candidate assembly — the merge

```dart
Iterable<AdvertisementModel> _candidates(AdScreen screen) {
  final targeted = screenAds[screen];
  if (targeted == null || targeted.isEmpty) return ads;
  final seen = <int>{};
  return [ for (final ad in [...targeted, ...ads]) if (seen.add(ad.id)) ad ];
}
```

- No slice for this screen (or an empty one) ⇒ the plain inventory.
- Otherwise **targeted rows first, then the inventory, de-duplicated by `id`**. The two
  overlap by design — every targeted row is in the unfiltered inventory too — and the
  targeted rows come first so **the freshest answer sets the order**.

### 12.2 `targets(screen, courseId:)` — the per-ad match

```dart
bool targets(AdScreen screen, {int? courseId}) {
  if (this.screen != screen) return false;           // screen always has to match
  if (screen != AdScreen.courseDetail) return true;  // elsewhere courseId is a destination
  if (this.courseId == null) return true;            // global => every course
  return this.courseId == courseId;                  // pinned => its own course only
}
```

| Ad | `targets(home)` | `targets(home, courseId: 99)` | `targets(courseDetail, courseId: 12)` | `targets(courseDetail, courseId: 7)` | `targets(courseDetail)` (no id) |
|---|---|---|---|---|---|
| `screen: home, courseId: null` | yes | yes | no | no | no |
| `screen: home, courseId: 12` | yes | yes | no | no | no |
| `screen: course_detail, courseId: null` | no | no | yes | yes | yes |
| `screen: course_detail, courseId: 12` | no | no | yes | no | **no** |
| `screen: checkout` (→ `unknown`) | no | no | no | no | no |

The bottom-right `no` is the case the server's `?courseId=` filter gets wrong, which is
why the match lives here.

### 12.3 Ordering — bucketed, never sorted

```dart
final wanted = placement == null ? null : _placementRank(placement);
final pinned = <int, List<AdvertisementModel>>{0: [], 1: [], 2: []};
final global = <int, List<AdvertisementModel>>{0: [], 1: [], 2: []};
for (final ad in _candidates(screen)) {
  if (!ad.targets(screen, courseId: courseId)) continue;
  final rank = _placementRank(ad.placement);
  if (wanted != null && rank != wanted) continue;
  final isPinned = screen == AdScreen.courseDetail && ad.courseId != null;
  (isPinned ? pinned : global)[rank]!.add(ad);
}
return [ for (var rank = 0; rank <= 2; rank++) ...[ ...pinned[rank]!, ...global[rank]! ] ];
```

- **`_placementRank`: `top` → 0, `inline` → 1, `unknown` → 1, `bottom` → 2.**
- **Bucketed rather than sorted, because `List.sort` is not guaranteed stable in
  Dart.** Two `top` ads could swap places between rebuilds — a promo carousel that
  reshuffles itself while you look at it. Bucket-append preserves arrival order within
  a rank, unconditionally. On the web, `Array.prototype.sort` *is* stable in every
  modern engine, but **keep the bucketing anyway**: it is simpler to verify than a
  stability assumption, and it is what the tests describe.
- **Two lanes per rank, so an ad pinned to *this* course outranks a global one.** The
  pinned ad only shows here; the global one shows everywhere; and callers cap the slot
  (`maxAds`). Without the pinned lane, the *more relevant* ad is the one that gets cut.
  Pinning applies **only on course detail** — elsewhere a `courseId` is just a
  destination, and sorting on it would reshuffle Home for no reason.
- `placement == null` returns **every** ad on the screen, ordered top → inline/unknown
  → bottom. No slot in the app does this today; all six pass an explicit placement.

### 12.4 Worked examples (from the test suite)

| Inventory (all `screen: course_detail`) | `adsFor(courseDetail, courseId: 42)` | `adsFor(courseDetail, courseId: 7)` |
|---|---|---|
| `1 (courseId null)`, `2 (courseId 42)`, `3 (courseId 7)` | `[2, 1]` | `[3, 1]` |

| Inventory (all `screen: home`) | `adsFor(home)` |
|---|---|
| `1 bottom`, `2 top`, `3 sidebar`, `4 inline`, `5 top` | `[2, 5, 3, 4, 1]` |

| Inventory | `adsFor(home)` |
|---|---|
| eight ads, all `placement: top`, ids 1…8 | `[1, 2, 3, 4, 5, 6, 7, 8]` — server order preserved |

| `ads` | `screenAds[courseDetail]` | `adsFor(courseDetail, courseId: 7)` |
|---|---|---|
| `1 (course_detail)`, `9 (course_detail, courseId 9)` | `[70 (course-detail)]` | `[70, 1]` — targeted first; ad 9 is still nowhere near course 7 |

### 12.5 `isFirstLoad`

```dart
bool get isFirstLoad =>
    ads.isEmpty && (status == initial || status == loading);
```

True only while the very first load is in flight. A refresh that already has ads keeps
showing them rather than flashing back to a skeleton. **Nothing in the app currently
reads this getter** — the strip renders nothing while loading either way (§15) — but it
is the hook a web build would use if it ever wanted a promo skeleton.

### 12.6 `copyWith` caveat

```dart
AdvertisementState copyWith({status, ads, screenAds, failure}) => AdvertisementState(
  status:    status    ?? this.status,
  ads:       ads       ?? this.ads,
  screenAds: screenAds ?? this.screenAds,
  failure:   failure   ?? this.failure,   // cannot be cleared through copyWith
);
```

`failure` can be set but never cleared through `copyWith`. It is cleared only by
`_loaded`, which builds a fresh state. Harmless today because nothing renders the
failure, but a web port that adds an error display must not read a stale `failure`
alongside `status: success`.

---

## 13. State machines

### 13.1 `AdvertisementCubit` — the shared inventory

```dart
enum AdvertisementStatus { initial, loading, success, failure }

class AdvertisementState {
  AdvertisementStatus status = initial;
  List<AdvertisementModel> ads = const [];
  Map<AdScreen, List<AdvertisementModel>> screenAds = const {};
  Failure? failure;
}
```

| From | Trigger | To | On-screen effect |
|---|---|---|---|
| `initial` | `ensureLoaded()` / `load()` | `loading` | nothing (no skeleton — §15) |
| `loading` | page 1 succeeds, `hasMore: false` | `success` + `ads` | strips appear, `FadeSlideIn` reveal |
| `loading` | page 1 succeeds, `hasMore: true` | stays `loading`; fetch page 2, then 3 | nothing until it settles |
| `loading` | page 3 still says `hasMore: true` | `success` with the 300 collected | page cap reached, loop exits |
| `loading` | page 1 fails, `ads` empty | `failure` + `failure` | nothing |
| `loading` | page 1 fails, `ads` **not** empty (a refresh) | `success`, old `ads` retained | ads stay exactly as they were |
| `loading` | page N>1 fails, something collected | `success` with the partial haul | the ads that did arrive |
| `success` (fresh, <10 min) | `ensureLoaded()` | `success`, no request | no change |
| `success` (stale, ≥10 min) | `ensureLoaded()` | `loading` → … | a re-check; a campaign that ended disappears |
| `failure` | `ensureLoaded()`, attempts < 2 | `loading` → … | one more automatic try |
| `failure` | `ensureLoaded()`, attempts ≥ 2 | `failure`, no request | permanently quiet until a pull-to-refresh |
| any | `load()` (pull-to-refresh) | `loading` → … | always hits the network |
| any | `loadForScreen(s)` | **`status` unchanged**, `screenAds[s]` replaced | that screen's slot may gain ads |

There is **no `empty` status**. An empty inventory is `success` with `ads: []`, and the
strip renders nothing — indistinguishable on screen from `loading` and `failure`.

**No pagination UI exists.** Paging is entirely internal to `load()`/`loadForScreen()`;
the user never sees a page control, a "load more", or a count.

### 13.2 `AdvertisementDetailCubit` — one ad's page

```dart
enum AdvertisementDetailStatus { loading, success, failure }

class AdvertisementDetailState {
  AdvertisementDetailStatus status = loading;   // note: the default, no `initial`
  AdvertisementModel? ad;
  Failure? failure;
}
```

`load(int id, {AdvertisementModel? seed})`:

```
existing = seed ?? state.ad          // a seedless refresh falls back to what is on screen
emit(status: existing == null ? loading : success, ad: existing)   // synchronous
result = GET /advertisements/<id>
on Success(ad):     emit(status: success, ad: ad)                  // the server's copy wins
on Failure(f):
   fallback = state.ad
   if fallback != null: emit(status: success, ad: fallback)        // keep what is showing
   else:                emit(status: failure, failure: f)
```

| Entry | First frame | After the fetch succeeds | After the fetch fails |
|---|---|---|---|
| Tapped a card (seed present) | `success` with the seeded ad — **paints instantly** | `success` with the server's copy | `success`, seed retained — no error over working content |
| Deep link / refresh with no seed and nothing on screen | `loading` — skeleton | `success` | `failure` — full error view with Retry |
| Pull-to-refresh on a page that already shows an ad | `success`, ad retained — **no skeleton flash** | `success`, refreshed | `success`, old ad retained |

The seedless-refresh fallback (`seed ?? state.ad`) is load-bearing: without it the
emit wiped `ad` to null, the content flashed out to a skeleton on every pull, and a
refresh that then failed replaced a perfectly good ad with a full-screen error. Pinned
by four tests in `test/advertisement_cubit_test.dart`.

### 13.3 Banners — no state machine of their own

Banners have no cubit. `HomeService.fetchBanners()` is one of five calls fired
concurrently by `HomeCubit.loadDashboard()`, and its `Result<List<BannerModel>>` is
stored as one field of `HomeData`. The section therefore has exactly three states,
each rendered inline by the Home dashboard:

| `HomeData.banners` | Home renders |
|---|---|
| `Success` with an **empty** list | `SizedBox.shrink()` — nothing, **and no surrounding gap** |
| `Success` with items | `Padding(top: 24)` + `BannerCarousel` |
| `ResultFailure` | `Padding(top: 24)` + `SectionErrorView(failure, onRetry: retryBanners)` |

`HomeCubit.retryBanners()` re-fetches only `/banners` and merges the new `Result` into
`HomeData` without touching the other four sections. Home's own pull-to-refresh
re-runs `loadDashboard()` (all five) **and** `AdvertisementCubit.load()`.

Note the asymmetry with advertisements, and keep it: **a failed banner section shows
an error card with a retry; a failed ad section shows nothing at all.** The reason is
in §15.

---

## 14. The slot map — every placement on every surface

**Every documented placement needs a slot to land in.** `adsFor` filters on *exact*
placement, so an ad whose placement has no strip on that screen is fetched, kept in
the cache, counted as renderable — and drawn nowhere. A paid impression that never
happens, silently. This has shipped twice in this codebase (Home had no `bottom`
strip; course detail had a single strip that every placement piled into) and is now
covered by two tests.

### 14.1 Home (`lib/feature/home/presentation/widgets/home_dashboard_view.dart`)

Top-to-bottom order of the Home list, with the promo slots in place. Screen
horizontal padding is **16px each side**, applied once by the screen shell — the strips
add none of their own.

| # | Item | Notes |
|---|---|---|
| 1 | 8px spacer | |
| 2 | Welcome header | `FadeSlideIn`, no delay |
| 3 | **Banner slot** | `Success`+empty → nothing; `Success`+items → `Padding(top: 24)` + `BannerCarousel`; failure → `Padding(top: 24)` + `SectionErrorView` |
| 4 | **Ad slot — `AdScreen.home` / `AdPlacement.top`** | `AdvertisementStrip(screen: home, placement: top)`. Default `maxAds: 3`, `height: 180`, `padding: top 24` |
| 5 | 24px spacer | Safe as a plain sibling — the hero below always draws |
| 6 | Serif hero — `Boost your value` / `Level up your skills for today and tomorrow.` | `FadeSlideIn(delay: 70ms)` |
| 7 | 24px spacer + search field | `FadeSlideIn(delay: 140ms)` |
| 8 | Categories section | self-hiding, owns its own leading gap |
| 9 | **Ad slot — `home` / `inline`** | after the category chips, before the rails — "a promo reads as part of the browse flow rather than an interruption to it" |
| 10 | "Recommended for you" rail | self-hiding |
| 11 | "Featured courses" rail | self-hiding |
| 12 | 24px spacer + "Popular courses" header + 16px + rail | |
| 13 | **Ad slot — `home` / `bottom`** | closes the list |

**The gap rule, restated because it is the trap.** A gap belongs to the widget *below*
it, and a section that can vanish owns its own. Never write a spacer as a *sibling* of
a collapsible section — the gap outlives the section. `/banners` is empty in
production and the ad inventory often is, so the separators once written around those
two slots were drawn over nothing on every single load; the hero sat two extra 24px
gaps down the page. `AdvertisementStrip`'s `padding` is applied **only when it has ads
to draw** for exactly this reason. Covered by `premium_smoke_test.dart` — "a promo slot
that hides itself leaves no gap behind", which measures the header-to-hero distance
with both slots collapsed and asserts it is under `2 × 24px`.

Both Home strips take `maxAds` at its default of **3**.

### 14.2 Course detail (`lib/feature/home/presentation/screens/course_detail_screen.dart`)

The course-detail body is a single column inside `EdgeInsets.fromLTRB(24, 24, 24, 24)`
— so **24px** horizontal padding here, not 16. Order, with only the promo-relevant
blocks named:

| # | Item |
|---|---|
| 1 | Category label, title, subtitle, Bestseller badge |
| 2 | Rating line, "Created by", meta list, sale banner |
| 3 | **Ad slot — `AdScreen.courseDetail` / `AdPlacement.top`**, `courseId: course.id` |
| 4 | "What you'll learn" |
| 5 | The course's own promo **module slot cards** (`state.promoModules`), each preceded by a 24px spacer |
| 6 | **Ad slot — `courseDetail` / `inline`**, `courseId: course.id` |
| 7 | 24px spacer, curriculum preview, "This course includes", requirements, description |
| 8 | "Students also bought", instructors, student feedback |
| 9 | **Ad slot — `courseDetail` / `bottom`**, `courseId: course.id` |
| 10 | 24px spacer |

Placement reasoning, verbatim from the code, because a web implementer will want to
move slot 3 up:

- **`top` sits *below* the title, price, rating and meta rows.** "Those are what a buyer
  came for, and an ad above them would sit between the student and the decision."
- **`inline` sits with the course's own promo cards, above the curriculum.** Unplaced
  ads land here too: `AdPlacement.unknown` ranks with `inline`, so a token nobody
  anticipated still draws somewhere sensible instead of vanishing.
- **`bottom` closes the page, after the reviews.**

**`maxAds` on course detail is dynamic:**

```dart
static int _adSlotSize(CourseDetailState state) =>
    state.promoModules.isEmpty ? 2 : 1;
```

A course that already carries its own promo module cards gets **one** ad per slot; a
course with none gets **two**. The page is already long and the course's own promos
outrank a third party's.

All three course-detail strips pass `courseId: course.id` — **required**, because that
is what distinguishes a global ad from one pinned elsewhere.

### 14.3 Slot summary

| Screen | Placement | Widget call | `maxAds` | `courseId` passed |
|---|---|---|---|---|
| Home | `top` | `AdvertisementStrip(screen: home, placement: top)` | 3 (default) | no |
| Home | `inline` | `AdvertisementStrip(screen: home, placement: inline)` | 3 | no |
| Home | `bottom` | `AdvertisementStrip(screen: home, placement: bottom)` | 3 | no |
| Course detail | `top` | `AdvertisementStrip(screen: courseDetail, placement: top, courseId: id, maxAds: …)` | 1 or 2 | **yes** |
| Course detail | `inline` | same with `placement: inline` | 1 or 2 | **yes** |
| Course detail | `bottom` | same with `placement: bottom` | 1 or 2 | **yes** |

No other screen in the app hosts an advertisement. An ad whose `screen` normalises to
`unknown` has no slot anywhere and never draws.

### 14.4 Refresh wiring

| Surface | Gesture | What it calls |
|---|---|---|
| Home | pull-to-refresh | `Future.wait([HomeCubit.loadDashboard(), AdvertisementCubit.load()])` — dashboard (banners included) **and** an unconditional inventory refetch |
| Course detail | pull-to-refresh | `Future.wait([CourseDetailCubit.retry(), AdvertisementCubit.loadForScreen(AdScreen.courseDetail)])` — the course **and** the targeted ad slice. Note: **not** the inventory |
| Home banner section | `SectionErrorView` → "Try again" | `HomeCubit.retryBanners()` only |
| Ad detail page | pull-to-refresh, or the error view's Retry | `AdvertisementDetailCubit.load(id)` with **no seed** |
| Navigation shell | every render | `AdvertisementCubit.ensureLoaded()` — warms the inventory, throttled |

Pull-to-refresh is the only way to force an inventory refetch inside the 10-minute
window, and the only escape hatch after `ensureLoaded` has exhausted its two automatic
retries. On the web, give the promo inventory a manual refresh path (a page reload is
enough) and keep the freshness window.

---

## 15. `AdvertisementStrip` — render rules, and the deliberate absence of skeleton and retry

Source: `lib/feature/advertisement/presentation/widgets/advertisement_strip.dart`.

### 15.1 Parameters and defaults

| Parameter | Default | Meaning |
|---|---|---|
| `screen` | required | which screen's ads to select |
| `placement` | `null` | narrows to one slot. Null takes every ad on the screen (unused today) |
| `courseId` | `null` | **required in practice for `courseDetail`** — a global ad shows on every course, a pinned one only on its own |
| `height` | `180` | matches `BannerCarousel`'s slot so the two sit flush when both have content |
| `maxAds` | `3` | hard ceiling on one slot. The inventory is unbounded and nothing stops an admin loading twenty ads onto one screen; past a handful a carousel stops being browsable and starts being a wall. **Extras are dropped, not deferred** |
| `padding` | `EdgeInsets.only(top: 24)` | applied **only when there are ads to draw**, so an empty slot leaves no gap behind it |

### 15.2 Render decision

```
cubit = the app-wide AdvertisementCubit (bound directly, NOT via a provider)
if screen == courseDetail: cubit.ensureLoadedForScreen(screen)   // fire and forget
else:                      cubit.ensureLoaded()

ads = adsFor(screen, courseId: courseId, placement: placement).take(maxAds)

if ads.isEmpty:      render NOTHING (no padding, no box, zero height)
if ads.length == 1:  render FadeSlideIn( Padding( SizedBox(height: 180, child: card) ) )
else:                render FadeSlideIn( Padding( PromoCarousel(count, height: 180,
                       itemBuilder: card inside Padding(horizontal: 4)) ) )
```

- **One ad is not a carousel**: no dots, no auto-advance, and no pager to swipe
  uselessly against.
- The strip **binds to the singleton directly** rather than looking it up through the
  widget tree, because ads are dropped into screens on both sides of the tab shell and
  a forgotten provider would be a crash in front of a user rather than a missing ad.
  On the web: read the inventory from a module-level store/context that is always
  mounted, not from a provider a page might forget.
- It **re-renders only when the ads for *this* strip actually change**, compared by id
  sequence:

```dart
buildWhen: (previous, current) => !_sameIds(previous._select(this), current._select(this));
```

  Every course-detail page in the stack listens to the same singleton, so without this
  a refresh would re-render all of them. Both the gate and the builder call the same
  `_select`, so the two can never disagree about what changed.
- The fetch call happens **in render**, unawaited. That is safe only because
  `ensureLoaded`/`ensureLoadedForScreen` are no-ops when loading, fresh, or
  out of retries (§11.4, §11.5). Do not port the render-time call without porting the
  throttle.

### 15.3 No skeleton, no retry, no error — and why

This is the one section in the entire app with **no loading skeleton and no error
state**. `AdvertisementStrip` renders `nothing at all` when:

- there are no ads for this screen,
- the inventory is still loading,
- the inventory failed to load,
- the targeted `?screen=` fetch failed.

All four are visually identical: zero height, no padding, no trace.

The reason, verbatim: *"a missing course rail is a problem worth showing the user a
retry for, whereas a missing ad is only ever the advertiser's problem. A skeleton or
an error card here would spend the user's attention and screen space on something that
was never theirs to care about."*

**Do not add a promo skeleton on the web.** Do not add a retry button. Do not log the
failure to the user. A collapsed ad slot must be indistinguishable from a page that
never had one — including in layout: no reserved height, no placeholder box, no
`min-height`. (Reserved space is the web-specific temptation here, in the name of
avoiding layout shift. Resist it: the slot is empty on most real page loads, and a
reserved 180px hole is worse than a shift.)

---

## 16. `AdvertisementCard` — anatomy, pixels, and the Sponsored disclosure

Source: `lib/feature/advertisement/presentation/widgets/advertisement_card.dart`.

### 16.1 Layout

A layered box, corners `radiusImage` = **0** (square, Udemy-style):

| Layer | Spec |
|---|---|
| Creative | fills the box, `object-fit: cover`, full width. Accessible name = the ad's `title`, or the literal `Advertisement` when the title is empty |
| Creative — loading | a `surfaceContainerHigh` (`#E9E9E9`) box with a centred 2px-stroke spinner |
| Creative — missing or failed | `_CreativeFallback`: a linear gradient from `primary` (`#E91E64`) top-left to `primaryContainer` (`#FFD9E2`) bottom-right, 24px padding, the title centred in `titleMedium` (15px / weight 700) at `onPrimary` (`#FFFFFF`), max 3 lines with ellipsis. An empty title falls back to the literal app name `Course Fisher`. **An ad whose creative 404s still has a title worth showing — a branded panel keeps the slot from becoming a grey hole** |
| Scrim | **only when `title` is non-empty AND `hasImage`** — a vertical gradient, `transparent` at 45% of the height to `#CC000000` at 100% |
| Title | positioned 16px from left, right and bottom. `titleMedium` (15px) overridden to white, weight **800**, line-height **1.15**, with a `black54` text shadow at 8px blur. Max 2 lines, ellipsis |
| `Sponsored` tag | positioned **8px from the top, 8px from the left** |

The title is gated on `hasImage` as well as on being non-empty because the fallback
panel already draws the title — without the gate it would be drawn twice.

**Aspect ratio.** `defaultAspectRatio = 16 / 9`. The strip overrides it with a fixed
180px height; the ad detail page uses 16:9 explicitly. The live creative is
**1408×768** (≈1.83:1); 16:9 crops that by about 3% at the sides, which is far better
than the letterboxing or heavy vertical crop a squarer box would give.

### 16.2 Interaction

- The whole card is one button. Accessible label: `Sponsored: <title>`, or
  `Sponsored: advertisement` when the title is empty. Child semantics are excluded so
  a screen reader announces the card once, not the image and the text separately.
- Tapping pushes the ad's **own page**, `/advertisements/:id`, with the tapped
  `AdvertisementModel` as the route's `extra` seed — **it does not fire off to the
  advertiser**. The outbound link lives behind one more deliberate tap there, which is
  both what the detail endpoint is for and the honest way to hand someone to a
  third-party site.

```dart
void openAdvertisement(BuildContext context, AdvertisementModel ad) =>
    context.pushNamed(
      AppRoutes.advertisementDetail,        // name: 'advertisement-detail'
      pathParameters: {'id': '${ad.id}'},   // path: '/advertisements/:id'
      extra: ad,                            // the seed
    );
```

Every entry point routes through this one function so the route name lives in one
place. On the web: the card is an `<a href="/advertisements/:id">` — a real link, so it
is middle-clickable and crawlable — and the seed becomes router state (or is simply
dropped, in which case the page shows its skeleton for one request).

### 16.3 `SponsoredTag` — the disclosure

| Property | Value |
|---|---|
| Text | `Sponsored` (exact) |
| Typography | `labelSmall` — 11px, weight 600 — overridden to weight **700**, letter-spacing **0.4** |
| Padding | 8px horizontal, 3px vertical |
| Corner radius | `AppConstants.radius` = **4** |
| Background, over artwork (`onLight: false`, the default) | black at **55%** alpha |
| Text colour, over artwork | white |
| Background, on a themed surface (`onLight: true`) | `surfaceContainerHigh` = `#E9E9E9` |
| Text colour, on a themed surface | `onSurfaceVariant` = `#6A6F73` |

**Never brand this pink.** `primary` is Course Fisher's own voice; lending it to a
third-party placement tells the user the app vouches for whatever is on the other side
of the link. Neutral on themed surfaces, white-on-scrim over artwork.

**Paid placement is always labelled.** Every advertisement surface — the card in a
strip and the detail page — carries this tag. A promo that reads as editorial content
is the thing that costs a marketplace its trust. On the web this is also a regulatory
requirement in most jurisdictions; keep the label above the fold of the unit, not in a
tooltip.

---

## 17. The advertisement detail page — `/advertisements/:id`

Source: `lib/feature/advertisement/presentation/screens/advertisement_detail_screen.dart`.

### 17.1 Route and why the page exists

| | |
|---|---|
| Path | `/advertisements/:id` |
| Route name | `advertisement-detail` |
| Auth | **none** — public, reachable by guests |
| Route `extra` | the tapped `AdvertisementModel`, used as a seed. Optional |
| Bad `:id` (not parseable as an int) | a generic route-error screen. **No request is made** |

The endpoint hands back nothing a list item didn't already have, so this page earns
its place by being **the deliberate step between "I saw a promo in a course app" and "I
am now on a third-party website"**: it names the advertiser's destination, labels the
placement as paid, and makes the outbound tap an explicit choice rather than a mis-tap
on a carousel.

Keep that step on the web. Do not make an ad card link straight to `linkUrl`.

### 17.2 Chrome

- App bar title: the literal string **`Sponsored`**.
- Scrollable body, with pull-to-refresh wired to `load(id)` (no seed).
- Bottom padding: **32px + the device's bottom safe-area inset**.
- State swap uses a 350ms cross-fade-and-lift between three keyed children.

### 17.3 The three states

| Status | Body |
|---|---|
| `loading` | `_DetailSkeleton` — a non-scrolling column of shimmer blocks: 16px spacer, a 16:9 shimmer creative, 24px, a 90×18 shimmer (the tag), 8px, a full-width 26px shimmer (the title), 8px, a 220×26 shimmer (title line 2), 24px, a full-width 52px shimmer (the button) |
| `failure` | the app's standard full-screen error view: the failure's icon at 56px in the error colour, its title in `titleLarge`, its message in `bodyMedium` at `onSurfaceVariant`, and a **`Try again`** filled button with a refresh icon. It scrolls to fill the viewport so pull-to-refresh still answers a drag |
| `success` | `_DetailBody` (below) |

Failure titles/messages come from the shared `Failure` mapping — e.g. a 404 shows
**`Not found`** / **`We couldn't find what you were looking for.`**; a dropped
connection shows **`No connection`** / **`No internet connection. Please check your
network.`**. See `01-architecture-and-api-foundation.md` for the full table.

### 17.4 `_DetailBody`, top to bottom

| # | Element | Spec |
|---|---|---|
| 1 | 16px spacer | |
| 2 | Creative | `FadeSlideIn`, no delay. 16:9 `AspectRatio`, corners 0, `object-fit: cover`. Missing/failed → `_ImageFallback`: a `surfaceContainerHigh` box with a centred `campaign_outlined` icon at 48px in `onSurfaceVariant` |
| 3 | 24px spacer | |
| 4 | `SponsoredTag(onLight: true)` | the themed-surface variant — grey pill, grey text |
| 5 | 8px spacer | `FadeSlideIn(delay: 70ms)` wraps items 4–7 as one block |
| 6 | Title | only when non-empty. `headlineSmall` (18px / weight 700) overridden to weight **800**, line-height **1.2** |
| 7 | Description | only when `metadata` yielded one. 8px above it, `bodyLarge` (15px) with line-height **1.45** |
| 8 | 24px spacer | |
| 9 | Destination block | `FadeSlideIn(delay: 140ms)` — see below |

### 17.5 The destination block — three cases, in this exact precedence

```dart
if (ad.courseId != null)   → "View course"  (or ad.ctaLabel)
else if (ad.linkUrl != null) → "Visit site" (or ad.ctaLabel) + the host line
else                        → "This promotion has no link."
```

| Case | Rendering |
|---|---|
| **`courseId` is set** | One full-width filled button, label `ad.ctaLabel ?? 'View course'`, with a 20px `school_outlined` icon. Tapping pushes `/courses/<courseId>` (course detail). **No host line** |
| **`courseId` is null and `linkUrl` is set** | One full-width filled button, label `ad.ctaLabel ?? 'Visit site'`, with a 20px `open_in_new_rounded` icon. Below it, 8px down, centred: **`Opens <host> in your browser`** in `bodySmall` (13px) at `onSurfaceVariant`. Tapping opens the URL externally; if the platform refuses, an error snackbar reads **`Couldn't open this link`** |
| **Neither** | The literal text **`This promotion has no link.`** in `bodyMedium` (14px) at `onSurfaceVariant`. No button — an ad with nowhere to send anyone says so instead of offering a button that does nothing |

**`courseId` wins over `linkUrl`.** An ad with both shows only "View course"; the
external link is unreachable from the page. That is deliberate — an in-app destination
is always the better one — but state it plainly so the web build does not render two
buttons.

**Naming the host is the cheapest anti-phishing measure there is: the user sees where
the button goes before they press it.** The host is derived defensively:

```dart
static String _host(String url) {
  final normalised = url.contains('://') ? url : 'https://$url';
  final host = Uri.tryParse(normalised)?.host ?? '';
  return host.isEmpty ? url : host;   // never an exception, never a blank line
}
```

For the live ad (`https://www.knowlary.com/`) the line reads exactly
**`Opens www.knowlary.com in your browser`**. Note it is the bare host — subdomain
included, no scheme, no path.

Button geometry (the shared filled button): full width, **52px** tall, corner radius
**4**, label 16px weight 600 with the icon 8px to its left, 24px horizontal padding,
zero elevation, label truncated to one line with an ellipsis if it overflows.

### 17.6 Web adaptation of this page

- Keep the interstitial. Keep the `Sponsored` label. Keep the host line.
- The outbound button becomes `<a href="…" target="_blank" rel="noopener noreferrer nofollow">`.
- Because there is no "platform can't handle it" failure mode on the web, the
  `Couldn't open this link` snackbar has no trigger — drop it rather than fake it. A
  popup blocker intercepting `window.open` is the nearest equivalent, which is another
  reason to use a real anchor rather than script.
- `/advertisements/:id` should be server-renderable from the endpoint alone (it needs
  no session), so a shared ad link works. The seed is purely a speed optimisation.

---

## 18. Banners — `BannerModel` and `BannerCarousel`

### 18.1 `BannerModel` (`lib/feature/home/models/banner_model.dart`)

The backend's banner shape **is not documented**, so the parser checks a few likely key
names per field rather than assuming one.

| Wire key(s), in precedence order | Field | Type | Nullable | Coercion |
|---|---|---|---|---|
| `id` | `id` | `int` | no (falls back to `0`) | **hard cast** `json['id'] as int?` — see the warning below |
| `title` | `title` | `String?` | yes | hard cast `as String?` |
| `image`, then `imageUrl`, then `thumbnail` | `imageUrl` | `String?` | yes | hard cast `as String?` per key |
| `link`, then `url`, then `actionUrl` | `link` | `String?` | yes | hard cast `as String?` per key |

**Three differences from `AdvertisementModel`, all of them currently hazards rather
than features. Fix them in the web build:**

1. **No URL sanitising whatsoever.** `link` is handed raw to the external-URL opener,
   which prepends `https://` when the string contains no `://` and otherwise passes it
   through. A `javascript:` banner link would be handed to the platform verbatim. On
   the web this is a stored-XSS vector — **run banner URLs through the same
   `_safeUrl` allowlist as advertisements** (§9). There is no reason the two should
   differ; they only do because the ad parser was hardened later.
2. **Hard casts throw.** `json['id'] as int?` throws on a numeric *string* id
   (`"id": "3"`), and the shared list parser has **no per-row `try`** — so **one
   malformed banner fails the entire banner section**, which then shows an error card
   with a retry. Advertisements are immune to this by design (§10.1). Port the ad
   parser's tolerance to banners.
3. **No `isRenderable` equivalent.** A banner with neither title nor image renders as
   an empty page in the carousel, with dots implying there is something there. Apply
   the ad rule: drop a banner with no image and no title.

`UNVERIFIED`: which of the three aliases the real backend actually sends, and whether
there are further fields (start/end dates, ordering, target screen). No populated
response has ever been observed.

### 18.2 `BannerCarousel` (`lib/feature/home/presentation/widgets/banner_carousel.dart`)

The full-width editorial promo slot. Paging, auto-advance and dots come from the shared
`PromoCarousel` (§19) so the two strips cannot drift apart; this widget owns only what
one banner page looks like.

| Property | Value |
|---|---|
| Height | **180px** — the same as `AdvertisementStrip`, so the two sit flush |
| Per-page horizontal padding | **4px** each side (an 8px gutter between pages) |
| Corners | `radiusImage` = **0** |
| Image fit | cover, full width |
| Loading | a `surfaceContainerHigh` box with a centred 2px-stroke spinner |
| Missing / failed image | `_BannerFallback`: `primary` → `primaryContainer` gradient top-left to bottom-right, 16px padding, `title ?? 'Course Fisher'` centred in `titleMedium` weight 700 at `onPrimary` |
| Scrim | only when the title is non-empty — vertical gradient `transparent` at **40%** of the height to `#CC000000` at 100%. (Advertisements use **45%**; the two differ by 5% and always have) |
| Title | positioned 16px from left, right and bottom. `titleMedium` overridden to white, weight 800, line-height 1.15, `black54` shadow at 8px blur. Max 2 lines, ellipsis |
| `Sponsored` tag | **none.** Banners are editorial |
| Tap | opens `banner.link` **directly in the external browser** — no interstitial page. A banner with no link (null or blank after trim) has **no tap handler at all** |
| Tap failure | snackbar **`Could not open this link`** — note this is a *different string* from the ad page's `Couldn't open this link`, and it is shown as a **neutral** snackbar rather than an error one. Both spellings are live; preserve them as-is or unify them deliberately, but do not assume they are the same string |

There is no per-banner detail page and no `Sponsored` disclosure, because banners are
the platform's own promotions, not paid third-party placement.

---

## 19. `PromoCarousel` — the shared paging shell

Source: `lib/config/feature_custom_widgets/promo_carousel.dart`. Extracted so
`BannerCarousel` and `AdvertisementStrip` cannot drift apart — they sit on the same
screen, and two hand-rolled carousels with different timings and dot styling would read
as a bug. Callers own what a page *looks* like; this owns paging.

### 19.1 Parameters

| Parameter | Default | Meaning |
|---|---|---|
| `itemCount` | required | number of pages |
| `itemBuilder` | required | builds page `index` |
| `height` | required | **fixed, not intrinsic.** A pager needs a bounded height, and pages of differing heights would make the strip jump as it advances. Both callers pass `180` |
| `autoAdvance` | `Duration(seconds: 4)` | `null`, or a single page, disables it |
| `viewportFraction` | `0.98` | each page occupies 98% of the viewport, so the neighbouring page peeks by ~1% on each side — the visual cue that the strip is swipeable |

### 19.2 Behaviour

- `itemCount == 0` → renders nothing at all.
- A **4-second periodic timer** advances to `(page + 1) % itemCount`, animated over
  **400ms** on an ease-out curve. The timer is armed only when `autoAdvance` is
  non-null **and** `itemCount >= 2`.
- **The wrap-around animates through every intermediate page**, because it animates to
  page 0 rather than jumping. With three pages the last→first transition is a visible
  reverse sweep. That is current behaviour; if the web build prefers an infinite loop,
  that is a deliberate change, not a port.
- The timer is **re-synced when `itemCount` or `autoAdvance` changes**, and the current
  page index is reset to 0 if it now exceeds the count. The list can arrive after the
  first render (one ad, then three), and a strip that never starts advancing because it
  was built empty is a silent failure.
- The timer is cancelled on dispose.
- **There is no pause on user interaction, no pause on hover, and no pause when the
  page is hidden.** On the web, pausing on hover and on `document.hidden` is the
  expected behaviour and is worth adding; note it as an intentional improvement.

### 19.3 Dot indicators

Shown **only when `itemCount > 1`**, in a centred row **8px** below the pager.

| Property | Value |
|---|---|
| Dot height | 6px |
| Dot width | **18px when active, 6px when inactive** (a pill, not a circle) |
| Horizontal margin | 3px each side |
| Corner radius | 3px |
| Active colour | `primary` = `#E91E64` |
| Inactive colour | `outlineVariant` = `#D1D7DC` |
| Transition | 200ms animated width/colour |

Dots are **indicators, not controls** — there is no tap handler on them. Add one on the
web if you like, but the app has none.

---

## 20. Permissions, gating and guest behaviour

| Surface / action | Session required? | Enrolment required? | What a guest sees | Gate copy |
|---|---|---|---|---|
| `GET /advertisements` | **No** | No | the same ads | — |
| `GET /advertisements/:id` | **No** | No | the same page | — |
| Home ad slots (top / inline / bottom) | **No** | No | the ads, labelled `Sponsored` | — |
| Course-detail ad slots | **No** | No | the ads | — |
| Ad detail page `/advertisements/:id` | **No** | No | the full page, including the outbound button | — |
| Ad → "View course" | **No** | No | course detail (itself public) | — |
| Ad → "Visit site" | **No** | No | the external site opens | — |
| `GET /banners` | **No** | No | the banners | — |
| Banner tap → external link | **No** | No | the external site opens | — |

**There is no gate anywhere in this chapter, and therefore no gate copy.** Nothing
here is behind `LoginRequired`, nothing checks purchase or enrolment, and no promo
behaves differently for a signed-in user than for a guest. The only thing a session
changes is that the request happens to carry a bearer token the endpoint ignores.

Two consequences for the web build:

- Ad and banner rendering must not be inside any auth-gated data fetch or
  session-suspense boundary. A guest landing on Home must see the promos on the first
  paint.
- `/advertisements/:id` must be reachable without a session and is safe to
  server-render and to share as a link.

**No personalisation, no consent, no tracking.** The inventory is identical for every
user, there is no ad-preferences or opt-out surface, and **no impression or click is
ever reported to any endpoint** (verified: no tracking call exists anywhere in the
app). If the web build adds impression tracking, that is new behaviour that will also
need a consent story — it is not a port.

---

## 21. Design tokens used by this chapter

Every value comes from the shared token set; nothing here hardcodes a colour, radius
or font.

| Token | Value | Used for |
|---|---|---|
| `spacingXs` | 4px | the per-page horizontal padding inside a carousel (4px each side) |
| `spacingSm` | 8px | Sponsored tag inset, gap above the dots, gap under the tag / above the host line |
| `spacingMd` | 16px | card title inset (left/right/bottom), fallback panel padding on banners, leading spacer on the detail page |
| `spacingLg` | 24px | the strip's own top padding, gaps between detail-page blocks, fallback padding on ad creatives, screen padding on course detail |
| `spacingXl` | 32px | the detail page's bottom padding (plus the safe-area inset) |
| `radius` | **4px** | the Sponsored tag pill, every button |
| `radiusImage` | **0px** | every creative, every banner — square corners by design |
| `primary` | `#E91E64` | active carousel dot, creative-fallback gradient start. **Never the Sponsored tag** |
| `primaryContainer` | `#FFD9E2` | creative-fallback gradient end |
| `onPrimary` | `#FFFFFF` | fallback-panel text |
| `onSurfaceVariant` | `#6A6F73` | host line, "no link" text, Sponsored tag text on light, detail-page fallback icon |
| `outlineVariant` | `#D1D7DC` | inactive carousel dot |
| `surfaceContainerHigh` | `#E9E9E9` | image loading box, Sponsored tag background on light, detail-page image fallback |
| scrim | `#CC000000` (80% black) | the bottom of the title gradient, on both ads (from 45%) and banners (from 40%) |
| tag background over art | `rgba(0,0,0,0.55)` | Sponsored pill over a creative |
| title shadow | `black54`, 8px blur | overlay titles on both ads and banners |
| `labelSmall` | 11px / 600 | Sponsored tag (overridden to 700, +0.4 letter-spacing) |
| `bodySmall` | 13px / 400 / lh 1.35 | the `Opens … in your browser` line |
| `bodyMedium` | 14px / 400 / lh 1.4 | `This promotion has no link.` |
| `bodyLarge` | 15px / 400 / lh 1.4 | the detail page's description (overridden to lh 1.45) |
| `titleMedium` | 15px / 700 | overlay titles (overridden to 800, lh 1.15) and fallback-panel text |
| `headlineSmall` | 18px / 700 | the detail page's title (overridden to 800, lh 1.2) |
| Font family | **Inter** everywhere in this chapter | no serif on any promo surface |
| Strip / carousel height | **180px** | shared by ads and banners so they sit flush |
| Creative aspect ratio | **16 : 9** | the detail page, and the card's default when a parent does not fix the height |
| Screen horizontal padding | **16px** on Home and on the ad detail page, **24px** inside the course-detail sheet | applied by the screen shell, not by the strip or the card |
| Entrance animation | fade + 12px slide-up over 400ms, ease-out-cubic, honouring reduce-motion | wraps every strip and every detail-page block; delays 0 / 70 / 140ms stagger the detail page |
| State-swap animation | 350ms cross-fade + 3.5% lift | the detail page's skeleton ↔ content ↔ error |

---

## 22. Copy string inventory

Every user-visible string this chapter owns. These are the exact spellings.

| String | Where |
|---|---|
| `Sponsored` | the disclosure tag, on every ad card and on the ad detail page; also the ad detail page's app-bar title |
| `Advertisement` | the accessible name of a creative whose ad has no title |
| `Sponsored: <title>` | the accessible label of an ad card |
| `Sponsored: advertisement` | the same, when the title is empty |
| `Course Fisher` | the creative-fallback panel's text when the ad or banner has no title |
| `View course` | the ad detail page's CTA when `courseId` is set (overridable by `metadata.ctaLabel` / `.cta` / `.buttonText`) |
| `Visit site` | the ad detail page's CTA when only `linkUrl` is set (same override) |
| `Opens <host> in your browser` | under the "Visit site" button. `<host>` is the bare host, e.g. `www.knowlary.com` |
| `This promotion has no link.` | the ad detail page when there is neither `courseId` nor `linkUrl` |
| `Couldn't open this link` | error snackbar when the ad detail page's outbound open fails |
| `Could not open this link` | neutral snackbar when a **banner** tap's open fails — **deliberately noted as a different string** |
| `Try again` | the ad detail page's error-view retry button |
| `Not found` / `We couldn't find what you were looking for.` | the ad detail error view for a 404 |
| `No connection` / `No internet connection. Please check your network.` | the ad detail error view with no network |

Strings the ad **strip** does not have, because it renders nothing on empty, loading
or failure: no empty-state copy, no error copy, no retry label.

---

## 23. Logging and observability

Three log lines exist, all tagged `ADS`, all developer-facing only:

| Level | Message | When |
|---|---|---|
| info | `Dropped <n> advertisement(s) with no id, image or title` | `_renderable` discarded at least one row. *"An ad the admin published but nobody can see is worth a line in the log — otherwise it is invisible at both ends."* |
| error | `Could not load ads for screen "<token>"` (with the failure's display message) | the targeted `?screen=` fetch failed |
| error | `Skipped an unparseable advertisement` (with the exception) | one row in a page failed to parse |

Keep all three on the web. They are the only visibility anyone has into an ad that was
published, paid for, and not shown — there is no server-side impression log to compare
against (§26).

---

## 24. Web adaptation notes

What changes, and what must not:

**Keep exactly as-is**

- All three server-side traps and their client-side workarounds (§6). This is the part
  most likely to be "optimised" into a regression.
- Whole-inventory fetch, 3-page cap, `limit` clamped to 100, de-duplication by id.
- The 10-minute freshness window, the per-screen throttle, the 2-attempt automatic
  retry budget, and the rule that a *failed refresh never blanks a live slot*.
- The two-cache merge (inventory + per-screen), targeted rows first, de-duplicated.
- Bucketed placement ordering with the pinned-before-global lane on course detail.
- The URL allowlist and the bare-host repair, verbatim (§9) — and extend it to banners.
- Row-level parse isolation.
- `Sponsored` on every paid unit, never in the brand pink.
- The interstitial ad page that names the destination host before the outbound tap.
- Render-nothing on empty/loading/failure, with **no reserved height**.
- Gaps owned by the element below, so a collapsed slot leaves nothing behind.

**Changes the web forces**

- The inventory cache belongs in a client-side store that survives route changes (the
  app's is an app-wide singleton). On a server-rendered page, fetch the inventory once
  per request and hydrate; do not fetch per slot.
- Six slots on two page types become six components reading one store. Selection stays
  a pure function of `(screen, courseId, placement)`.
- `AdvertisementStrip`'s render-time fetch becomes an effect or a loader; keep the
  throttle so three slots in one page still cost one request.
- Outbound links become real anchors with `target="_blank"` and
  `rel="noopener noreferrer nofollow"`.
- The `Couldn't open this link` snackbar has no web trigger — drop it.
- Pull-to-refresh has no web equivalent; a reload covers it. Keep a manual refresh
  affordance only if the page has one already.
- Carousel: add pause-on-hover and pause-on-hidden, and make the dots keyboard-
  reachable controls. Keep the 4s interval, the 400ms transition, the 180px height,
  the 98% viewport fraction and the 18px/6px pill dots.
- Responsiveness is unspecified by the app (single-column phone layout only). A
  desktop breakpoint showing two or three ad cards side by side instead of a pager is
  a reasonable extension, but `maxAds` must still cap the slot: **3** on Home, **1–2**
  on course detail depending on whether the course carries its own promo cards.
  `UNVERIFIED` — no desktop layout exists to port.

**Do not add**

- A promo skeleton, a promo error state, or a promo retry button.
- Impression or click tracking (see §20 — it would need a consent story).
- Any use of `?courseId=`, `?isPublished=`, or `?screen=` as the *sole* source.
- A gateway or checkout route reachable from an ad.
- Branching on `type` (`banner` / `card` / `video` / `popup`) — nothing does today.

---

## 25. Traps checklist — do not "fix" these

1. **`?courseId=` is never sent.** It is an exact match and drops every global ad.
2. **`courseId` means two different things**: a filter on course detail, a destination
   everywhere else. Filtering on it on Home made a paid ad invisible.
3. **`?isPublished=` is never sent.** It is a no-op.
4. **`?screen=` is never trusted alone.** Literal match, free-form admin token; the
   filtered response is only ever *added to* the unfiltered inventory.
5. **`?screen=` is omitted, never sent blank.** An empty string is a value that matches
   nothing.
6. **`limit` is clamped to ≤ 100.** Above that the server returns `400` and the section
   reads as failed.
7. **The page loop is hard-capped at 3.** A backend stuck on `hasMore: true` would
   otherwise loop forever.
8. **Ordering is bucketed, not sorted.** A reshuffling promo strip is a visible bug.
9. **Pinned ads come before global ones on course detail** — the slot cap would
   otherwise cut the more relevant ad.
10. **De-duplicate by id, both across pages and across the two caches.** Paging is not
    transactional.
11. **Parse every row in its own try/catch and every field through a type-tolerant
    helper.** One `"screen": 1` once took the entire inventory off the screen.
12. **A `data:` URL is allowed for a creative and never for a link.**
13. **A bare hostname is repaired to `https://`; everything else without an http(s)
    scheme is dropped.** Rejecting `google.com` left a real promo saying "This
    promotion has no link."
14. **Drop ads with `id <= 0`, and ads with neither image nor title.** They route to a
    guaranteed 404 and render as grey boxes respectively.
15. **Every documented placement needs a slot.** `adsFor` matches placement exactly; an
    ad with no slot is fetched, cached and drawn nowhere.
16. **`AdPlacement.unknown` ranks with `inline`** so an unanticipated token still draws.
17. **`AdScreen.unknown` is placed nowhere** and never queried — it is not guessed into
    a real screen.
18. **The strip renders nothing on empty, loading and failure.** No skeleton, no retry,
    no reserved space.
19. **A spacer is never a sibling of a collapsible slot.** The gap outlives the section.
20. **A failed refresh keeps the ads on screen** and keeps `status: success`.
21. **A failed targeted fetch keeps the previous slice** and never surfaces an error.
22. **An inventory refresh preserves the per-screen slices.**
23. **`loadForScreen` never touches the shared `status`.**
24. **Automatic retries are capped at 2**, and a success re-arms the budget.
25. **The ad card opens the in-app ad page, never the advertiser directly**, and the ad
    page names the host before the outbound tap.
26. **`Sponsored` is mandatory and never brand-pink.**
27. **`courseId` wins over `linkUrl`** on the detail page — one button, not two.
28. **The detail page's refresh falls back to the ad already on screen**, so a pull
    cannot blank it and a failed pull cannot replace it with an error.
29. **Banner link URLs are currently unsanitised and banner rows are parsed with hard
    casts** — this is a bug to fix on the web, not a pattern to copy (§18.1).
30. **`/banners` is empty in production.** Build it; do not design around it being
    populated.

---

## 26. Backend gaps

Ordered roughly by how much they cost.

| # | Gap | Effect today | What to ask for |
|---|---|---|---|
| 1 | **No impression or click reporting endpoint.** Nothing anywhere reports that an ad was rendered or tapped | Advertisers are billed for placement with no delivery evidence, and the platform cannot tell a mis-targeted ad from an unpopular one. The only trace is a client-side log line | `POST /advertisements/:id/impression` and `…/click`, or an events endpoint. Note this then needs a consent story on the web |
| 2 | **`?courseId=` is an exact match** | Cannot be used at all; the client fetches everything | Make it "this course **or** global", i.e. `courseId = :id OR courseId IS NULL` — then a course page could fetch only what it needs |
| 3 | **`?isPublished=` is a no-op** | Cannot be used; an unpublished row is indistinguishable from a published one | Make it filter, and default the public endpoint to published-only |
| 4 | **`screen` is a free-form string matched literally** | The client must send a guessed token and merge the result into an unfiltered fetch | Make `screen` an **enum** (`home`, `course_detail`, …) validated on write, and match case-insensitively |
| 5 | **No `total` in the envelope** | "How many ads exist" needs paging to the end. No count can be shown | Add `total` |
| 6 | **`/advertisements/:id` returns exactly the list row** | The detail page has nothing extra to show; its description and CTA label come only from free-form `metadata`, which is `null` on every live ad | Add first-class `description` and `ctaLabel` fields, or specify `metadata`'s shape |
| 7 | **No campaign schedule on an ad** — no `startsAt` / `endsAt` / `isActive` | A campaign that ends mid-session keeps showing until the 10-minute window lapses, and an ad cannot be scheduled ahead | Add `startsAt` / `endsAt`, and exclude out-of-window rows from the public list |
| 8 | **No ordering field** | Order within a placement is the server's arrival order; there is no way for an advertiser to buy the first slot | Add a `priority` or `sortOrder` integer |
| 9 | **The OpenAPI spec declares the list response as a bare `object` with no schema** | The only contract is one recorded body checked into the test suite; a shape change would be silent | Publish a real schema |
| 10 | **`metadata` is `null` on every live ad** | `description` and `ctaLabel` never populate | Either populate it via the admin panel or promote both to real fields (see #6) |
| 11 | **`type` is meaningless to the client** | `video` and `popup` render as still images inline; `card` is identical to `banner` | Either drop the field or define what each type must render as |
| 12 | **`/banners` returns an empty list in production, and its shape is undocumented** | The banner carousel is dead code in practice; the client guesses three aliases per field | Populate it and document the shape — or retire the endpoint and the feature with it |
| 13 | **`GET /banners/:id` is never called and its shape is `UNVERIFIED`** | — | Document or retire |
| 14 | **`/banners` has no placement, screen or scheduling** | Every banner shows on Home, always, in arrival order | If banners are to stay, give them the same targeting as ads — or merge the two inventories into one |
| 15 | **No creative dimensions or alt text** | 16:9 is assumed and crops the live 1408×768 creative by ~3%; the accessible name falls back to the ad's marketing title, or the literal word `Advertisement` | Add `width` / `height` / `altText` |

`UNVERIFIED` items carried in this chapter: the semantics of `?type=`, `?placement=`
and `?search=` on `/advertisements`; the true shape and paging envelope of
`/banners`; the response of `/banners/:id`; whether `/banners` honours `search` or
`category`; and any desktop/responsive layout for a promo slot (none exists in the
app).

---

## 27. Test coverage that pins this down

The behaviours above are not aspirational — they are asserted. If the web build wants
a regression suite, these are the cases, and each one corresponds to a bug that
actually shipped.

`test/advertisement_model_test.dart` — parsing:

- reads the real recorded `GET /advertisements?limit=3` body field by field;
- tolerates a bare array as well as the envelope;
- drops a malformed row instead of losing the whole page;
- one wrong-typed field costs that row, not the whole inventory;
- a non-String key does not take the page down;
- an unusable body is an empty page, not a crash;
- normalises `screen` across `course_detail` / `courseDetail` / `course-detail` /
  `COURSE DETAIL` / `coursedetails` / `coursePage`, and `HOME` / `dashboard`;
- an unrecognised `screen` is `unknown`, keeps its raw value, and targets nothing;
- normalises `placement` and `type` with `unknown` fallbacks;
- ids survive arriving as numeric strings;
- blank URLs become null so the render guards stay honest;
- repairs the scheme-less host an admin actually types, and rejects `nonsense` / `1.5`;
- rejects `/uploads/x`, `javascript:`, `intent://`, `https://`, `file:///…`;
- a creative may be a `data:` URI, a link may not;
- metadata with non-String keys parses instead of throwing;
- an ad with no usable id, or with neither image nor title, is not renderable;
- `targets`: a global ad shows on every course; a pinned ad only on its own; on Home a
  `courseId` is a destination, not a filter; `screen` always has to match.

`test/advertisement_cubit_test.dart` — the cache:

- loads a single page and stops; follows `hasMore` across pages;
- a backend stuck on `hasMore: true` cannot loop forever (≤ 3 requests);
- keeps the pages it did get when a later one fails; a first-page failure is a real
  failure;
- drops entries with nothing to draw;
- `ensureLoaded` fetches once but retries a failure, then goes free after success;
- a course page sends `screen=course-detail`;
- the targeted slice is merged with the inventory, not swapped in;
- an ad in both responses is drawn once;
- three slots on one page make one request each;
- more course pages inside the window cost nothing, and after it, it re-asks;
- a screen with no token is never queried;
- a token the server knows nothing about is remembered, not retried;
- a failed targeted fetch keeps the inventory and the last slice;
- an inventory refresh does not discard the per-screen slices;
- the same ad on two pages is shown once;
- a persistent failure stops refetching on every build; a success re-arms the retries;
- a screen opened inside the window reuses the cache, after it re-checks the server;
- a refresh that fails leaves the ads on screen and does not hammer;
- `adsFor` splits Home from course detail; gives a course page its global and its own
  pinned ads only; orders top → inline → bottom; keeps server order within a placement;
- `isFirstLoad` only covers the empty opening load;
- the detail cubit: a seed paints immediately; no seed starts on the skeleton; a
  refresh keeps the ad rather than blanking it; a failed refresh does not error over
  working content; a failed fetch keeps the seed; a failure with no seed is a real
  failure.

`test/premium_smoke_test.dart` — rendering:

- Home shows its sponsored placements, labelled as such, and course-detail ads do not
  leak onto Home;
- every home placement has a slot that actually renders (`top` and `bottom` both
  found on a 3000px-tall viewport, so "below the fold" cannot be mistaken for
  "absent");
- course detail shows global and own-course ads, never another course's;
- every course-detail placement has a slot that renders;
- course detail asks the server for that course **once**, and still shows the rows the
  literal filter misses;
- an ad page names its destination before sending you there (`Opens www.knowlary.com
  in your browser`);
- a promo slot that hides itself leaves no gap behind (measured in logical pixels with
  both the banner and the ad slot empty).
