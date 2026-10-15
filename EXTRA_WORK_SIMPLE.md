# Course Fisher App — Extra Work Done

**Date:** 2 October 2026
**Original agreement:** NPR 60,000

Everything below was built into the app but was **not** in the requirements list
we agreed on. All of it is working in the app today.

---

# PART 1 — The short list

## Main items

| # | What was built | NPR |
|---|---|---|


multiple revision in Learn screen layout and functionality, in UI, UX of course 
| 1 | Live class system (daily classes (day wise lock, unlock), countdown, join links, assignments, notes) | 13,000 |

| 4 | Course chat room | 6,000 |
| 5 | Discussion forum | 6,000 |
| 6 | Pay in instalments/bundles payment (day by day) | 5,000 |
| 7 | QR payment with screenshot upload | 5,000 |
| 8 | Advertisement system - in home, course-detail| 5,000 |

| 11 | Payment recovery + refund rules | 4,000 |
| | **Subtotal** | **79,500** |

## Smaller items

| # | What was built | NPR |
|---|---|---|

course video, drive integration

| 16 | Help & Support page with FAQs and contact | 3,500 |


| 21 | Invoice download  | 2,500 |
500 |
| 23 | App polish (animations, nav bar ) | 2,500 |
| 24 | Instructor profile page | 2,000 |
| 25 | Share a course to WhatsApp / Facebook with playstore and appstore link | 1,800 |
| 26 | Chat and forum extras (edit, delete, reply, report, search) | 1,800 |
| 27 | Notification inbox extras (unread count, filters, mark all read) and personalized notifications 
| | **Subtotal** | **33,900** |

## Total

| | NPR |
|---|---|
| Main items | 79,500 |
| Smaller items | 33,900 |
| **Extra work total** | **113,400** |
| *Rounded* | **110,000** |

---

# PART 2 — What each item means

## Main items

**1. Live class system — NPR 13,000**
Your requirements asked for recorded video courses, like Udemy. What we built is a
live class product instead. The app shows each class day by day, counts down to the
start time, gives a join link, and marks each class as upcoming, live now, finished
or cancelled. Inside each class the teacher can post notes, announcements, files and
assignments. Students can submit assignments with text, links and files. This is the
biggest difference between what was asked for and what was built.

**2. Push notifications — NPR 8,500**
Students get notifications on their phone screen even when the app is closed. This
works on both Android and iPhone. The iPhone side needed extra setup with Apple
(certificates and permissions) that takes time and is easy to get wrong. On Android
we also made a custom notification icon and set the alerts to show as banners so
class reminders are not missed.


**4. Course chat room — NPR 6,000**
A live group chat inside every course. Students and the teacher can talk together.
Messages can be sent, edited, deleted and replied to — like WhatsApp or Messenger.
It shows who is in the room, marks messages as read, and shows a badge on teachers so
students know who is staff.

**5. Discussion forum — NPR 6,000**
The requirement asked for a Q&A section. That was delivered. On top of it we built a
full forum: students can post questions, discussions and see announcements. They can
upvote, reply to replies, and the person who asked can mark one reply as the correct
answer. There is also search, sorting (Latest / Top / Unanswered) and a report button
for bad posts.

**6. Pay in instalments — NPR 5,000**
Students do not have to pay the whole course at once. They can buy it in parts. For
example, pay for Day 1 and start learning, while Day 2 stays locked until they pay
for it. The app shows which parts they already own, how much they save by paying in
full, and offers the right instalment when they reach a locked class.

**7. QR payment with screenshot upload — NPR 5,000**
The student scans your QR code, pays, then uploads a screenshot and the phone number
they paid from. Your admin reviews it and approves. The course shows "Payment under
review" until then. This is a full manual payment workflow — and right now it is the
only way students can pay you.

**8. Advertisement system — NPR 5,000**
A complete advertising system with six slots across the home page and course pages.
You can publish ads from your dashboard. Each ad is labelled as sponsored and has its
own page. This is a feature that earns money for your business. It was not in the
requirements anywhere.


**11. Payment recovery + refund rules — NPR 4,000**
If a payment gets interrupted — the student closes the app, the network drops — the
app finds the unfinished order and lets them continue instead of losing it. For
refunds, the app checks the rules first (payment completed, within 7 days, no request
already open) and tells the student exactly which rule failed, instead of just hiding
the button.


