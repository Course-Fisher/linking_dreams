# Course Fisher — Student App
## Appendix: Smaller Features Delivered Beyond the Agreed Scope

**Date:** 2 October 2026
**Companion to:** *Additional Work Delivered Beyond the Agreed Scope* (NPR 70,000)

The main document lists fourteen substantial work packages. This appendix covers
the **long tail** — smaller features that are individually modest but were never
asked for in the requirements, and which together represent several weeks of work.

None of the items below appear anywhere in the original requirements document. They
are grouped into themes rather than billed line by line, and offered as a single
rounded figure at the end.

---

### 1. Account security and recovery — NPR 3,500

The requirements ask only for "sign up / login". These were built on top:

- **Forgot password** — full reset by email code, with friendly messages for wrong, expired or over-attempted codes
- **Change password while signed in**, with the option to sign out your other devices
- **Verification code resend** with a countdown timer so students aren't left guessing
- **Unverified email recovery** — a student who signs in before verifying is taken straight to the code screen with a fresh code sent, instead of being blocked
- **"Keep me signed in"** option
- **Delete your account** permanently, from inside the app (also required by both app stores)
- **Terms and Privacy acceptance** at signup
- **Password rules shown as you type**, with a show/hide toggle
- **Automatic sign-out on other devices** when the password changes, handled cleanly so the student isn't left in a broken state

### 2. A fuller student profile — NPR 2,500

The requirements ask for "photo, bio, preferences" only:

- **Profile photo upload** from camera or gallery, with size guidance
- **Editable full name**
- **Date of birth** with a date picker
- **Academic background**
- **Address** (city / district)
- **Separate WhatsApp number**, for students whose WhatsApp differs from their phone
- **Phone number verification** by code, shown as a verified badge
- **Profile completeness prompt**, nudging students to finish their details
- **Account type badge** (full access / free tier) so a student can see what they have
- **App version** shown in the profile, so support can identify which build a student is on

### 3. Help, support and contact — NPR 3,500

Not mentioned anywhere in the requirements:

- **A dedicated Help & Support screen**
- **Frequently asked questions**, expandable, managed by you from the dashboard
- **One-tap contact** — call, WhatsApp, email and map, each opening the right app
- **Social media links**
- **A floating customer-care button** reachable from across the app
- **Contact details editable from the admin dashboard**, so support numbers can change without an app update

### 4. Sharing and word-of-mouth — NPR 1,800

- **Share a course** to WhatsApp, Messenger or anywhere else, with the course name and a link
- **Share a certificate** — "I completed [course] on Course Fisher 🎓"
- **Play Store link included** in shared messages, so a share brings new students in
- **Open any external link** safely, with a visible note when a link leaves the app

### 5. Course preview and media — NPR 2,500

The requirements ask only for a "YouTube video link/icon":

- **Preview a course before buying**, played inside the app
- **Free preview lessons** playable from the curriculum, with locked lessons clearly marked
- **Google Drive video support**, in addition to YouTube
- **Full-screen video**, with an "open in YouTube" option
- **Video thumbnails** pulled automatically with a branded play button
- **Recorded class playback** after a live class ends

### 6. Buying experience details — NPR 2,500

- **Discount coupon field** at checkout
- **Strike-through original price** and a calculated "% off" badge on every course
- **Limited-time offer banner** with a countdown
- **"Only N seats left"** nudge, and a clear sold-out state
- **"Enrollment closed"** explanation when a course has already started, instead of a dead button
- **Free courses enroll in one tap**, skipping payment entirely
- **Purchase celebration** with a confetti animation and a direct "Go to course" button
- **"Payment under review"** status shown on the course while an admin checks a manual payment

### 7. Orders, invoices and receipts — NPR 2,500

The requirements ask for "invoice and payment history":

