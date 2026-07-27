# Student API — Mobile App

REST API reference for the **Linking Dreams** Flutter mobile app. These are the
student-facing endpoints served by the NestJS backend. Admin/instructor routes
(`/admin/*`, `/instructor/*`) are documented separately and are **not** used by
the mobile app.

> Saved here for reference while building out features — see
> `lib/config/env/app_config.dart` for where the base URL is configured in the
> app (`AppConfig.baseUrl`), and `lib/core/network/api_endpoints.dart` for the
> relative paths actually wired up so far.

- **Base URL:** `https://linking-dreams-backend.onrender.com` (dev: `http://localhost:3000`)
- **Content type:** `application/json` unless a `multipart/form-data` upload is noted.
- **Auth:** Better Auth — bearer token in an `Authorization` header (see below).

---

## 1. Authentication

Auth is handled by [Better Auth](https://www.better-auth.com/) and mounted under
**`/api/auth/*`**. The mobile app uses the Expo/Bearer flow: sign in, capture the
returned session token, and send it as a bearer token on every subsequent request.

### Auth headers

```
Authorization: Bearer <session-token>
```

The token is returned in the `set-auth-token` response header (and body) of the
sign-in / sign-up calls. Store it securely and attach it to all protected
requests. Nepali (`ne`) and English (`en`) error messages are supported via the
`i18n` plugin.

### Common auth endpoints

| Method | Path | Purpose |
|--------|------|---------|
| `POST` | `/api/auth/sign-up/email` | Register with email + password |
| `POST` | `/api/auth/sign-in/email` | Sign in with email + password |
| `POST` | `/api/auth/sign-in/social` | Social login (Google, Facebook, Apple) |
| `POST` | `/api/auth/sign-out` | Sign out / revoke session |
| `GET`  | `/api/auth/get-session` | Current session + user |
| `POST` | `/api/auth/forget-password` | Send password-reset email |
| `POST` | `/api/auth/reset-password` | Complete password reset |
| `POST` | `/api/auth/send-verification-email` | Resend email verification |

**Sign-up body** (custom fields are supported):

```json
{
  "email": "student@example.com",
  "password": "••••••••",
  "name": "Asha Sharma",
  "accountType": "student",
  "phoneNumber": "+9779800000000",
  "bio": "Aspiring developer"
}
```

> `accountType` defaults to a normal student. Passing `"instructor"` auto-creates
> an instructor organization — the mobile app should always send `"student"` (or
> omit it).

For the full Better Auth surface (passkeys, social providers, session
management), see `docs/permissions/better-auth.md`.

> **All endpoints below require authentication** unless explicitly marked
> _Public_. A missing/invalid token returns `401 Unauthorized`.

---

## 2. Conventions

### Pagination

List endpoints accept `page` (default `1`, min `1`) and `limit` (default `10`,
max `100`) query params and return:

```json
{
  "data": [ /* items */ ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

`hasMore` is `true` when more pages exist. Request `page + 1` to continue.

### Errors

Errors use standard HTTP status codes with a JSON body:

```json
{
  "statusCode": 404,
  "message": "Course not found",
  "error": "Not Found"
}
```

| Status | Meaning |
|--------|---------|
| `400` | Validation failed / bad input |
| `401` | Missing or invalid session token |
| `403` | Authenticated but not allowed (e.g. not enrolled) |
| `404` | Resource not found |
| `409` | Conflict (e.g. duplicate enrollment / review) |
| `429` | Rate limited (throttled endpoints) |

Request bodies are validated strictly — unknown fields are rejected.

---

## 3. Profile & Preferences

Base: `/students`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/students/me` | Get the signed-in student's profile |
| `PATCH`| `/students/me` | Update profile |
| `GET`  | `/students/me/preferences` | Get preferred category IDs |
| `PUT`  | `/students/me/preferences` | Replace preferred category IDs |

**`PATCH /students/me`**

```json
{
  "phoneNumber": "+9779800000000",   // optional, ≤ 32 chars
  "bio": "Learning Flutter"           // optional, ≤ 1000 chars
}
```

**`PUT /students/me/preferences`** — drives course recommendations.

```json
{ "categoryIds": [1, 4, 7] }          // non-empty array of category IDs
```

---

## 4. Home Screen

### Banners

Base: `/banners`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/banners` | List active banners |
| `GET`  | `/banners/:id` | Single banner |

Query params for `GET /banners`: `search`, `category`, plus pagination.

### Categories

Base: `/categories`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/categories` | List all categories |
| `GET`  | `/categories/:id` | Single category |

> Create/update/delete on categories exist but require platform-admin
> permissions and are not available to students.

---

## 5. Courses

Base: `/courses`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses` | Browse / search published courses (paginated) |
| `GET`  | `/courses/recommended` | Personalized recommendations |
| `GET`  | `/courses/:id` | Course detail |
| `GET`  | `/courses/:id/sections` | Sections in a course |
| `GET`  | `/courses/:id/reviews` | Reviews for a course |
| `GET`  | `/courses/:id/announcements` | Announcements for a course |
| `GET`  | `/courses/:id/resources` | Downloadable resources (enrolled students) |

### `GET /courses` — filters

| Param | Type | Notes |
|-------|------|-------|
| `search` | string | Full-text search on title/description |
| `categoryId` | number | Filter by category |
| `isFeatured` | boolean | Only featured courses |
| `level` | `beginner` \| `intermediate` \| `advanced` | |
| `type` | `online` \| `offline` \| `private` | |
| `sortBy` | `newest` \| `popular` \| `trending` | |
| `minPrice` / `maxPrice` | number | Price range |
| `minRating` | number (0–5) | Minimum average rating |
| `page` / `limit` | number | Pagination |

Each course item includes aggregate fields such as `sectionsCount` and
`avgRating` (nullable when unrated).

**Response** (`200 OK`) — paginated list:

```json
{
  "data": [
    {
      "id": 42,
      "slug": "flutter-from-scratch",
      "title": "Flutter From Scratch",
      "description": "Build cross-platform apps with Flutter and Dart.",
      "isFree": false,
      "level": "beginner",
      "type": "online",
      "price": "1500.00",
      "isFeatured": true,
      "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
      "discountedPrice": "999.00",
      "promotionalVideo": "https://res.cloudinary.com/.../promo.mp4",
      "createdAt": "2026-05-12T09:30:00.000Z",
      "category": {
        "id": 4,
        "slug": "mobile-development",
        "title": "Mobile Development",
        "description": "iOS, Android and cross-platform courses."
      },
      "teacher": { "id": "usr_abc123", "name": "Ram Karki" },
      "sectionsCount": 8,
      "avgRating": 4.6
    }
  ],
  "page": 1,
  "limit": 10,
  "hasMore": true
}
```

> Notes: `price` / `discountedPrice` are decimal **strings** (or `null` for free
> courses); `avgRating` is a number or `null` when the course has no ratings;
> `level` ∈ `beginner|intermediate|advanced`; `type` ∈ `online|offline|private`.

### `GET /courses/recommended`

Returns up to 10 courses tailored to the student's category preferences and
prior enrollments, excluding already-enrolled courses. Falls back to
newest/featured for brand-new accounts.

**Response** (`200 OK`) — a plain array (not paginated). Each item has the same
course fields as a list item above, minus `sectionsCount` / `avgRating`:

```json
[
  {
    "id": 51,
    "slug": "advanced-dart",
    "title": "Advanced Dart",
    "description": "Isolates, generics, and metaprogramming in Dart.",
    "isFree": true,
    "level": "advanced",
    "type": "online",
    "price": null,
    "isFeatured": false,
    "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
    "discountedPrice": null,
    "promotionalVideo": null,
    "createdAt": "2026-06-01T12:00:00.000Z",
    "category": {
      "id": 4,
      "slug": "mobile-development",
      "title": "Mobile Development",
      "description": "iOS, Android and cross-platform courses."
    },
    "teacher": { "id": "usr_abc123", "name": "Ram Karki" }
  }
]
```

### `GET /courses/:id`

**Response** (`200 OK`) — full course with its category, teacher, and published
sections. Returns `404` if the course doesn't exist or isn't published.

```json
{
  "id": 42,
  "slug": "flutter-from-scratch",
  "title": "Flutter From Scratch",
  "description": "Build cross-platform apps with Flutter and Dart.",
  "isFree": false,
  "level": "beginner",
  "type": "online",
  "price": "1500.00",
  "isFeatured": true,
  "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
  "discountedPrice": "999.00",
  "promotionalVideo": "https://res.cloudinary.com/.../promo.mp4",
  "createdAt": "2026-05-12T09:30:00.000Z",
  "category": {
    "id": 4,
    "slug": "mobile-development",
    "title": "Mobile Development",
    "description": "iOS, Android and cross-platform courses."
  },
  "teacher": { "id": "usr_abc123", "name": "Ram Karki" },
  "sections": [
    { "id": 3, "slug": "getting-started", "title": "Getting Started" },
    { "id": 4, "slug": "widgets-101", "title": "Widgets 101" }
  ]
}
```

### Sections & Lessons

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:courseId/sections` | List sections (`search` + pagination) |
| `GET`  | `/courses/:courseId/sections/:id` | Section detail |
| `GET`  | `/sections/:sectionId/lessons` | List lessons in a section (`search` + pagination) |
| `GET`  | `/sections/:sectionId/lessons/:id` | Lesson detail |

Lesson detail is **access-gated**: full content (e.g. video URLs) is returned
only for enrolled students or free/preview lessons; otherwise a locked/preview
representation is returned.

### Resources

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:id/resources` | Resources for a course (enrolled students) |
| `GET`  | `/resources/:id` | Single resource |

---

## 6. Enrollments & Payments

Base: `/enrollments`

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/enrollments/intent` | Dynamic "Enroll now" — free join, partial pay, or full pay |
| `GET`  | `/enrollments/history` | My enrollments (paginated) |
| `GET`  | `/enrollments/course/:courseId` | My enrollment status for a course |
| `GET`  | `/enrollments/:id` | Single enrollment |
| `PATCH`| `/enrollments/:id` | Update enrollment status |

### `POST /enrollments/intent` — dynamic enroll

One endpoint drives all three tiers. The tier is chosen by `mode` + `sectionIds`:

```json
{
  "courseId": 42,
  "mode": "full",                // "free" | "full" (default "full"); ignored for wholly-free courses
  "sectionIds": [3, 4],          // optional — buy specific sections only (partial payment)
  "couponCode": "WELCOME10",      // optional — full/partial purchases only
  "image": "https://...",         // optional — payment proof image URL
  "remarks": "Paid via eSewa"     // optional
}
```

| Request | Result |
|---------|--------|
| Wholly-free course (any `mode`) | Immediate **full** enrollment |
| Paid course, `mode: "free"` | Immediate **free-tier** enrollment — unlocks the course's free sections only, no payment |
| Paid course, `sectionIds: [...]` | **Partial** purchase → `pending` transaction for those sections |
| Paid course, `mode: "full"` / omitted | **Full** purchase → `pending` transaction for the whole course |

**Immediate (free-tier or free course) →** the enrollment is returned:

```json
{ "enrollment": { "accessType": "free", "...": "..." }, "status": "active", "isFree": true }
```

**Paid (partial or full) →** a `pending` transaction is created (awaiting payment
verification):

```json
{ "transaction": { "...": "..." }, "status": "pending", "isFree": false }
```

Notes:
- A free-tier member can later upgrade: sending a full or partial purchase for the
  same course is allowed and, on approval, **upgrades the same enrollment** to full
  access (`accessType: "full"`).
- A second intent is blocked (`409`) if you already have full access, a matching
  free-tier row (`mode: "free"`), or a pending transaction for the course.
- `couponCode` / `sectionIds` are rejected on free-tier and wholly-free courses.
- For paid tiers, upload payment proof via the transactions receipt endpoint
  (section 7).

### Content access model

"Enroll now" is **freemium** — access is resolved consistently across all student
read endpoints (lessons, resources, quizzes, progress, Q&A, attendance):

| Tier | Grants | Backing record |
|------|--------|----------------|
| **Free enroll** (`mode: "free"`) | Free sections + preview lessons + progress on them + "My Learning" | `enrollments` row, `accessType: "free"` |
| **Partial** (`sectionIds`) | Only the purchased sections' lessons | `sectionEnrollments` rows + a `partial` course-membership `enrollments` row |
| **Full** (`mode: "full"` / free course) | The entire course — all sections, lessons, resources, quizzes | `enrollments` row, `accessType: "full"` |
| **Trial / preview** (no enrollment) | Lessons flagged `isFreePreview`, any lesson in an `isFree` section, resources flagged `isFree` | none needed |

- Access is granted while the enrollment status is **`active`** or **`completed`**;
  `cancelled` and `refunded` do **not** grant access.
- Lesson **list** and **detail** withhold `videoUrl` / `content` for lessons the
  caller can't access; unpurchased paid resources return `403`.
- Course-level **quizzes** and non-free **resources** require **full** access — a
  free-tier or section-only purchase unlocks section lessons but not course-wide
  extras.
- **Completion & certificates** are earned by **full-access** students only. Free
  and section-only members track progress on their lessons but don't complete the
  course or receive a certificate until they buy full access.

**`PATCH /enrollments/:id`** — `status` ∈ `active | completed | cancelled | refunded`.
Students may only cancel their own active enrollment; only a full-access enrollment
can be marked `completed`.

### Transactions

Base: `/transactions`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/transactions/my` | My transactions (paginated; `status` filter) |
| `GET`  | `/transactions/:id` | Single transaction |
| `GET`  | `/transactions/:id/invoice` | Download invoice PDF (`application/pdf`) |
| `POST` | `/transactions/:id/receipt` | Upload payment receipt (multipart) — throttled |
| `GET`  | `/transactions/:id/receipt` | Get signed receipt URL |

`GET /transactions/my` query: `status` ∈ `pending | completed | failed | refunded`, plus pagination.

**`POST /transactions/:id/receipt`** — `multipart/form-data` with a single
`file` field. Rate limited to **5 requests / minute**. Returns:

```json
{ "publicId": "transaction-receipts/abc", "url": "https://res.cloudinary.com/..." }
```

**`GET /transactions/:id/receipt`** returns a time-limited signed URL:

```json
{ "url": "https://res.cloudinary.com/...", "expiresAt": 1751520000 }
```

### Refunds

Base: `/refunds`

| Method | Path | Description |
|--------|------|-------------|
| `POST` | `/refunds` | Request a refund for one of your completed transactions |

```json
{ "transactionId": 128, "reason": "Enrolled by mistake" }   // reason ≥ 3 chars
```

Approval is handled by admins/instructors — the app only submits the request.

---

## 7. Learning

### Progress

| Method | Path | Description |
|--------|------|-------------|
| `PUT`  | `/lessons/:lessonId/progress` | Record watch progress / completion |
| `GET`  | `/courses/:courseId/progress` | My progress across a course |

**`PUT /lessons/:lessonId/progress`**

```json
{
  "watchedSeconds": 320,   // optional, ≥ 0
  "isCompleted": true       // optional
}
```

### Quizzes

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:courseId/quizzes` | Quizzes for a course |
| `GET`  | `/quizzes/:id` | Quiz detail (questions & options) |
| `POST` | `/quizzes/:id/attempts` | Submit an attempt |
| `GET`  | `/quizzes/:id/attempts` | My attempts for a quiz |

**`POST /quizzes/:id/attempts`**

```json
{
  "answers": [
    { "questionId": 10, "optionId": 41 },
    { "questionId": 11, "optionId": 45 }
  ]
}
```

Returns the graded result (score, pass/fail against the quiz's passing score).
Passing may trigger a `quiz_passed` notification and count toward certificate
eligibility.

> Quiz create/update/delete endpoints exist on the same paths but are
> instructor/admin-only.

### Q&A

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:courseId/questions` | List questions on a course |
| `POST` | `/courses/:courseId/questions` | Ask a question |
| `GET`  | `/questions/:id` | Question detail with answers |
| `PATCH`| `/questions/:id` | Edit your question |
| `DELETE`| `/questions/:id` | Delete your question |
| `POST` | `/questions/:id/answers` | Answer a question |
| `PATCH`| `/answers/:id` | Edit your answer |
| `DELETE`| `/answers/:id` | Delete your answer |

**`POST /courses/:courseId/questions`**

```json
{
  "title": "How do I run migrations?",   // ≤ 255 chars
  "body": "I'm stuck on step 3...",       // required
  "lessonId": 88                           // optional — pin to a lesson
}
```

**`POST /questions/:id/answers`** → `{ "body": "Run npm run db:migrate" }`

Students may only edit/delete their own questions and answers.

### Attendance (offline / private courses)

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:courseId/sessions` | List class sessions (paginated) |
| `GET`  | `/sessions/:id` | Session detail |
| `GET`  | `/courses/:courseId/attendance/me` | My attendance summary for a course |

> Creating sessions and marking the roster are instructor/admin actions; the
> student app is read-only here plus its own attendance view.

### Certificates

Base: `/certificates`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/certificates` | My earned certificates |
| `GET`  | `/certificates/verify/:uid` | _Public_ — verify a certificate by UID |

The `verify` endpoint requires **no authentication** — anyone with the
certificate UID can confirm authenticity (useful for sharing/employers).

---

## 8. Reviews

Base: `/courses/:courseId/reviews`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/courses/:courseId/reviews` | List reviews (filter by `rating`, pagination) |
| `POST` | `/courses/:courseId/reviews` | Post a review |
| `GET`  | `/courses/:courseId/reviews/:id` | Single review |
| `PATCH`| `/courses/:courseId/reviews/:id` | Edit your review |
| `DELETE`| `/courses/:courseId/reviews/:id` | Delete your review |

**`POST /courses/:courseId/reviews`**

```json
{
  "rating": 5,                       // required, 1–5
  "comment": "Excellent course!"      // optional
}
```

Typically only enrolled students may review, and a student may leave one review
per course (a duplicate returns `409`).

---

## 9. Wishlists

Base: `/wishlists`

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/wishlists` | My wishlist (paginated) |
| `POST` | `/wishlists` | Add a course to the wishlist |
| `DELETE`| `/wishlists/:id` | Remove a wishlist entry |

**`POST /wishlists`** → `{ "courseId": 42 }`

---

## 10. Notifications

Base: `/notifications` — all endpoints require authentication.

| Method | Path | Description |
|--------|------|-------------|
| `GET`  | `/notifications` | My notifications (filter by `type`, `isRead`; paginated) |
| `GET`  | `/notifications/unread` | Unread count |
| `GET`  | `/notifications/:id` | Single notification |
| `PATCH`| `/notifications/:id/read` | Mark one as read |
| `PATCH`| `/notifications/read-all` | Mark all as read |
| `GET`  | `/notifications/stream` | **SSE** live stream of new notifications |
| `GET`  | `/notifications/preferences` | Get notification preferences |
| `PATCH`| `/notifications/preferences` | Update notification preferences |
| `POST` | `/notifications/device-tokens` | Register a device for push |
| `DELETE`| `/notifications/device-tokens/:token` | Unregister a device |

### Notification types

`announcement`, `review`, `enrollment`, `course_published`,
`course_unpublished`, `course_completed`, `transaction_initiated`,
`transaction_completed`, `welcome`, `instructor_application`,
`instructor_approved`, `certificate_issued`, `quiz_passed`, `qa_question`,
`qa_answer`.

### `GET /notifications/stream` (Server-Sent Events)

Open an `EventSource`/SSE connection to receive notifications in real time for
the signed-in user. Each message is a JSON notification payload.

### Push registration

**`POST /notifications/device-tokens`**

```json
{
  "token": "<fcm-or-apns-token>",
  "platform": "android"            // "ios" | "android" | "web"
}
```

### Preferences

**`PATCH /notifications/preferences`** (all optional booleans)

```json
{
  "pushEnabled": true,
  "courseUpdates": true,
  "transactionUpdates": true,
  "qaUpdates": false
}
```

---

## Appendix — Quick endpoint index

```
Auth (public)         POST   /api/auth/sign-up/email
                      POST   /api/auth/sign-in/email
                      POST   /api/auth/sign-in/social
                      GET    /api/auth/get-session

Profile               GET    /students/me
                      PATCH  /students/me
                      GET    /students/me/preferences
                      PUT    /students/me/preferences

Home                  GET    /banners
                      GET    /categories

Courses               GET    /courses
                      GET    /courses/recommended
                      GET    /courses/:id
                      GET    /courses/:id/sections
                      GET    /courses/:id/announcements
                      GET    /courses/:id/reviews
                      GET    /courses/:id/resources
                      GET    /courses/:courseId/sections/:id
                      GET    /sections/:sectionId/lessons
                      GET    /sections/:sectionId/lessons/:id
                      GET    /resources/:id

Enrollment/Payments   POST   /enrollments/intent
                      GET    /enrollments/history
                      GET    /enrollments/course/:courseId
                      GET    /enrollments/:id
                      PATCH  /enrollments/:id
                      GET    /transactions/my
                      GET    /transactions/:id
                      GET    /transactions/:id/invoice
                      POST   /transactions/:id/receipt
                      GET    /transactions/:id/receipt
                      POST   /refunds

Learning              PUT    /lessons/:lessonId/progress
                      GET    /courses/:courseId/progress
                      GET    /courses/:courseId/quizzes
                      GET    /quizzes/:id
                      POST   /quizzes/:id/attempts
                      GET    /quizzes/:id/attempts
                      GET    /courses/:courseId/questions
                      POST   /courses/:courseId/questions
                      GET    /questions/:id
                      PATCH  /questions/:id
                      DELETE /questions/:id
                      POST   /questions/:id/answers
                      PATCH  /answers/:id
                      DELETE /answers/:id
                      GET    /courses/:courseId/sessions
                      GET    /sessions/:id
                      GET    /courses/:courseId/attendance/me
                      GET    /certificates
                      GET    /certificates/verify/:uid   (public)

Reviews               GET    /courses/:courseId/reviews
                      POST   /courses/:courseId/reviews
                      PATCH  /courses/:courseId/reviews/:id
                      DELETE /courses/:courseId/reviews/:id

Wishlist              GET    /wishlists
                      POST   /wishlists
                      DELETE /wishlists/:id

Notifications         GET    /notifications
                      GET    /notifications/unread
                      PATCH  /notifications/:id/read
                      PATCH  /notifications/read-all
                      GET    /notifications/stream            (SSE)
                      GET    /notifications/preferences
                      PATCH  /notifications/preferences
                      POST   /notifications/device-tokens
                      DELETE /notifications/device-tokens/:token
```

---

## Implementation status (mobile app)

What's actually wired up in `lib/` so far, vs. still to build:

| Area | Status |
|------|--------|
| Home dashboard (banners, categories, recommended, popular courses) | ✅ `feature/home` — `GET /banners`, `GET /categories`, `GET /courses/recommended`, `GET /courses` |
| Bottom navigation (Home / My Learning / Wishlist / Profile) | ✅ `feature/navigation` — shell scaffold only, non-Home tabs are placeholders |
| Auth (sign up / sign in / session) | ❌ not started — `ApiClient`'s `tokenProvider` currently always returns `null` |
| Course detail, sections, lessons, player | ❌ not started |
| Enrollments, transactions, refunds | ❌ not started |
| My Learning, Wishlist, Profile screens | ❌ placeholders only |
| Quizzes, Q&A, attendance, certificates | ❌ not started |
| Notifications (list, preferences, push, SSE) | ✅ `feature/notification` — list + filters + paging, unread badge, mark read/read-all, preferences, FCM device tokens and the SSE feed. See `docs/notifications_mobile.md` |

Note: the doc says every endpoint below Auth requires a bearer token unless
marked _Public_. Home currently calls `/banners`, `/categories`, `/courses`,
and `/courses/recommended` without a signed-in session — if the backend
enforces auth on these, Home will surface a 401 via `AppErrorView` until sign-in
is implemented.