**13. Crash reporting, app rename, login fix — NPR 4,000**
Crash reporting tells us when the app fails on a student's phone, so problems get
fixed without waiting for complaints. We also renamed the app from Linking Dreams to
Course Fisher across both platforms — this was a change you asked for during the
project. And we solved a Google login problem caused by a conflict outside our
control.

**14. API documents for your backend team — NPR 4,000**
Your quotation says clearly that backend work is **not included**. Even so, we wrote
the specification documents your backend team needed, listing exactly what the server
must send for each notification type. We also documented around 20 gaps in the server
and built workarounds in the app for them.

---

## Smaller items

**15. Forgot password and change password — NPR 3,500**
The requirements only said "sign up / login". We added: forgot password by email code,
change password while logged in, a resend timer, help for students who did not verify
their email, "keep me signed in", and delete your account (which Apple and Google both
require).

**16. Help & Support page — NPR 3,500**
A full support page with frequently asked questions, and one-tap buttons to call,
WhatsApp, email or find you on the map. You can change all of these from your
dashboard without needing a new app release.

**17. Loading, errors and offline — NPR 3,500**
Instead of spinning circles, the app shows placeholder shapes while loading. If one
part of a page fails, only that part shows an error with a retry button — the rest of
the page still works. There are clear messages when there is no internet, friendly
empty screens, and pull-down-to-refresh on every list.

**18. Safety features — NPR 3,500**
Students are not logged out in the middle of using the app. When someone signs out,
their courses, wishlist and orders are cleared immediately — so on a shared phone the
next person never sees their data. Actions like saving a course undo themselves
automatically if the server rejects them, so the app never shows something false.

**19. Full profile — NPR 2,500**
The requirements said photo, bio and preferences. We also added: profile photo upload
from camera or gallery, editable name, date of birth, academic background, address,
and a separate WhatsApp number for students whose WhatsApp differs from their phone.

**20. Course preview video — NPR 2,500**
Students can watch a preview of the course before buying, played inside the app. Free
preview lessons can also be played from the curriculum, with locked lessons clearly
marked. Both YouTube and Google Drive videos are supported, plus full-screen viewing.

**21. Invoice download and share — NPR 2,500**
Students can download their invoice to their phone and share it. There is also a
full-screen viewer with zoom, an itemised breakdown (price, discount, amount paid),
and any remarks your admin added.

**22. Buying details — NPR 2,500**
A coupon code box at checkout. Crossed-out original prices with a "% off" badge.
Limited-time offer countdowns. "Only N seats left" warnings and a sold-out state.
Free courses enrol in one tap. And a celebration animation after a successful
purchase.

**23. App polish — NPR 2,500**
Smooth animations throughout. Press back twice to exit so the app is never closed by
accident. Forms and payment sheets move up so the keyboard never hides what you are
typing. Images fade in instead of jumping. The app also respects the phone's
accessibility settings.

**24. Instructor profile page — NPR 2,000**
A full page for each teacher showing their photo, headline, biography, rating,
student numbers, qualifications, work experience, previous companies and all the
courses they teach. Students can open it from the course page.

**25. Share a course — NPR 1,800**
Students can share any course to WhatsApp, Messenger, or anywhere else, with the
course name and a link. The message also includes your Play Store link, so every
share can bring in a new student. Certificates can be shared the same way.

**26. Chat and forum extras — NPR 1,800**
Edit and delete your own messages and replies, like WhatsApp or Messenger. Quote and
reply to a specific message. Search inside discussions. Report bad posts. See how
many people are in the room. Endless scrolling through long conversations.

**27. Notification inbox extras — NPR 1,800**
An unread count badge on the bell. Notifications grouped by date. Filter by type.
Show unread only. Mark all as read in one tap. A different icon and colour for each
kind of notification.

---

# Final summary

| | NPR |
|---|---|
| Original agreed contract | 60,000 |
| Extra work (items 1–27 above) | **110,000** |
| **Total** | **170,000** |

*Less any amount already paid.*

**Note:** The prices above use the same daily rate as your original quotation. No
higher rate has been applied. Every item listed is working in the app now and can be
shown to you on a phone.