- **Download your invoice** to the device
- **Share an invoice** straight from the app
- **Full-screen invoice and receipt viewer** with pinch-to-zoom
- **Itemised order breakdown** — list price, discount applied, amount paid
- **Admin remarks** shown to the student on their order
- **Order number and timestamps** on every transaction
- **A "view course" escape** when an order can't be found, so a payment notification never dead-ends

### 8. Loading, errors and offline behaviour — NPR 3,500

None of this is specified anywhere, and all of it is what makes an app feel finished:

- **Skeleton placeholders** that mirror the real layout while content loads, instead of spinners
- **Each section fails independently** — one part of the home page failing never blanks the whole screen
- **Retry buttons** on each failed section
- **Clear offline message** when there's no connection, rather than a silent failure
- **Friendly empty states** everywhere — no saved courses, no reviews, no notifications, no results
- **Pull-to-refresh** on every list in the app
- **Request timeouts** so the app never hangs indefinitely
- **Plain-English error messages** mapped from server responses

### 9. Reliability and data safety — NPR 3,500

Invisible when working, very visible when missing:

- **Automatic login renewal** so students aren't signed out mid-session
- **Previous account's data cleared on sign-out**, so one student can never see another's courses, wishlist or orders on a shared device
- **Optimistic actions that undo themselves** if the server rejects them — a wishlist heart or an upvote never lies about its state
- **Protection against slow responses overwriting newer ones**, so tapping quickly between categories can't show the wrong results
- **Graceful handling of unrecognised data** from the server instead of crashing — the app keeps working when the backend adds something new
- **Crash reporting** so faults are seen and fixed without waiting for a student to report them

### 10. Navigation and app-wide polish — NPR 2,500

- **Bottom tab navigation** with state preserved per tab
- **Press back twice to exit**, so the app is never closed by accident
- **Keyboard-aware forms and sheets** that don't hide the field being typed in
- **Smooth entrance and transition animations** throughout
- **Respects the phone's "reduce motion" accessibility setting**
- **Screen-reader labels** on key controls
- **Images fade in** with placeholders instead of popping
- **Consistent design system** across every screen — one set of buttons, cards, inputs and dialogs

### 11. Community conveniences — NPR 1,800

Small features inside the discussion and chat areas:

- **Search within discussions**
- **Sort by Latest / Top / Unanswered**
- **Report a post or reply**, with reasons
- **Edit or delete your own messages and replies**
- **Reply-to-message quoting** in chat
- **Who's in the room** — member count
- **Instructor badges** so students can tell staff from classmates
- **Infinite scroll** on long discussions

### 12. Notification inbox conveniences — NPR 1,800

- **Unread count badge** on the bell
- **Grouped by date** for easy scanning
- **Filter by category and type**
- **Unread-only view**
- **Mark all as read**
- **Distinct icon and colour per notification type**
- **Infinite scroll** through history

---

### Summary

| Theme | NPR |
|---|---|
| 1. Account security and recovery | 3,500 |
| 2. A fuller student profile | 2,500 |
| 3. Help, support and contact | 3,500 |
| 4. Sharing and word-of-mouth | 1,800 |
| 5. Course preview and media | 2,500 |
| 6. Buying experience details | 2,500 |
| 7. Orders, invoices and receipts | 2,500 |
| 8. Loading, errors and offline behaviour | 3,500 |
| 9. Reliability and data safety | 3,500 |
| 10. Navigation and app-wide polish | 2,500 |
| 11. Community conveniences | 1,800 |
| 12. Notification inbox conveniences | 1,800 |
| **Total** | **NPR 32,000** |

Roughly 13 developer-days, priced at the same rate as the main document
(approximately NPR 2,200 per day).

These are offered as **one rounded figure of NPR 32,000** rather than billed item
by item. Every feature listed is live in the app today and can be demonstrated.

---

### Revised overall position

| | NPR |
|---|---|
| Original agreed contract | 60,000 |
| Additional work — fourteen main packages | 70,000 |
| Additional work — smaller features (this appendix) | 32,000 |
| **Total** | **162,000** |

*Less any amount already paid.*
