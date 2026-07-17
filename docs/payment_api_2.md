# Courses & Resources API — Before vs. After Enrollment

How the **course**, **curriculum**, and **resource** surface behaves for a visitor
**before** they enrol versus a student **after** they enrol. Companion to the
enrollment model in [`docs/enrollment.md`](../enrollment.md); the full student
surface is in [`student.md`](./student.md).

- **Base URL:** `https://<your-host>` (dev: `http://localhost:3000`)
- **Auth:** Better Auth bearer token — `Authorization: Bearer <session-token>`.
  See [`auth.md`](./auth.md).

> **Design rule:** the entire pre-enrollment surface is **one endpoint** —
> `GET /courses/:id`. It returns the course, its section/lesson **outline**
> (paid lesson content withheld), the rating summary, and the published
> **reviews**. There are **no** standalone `:id/sections`, `:id/reviews` or
> `:id/resources` routes. Sections' content, resources and assignments are
> reachable **only after enrollment**, through the enrolled-only routes in §4.

---

## 1. Access tiers at a glance

Access is granted only while an enrollment's status is **`active`** or
**`completed`**. `cancelled` and `refunded` grant nothing. The single source of
truth is `StudentCourseAccessService`
(`src/common/shared/student-course-access.service.ts`).

| Tier | How you get it | Lesson content | Resources / assignments |
|------|----------------|----------------|-------------------------|
| **Anonymous** (no token) | — | preview only (via `GET /courses/:id`) | **none** — `401` (routes require auth) |
| **Signed-in, not enrolled** | logged in only | preview + any free section | free sections' resources only; everything else `403` |
| **Free-tier** (`mode: "free"`) | free join of a paid course | free sections + preview lessons | free sections' resources |
| **Partial** (`sectionIds`) | bought specific sections | the purchased sections' lessons | the purchased sections' resources |
| **Full** (`mode: "full"` / free course) | full purchase / free course | the whole course | all course & section resources |

Two checks drive gating:

- **`hasFullCourseAccess`** — a whole-course enrollment with `accessType: 'full'`.
  Free-tier does **not** satisfy this.
- **`hasSectionAccess`** — the section is `isFree`, **or** the student has
  full-course access, **or** they made a section-only (partial) purchase of it.

---

## 2. Pre-enrollment — the only public endpoints

All three are `@OptionalAuth()`: a token personalises the response but is not
required. They never expose paid lesson content, resources, or assignments.

| Method | Path | Description |
|--------|------|-------------|
| `GET` | `/courses` | Browse / search **published** courses (paginated) |
| `GET` | `/courses/recommended` | Up to 10 personalised picks (falls back to featured/newest) |
| `GET` | `/courses/:id` | **The full course preview** — metadata, curriculum outline, rating summary, reviews |

