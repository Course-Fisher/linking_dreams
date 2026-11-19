# Play Store submission package — Course Fisher

Everything I could produce truthfully, in one folder. Generated from an audit of
the actual source, not from a template.

```
store/play/
├── BLOCKERS.md                        ← READ FIRST: 6 things between you and approval
├── listing/
│   ├── app-name.txt                   13 / 30 chars
│   ├── short-description.txt          72 / 80 chars
│   ├── full-description.txt         2473 / 4000 chars
│   ├── release-notes-en-US.txt       310 / 500 chars
│   └── categorization.md              category, tags, console fields
├── graphics/
│   ├── icon-512.png                   512×512, no alpha — from your app icon
│   └── feature-graphic-1024x500.png   1024×500, no alpha — from your brand logo
├── screenshots/
│   ├── 01-home.png .. 04-explore.png  REAL captures, 1080x1920, Play-compliant
│   ├── README.md                      what is captured, what is still missing
│   └── capture.sh                     captures more from a device
├── data-safety.md                     every row cited to source
├── content-rating.md                  IARC answers
└── privacy-policy.md                  draft — must be hosted at a public URL
```

## Ready to paste into Play Console

Listing text, categorization, both graphics, the Data safety answers and the
content rating answers. All character counts are within Play's limits.

## Needs work from you

| What | Why I could not do it |
| --- | --- |
| **4 more screenshots** | Four are captured and usable. The rest (lecture player, live class, My Learning, forum, certificate) need a demo account with real enrolments — the account used had none. |
| **Account deletion** | Needs a backend endpoint and a hosted web form. Play requires both. |
| **Hosting the privacy policy** | Needs a public URL and your legal entity details. |
| **Payments decision** | A business call about Play Billing vs eSewa. |
| **SHA-1 registration** | Needs your keystore and Play Console access. |

## Verifying the graphics

```sh
sips -g pixelWidth -g pixelHeight -g hasAlpha store/play/graphics/*.png
```

Both are flattened RGB — Play rejects feature graphics with an alpha channel.

## A note on the description

**It was rewritten after running the app.** The first draft described a
language-learning app, because the onboarding screens hardcoded in
`onboarding_screen.dart` say "Speak the world's languages" and "From French to
Mandarin". The live catalogue is nothing of the sort — it is Artificial
Intelligence, Data Science, Graphic Design, Design and Animation and full-stack
web development, with top searches for python, excel, sql, power bi and react.

The description now matches the real catalogue. **Your in-app onboarding still
does not** — three screens promise language learning to every new user before
they reach a catalogue that has none. That mismatch is worth fixing in the app,
and Play reviewers do compare a listing against first-run experience.

Every claim now traces to something observed running or in source: live cohorts
(`ModuleStatus.live`, "Live Evening Cohort"), free previews (`isFreePreview`),
forum and chat (routed in `app_router.dart`, seen in the UI), reviews
(`reviews_cubit.dart`), bundles and coupons (`CourseBundleModel`), certificates
(Profile → Certificates), eSewa checkout, and course notices (the Dashain &
Tihar schedule notice on the live course).

If you cut a feature before launch, cut its line too.
