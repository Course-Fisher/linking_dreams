# Start Here — Course Fisher, and how this brief is organised

## Scope

This is the front door to the Course Fisher web specification. It tells you
**what the product is**, **who uses it**, **what every domain term means**, **how
the entities relate**, **which features exist and which the website must add**,
**what every URL is**, and **which chapters to read in what order**. It contains
no endpoint reference tables and no screen specs — those live in the twelve
domain chapters that follow, and this chapter's job is to point you at the right
one.

Read it once, end to end, before opening anything else. It is the only chapter
that is about the *whole* system rather than one slice of it.

Two facts frame everything that follows:

1. **The website must reach parity with the mobile app.** Every screen, flow and
   API call the Flutter app has, the web has.
2. **The website must be able to take payment, because the iOS app cannot.**
   Apple's App Review guideline 3.1.1 forbids unlocking content through the app's
   own mechanism, and it names QR codes explicitly. The app therefore gates every
   purchase entry point behind a platform predicate that is false on iOS and
   macOS, and shows *"This course isn't available for enrolment in the app right
   now."* The website is the only place Course Fisher can sell.

**Scope decision from the product owner: the website ships manual bank-QR
checkout only.** The eSewa gateway path is documented as reference and is
explicitly out of scope for this build. Manual QR needs **zero backend
changes** — the site can take payment end to end against the API exactly as it
exists today. See `05-enrollment-payments-transactions-refunds.md` (Enrolment,
Payments, Transactions, Refunds) for the flow, the state machine and the
acceptance criteria.

---

## 1. What Course Fisher is

Course Fisher is a **cohort-based live-class marketplace for Nepal**. A student
browses a catalogue of courses, buys one, and then joins a *running class* —
scheduled days with a recurring daily time window, a join link while the class is
live and a recording afterwards. It is **not** an on-demand video library, even
though it looks like one.

That distinction drives almost every non-obvious thing in this brief:

| Course Fisher | Udemy (which the UI is styled after) |
|---|---|
| **Cohorts.** A course has a start date, an end date, an overall length ("8 weeks"), and a recurring daily class window ("6:00 AM – 8:00 AM") that is shown on *every* course card so a student can judge the timetable before opening the course. | Self-paced. No schedule exists to show. |
| **Modules are the unit of delivery.** The classroom is a strip of days; each day is a module with its own notes, resources, assignments and announcements. | Sections and lectures; the unit is a video. |
| **Installment bundles.** A course's modules are grouped into bundles that are priced and sold separately, so a student can pay a cohort off in stages. Access is per-module (`isUnlocked`), not per-course. | One price, one purchase. |
| **Manual Nepali payment rails.** Prices are in `Rs.` (NPR). The live checkout is a single platform-wide bank/wallet QR image: the student pays from their own banking app, uploads a screenshot, and a staff member approves it by hand. Approval is **out of band** — there is no gateway to poll. | Card gateways, instant unlock. |
| **A separate live/async community per course** — a threaded forum *and* a flat chat room, both enrolled-only. | Q&A per lecture. |
| **Access is server-resolved, never inferred.** Per-module access is a boolean on the module row; per-lesson access is the presence of a content URL. Never derive access from price, sign-in state or a "free preview" flag. | — |

There is also a **second, older content hierarchy** — sections and lessons — that
coexists with modules. Both are real, both are served by the API, and §3 and §4
say exactly how they relate. In short: **sections/lessons are the syllabus,
modules are the timetable.** The classroom runs on modules; the public course page
shows sections.