`GET /courses` filters (`search`, `categoryId`, `isFeatured`, `level`, `type`,
`sortBy`, `minPrice`/`maxPrice`, `minRating`, `page`/`limit`) and the paginated
envelope are unchanged — see [`student.md`](./student.md#5-courses).

---

## 3. `GET /courses/:id` — the whole preview in one response

Returns **published** courses only (`404` otherwise). Everything a client needs to
render a course page before enrolling is here: category, teacher, the full
section + lesson **outline**, the rating summary, and the **published reviews**.

- **Lessons are outline-only.** Each lesson carries `id`, `title`, `description`,
  `order`, `isFreePreview` — and deliberately **no `videoUrl` or `content`**.
  There is nothing paid to leak; actual lesson content is fetched post-enrollment
  from the lesson endpoints (§4).
- **`reviews`** is the full list of **published** reviews, newest-first, each with
  the reviewer's `{ id, name }`. `reviewsCount` (from the rating summary) counts
  **all** reviews, so it can exceed `reviews.length` when some are unpublished.

```jsonc
// GET /courses/42
{
  "id": 42,
  "slug": "flutter-from-scratch",
  "title": "Flutter From Scratch",
  "description": "Build cross-platform apps with Flutter and Dart.",
  "isFree": false,
  "level": "beginner",
  "type": "online",
  "price": "1500.00",
  "discountedPrice": "999.00",
  "isFeatured": true,
  "thumbnail": "https://res.cloudinary.com/.../thumb.jpg",
  "promotionalVideo": "https://res.cloudinary.com/.../promo.mp4",
  "createdAt": "2026-05-12T09:30:00.000Z",
  "category": { "id": 4, "slug": "mobile-development", "title": "Mobile Development", "description": "…" },
  "teacher": { "id": "usr_abc123", "name": "Ram Karki", "image": "https://…" },

  "sections": [
    {
      "id": 3, "title": "Getting Started", "description": "…", "order": 1, "isFree": true,
      "lessons": [
        { "id": 10, "title": "Welcome", "description": "…", "order": 1, "isFreePreview": true }
      ]
    },
    {
      "id": 4, "title": "Advanced Widgets", "description": "…", "order": 2, "isFree": false,
      "lessons": [
        { "id": 20, "title": "Custom Painters", "description": "…", "order": 1, "isFreePreview": false }
      ]
    }
  ],
  "sectionsCount": 2,

  "avgRating": 4.6,
  "reviewsCount": 128,
  "ratingBreakdown": { "1": 2, "2": 3, "3": 10, "4": 40, "5": 73 },
  "reviews": [
    {
      "id": 501, "rating": 5, "comment": "Excellent course!",
      "createdAt": "2026-06-20T10:00:00.000Z", "updatedAt": "2026-06-20T10:00:00.000Z",
      "student": { "id": "usr_xyz789", "name": "Asha Sharma" }
    }
  ]
}
```

> No `videoUrl`/`content` appears anywhere in this response, for any section —
> including free sections and preview lessons. Content is served post-enrollment.

---

## 4. After enrollment — enrolled-only content

These routes **require authentication** — a missing token is **`401`** (they are
not `@OptionalAuth()`, unlike the course routes in §2). With a token, content is
gated by enrollment: a non-enrolled caller (who otherwise only sees the §3
preview) gets **`403`**, with no `isFree` teaser subset.

### Lessons

| Method | Path | Gate |
|--------|------|------|
| `GET` | `/sections/:sectionId/lessons` | section access; locked non-preview lessons return `videoUrl`/`content` = `null` |
| `GET` | `/sections/:sectionId/lessons/:id` | section access; full content only when unlocked |

A lesson is unlocked when its section is `isFree`, the lesson is `isFreePreview`,
the caller has full-course access, or they bought that section.

### Resources & assignments

Resources carry a **scope** (`course` / `section` / `student`) and an `isFree`
flag. A resource's own `isFree` flag **no longer grants access** — reads are gated
purely by **section / full-course access**, so a signed-in but non-enrolled caller
gets `403` and paid resources can't be fetched by id before enrollment.

| Method | Path | Gate |
|--------|------|------|
| `GET` | `/sections/:sectionId/resources` | `hasSectionAccess` — else `403` |
| `GET` | `/resources/:id` | section-scope → `hasSectionAccess`; else `hasFullCourseAccess` — else `403` |
| `POST` | `/resources/:id/submissions` | any active enrollment tier (`isEnrolled`); assignment-type only |

> **Free-section exception:** `hasSectionAccess` treats an `isFree` **section** as
> accessible, so a signed-in user can read that section's resources without
> enrolling — the same way its lessons are previewable. Resources under **paid**
> sections stay locked until you buy the section or the whole course. (If you'd
> rather free-section resources also require enrollment, the check can switch from
> `hasSectionAccess` to `isEnrolled`.)

Public resource columns: `id`, `courseId`, `sectionId`, `scope`, `type`, `title`,
`url`, `description`, `metadata`, `order`, `isFree`, plus a `files` array.
`type` ∈ `text | image | video | pdf | link | assignment`.

A caller without the needed access gets:

```json
{
  "statusCode": 403,
  "message": "You must be enrolled in this course to access its resources",
  "error": "Forbidden"
}
```

**`POST /resources/:id/submissions`** (assignments) — requires **any** enrollment
tier (free-tier counts, unlike the resource *read* gate). Re-submitting overwrites
the prior submission and resets it to `submitted`.

```json
{
  "files": [{ "url": "https://res.cloudinary.com/.../answer.pdf", "name": "answer.pdf" }],
  "metadata": { "note": "Question 3 attempted" }
}
```

Both fields optional. Errors: `404` (no such resource), `400 "This resource is not
an assignment"`, `403 "You must be enrolled in this course"`.

### Reviews (write)

The public review **list** is embedded in `GET /courses/:id` (§3). Writing a review
still has its own routes and requires enrollment:

| Method | Path | Notes |
|--------|------|-------|
| `POST` | `/courses/:courseId/reviews` | Enrolled students only; one review per course (`400` on duplicate) |
| `GET` | `/courses/:courseId/reviews/:id` | Single review |
| `PATCH` | `/courses/:courseId/reviews/:id` | Edit your own |
| `DELETE` | `/courses/:courseId/reviews/:id` | Delete your own |

---

## 5. Before → after summary

| Data | Before enrollment | After enrollment |
|------|-------------------|------------------|
| Course metadata | `GET /courses/:id` | same |
| Curriculum (sections + lessons) | outline inside `GET /courses/:id`, no `videoUrl`/`content` | full content via `/sections/:sectionId/lessons(/:id)` (section access) |
| Reviews (read) | embedded in `GET /courses/:id` | same |
| Resources | `401` (no token) / `403` — not available (free-section resources excepted) | `/sections/:sectionId/resources`, `/resources/:id` (section/full access) |
| Assignments (submit) | **`403`** | `POST /resources/:id/submissions` (any tier) |
| Review (write) | `403` — must enrol | `POST /courses/:courseId/reviews` |

> Partial (section-only) purchases unlock a specific section's lessons **and**
> resources (`hasSectionAccess`) but not course-scoped resources, course-wide
> quizzes, or certificates — those need full access. See the content-access model
> in [`student.md`](./student.md#6-enrollments--payments).