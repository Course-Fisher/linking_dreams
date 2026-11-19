# Screenshots

Four **real** screenshots are captured and in this folder, taken from the release
build running on an Android 15 emulator at 1080×1920 (9:16, Play-compliant) with
a demo-mode status bar. They are not mockups.

| File | Screen | Store-ready? |
| --- | --- | --- |
| `01-home.png` | Home — categories and "Recommended for you" with real courses | Yes |
| `02-course-detail.png` | Course detail — Graphic Design Masterclass, live cohort, price, Enroll CTA | **Best one — lead with this** |
| `03-what-you-learn.png` | Course outcomes and the schedule notice | Yes |
| `04-explore.png` | Explore — top searches and category browse | Only after the test categories are removed (see below) |

Play requires a **minimum of two** phone screenshots, so you can ship with these.
Eight is the maximum and gets you more of the listing.

## Fix these before uploading

**1. Placeholder content is visible in the live catalogue.**
These are backend data problems, not app bugs, and a reviewer will see them:

- The home banner carousel shows **"Hello World 3"**. Visible in `01-home.png` if
  you scroll up. Replace the banners or the screenshot looks unfinished.
- Explore lists a **"Module Type Demo"** category and another beginning "Test P…".
  Visible in `04-explore.png`. Remove the test categories.

**2. Do not capture the Profile tab from a personal account.**
The Profile screen renders the signed-in user's real name, email address and
photo. Capturing it from your own account would publish
`alishabudhathoki69@gmail.com` on a public store listing. Use a demo account.

## Still missing — needs a populated demo account

The account used here has **no enrolments**, so these came up empty and were not
saved. They are the screenshots that actually sell the app:

- **The lecture player / Learn screen** — a lesson playing with the module list.
- **A live class in progress** — your genuine differentiator.
- **My Learning** with two or three courses in progress. It currently reads
  "No courses yet", which makes the app look broken.
- **A forum thread** with a marked answer.
- **A quiz or a certificate** — proof of the completion claim.
- **My Transactions** with a completed order.

Create a demo account, enrol it in two or three courses (at least one live cohort
with a recording), post a forum question, and complete a quiz. Then run
`./capture.sh <name>` for each screen.

## Capturing more

```sh
adb shell wm size 1080x1920   # 9:16; the emulator's native 1080x2400 is 20:9
                              # and violates Play's aspect-ratio limit
./capture.sh learn            # saves 05-learn.png, auto-incrementing
adb shell wm size reset       # when you are done
```

`capture.sh` turns on status-bar demo mode (clean 9:30 clock, full battery, no
notification clutter) and turns it off on exit.

## Rules worth not breaking

- **Never fabricate a screenshot.** Play requires them to show the real in-app
  experience; rendered mockups are a listing-deception violation and a takedown
  risk even after approval.
- Device frames are fine; obscuring the real UI is not.
- No other brand's logos, no lorem ipsum, no empty states.