The UI is deliberately Udemy-shaped (Inter for UI, Lora for hero headlines,
Udemy's neutral greys, square media, hairline card borders) with **one** brand
substitution: everywhere Udemy uses purple, Course Fisher uses pink `#E91E64`.
Do not reintroduce purple. Full visual contract in
`11-design-system-and-components.md` (Design System, Components, Motion, Copy).

---

## 2. Who uses it

### The student — the only role this API surface serves

Every endpoint in this brief is a **student** endpoint. Sign-up sends
`accountType: "student"` and nothing else. There is no role switch, no
permissions model beyond "signed in / enrolled", and no admin affordance anywhere
in the app.

Three states a visitor can be in, and all three are first-class:

| State | How it happens | What they can do |
|---|---|---|
| **Signed out** | no credential | In the app: redirected to `/login` from every content route. **On the web this is impossible** — crawlers, social unfurls and shared links all arrive anonymous. Treat every anonymous visitor as a *guest* (below) and never redirect. |
| **Guest** | tapped "Skip" at login | Browses Home, Explore, Search, course detail, instructor pages, reviews, ads and banners in full. Gated surfaces (My Learning, Wishlist, Profile, Notifications, Orders) render an in-page sign-in panel rather than bouncing. Gated *actions* (wishlist heart, enrol) prompt a login. |
| **Signed in** | Better Auth bearer session | Everything, subject to enrolment. |

`02-auth-and-account.md` (Auth, Session & Account) owns this in full, including
the redirect guard and the exact copy of every login gate.

### Instructors and admins — out of scope

They use a **separate web dashboard at `dashboard.coursefisher.com`**, which is
not specified anywhere in this brief and which the student website must not
duplicate. Two of its pages are linked from the app and are **store-compliance
surfaces** — they must keep working at those exact URLs:

| URL | What it is | Why it matters |
|---|---|---|
| `https://dashboard.coursefisher.com/signup` | Instructor sign-up. Linked from the app's login screen ("Become an instructor") and from Profile → Teaching. | — |
| `https://dashboard.coursefisher.com/delete-account` | Account deletion. The app opens **this exact deep page**, never the dashboard root. | Apple guideline 5.1.1(v) requires deletion to be initiated in-app and to link *directly* to the completion page; Google requires the same page to work without the app installed. A root link still builds, still opens, and still fails review. |

The admin side also owns the half of the checkout the website cannot see: **a
staff member approves or rejects payment proofs by hand**, in the dashboard. The
website's job ends at "proof submitted" and resumes when the enrolment status
flips.

---

## 3. Glossary

Every term an implementer will meet, in alphabetical order. Where a term is a
wire value it is shown in `code`. Chapter references are given for the full
treatment.

### Catalogue and content

| Term | Definition |
|---|---|
| **Course** | The sellable unit. Carries title, description, price, thumbnail, level, type, a category, one or more instructors, cohort dates, a daily class window, and — on the detail payload — the whole syllabus. Addressed by **numeric `id`** everywhere in the API; `slug` exists on every payload but the app never routes on it. Field-by-field table in `03-catalog-home-explore-search.md` (Catalog) §5 — the most important table in the set. |
| **Category** | A flat taxonomy on a course (`course.category`). Drives the Explore grid and the Home category chips. `GET /categories`. |
| **Instructor** / **teacher** | Two shapes for the same person. `course.teacher` is a lightweight `{ id, name, image }`; `course.instructors[]` is the rich form (headline, bio, rating, counts). Instructor **ids are Strings**, not ints — do not coerce. `GET /instructors/:id` returns **no `id`, `name` or `image` at all**, so the response is *merged onto* a seed rather than replacing it. `03` §14. |
| **Level** | `beginner` \| `intermediate` \| `advanced`; anything else → `unknown`, and the badge is not drawn. |
| **Type** (of course) | `online` \| `offline` \| `private`; anything else → `unknown`, and the delivery row hides rather than printing "Unknown". |
| **Section** | A chapter of the **syllabus**. Belongs to a course, contains lessons, carries `isFree`. Rendered inline on the course-detail page as the curriculum; also has its own (entrance-less) sub-pages. |
| **Lesson** | A leaf of the syllabus. Belongs to a section. Carries `isFreePreview` and, when the caller is entitled, `videoUrl` and/or `content` — both **withheld by the server** otherwise. A lesson URL is how you address syllabus content. |
| **Curriculum** | The sections→lessons tree. Served flat on the course preview payload, and separately at `GET /courses/:id/curriculum` for the classroom. |
| **Module** | A **day of the cohort** — the unit of delivery in the classroom, and the thing bundles are sold in. Carries a title, description, planned `startTime`/`endTime`, actual `liveStartedAt`/`liveEndedAt`, a `status`, a `type` (below), and `isUnlocked` — the authoritative access answer. Modules are **not** sections: they are a parallel timetable over the same course. `06-classroom-learn-modules-quizzes.md` (The Classroom) §6. |
| **Module type** | `regular` (a class — also what `null` and `""` mean), `offer`, `payment`, `notification`, `ad`; anything else → `unknown`. Only `regular` is a class; the rest are **slot cards**. Only `offer` accepts a response. |
| **Slot card** | A non-class row in the module feed (`offer` / `payment` / `notification` / `ad`). Renders as a promo or notice card with optional media, an optional CTA and, for `offer`, pickable choices posted back via `POST /courses/:cid/modules/:mid/respond`. |
| **`ModuleType.ad`** | A slot card **inside a course's own module feed**, authored by the same admin who authors the classes. It is **not** third-party advertising and must not be fed from `/advertisements`. Three different things in this system are called "ad" or "banner" — see the next three rows. |
| **Advertisement** | **Paid** third-party placement from `GET /advertisements` (public, no auth). Always labelled `Sponsored`. Has screen/placement/course targeting, and its own interstitial page that names the outbound host before the user leaves. `10-advertisements-and-banners.md`. |
| **Banner** | **Editorial**, unpaid, from `GET /banners` (public). Home only, one carousel, no targeting, never labelled, taps straight out to the browser. Empty in production today — build the carousel, don't design the page around it. |
| **Placement** / **screen** (ads) | An advertisement's targeting pair. `placement` ∈ `top` \| `inline` \| `bottom`; `screen` is a free-form token the admin panel writes (`home`, `course-detail`, …). Both are normalised tolerantly (strip `_ - space`, lowercase) with an `unknown` fallback. **Every documented placement needs a slot to land in**, or the ad is fetched, kept, and drawn nowhere. |
| **Slug** | A human-readable course/instructor identifier present on every payload. Unused by the app's routing; the web uses it for SEO-friendly canonical URLs on top of the numeric id. |

### Money and access

| Term | Definition |
|---|---|
| **Enrolment** | *"This student has access to this course."* The record you actually care about. Carries `status` (`active` \| `completed` \| `cancelled` \| `refunded`) and `accessType` (`free` \| `partial` \| `full`). **Access is granted only while the status is `active` or `completed`**; `cancelled` and `refunded` grant nothing. A **free course produces an enrolment with no transaction and no payment at all.** |
| **Transaction** | *"An order was placed for X, for amount Y."* Provider-agnostic, one per purchase. This is what the UI calls an **order** and what the app's screen calls "My Transactions". Statuses: `pending` · `completed` · `failed` · `refunded`. Amounts are **decimal strings** (`"1125.00"`). `reviewedAt` is when staff last acted. |
| **Payment attempt** | *"Attempt #N to pay that order via `<provider>`."* One row per try. `POST /enrollments/intent` creates the order **and** the first attempt; `POST /payments/:provider/initiate` creates *another* attempt on the same order, and is therefore **retry-only** — useless as a first call. |
| **Enrolment intent** | `POST /enrollments/intent` — the single entry point to checkout. Body is `courseId` + **exactly one** of `mode` (`"full"` default \| `"free"`), `sectionIds: [int]`, or `bundleIds: [int]`, plus optional `couponCode` and a **required** `provider`. Re-calling it while an order is pending returns **`409`**. |
| **Provider token** | The `:provider` URL segment / `provider` body value. `manual` = bank-QR (the website's scope). `esewa` = the hosted web form (out of scope, phase two). `esewa_sdk` = the native mobile SDK product. **Never mix `esewa` and `esewa_sdk` refs** — separate transaction namespaces; a ref minted by one and verified against the other fails a real payment. |
| **`providerRef`** | The gateway's own reference for an attempt, used to poll `GET /payments/:provider/status/:providerRef`. For the hosted eSewa form it is `payment.fields.transaction_uuid`. **Manual QR has no providerRef and no status poll** — that is the defining difference. |
| **Payment proof** | The student's payment screenshot, uploaded as `multipart/form-data` to `POST /transactions/:id/payment-proof` with fields `phoneNumber` (text) and `file` (the image). The response is the updated transaction, **still `status: "pending"`**. |
| **`paymentQrImageUrl`** | The single platform-wide QR image from `GET /settings/payment-qr` (auth required). The model defaults it to `''` when absent, so **an empty QR is a real, renderable state** the UI must handle. |
| **Signed URL** | `paymentProofUrl`, `billImage`, `invoiceImage` and `contactPhone` are **signed, time-limited** URLs. Never cache or persist them — re-fetch the transaction on every view. |
| **`adminRemarks`** | The staff member's reason when a manual payment is **rejected** (`status: "failed"`). Aliases: `admin_remarks`, `cancellationReason`, `cancellation_reason`. **Rejection is not terminal** — the retry is a *fresh* `intent`, not `initiate`. Distinct from `remarks`, a general note on the order; the two render under separate labels. |
| **Bundle** / **installment bundle** | A group of a course's modules sold together at its own price, from `GET /courses/:id/modules/bundles`. **Caller-scoped**: each bundle states what *this* student owns (`isUnlocked`, `ownedModuleIds`, `pricePaid`, `purchasedAt`). Bought by sending `bundleIds: [id]` to `intent` instead of `mode`. **Bundles are priced independently of the course** — a free course can carry a Rs. 1500 installment, so never conclude "this course cannot be bought" from the course price alone. |
| **Access tier** | What a purchase actually buys. **Full** = whole course (`mode: "full"`, or a wholly-free Rs. 0 course). **Partial** / **section-only** = the sections named in `sectionIds`. **Free tier** = `mode: "free"` on a *paid* course: free sections and preview lessons **only**. Free tier does **not** satisfy `hasFullCourseAccess`, so quizzes, non-free resources, completion and certificates stay locked — the free join moves where the student meets the paywall, it does not remove it. A free-tier member can upgrade, and the upgrade **mutates the same enrolment row** to `accessType: "full"`. |
| **`myEnrollmentStatus`** | The app's **sole** source of truth for "have I bought this", read off `GET /courses/:id/preview`. `active` → unlock. `payment_pending` / `paymentPending` → order exists, unconfirmed, **do not unlock**. `pending_verification` / `pendingVerification` → a manual proof is with an admin, **do not unlock**. Anything else including `null` → `none`. Both camelCase and snake_case are accepted; unknown values degrade to `none`. On the website this field **is the approval signal** for manual checkout. |
| **Coupon code** | Optional `couponCode` on `intent`. Sending it alongside `mode: "free"`, or on a wholly-free course, is a `400`. |
| **Refund** | `POST /refunds { transactionId, reason }` — `reason` trimmed, ≥ 3 chars. Only a **`completed`** transaction belonging to the caller is eligible. `GET /refunds`, `GET /refunds/:id`. |
| **Purchase gate** (`inAppPurchasesAvailable`) | The app-side predicate that is **false on iOS and macOS**, blocking four checkout entry points with *"This course isn't available for enrolment in the app right now."* Its wording is itself a compliance constraint — guideline 3.1.3(a) bars steering users to an external purchase, so the message must not mention a website, a browser, or a URL. **This predicate is the reason the website exists.** `05` §16. |

### The classroom

| Term | Definition |
|---|---|
| **Cohort** | The run of a course: a start date, an end date, an overall length, a daily class window, and a set of dated modules. One course = one cohort in the current model. |
| **Class window** (`startHour` / `endHour`) | The **recurring daily** time the class runs — a timetable, not a date. Accepts `18`, `"06:00"`, `"06:00:00"`, `"6:00 AM"` or a full ISO timestamp; aliases `start_hour`/`end_hour`/`startTime`/`endTime`. Rendered `"6:00 AM - 8:00 AM"`; anything unreadable **hides the pill** rather than printing junk. Shown on every course card. |
| **Day strip** | The classroom's horizontal strip of module tabs. Classes are numbered `D1`, `D2`, …; slot cards keep their position but are **skipped by the numbering**, so the day count stays continuous. |
| **Class session** | A *documented but unimplemented* record (`/courses/:id/sessions`, `/sessions/:id`). The app has no service, cubit, model or screen for it. Live-class presence is expressed through the module's `status` and `liveStartedAt` instead. |
| **Attendance** | Likewise **not implemented** (`/courses/:id/attendance/me`). No caller anywhere. |
| **Quiz** | Likewise **not implemented** (`/courses/:id/quizzes`, `/quizzes/:id`, `/quizzes/:id/attempts`). No service, cubit, model, screen or call. |
| **Progress** | Two granularities. Course-wide (`GET /courses/:id/progress` → `totalModules`, `completedModules`, percent) drives the app-bar strip and is **shipped**. Per-module (`GET /modules/:id/progress/me`) is fetched and parsed but **never displayed**. Lesson-level progress reporting (`PUT /lessons/:id/progress`) is **not implemented at all** — nothing ever reports watch progress. |
| **Assignment** / **submission** | Per-module assignments (`GET /modules/:id/assignments`), submitted as a **JSON body** (`{ files: […], metadata: { notes } }`) — not multipart, and the app has no file picker. `POST /module-assignments/:id/submissions` creates or overwrites. |
| **Note** / **Resource** / **Announcement** (module-level) | The three read-only tabs on a module: `GET /modules/:id/notes`, `/resources`, `/announcements`. Distinct from the **course-level** `GET /courses/:id/announcements` and `GET /courses/:id/resources`. |

### Community and messaging

| Term | Definition |
|---|---|
| **Forum** | A **threaded, asynchronous board per course**, enrolled-only, rooted at `GET` / `POST /courses/:courseId/forum/threads`. `08-community-forum-and-chat.md`. |
| **Thread** | A forum root post. Has a **type** (`question` / `discussion` / `announcement`), a title, a body, an upvote count, and replies. Only a thread carries a title and a type. |
| **Post** | A reply inside a thread. Has a body, an author, votes, an optional `parentId` (so replies nest), and — on question threads — an `isAnswer` flag. Posts have **no title and no type**. |
| **Accepted answer** | The `isAnswer` flag on one post of a question thread, set via `PATCH /forum/posts/:id`. Locally invariant: at most one per thread. |
| **Vote** | A toggle expressed as `POST` to add and `DELETE` to remove **the same path**, with no body either way (`/forum/threads/:id/vote`, `/forum/posts/:id/vote`). |
| **Chat room** | **One flat, near-real-time message room per course cohort**, enrolled-only, rooted at `GET` / `POST /courses/:courseId/chat/messages`. Not threaded — a message may quote a parent, but there is no tree. Polled, **not** SSE. |
| **Chat message** | Body, sender, optional quote-reply parent, edit and delete, and a per-user read marker (`POST /courses/:id/chat/read { lastReadMessageId }`). |
| **Review** | A student's rating (1–5) and optional comment on a course. Enrolled-only, **one per course**. `POST` / `PATCH` / `DELETE /courses/:courseId/reviews[/:id]`. A third UGC surface, unrelated to forum and chat. |
| **Rating distribution** | `{ "5": 57, "4": 33, … }` on the course preview, drawing the feedback histogram. Each bar links to `/courses/:id/reviews?rating=n`. |

### Notifications

| Term | Definition |
|---|---|
| **Notification** | A row from `GET /notifications`. 39 types, four categories (`commerce`, `content`, `account`, `review`), a read flag, and a **`target`**. `09-notifications.md`. |
| **`target`** | The server-computed destination: `{ type, id, courseId }`, or `null` meaning *no destination*. Nine known types (`course`, `module`, `lesson`, `assignment`, `transaction`, `certificate`, `qa_question`, `forum_thread`, `profile`) plus `unknown`. **Ids are positive integers — `0` is treated as a real id and will 404.** `module`/`lesson`/`assignment`/`qa_question` targets **require `courseId`**, because those screens do not exist outside the course shell. |
| **SSE stream** | `GET /notifications/stream` — a live server-sent-events feed that splices new notifications into the list without a refetch. |
| **Device token** | An FCM push token registered with `POST /notifications/device-tokens { token, platform }` where platform ∈ `ios` \| `android` \| **`web`**, and revoked with `DELETE /notifications/device-tokens/:token` (percent-encoded as one path segment). The `web` platform value already exists on the wire. |
| **`linkingdreams://`** | The app's custom deep-link scheme (e.g. `linkingdreams://module/88?courseId=12`). The web equivalent is the corresponding HTTPS route. |

### Plumbing

| Term | Definition |
|---|---|
| **Better Auth** | The backend's auth library, mounted at `/api/auth`. Sign-in/sign-up returns the session token in the **`set-auth-token` response header** (and usually in the body); it goes back as `Authorization: Bearer <token>`. `docs/payment_api.md` describes a session **cookie** instead; both appear supported server-side. See §8 and `01` §3. |
| **Seed** | An object handed to a route so the page can paint before its fetch lands (the app's `extra`). Never part of the URL, never serialised — **always lost on reload and on a cold link**. Every seed must be optional. One is load-bearing rather than cosmetic: the instructor seed, because `GET /instructors/:id` returns no identity fields. |
| **`Result<T>` / `Failure`** | The app's service return type — `Success` or `ResultFailure` carrying one of nine `Failure` variants, each with an exact user-facing string, an icon and a retryability. Reproduce the taxonomy, not just the strings. `01` §5–§6. |
| **Envelope** | List endpoints answer `{ data: [...], page, limit, hasMore }` — **no `total`**. `page` defaults to 1, `limit` to 10 (max 100). Parsers also tolerate a bare array, a `{ data: {...} }` single-object wrapper, and (for transactions) a `{ transaction: {...} }` wrapper. |
| **`dashboard.coursefisher.com`** | The instructor/admin web dashboard. Out of scope; two of its pages are linked and must keep working (§2). |

---

## 4. Entity model

Cardinalities as the API actually behaves. `||--o{` = one-to-many,
`}o--o{` = many-to-many, `||--o|` = one-to-zero-or-one.

```mermaid
erDiagram
    STUDENT ||--o{ ENROLLMENT : has
    STUDENT ||--o{ TRANSACTION : places
    STUDENT ||--o{ WISHLIST_ITEM : saves
    STUDENT ||--o{ REVIEW : writes
    STUDENT ||--o{ NOTIFICATION : receives
    STUDENT ||--o{ DEVICE_TOKEN : registers
    STUDENT ||--o{ CERTIFICATE : earns
    STUDENT ||--o{ FORUM_THREAD : opens
    STUDENT ||--o{ FORUM_POST : replies
    STUDENT ||--o{ CHAT_MESSAGE : sends
    STUDENT ||--o{ SUBMISSION : submits
    STUDENT ||--o{ REFUND : requests

    CATEGORY ||--o{ COURSE : classifies
    COURSE }o--o{ INSTRUCTOR : taught_by

    COURSE ||--o{ SECTION : syllabus
    SECTION ||--o{ LESSON : contains

    COURSE ||--o{ MODULE : timetable
    COURSE ||--o{ BUNDLE : installments
    BUNDLE }o--o{ MODULE : unlocks

    MODULE ||--o{ MODULE_NOTE : has
    MODULE ||--o{ MODULE_RESOURCE : has
    MODULE ||--o{ MODULE_ANNOUNCEMENT : has
    MODULE ||--o{ ASSIGNMENT : has
    ASSIGNMENT ||--o{ SUBMISSION : receives

    COURSE ||--o{ ENROLLMENT : grants
    COURSE ||--o{ TRANSACTION : ordered_as
    COURSE ||--o{ REVIEW : rated_by
    COURSE ||--o{ ANNOUNCEMENT : posts
    COURSE ||--o{ RESOURCE : offers
    COURSE ||--o{ FORUM_THREAD : hosts
    COURSE ||--|| CHAT_ROOM : has
    COURSE ||--o{ WISHLIST_ITEM : saved_in
    COURSE ||--o{ CERTIFICATE : certifies

    TRANSACTION ||--o{ PAYMENT : attempted_by
    TRANSACTION ||--o{ REFUND : refunded_by
    TRANSACTION ||--o| ENROLLMENT : on_approval_creates

    ENROLLMENT }o--o{ SECTION : partial_access
    ENROLLMENT }o--o{ BUNDLE : bundle_access

    FORUM_THREAD ||--o{ FORUM_POST : contains
    FORUM_POST ||--o{ FORUM_POST : nests
    CHAT_ROOM ||--o{ CHAT_MESSAGE : contains
    CHAT_MESSAGE ||--o| CHAT_MESSAGE : quotes

    NOTIFICATION ||--o| NOTIFICATION_TARGET : points_at

    ADVERTISEMENT }o--o| COURSE : may_target
    BANNER {
        int id
        string imageUrl
        string linkUrl
    }
```

**Entities deliberately absent from the diagram.** `QUIZ`, `QUIZ_ATTEMPT`,
`CLASS_SESSION` and `ATTENDANCE` are documented by the backend and have path
constants in the app, but **nothing calls them** — no service, cubit, model or
screen. `CERTIFICATE` is drawn because the notification type and the
`hasCertificate` marketing flag exist, but the app never calls either
certificates endpoint and a student cannot see a certificate anywhere. Do not
model any of these five as verified behaviour; see `06-classroom-learn-modules-quizzes.md`
(The Classroom) §25–§28 and `07-my-learning-wishlist-certificates.md`
(My Learning, Wishlist & Certificates) §14.

### The two hierarchies, side by side

This is the single most-misread part of the data model, so here it is plainly.
**Both exist. They are not two views of one thing, and neither replaces the
other.**

```
COURSE
 │
 ├── SECTION ──── LESSON            "the syllabus"
 │   (isFree)     (isFreePreview,     · what the public course page lists
 │                 videoUrl/content)  · what a `sectionIds` purchase buys
 │                                    · addressed /courses/:c/sections/:s/lessons/:l
 │
 └── MODULE                         "the timetable"
     (type, status, isUnlocked,       · what the CLASSROOM runs on
      startTime/endTime,              · one row per cohort DAY (or a slot card)
      liveStartedAt/liveEndedAt)      · what a BUNDLE groups and sells
       │                              · addressed /courses/:c/learn?moduleId=m
       ├── MODULE_NOTE
       ├── MODULE_RESOURCE
       ├── MODULE_ANNOUNCEMENT
       └── ASSIGNMENT ── SUBMISSION
```

- A **lesson belongs to a section, never to a module.** A module has notes,
  resources, assignments and announcements — not lessons.
- The **course preview payload carries sections + lessons**; the **modules feed is
  a separate, enrolled-only call**. A signed-out visitor can see the syllabus and
  cannot see the timetable.
- The classroom's "Course Content" mode does render sections/lessons
  (`GET /courses/:id/curriculum`), but the toggle that reaches it is **hard-disabled
  in the app** — fetched on every load, never shown. `06` §21.
- **Partial purchases buy sections. Installments buy modules.** They are two
  different products against two different hierarchies, both sold through the same
  `intent` call.

### The three-record money split

```
enrollments      "this student has access to this course"        ← the thing you care about
   ▲                 status: active | completed | cancelled | refunded
   │                 accessType: free | partial | full
   │
transactions     "an order was placed for X, for amount Y"       ← provider-agnostic, one per purchase
   ▲                 status: pending | completed | failed | refunded
   │                 amount / originalAmount / discountAmount — DECIMAL STRINGS
   │
payments         "attempt #N to pay that order via <provider>"   ← one row per try
                     provider: manual | esewa | esewa_sdk
```

Rules that fall out of it, and that the web build must respect:

1. `POST /enrollments/intent` creates the **order and the first attempt** in one
   call. It is always the first call.
2. `POST /payments/:provider/initiate` creates **another attempt on the same
   order**. It never creates an order, so it cannot be a first call. Retry/resume
   only — and **irrelevant to manual QR**, whose retry is a fresh `intent`.
3. A **free course or free tier produces an enrolment with no transaction and no
   payment at all.**
4. There is **no cart.** One intent call buys one thing: a whole course, a set of
   sections, or one installment bundle.
5. Manual QR has **no authoritative status poll**. Approval is observed through
   `myEnrollmentStatus` on `GET /courses/:id/preview` flipping
   `payment_pending` → `active`.

---

## 5. Feature matrix

**App** = the Flutter client ships it today. **Web** = required for this build.
Legend: ✅ shipped / required · ⚠️ partial (see notes) · ❌ absent · **★ web-only**.

### Auth and account — `02-auth-and-account.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Email sign-up + 6-digit OTP email verification | ✅ | ✅ | Sign-up returns **no session**; the OTP verify call is what mints it. |
| Email + password sign-in | ✅ | ✅ | |
| Password reset by OTP (request → verify+set in one call) | ✅ | ✅ | Never put the OTP in a URL, a history entry or a `Referer`. |
| Change password (re-authenticating) | ✅ | ✅ | May rotate the session. |
| Google sign-in | ✅ native | ✅ | Web needs the browser OAuth equivalent; `idToken` must be **nested** (`{ token }`), never a bare string. |
| Apple sign-in | ✅ native, Apple platforms only | ⚠️ | Web requires a Services ID + hosted redirect. Confirm before committing. |
| Guest mode | ✅ | ✅ | **The web's default state for every anonymous visitor.** Never redirect. |
| Profile view / edit (`phoneNumber`, `bio` only) | ✅ | ✅ | `PATCH /students/me` accepts nothing else. |
| Learning preferences (category ids) | ✅ | ✅ | `PUT` **replaces** the set; must be non-empty. |
| Account deletion | ⚠️ links out | ⚠️ | Link `dashboard.coursefisher.com/delete-account`, or own the flow — but that URL must not break. |
| Onboarding tour | ✅ blocking gate | ⚠️ | Keep the page if the content is good; **never redirect into it**. The landing page is the web's first-run orientation. |

### Catalogue and discovery — `03-catalog-home-explore-search.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Home dashboard (welcome, hero, search, rails) | ✅ | ✅ | Guests see it in full. |
| Explore tab + category grid | ✅ | ✅ | Shares one cached `/categories` fetch with Home. |
| Search (query, category, level, type, price, rating, sort) | ✅ | ✅ | **★** move query + category into the **query string** so searches are linkable. |
| Recommended rail (personalised) | ✅ | ✅ | Bare array, max 10, not paginated. Must be reset on sign-out or the next user inherits the feed. |
| Featured rail | ✅ | ✅ | **No server-side filter** — fetch `/courses` and keep `isFeatured == true`. |
| Popular rail | ✅ | ✅ | `sortBy=popular&limit=10`. |
| Banners carousel | ✅ | ✅ | Empty in production; must collapse without leaving a gap. |
| Instructor profile | ✅ | ✅ | Seed-plus-merge; renders correctly with **no** seed. |
| Course cards (schedule pill, duration, rating, bestseller badge) | ✅ | ✅ | Every derived value (price, discount %, class time, duration) is **client-computed** — match the formulas or the cards disagree with the app. |

### Course detail and curriculum — `04-course-detail-and-curriculum.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Course detail page | ✅ | ✅ | Served by **`GET /courses/:id/preview`**, not `GET /courses/:id`. The single most valuable indexable page on the site. |
| Curriculum block (sections inline) | ✅ | ✅ | |
| Sections index / section detail / lesson detail sub-pages | ⚠️ routed, **no entrance** | ✅ | Build them **and give them entrances**. |
| Reviews list + rating histogram | ✅ | ✅ | `?rating=n` variants should be `noindex`. |
| Write / edit / delete a review | ✅ | ✅ | Enrolled-only, one per course. `POST` omits an empty `comment`; `PATCH` **always sends** it (an emptied box means "remove my comment"). |
| Course announcements page | ⚠️ routed, entrance commented out | ✅ | |
| Course resources page | ⚠️ routed, entrance commented out | ✅ | Unpurchased paid resources `403`. |
| Related / "Students also bought" | ✅ | ✅ | |
| Promo slot cards on the course page | ✅ | ✅ | `notification` slot cards are **deliberately excluded** here. |
| Share | ❌ stub snackbar | **★** ✅ | The website is the **first place a Course Fisher link can be created at all**. |

### Commerce — `05-enrollment-payments-transactions-refunds.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Free enrolment (`isFree` / `mode: "free"`) | ✅ | ✅ | Runs on every platform, gate or not. `isFree: true` → `status: "completed"`, **no `payment` object** → unlock immediately. |
| **Manual bank-QR checkout** | ✅ (the only live method) | ✅ **P0** | The whole reason this site exists. `intent` → QR → proof upload → out-of-band approval. **Zero backend changes needed.** |
| `409` recovery / resume an interrupted checkout | ✅ | ✅ **P0** | **The main path, not an edge case.** A returning student's `intent` `409`s with no transaction id in the body. |
| Payment-proof upload | ✅ | ✅ | `multipart/form-data`: `phoneNumber` + `file`. Failure returns to the QR step **without losing the QR**. |
| Installment bundles in checkout | ✅ | ✅ | Owned bundles unselectable. Never conclude "unsellable" from the course price. |
| Coupon code | ✅ | ✅ | `400` if combined with `mode: "free"` or a free course. |
| Orders list | ✅ | ✅ | **★** the app sends no `page`/`limit`, so it shows only the server default of 10 rows with no paging UI. **Build real pagination.** |
| Order detail (by id, and by course) | ✅ | ✅ | "The order for this course" is `GET /transactions?courseId=`, then a client-side pick: settled beats in-flight, then newest, then highest id. |
| Refund request + history | ✅ | ✅ | `completed` transactions only; `reason` ≥ 3 chars. |
| Invoice / receipt download | ❌ doc-only | ⚠️ | `GET /transactions/:id/invoice` is documented and never called. Unexercised. |
| **eSewa hosted checkout** | ❌ (row commented out) | **out of scope** | Documented as **phase two** reference only. No gateway redirect, no `success_url`/`failure_url`, no `providerRef` poll in this build. |
| iOS purchase gate | ✅ | n/a | Does not apply to a browser. Do not port the message. |

### The classroom — `06-classroom-learn-modules-quizzes.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Module feed + day strip | ✅ | ✅ | Enrolled-only (`403` otherwise). |
| Class hero: join live / watch recording | ✅ | ✅ | Links arrive on **module detail**, not on list rows. |
| Class countdown | ✅ | ✅ | |
| Slot cards + `POST .../respond` | ✅ | ✅ | Only `offer` accepts a response. |
| Locked class → bundle unlock | ✅ | ✅ | On the web this is a **real checkout page**, not a blocked sheet. |
| In-classroom payment slot | ✅ | ✅ | |
| Module notes / resources / announcements | ✅ | ✅ | |
| Module assignments + submission | ✅ | ✅ | JSON body, no file picker. **★** a real uploader is an obvious web win. |
| Course-wide progress | ✅ | ✅ | |
| Per-module progress | ⚠️ fetched, never displayed | **★** | The data is already there. |
| Curriculum ("Course Content") mode | ⚠️ fetched, toggle disabled | ✅ | Ship the toggle. |
| Media playback (YouTube / Drive / direct) | ✅ | ✅ | |
| **Quizzes** | ❌ | ❌ | Documented endpoints exist; nothing is verified. Out of scope unless the backend is confirmed. |
| **Live sessions / attendance** | ❌ | ❌ | Same. |
| **Lesson-level progress reporting** | ❌ | **★** ⚠️ | `PUT /lessons/:id/progress` is documented and never called. Unverified. |

### The student's shelf — `07-my-learning-wishlist-certificates.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| My Learning (enrolments + progress + filters) | ✅ | ✅ | `cancelled`/`refunded` enrolments are still listed with **no marker that they are dead** — fix, don't copy. |
| "Continue learning" resume card | ✅ | ✅ | Only this card goes straight into the classroom; the card body goes to course detail. |
| Rate a finished course | ✅ | ✅ | |
| Wishlist tab | ✅ | ✅ | |
| Wishlist heart on every card (optimistic, with rollback) | ✅ | ✅ | **One shared store**, not per-page state. `DELETE /wishlists/:id` takes the **entry** id, not the course id. |
| **Certificates** | ❌ two unused constants + a "coming soon" snackbar | ⚠️ | `GET /certificates` and the public `GET /certificates/verify/:uid` are documented and **never called**. Nothing here is verified. Full-access students only. |

### Community — `08-community-forum-and-chat.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Forum list (sort, type filter, search, pagination) | ✅ | ✅ | Enrolled-only. **Undocumented in the backend's own API doc** — this chapter is the contract. |
| Create thread | ✅ | ✅ | |
| Thread view + nested reply tree | ✅ | ✅ | |
| Votes (thread and post) | ✅ | ✅ | `POST`/`DELETE` same path, no body. |
| Accepted answers | ✅ | ✅ | Question threads only, at most one. |
| Edit / delete own content | ✅ | ✅ | |
| Report thread / post | ✅ | ✅ | |
| Chat room (flat, polled) | ✅ | ✅ | Polling, **not** SSE — deliberately. |
| Chat compose / quote-reply / edit / delete | ✅ | ✅ | |
| Read marker | ✅ | ✅ | Cross-room unread (`GET /chat/unread`) is defined and **never called**. |

### Notifications — `09-notifications.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Inbox list + read/unread segmentation | ✅ | ✅ | |
| Category / type filters | ✅ | ✅ | `GET /notifications/filters` is **advisory only** and never surfaces its own failure. |
| Mark one / mark all read, unread count, bell badge | ✅ | ✅ | |
| SSE live stream | ✅ | ✅ | Browsers have `EventSource` — but it cannot send an `Authorization` header. See `09` §28. |
| Preferences (4 switches) | ✅ | ✅ | |
| Push | ✅ FCM (iOS+Android) | ⚠️ | Web Push exists and the `platform: "web"` value is already on the wire. Permission and service-worker constraints are the web's own. |
| Deep links (target → route) | ✅ | ✅ | Reproduce the full target→route table, including the `transaction_completed` override and the `?courseId=` cross-check. |
| Payment approval signal | — | ✅ **P0** | `transaction_completed` / `refund_*` are how a student learns their **manually approved** payment went through. This is the web's substitute for "a human approved my proof". |

### Promotions — `10-advertisements-and-banners.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Advertisement inventory + in-memory selection | ✅ | ✅ | **Three server-side traps are handled client-side — do not "optimise" them back into query params.** |
| Three ad slots on Home, three on course detail | ✅ | ✅ | Every documented placement needs a slot, or the ad renders nowhere. |
| `Sponsored` labelling | ✅ | ✅ | The only visual difference from a banner, and the thing that keeps paid placement honest. |
| Ad interstitial page | ✅ `/advertisements/:id` | ✅ **at `/promo/:id`** | `/advertisements/*` is what consumer ad-blocker filter lists match — a real page there is hidden or blocked for a large slice of visitors. |
| Link-URL repair | ✅ | ✅ | A bare hostname is promoted to `https://`; everything else without `http`/`https` is **dropped**. `data:` allowed for a creative only. |
| Banners carousel | ✅ | ✅ | Editorial, never labelled, empty in production. |

### Shell and global behaviour — `12-app-shell-navigation-and-global-behaviour.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Five-tab shell with per-tab state | ✅ | ✅ | Keep route components mounted (or cache) — the app never re-fetches on a tab switch. |
| Redirect guard | ✅ | ⚠️ | **The biggest single change.** Anonymous ≠ redirect; anonymous = guest. |
| Customer-care button on every screen | ✅ | ✅ | Two channels only, phone + WhatsApp. **Do not invent a third.** Use `wa.me/9779705478100` (the app's number lacks the country code). Do not loop the pulse under `prefers-reduced-motion`. |
| Global snackbars / dialogs / empty / error / login-gate views | ✅ | ✅ | One vocabulary, reused everywhere. |
| App-version footer | ✅ | ✅ | |
| In-app browser (`/webview`) | ⚠️ routed, no caller | ❌ **drop** | A browser inside a browser. Link out with `target="_blank" rel="noopener"`. |
| Standalone video route (`/video`) | ✅ routed | ❌ **drop** | Takes an arbitrary media URL — an open-redirect / embedding hazard as a web route. Play inline or in a modal. |
| 404 / error page | ⚠️ untitled in-app page | **★** ✅ | Real 404/500 **statuses**, a designed page, never an exception string. |
| Marketing landing page at `/` | ❌ (`/` is a splash screen) | **★** ✅ **P0** | The site's most valuable URL must not be a spinner. |
| SEO: titles, canonicals, OG, JSON-LD, `robots.txt`, `sitemap.xml` | ❌ n/a | **★** ✅ | Per-route matrix in `12` §29.3. `AggregateRating` **only** when `ratingsCount > 0`. |
| Legal pages (`/terms`, `/privacy`, `/refund-policy`) | ❌ | **★** ✅ | The refund policy is a real document — see `05`. |
| Help / contact page | ❌ "coming soon" | **★** ✅ | |
| Cookie / session strategy | n/a | **★** ✅ | See §8 and `12` §29.6. **Never** a long-lived bearer token in `localStorage`. |

### Design system — `11-design-system-and-components.md`

| Feature | App | Web | Notes for the web |
|---|:--:|:--:|---|
| Tokens: colour, type, spacing, the two radius knobs | ✅ | ✅ | `radius = 4` for interactive surfaces, `radiusImage = 0` for media. These two are the **only** rounding knobs. |
| Component catalogue | ✅ | ✅ | Reuse before you build; the app has exactly one of everything. |
| Motion + reduce-motion | ✅ | ✅ | 200–400 ms, `easeOut*`. Honour `prefers-reduced-motion`. |
| Skeletons mirroring real layout | ✅ | ✅ | Ads are the **one** surface with no skeleton and no retry — a missing ad is the advertiser's problem. |
| Dark mode | ❌ forced light | ❌ | A dark palette exists in the code, was never rebranded, and is never rendered. If the site wants dark mode it is a **new design**, not a port. |

---

## 6. The full route map

The app's paths are already URL-shaped, so **the default is to keep them
verbatim** — every in-app deep link, every notification payload and (later) every
Universal Link depends on it. The "Web URL" column diverges only where the app
path makes a bad public URL, and "Change" says why.

Full detail, including path-parameter parsing, query parameters, `extra` payloads
and the redirect guard, is in `12-app-shell-navigation-and-global-behaviour.md`
(App Shell, Navigation & Global Behaviour) §2–§5.

### 6.1 Launch and auth

| Route name | App path | Auth | Web URL | Change |
|---|---|---|---|---|
| `splash` | `/` | any | **`/` = marketing landing page** | ✅ A splash screen has no web analogue, and `/` is the most valuable URL the site owns. Signed-in visitors get the dashboard or a `302` to `/home`. |
| `onboarding` | `/onboarding` | signed-out, not guest | `/onboarding` | ⚠️ Keep the path; **never a blocking gate**. |
| `login` | `/login` | signed-out or guest | `/login` + **`?next=<path>`** | ⚠️ Return the user where they were. The app always lands on Home — a real shortcoming worth fixing rather than copying. |
| `signup` | `/signup` | signed-out or guest | `/signup` | — Note `dashboard.coursefisher.com/signup` is the *instructor* sign-up. |
| `forgot-password` | `/forgot-password` | signed-out or guest | `/forgot-password` | — |
| `otp-verification` | `/verify-otp` | signed-out or guest | `/verify-otp?purpose=signup\|passwordReset` | ✅ The email must move to `sessionStorage` (or a server-side flow token), never the URL. Missing state on mount → redirect back to the step that mints the code. |
| `reset-password` | `/reset-password` | signed-out or guest | `/reset-password` | ✅ Same, and **never the OTP in the URL** — it is a single-use credential. |

### 6.2 The five tabs

| # | Route name | App path | Auth | Web URL |
|---|---|---|---|---|
| 0 | `home` | `/home` | any, guests included | `/home` |
| 1 | `explore` | `/explore` | any, guests included | `/explore` |
| 2 | `my-learning` | `/my-learning` | session; guest sees the gate | `/my-learning` |
| 3 | `wishlist` | `/wishlist` | session; guest sees the gate | `/wishlist` |
| 4 | `profile` | `/profile` | session; guest sees the gate | `/profile` |

### 6.3 Catalogue and course

| Route name | App path | Auth | Web URL | Change |
|---|---|---|---|---|
| `search` | `/search` | any | **`/search?q=…&categoryId=…`** | ✅ The app passes both via in-memory `extra`, so a search is not linkable. Searches must be shareable. |
| `course-detail` | `/courses/:id` | any, guests included | **`/courses/:id/:slug`** canonical, `/courses/:id` → `301` | ✅ `:id` stays required (the API is id-addressed); the slug is for humans and crawlers. **One canonical per course** — every old slug `301`s to the current one. |
| `learn` | `/courses/:courseId/learn` | session + enrolment | `/courses/:courseId/learn` (`?moduleId=`) | — `noindex`. |
| `course-chat` | `/courses/:courseId/chat` | session + enrolment | same | — `noindex`. |
| `course-forum` | `/courses/:courseId/forum` | session + enrolment | same | — `noindex`. |
| `forum-thread` | `/forum/threads/:id` | session + enrolment | **`/courses/:courseId/forum/threads/:id`**, flat path kept as a redirect | ✅ The flat path drops the course — exactly why a `forum_thread` notification with no id has to fall back to the course. |
| `course-sections` | `/courses/:courseId/sections` | session + enrolment | same | — **Nothing in the app opens this.** Give it an entrance. |
| `section-detail` | `/courses/:courseId/sections/:sectionId` | session + enrolment | same | — |
| `lesson-detail` | `/sections/:sectionId/lessons/:lessonId` | session + enrolment | **`/courses/:courseId/sections/:sectionId/lessons/:lessonId`** | ✅ The app path has no course in it, so a lesson URL can render no breadcrumbs, cannot be checked against the viewer's enrolments without an extra fetch, and cannot be walked back up. |
| `course-reviews` | `/courses/:courseId/reviews` | any | same (`?rating=1..5`) | — Indexable; `?rating=` variants `noindex`. |
| `course-announcements` | `/courses/:courseId/announcements` | session + enrolment | same | — **No entrance today.** Give it one. |
| `course-resources` | `/courses/:courseId/resources` | session + enrolment | same | — **No entrance today.** Give it one. |
| `instructor` | `/instructors/:id` | any | **`/instructors/:id/:slug`** canonical | ✅ Indexable author page. `:id` is a **String**, not an int. |

### 6.4 Promotions

| Route name | App path | Auth | Web URL | Change |
|---|---|---|---|---|
| `advertisement-detail` | `/advertisements/:id` | **public** | **`/promo/:id`** (or `/offers/:id`), `noindex, nofollow` | ✅ Two reasons. `/advertisements/*` is the shape consumer ad-blocker filter lists match, so a real page there is cosmetically hidden or network-blocked for a large slice of visitors — and the advertiser paid for it. And it has no SEO value. **Keep the API path; change only the browser URL.** |

### 6.5 Account, orders, notifications

All of these are **top-level routes, not children of the profile tab** — opening
one covers the whole shell. Preserve that precedence: a router that matches
`/profile/*` to the profile tab first would swallow four routes.

| Route name | App path | Auth | Web URL | Change |
|---|---|---|---|---|
| `edit-profile` | `/profile/edit` | session | `/profile/edit` | — |
| `preferences` | `/profile/preferences` | session | `/profile/preferences` (`?onboarding=true`) | — |
| `change-password` | `/profile/change-password` | **session** | `/profile/change-password` | — Deliberately *not* an auth-flow path. |
| `notifications` | `/notifications` | session; guest sees the gate | `/notifications` | — This is the **inbox**. |
| `notification-settings` | `/profile/notifications` | session | **`/settings/notifications`** | ✅ `/notifications` (inbox) and `/profile/notifications` (switches) are one word apart and mean opposite things. Users mistype it, support articles link the wrong one, analytics conflate them. |
| `transactions-list` | `/transactions` | session; guest sees the gate | **`/orders`**, `/transactions` → `301` | ⚠️ Optional. "Transactions" is internal vocabulary; customers look for orders and receipts. Parity is also defensible. |
| `transaction-detail` | `/transactions/:id` | session | **`/orders/:id`** (`?courseId=` cross-check) | ⚠️ As above. |
| `transaction-for-course` | `/transactions/course/:courseId` | session | **`/orders?courseId=42`** → `302` → `/orders/:id` | ⚠️ This is a *lookup*, not a resource — the screen's whole job is to find the order for a course. Keep the app route **name** so notification deep links keep working. |

### 6.6 Utility routes — both dropped on the web

| Route name | App path | Web | Why |
|---|---|---|---|
| `web-view` | `/webview` | ❌ **drop** | An in-app browser inside a browser. Link out with `target="_blank" rel="noopener"`. No caller in the app either. |
| `video-player` | `/video` | ❌ **drop** | The URL rides in `extra` *specifically* so it cannot be deep-linked into. A web route taking an arbitrary media URL in the query is an open-redirect / embedding hazard. If a standalone page is ever wanted, address it by lesson or module id and resolve the URL server-side. |

### 6.7 Routes the website must add

Every one of these is **web-only**. The app has no equivalent route.

| Web URL | What it is | Spec |
|---|---|---|
| **`/checkout/:courseId`** | **The reason this site exists.** A real, linkable, session-required checkout page implementing manual bank-QR only: `POST /enrollments/intent` with `provider: "manual"` → the QR from `GET /settings/payment-qr` → proof upload at `POST /transactions/:id/payment-proof` → a "waiting for approval" state observed via `myEnrollmentStatus`. **Do not invent a gateway redirect route.** | `05` |
| `/` | Marketing landing page: hero + search, category grid, featured/recommended rails, how-it-works, the instructor CTA, footer. | `12` §29.2 |
| `/terms`, `/privacy`, `/refund-policy` | The app links none of these. The refund policy is a real document. | `05`, `12` §29.7 |
| `/help` or `/contact` | The app shows a "coming soon" snackbar. Carry the two customer-care channels. | `12` §14 |
| 404 / 500 pages | Real HTTP statuses, a designed page with search plus links to `/explore` and `/`, the care contact, never an exception string. | `12` §22, §29.5 |
| `/robots.txt`, `/sitemap.xml` | `Disallow: /search`, `/promo/` and every gated prefix. Generate the sitemap from published courses, categories and instructors with `lastmod` from `updatedAt`. | `12` §29.3 |
| `/.well-known/*` | App Links / Universal Links association files, once URLs are stable — then the same URLs open the app for people who have it, which is the whole point of keeping the app's paths verbatim. | `12` §28 |

### 6.8 Route-map rules that are easy to miss

1. **Every numeric path id is `int.tryParse`d and a failure renders an in-app
   "Not found" page, not a router 404.** On the web, return a real `404` status.
2. **Instructor ids are Strings.** Only checked non-empty. Do not coerce.
3. **`?rating=` is kept only when `1 <= rating <= 5`.** `?rating=banana` is
   silently ignored — the filter is a convenience, not the route.
4. **Declaration order matters.** `/transactions`, `/transactions/:id` and
   `/transactions/course/:courseId` are safe only because of segment counts;
   likewise the two `/sections` routes. Every top-level route is declared **before**
   the tab shell.
5. **`extra` never survives a reload.** Four routes in the app *require* it; two of
   those are being dropped, and the OTP pair needs the treatment in §6.1. Every
   *optional* seed must degrade to a normal load.

---

## 7. Reading order

### The four that are non-negotiable before you write any code

Read these in this order. Together they are the skeleton every other chapter
hangs on, and each one contains decisions that are expensive to retrofit.

| # | Chapter | Why it must come first |
|---|---|---|
| 1 | **`01-architecture-and-api-foundation.md`** — Architecture & API Foundation | The transport layer every other chapter assumes: base URL, timeouts, how the bearer token is captured and attached, the paginated envelope and the four tolerance rules around it, the nine-variant `Failure` taxonomy with its exact user-facing strings, the `Result` contract, and a **master index of every endpoint the app calls**. Implement it once and every feature chapter becomes "which endpoint, and what to draw". |
| 2 | **`05-enrollment-payments-transactions-refunds.md`** — Enrolment, Payments, Transactions, Refunds | The website's reason for existing. The three-record model, the `intent` call, the **manual bank-QR flow end to end**, the `409` recovery path (which is the *main* path), access tiers, orders, refunds and money formatting. Getting this wrong means the site does not sell. |
| 3 | **`12-app-shell-navigation-and-global-behaviour.md`** — App Shell, Navigation & Global Behaviour | Every URL, the redirect guard, the guest-vs-anonymous decision, the shell, the global feedback vocabulary, and the web-only recommendations (landing page, SEO, share URLs, sessions and cookies). Routing and the public/private split are the two things you cannot cheaply change later. |
| 4 | **`90-WEB-BUILD-SPEC.md`** — The Web Build Spec | The engineering plan: the stack, the project tree, how a browser holds a session against a bearer-token API on another origin, the data layer, the checkout build, rendering strategy, the test plan and the phased delivery plan. It is the **only** chapter that makes engineering decisions; the twelve domain chapters decide *what*, this one decides *how*. Read it before you create the repo, not after. |

### Then, by what you are building

| If you are building… | Read |
|---|---|
| The stack, the project tree, the session proxy, rendering strategy — any engineering decision | **`90-WEB-BUILD-SPEC.md`** — the only chapter that decides *how*; every other chapter decides *what*. |
| The visual foundation, before the first component | **`11-design-system-and-components.md`** — tokens, the component catalogue, motion, skeletons, the exact output of every formatter, the copy inventory. |
| Sign-up, sign-in, profile, settings | **`02-auth-and-account.md`** |
| Landing page, Home, Explore, Search, instructor pages | **`03-catalog-home-explore-search.md`** |
| The course page, curriculum, reviews | **`04-course-detail-and-curriculum.md`** |
| The classroom | **`06-classroom-learn-modules-quizzes.md`** |
| My Learning, Wishlist, certificates | **`07-my-learning-wishlist-certificates.md`** |
| Forum, chat | **`08-community-forum-and-chat.md`** |
| The inbox, live updates, push, deep links | **`09-notifications.md`** |
| Ad and banner slots | **`10-advertisements-and-banners.md`** |
| A question for the backend, or something nobody has verified | **`95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md`** — priority-tagged, and forwardable to the backend team on its own. |
| Driving an AI coding agent through the build | **`99-AI-BUILD-PROMPT.md`** — the master prompt plus one prompt per milestone. |

### A suggested build order

> **Two chapters own a milestone plan and they are deliberately different. This
> is a summary of neither — read the owner before you plan a sprint.**
>
> - **`90-WEB-BUILD-SPEC.md` (The Web Build Spec) §15 is the delivery plan**:
>   seven milestones **M0–M6**, each with a demoable outcome. It is the
>   authoritative version and the numbering below follows it.
> - **`99-AI-BUILD-PROMPT.md` (The AI Build Prompt) uses its own M0–M7**, which
>   **re-orders `90` §15 in one place on purpose: auth (its M1) comes before the
>   public catalogue (its M2)**, and it splits `90`'s M6 into a community
>   milestone and a hardening milestone. `99` carries a mapping table from its
>   numbers to `90`'s. **The M-numbers are not interchangeable between the two
>   chapters** — always say which plan you mean.

Following `90` §15. Each milestone is shippable and depends only on the ones
before it.

| Milestone (`90` §15) | Contents | Chapters |
|---|---|---|
| **M0 — Foundations** | HTTP client + BFF session proxy, envelope + the nine-variant `Failure` handling, `Result`, the tolerant list parsers, the formatters with their unit tests, the router with its guard, the design tokens and the base component set. Nothing user-facing. | 01, 12, 11, 90 §1–§4 |
| **M1 — Public catalogue** | Landing page, Explore, Search, category pages, course detail, reviews (read), instructor pages, banners and ad slots. All anonymous-safe, all server-rendered, all indexable. **This is the SEO surface — ship it early so it can start being crawled.** | 03, 04, 10, 12 §29, 90 §8 |
| **M2 — Accounts** | Sign-up + OTP, sign-in, password reset, guest → signed-in transitions, profile, preferences, the wishlist store. | 02, 07, 90 §3 |
| **M3 — SELLING** | `/checkout/:courseId`: manual bank-QR end to end, including `409` recovery, proof upload, the "under review" state and rejection-with-retry. Free enrolment. Orders list + detail. **The project's reason for existing — do not let it slip behind the classroom.** | 05, 90 §5 |
| **M4 — The learner's own surfaces** | My Learning, module feed, day strip, class hero, slot cards, module content tabs, assignments, progress, bundle unlock (which routes back into M3's checkout), certificates **if** the backend confirms them. | 06, 07 |
| **M5 — Notifications, live updates, refunds** | The notification inbox, filters, read state, SSE, preferences, deep links, Web Push — and the refund request flow. | 09, 05 §13, 90 §6 |
| **M6 — Community, polish, hardening** | Forum, chat, legal pages, help, share URLs, sitemap/robots, structured data, 404/500, association files, accessibility, performance, CSP, the contract and E2E suites. | 08, 12 §29, 90 §10–§14 |

### Before M3 starts, settle these with the backend

None of them block M0–M2, and **none of them block manual QR**, which needs no
backend changes at all. They are the questions worth having answered.

The complete, priority-tagged list — every gap, every `UNVERIFIED` item, and a
`curl` probe for each — is `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` (Backend
Requests & Open Questions), which is written to be forwarded to the backend team
on its own. The seven below are the subset worth raising in the kickoff call.

| Question | Why | Chapter |
|---|---|---|
| Is the session a **bearer token** or a **cookie** for a browser client? The app uses `Authorization: Bearer` from the `set-auth-token` header; `docs/payment_api.md` describes a session cookie. Both appear supported server-side. | Decides the whole auth transport, CORS config and CSRF story. A cookie on a shared parent domain is the recommended web design. | 01 §3, 12 §29.6 |
| Does `GET /transactions?status=pending` reliably return the row needed for `409` recovery? (`docs/student_api.md` documents `/transactions/my`; the app calls `/transactions`.) | `409` recovery is the **main** manual-checkout path. | 05 §10–§11 |
| Does `/transactions` honour `page` and `limit`? | The app sends neither and is stuck at 10 rows. | 05 §11 |
| Is `GET /settings/payment-qr` auth-required or public? | Marked `UNVERIFIED`. | 01 §11.9 |
| Can `bundleIds` carry more than one id? | The app always sends exactly one. | 05 §9 |
| The type→category membership behind `?category=` on notifications. | The client cannot evaluate a category filter locally, which breaks the SSE splice. | 09 §7 |
| Can `GET /courses/:id/preview` carry `myReview`? Can `GET /instructors/:id` carry `id`, `name` and `image`? | Each removes a workaround the web would otherwise have to reproduce. | 04, 03 §14 |

---

## 8. Conventions used across this brief

### The chapters are peers

There are **twelve domain chapters** (`01`–`12`) plus this one, and then three
chapters that are not domain chapters at all: `90-WEB-BUILD-SPEC.md` (the
engineering plan), `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` (the backend
hand-off list) and `99-AI-BUILD-PROMPT.md` (prompts for an AI coding agent).
Among the twelve, **none is a parent of another.**
Each restates what it needs so it can be read alone, and cross-references
siblings by **filename and title together** — e.g. "see
`05-enrollment-payments-transactions-refunds.md` (Enrolment & Payments)" — so the
reference resolves whether you are reading the files or the merged brief.

Every cross-reference in the set was checked against this table and resolves.
If you still meet a filename that is not in it, **match by domain title** — a
handful of chapters were originally drafted against an earlier numbering, and the
titles never moved.

| File | Title | Domain |
|---|---|---|
| `00-START-HERE.md` | Start Here | this chapter: product, glossary, entities, features, routes, reading order |
| `01-architecture-and-api-foundation.md` | Architecture & API Foundation | transport, auth headers, envelopes, failures, DI, **master endpoint index** |
| `02-auth-and-account.md` | Auth, Session & Account | sign-up/in, OTP, social, session, profile, preferences, deletion |
| `03-catalog-home-explore-search.md` | Catalog | Home, Explore, Search, categories, banners, instructors, **`CourseModel`** |
| `04-course-detail-and-curriculum.md` | Course Detail & Curriculum | the detail page, curriculum, reviews, announcements, resources |
| `05-enrollment-payments-transactions-refunds.md` | Enrolment & Payments | intent, **manual QR checkout**, transactions, refunds, eSewa reference |
| `06-classroom-learn-modules-quizzes.md` | The Classroom | modules, day strip, assignments, attendance, progress, what is unimplemented |
| `07-my-learning-wishlist-certificates.md` | My Learning, Wishlist & Certificates | enrolments, wishlist, certificates |
| `08-community-forum-and-chat.md` | Community | forum threads/posts/votes/reports, course chat |
| `09-notifications.md` | Notifications | list, filters, preferences, SSE, push, deep links |
| `10-advertisements-and-banners.md` | Advertisements & Banners | ad inventory, placements, link-URL repair |
| `11-design-system-and-components.md` | Design System | colour, type, spacing, components, motion, copy |
| `12-app-shell-navigation-and-global-behaviour.md` | App Shell & Navigation | routes, guards, bottom nav, shell, global feedback, web-only recommendations |
| `90-WEB-BUILD-SPEC.md` | The Web Build Spec | **the engineering plan**: stack, project tree, the BFF session proxy, the data layer, the checkout build, responsive translation of the 375px design, rendering/SEO, a11y, uploads, i18n, env config, the test plan, performance/security/deployment, the phased delivery plan (§15) |
| `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` | Backend Requests & Open Questions | **the hand-off list, forwardable on its own**: every backend gap, `UNVERIFIED` item and "ask the backend" request from the twelve domain chapters, priority-tagged P0/P1/P2, plus the `curl` probes that would settle them. Contains no new design. |
| `99-AI-BUILD-PROMPT.md` | The AI Build Prompt | **not documentation**: the master prompt plus eight milestone prompts (M0–M7) to paste into an AI coding agent, each naming the chapters to read and an acceptance checklist, with guardrails and a self-audit prompt |

### Provenance, and what "verified" means

Every chapter is derived from the Flutter app's source and the backend's own
docs. **File paths appear only in parentheses as provenance** — you do not have
the repository and you never need it. Every field name, wire value, copy string,
number, duration and rule is restated in full.

### The two labels that matter most

The brief mixes two kinds of statement, and an implementer (human or AI) must
never confuse them, because **both will get built**:

| Label | Means | How it appears |
|---|---|---|
| unlabelled prose | **Documented app behaviour.** Read from the code. Build it as written. | plain text and tables |
| **`UNVERIFIED`** | The repository does not answer this. It is *not* a guess and *not* a recommendation — it is a **question for the backend**, and building on it is a risk you are taking knowingly. Each chapter also collects its own in a trailing "UNVERIFIED items" section. | inline as `UNVERIFIED`, and as a dedicated section |
| **Recommendation** | **Not app behaviour.** A proposal for the website, where the app has nothing to copy or where copying it would be wrong. Chapters mark these as **Recommendation**, **(recommendation)**, **web-only**, or with a blockquote banner at the top of the section (as `12` §29 does: *"Everything in this section is a recommendation for the website, not a description of the app."*). | bold label, `★`, or a section banner |

When you cannot tell which you are reading: if the sentence describes a screen,
a field, a string or a number, it is app behaviour. If it describes SEO,
cookies, a landing page, pagination the app lacks, or anything about crawlers,
it is a recommendation.

### Item ids are chapter-local

Several chapters number their items — endpoint catalogues, blocker lists,
open-question registers. **Those ids are local to the chapter that defines
them, and the letters are reused across chapters.** In the merged brief a bare
`B4` or `C5` is ambiguous, so **always cite an id with its chapter**
("`95` B4", "`08` C5").

| Series | Owner | What it numbers |
|---|---|---|
| `F1`–`F15` | `08-community-forum-and-chat.md` §6 | the forum endpoints |
| `C1`–`C9` | `08-community-forum-and-chat.md` §22 | the **chat** endpoints |
| `W1`–`W18` | `90-WEB-BUILD-SPEC.md` §17 | blockers phrased against the engineering plan |
| `B1`–`B9` | `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` §1 | blockers for the website |
| `C1`–`C6` | `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` §1 | in-scope checkout confirmations — **a different `C` from `08`'s** |
| `E…` `S…` `D…` `U…` | `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` §§2–6 | missing endpoints · doc-vs-code splits · documentation debt · unverified assumptions |
| `M0`–`M6` | `90-WEB-BUILD-SPEC.md` §15 and §7 above | delivery milestones |
| `M0`–`M7` | `99-AI-BUILD-PROMPT.md` | the **prompt** milestones, which re-order `90` §15 — see §7 above |
| `P0` / `P1` / `P2` | `95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` | priority, and the same scale wherever else it appears |

`95-BACKEND-REQUESTS-AND-OPEN-QUESTIONS.md` is the **consolidated owner of every
backend ask** in the brief: it collects the domain chapters' gaps and
`UNVERIFIED` items and `90` §17's blockers into one priority-tagged list with a
`curl` probe per item, and it is written to be forwarded to the backend team on
its own.

### Other conventions

- **Endpoint tables** are laid out `Method | Path | Auth | Query/body | Notes`.
  The **Auth** column reads `public` (no token needed), `optional` (a token
  personalises the response), `bearer` (401 without one), or `enrolled` (403 for a
  signed-in non-enrolled caller).
- **"Traps checklist — do not 'fix' these"** appears near the end of most
  chapters. Every item there is a **workaround for real server behaviour**, and a
  build that tidies it up reintroduces the bug named alongside. Read these
  sections; they are the most expensive knowledge in the brief.
- **"Backend gaps"** sections list fields and endpoints the backend should add.
  They are the ask-list, not the build-list.
- **Copy strings** are reproduced verbatim, in bold or `code`. Use them exactly —
  several are pinned by tests, and one (the iOS purchase-unavailable message) is a
  compliance constraint whose *absence* of certain words is the point.
- Tables are preferred over prose for anything that is an inventory. Where a
  chapter already owns a big table, siblings point at it rather than copying it.
