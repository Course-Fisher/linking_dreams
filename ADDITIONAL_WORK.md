# Course Fisher — Student App
## Additional Work Delivered Beyond the Agreed Scope

**Date:** 30 September 2026
**Agreed contract:** NPR 60,000 (quoted 2 July 2026, agreed at a discount on the quoted base)
**Development period:** 6 July – 29 September 2026 (12 weeks)

The features below were built and delivered but do **not** appear anywhere in the
agreed requirements document. Each is live in the app today.

---

### Summary

| # | Feature | What it does | Why it is outside the original scope | NPR |
|---|---|---|---|---|
| 1 | **Live class platform** | Day-by-day class timeline, live countdown, class status (upcoming / live / completed / cancelled), join links, per-class payment unlocking, plus instructor announcements, notes, resources and **assignments with student file submission** | The requirements describe *self-paced recorded video courses*. This is a scheduled live-class product — a different app | 11,500 |
| 2 | **Push notifications (Android + iOS)** | Notifications reach students on the lock screen even when the app is closed. Includes Firebase and Apple APNs setup, Apple certificate provisioning, Android notification channel and custom status-bar icons | The requirement is one line — "notifications" — which an in-app list satisfies. Push delivery infrastructure was not requested | 7,500 |
| 3 | **Automated test suite** | 328 automated tests (19 files, ~9,900 lines) covering payments, refunds, notifications, logins, reviews and the main screens — run before every release to catch regressions | Testing is not mentioned anywhere in the requirements | 6,000 |
| 4 | **Course chat room** | Live group chat inside each course — send, edit, delete, reply-to-message, read markers, unread counts, instructor badges | The requirement asks for a Q&A question board, which was delivered separately. A live chat room is a different feature | 5,500 |
| 5 | **Discussion forum** | Built on top of the agreed Q&A: upvoting, nested replies, "accepted answer" marking, report/moderation flow, sorting (Latest / Top / Unanswered), search and pagination | "Q&A with instructors" was delivered as agreed. The community layer above it was not requested | 5,500 |
| 6 | **Instalment payment plans** | Students can buy a course in parts, each unlocking a portion of the classes — with plan comparison, "Save Rs. X" calculation, owned and free-trial badges, and an in-course upgrade prompt | The requirement covers *how* a student pays, not a part-purchase commercial model | 4,500 |
| 7 | **Manual / QR payment with proof upload** | Student scans the QR, pays, uploads a screenshot and the phone number used; an admin approves it; the course tracks the whole review lifecycle | "Multiple payment options" means payment gateways. This is a manual reconciliation workflow — and it is currently the **only** way students can pay | 4,500 |
| 8 | **In-app advertising module** | Sponsored placements across six slots on the Home and course pages, ad detail pages, sponsored labelling and caching | Advertising appears nowhere in the requirements. It is a revenue feature for the business, not a student feature | 4,500 |
| 9 | **Live notification feed + tap-to-open routing** | New notifications appear instantly without refreshing, and tapping any of 35+ notification types opens the exact right screen — even from a fully closed app | Real-time streaming and cross-screen routing are not part of "notifications" | 3,500 |
| 10 | **eSewa SDK repair** | eSewa's official mobile SDK could not be used as published — it was rebuilt inside the project, its Android build repaired, and its iOS incompatibility diagnosed and documented | Integrating a gateway was agreed; rebuilding the vendor's broken SDK was not foreseeable | 3,500 |
| 11 | **Payment recovery + refund rules engine** | If a payment is interrupted, the app finds and resumes the pending order instead of failing. Refund eligibility is checked in-app and explains *which* rule failed rather than hiding the button | "Refund" was agreed and the basic flow is delivered as agreed. The recovery system and rules engine are additional | 3,500 |
| 12 | **Onboarding + guest browsing** | Animated first-run introduction, a one-time interest picker after signup, and full catalogue browsing **without an account** | "Option to set preferences" is a settings screen. The onboarding funnel and guest mode were not requested | 3,500 |
| 13 | **Crash reporting, app rename, signing fix** | Firebase Crashlytics for live crash monitoring; the rename from *Linking Dreams* to *Course Fisher* across both platforms and all configurations; and diagnosis of a Google Sign-In signing conflict | Crash reporting was not requested; the rename was a mid-project change requested by the client | 3,500 |
| 14 | **Backend API specification** | A written payload specification produced **for your backend team**, plus documentation of ~20 server gaps, plus app-side workarounds for server limitations | The quotation states in writing that backend/API work is **not included**. This work was still performed | 3,000 |
| | | | **Total additional work** | **NPR 70,000** |

---

### Scale of the additional work

| | |
|---|---|
| Application code written | ~51,000 lines |
| Of which implements features **not** in the requirements | ~17,300 lines (about one third) |
| Automated tests written (not requested at all) | 328 tests, ~9,900 lines |
| Agreed scope delivered | ~78% complete |

In effort terms, the work delivered outside the agreed specification is **approximately the
same size as the agreed project itself**.

---

### Notes

- Prices use the rate implied by the original quotation of 2 July 2026. The discount that
  brought that quotation to NPR 60,000 applied to the originally specified package.
- The full technical breakdown, with file-level evidence for every line above, is available
  on request.
- A small number of agreed items remain outstanding — completion certificates, three search
  filters, the trending list and Facebook login. **We propose completing all of these at no
  additional charge** as part of settling this invoice.
- Four further items are waiting on **backend endpoints that do not yet exist**: profile
  photo upload, coupon validation, mobile-number login, and offline video download. The app
  side is ready for each of these once the server supports them.

---

### Requested settlement

| | NPR |
|---|---|
| Original agreed contract | 60,000 |
| Additional work delivered beyond scope (above) | **70,000** |
| **Total** | **130,000** |

*Less any amount already paid.*
