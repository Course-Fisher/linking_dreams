# Design System, Components, Motion, Copy

**Scope.** This chapter is the visual contract for the Course Fisher website. It
restates, in full, every design token the mobile app ships — every colour with its
hex, every named text style with size/weight/height/tracking, the spacing scale, the
two corner-radius knobs, the per-component radii that the Material theme actually
applies, the asset inventory — plus a component-by-component specification of every
shared widget in the app's component library, the motion system (durations, curves,
stagger delays, reduce-motion rules), the skeleton-loading principle, the exact output
format of every formatting helper (dates, durations, money, strings), and a copy
inventory so the website uses the same words. It also records the places where the
app's own tokens contradict each other, and which value actually wins on screen —
because a web build that "tidies" those will not match.

What this chapter does **not** cover: per-screen composition and data flow (see
`03-catalog-home-explore-search.md`, `04-course-detail-and-curriculum.md`,
`06-classroom-learn-modules-quizzes.md`, `07-my-learning-wishlist-certificates.md`),
HTTP/auth plumbing (`01-architecture-and-api-foundation.md`,
`02-auth-and-account.md`), or checkout (`05-enrollment-payments-transactions-refunds.md`).
Where a component here is checkout-facing, the manual bank-QR scope decision is called
out inline.

Every number below was read out of the source. File paths appear only in parentheses
as provenance — the website team is not expected to have the repository. Anything the
repository does not answer is marked `UNVERIFIED`, and anything that is a
recommendation rather than an observed fact is marked **(recommendation)**.

## Contents

1. The two token files, and which one wins
2. Colour
3. Typography
4. Spacing, radius, and the rounding knobs
5. Layout: the 375×812 design frame and its web translation
6. Material component theme — what a bare control looks like
7. Component catalogue
8. Shared visual vocabulary defined inside features
9. Motion
10. Skeletons
11. Formatting helpers — exact outputs
12. Copy inventory
13. Iconography and assets
14. Accessibility, focus and input rules
15. Traps checklist — do not "fix" these
16. Gaps, dead tokens and open questions

---

## 1. The two token files, and which one wins

Two constant files carry design values, and they disagree. Knowing which one a given
pixel comes from is the difference between matching the app and guessing at it.

| File | Class | Holds | Consumed by |
|---|---|---|---|
| `lib/core/constants/app_constants.dart` | `AppConstants` | Spacing scale (4/8/16/24/32), `radius = 4`, `radiusImage = 0` | **Every hand-written widget** in the component library and in features |
| `lib/config/utils/constants/app_size.dart` | `AppSize` | A ladder of raw sizes and a second radius ladder (`appBR_2` … `appBR_100`) | **Only** `app_theme_layouts.dart`, i.e. the Material component themes, plus the scaffold's horizontal padding |

So the app has two rounding systems running at once:

- A **hand-written layer** that rounds at `AppConstants.radius = 4` (and small
  derived multiples — see §4.2). This is the Udemy-flavoured, nearly-square look the
  product is going for.
- A **Material default layer** that rounds at `AppSize.appBR_16 = 16`, `_22 = 22`,
  `_28 = 28`, `_100 = 100`. This is what you get whenever a screen drops a *bare*
  `FilledButton`, `TextField`, `Card`, `Dialog`, `Chip` or bottom sheet without a
  custom widget around it — which several shared components do.

`CLAUDE.md` claims "`radius` and `radiusImage` are the **only** rounding knobs in the
app". That is true of the hand-written layer and **false of the Material theme layer**.
§4.4 gives the effective radius per component so the web can reproduce both without
having to decide which claim to believe.

The spacing scale has no such split: `AppConstants.spacing*` is the only spacing
vocabulary in widget code, and `AppSize.appSize*` is used for essentially nothing
except the scaffold's 16px horizontal padding.

---

## 2. Colour

### 2.1 The brand rule

The primary is **pink `#E91E64`**, used as-is. The app is a Udemy clone in layout,
type and neutrals, but **not** in hue: everywhere Udemy would use its purple (links,
selected states, the "See all" action, focus rings, selection handles, progress fills,
the active nav item, the category pill's selected fill), Course Fisher uses this pink.

Do not reintroduce purple anywhere. Do not tint the neutrals toward the brand either —
the surfaces are pure white and pure greys, precisely so the pink is the only accent
on the page (`lib/config/theme/app_colors.dart`).

The app is **forced to light mode**: `MaterialApp.themeMode: ThemeMode.light`
(`lib/config/app.dart`). A dark palette exists in the code (§2.5) but is never
rendered, has never been rebranded (its primary is still a leftover blue `#B3C5FF`),
and must **not** be ported to the web as a dark theme. If the website wants dark mode,
it is a new design, not a port.

### 2.2 The complete light `ColorScheme`

This is the full `ColorScheme` the app builds (`lib/config/theme/color_schemes.dart` →
`LightColor` in `app_colors.dart`). Every role is listed because widget code reads
roles, not hexes: `context.colors.onSurfaceVariant` is the idiom, and a web
implementation that only ports "the colours it thinks it needs" will be missing the
one a component actually asks for.

| Role | Hex | Where it shows up |
|---|---|---|
| `primary` | `#E91E64` | Brand pink. Filled buttons, FAB, "See all", selected nav item/chip, focus border, cursor, progress fill, saved heart, dot indicator active |
| `onPrimary` | `#FFFFFF` | Text/icons on pink |
| `primaryContainer` | `#FFD9E2` | Selected chip fill (Material chip theme), nav-bar indicator, tab indicator, banner-fallback gradient end |
| `onPrimaryContainer` | `#3E001B` | Text on `primaryContainer`; chip checkmark |
| `primaryFixed` | `#FFD9E2` | (declared; no observed consumer) |
| `onPrimaryFixed` | `#3E001B` | (declared; no observed consumer) |
| `primaryFixedDim` | `#FFB1C8` | (declared; no observed consumer) |
| `onPrimaryFixedVariant` | `#8E0038` | (declared; no observed consumer) |
| `secondary` | `#000000` | Pure black — an emphasis colour, deliberately **not** a second brand hue |
| `onSecondary` | `#FFFFFF` | |
| `secondaryContainer` | `#E2E2E6` | |
| `onSecondaryContainer` | `#1B1B1F` | |
| `secondaryFixed` | `#E2E2E6` | |
| `onSecondaryFixed` | `#1B1B1F` | |
| `secondaryFixedDim` | `#C6C6CA` | |
| `onSecondaryFixedVariant` | `#46464A` | |
| `tertiary` | `#685C4F` | Restrained warm neutral that harmonises with pink + black |
| `onTertiary` | `#FFFFFF` | |
| `tertiaryContainer` | `#F0E0CE` | |
| `onTertiaryContainer` | `#221A10` | |
| `tertiaryFixed` | `#F0E0CE` | |
| `onTertiaryFixed` | `#221A10` | |
| `tertiaryFixedDim` | `#D4C4B3` | |
| `onTertiaryFixedVariant` | `#504538` | |
| `error` | `#B3261E` | Error icons, error borders, error snackbar background, destructive dialog icon |
| `onError` | `#FFFFFF` | |
| `errorContainer` | `#FFDAD6` | |
| `onErrorContainer` | `#93000C` | |
| `background` | `#FFFFFF` | Also the scaffold background (see §2.6) |
| `onBackground` | `#1C1D1F` | |
| `surface` | `#FFFFFF` | Page background, card fill, sheet background, app-bar background, enabled input fill in `CustomTextField` |
| `onSurface` | `#1C1D1F` | Primary text. Near-black, not black |
| `surfaceVariant` | `#E3E3E3` | |
| `onSurfaceVariant` | `#6A6F73` | **Secondary/meta text** — instructor names, byline, helper text, hints, empty-state message, inactive nav item, icon buttons |
| `outline` | `#6A6F73` | Checkbox/radio unselected stroke, switch thumb (off) |
| `outlineVariant` | `#D1D7DC` | **The hairline.** Card borders, input borders, chip borders, section-error border, drag handle, footer top rule, dot indicator inactive |
| `surfaceTint` | `#E91E64` | M3 elevation tint (all component themes set elevation 0, so this never actually tints anything) |
| `shadow` | `#000000` | Shadow base; always used at low alpha |
| `scrim` | `#000000` | |
| `inverseSurface` | `#303030` | Default snackbar background, tooltip background |
| `onInverseSurface` | `#F1F1F1` | Snackbar/tooltip text |
| `inversePrimary` | `#FFB1C8` | Snackbar action text colour |
| `surfaceDim` | `#DBDBDB` | |
| `surfaceBright` | `#FCFCFC` | |
| `surfaceContainerLowest` | `#FFFFFF` | |
| `surfaceContainerLow` | `#F5F5F5` | Card/dialog/sheet/menu/popup/nav-bar/chip fill in the Material themes; section-error panel; care-sheet tile; bill preview mat; input fill (`AppTextInputField`) |
| `surfaceContainer` | `#EFEFEF` | |
| `surfaceContainerHigh` | `#E9E9E9` | Shimmer base; thumbnail placeholder; the little trailing arrow chip in the care sheet; `SponsoredTag` on a light surface |
| `surfaceContainerHighest` | `#E3E3E3` | Image placeholder fill; progress-bar track; switch track (off); disabled input fill (at 30% alpha) |

### 2.3 Udemy accent tokens

Fixed, brand-neutral accents lifted from Udemy's design language. Because the app is
light-only, these are plain constants with no theme variant
(`AppColors`, `lib/config/theme/app_colors.dart`).

| Token | Hex | Used for |
|---|---|---|
| `AppColors.ratingStar` | `#E59819` | The filled/half/empty star glyphs in a rating row (`Icons.star_rounded` / `star_half_rounded` / `star_border_rounded`, 14px) |
| `AppColors.ratingText` | `#B4690E` | The bold numeric average beside the stars ("4.6") |
| `AppColors.bestsellerBackground` | `#ECEB98` | "Bestseller" badge fill (pale yellow) |
| `AppColors.bestsellerText` | `#3D3C0A` | "Bestseller" badge text |
| `AppColors.courseBorder` | `#D1D7DC` | Hairline around cards, category pills, bordered panels. **Identical to `outlineVariant`** — two names for one value; widget code overwhelmingly reaches for `context.colors.outlineVariant`, and `AppColors.courseBorder` is the documented-but-rarely-used alias |

### 2.4 Status and legacy tokens in `AppColors`

`AppColors` predates the Udemy rebrand and still carries a full status palette plus a
set of tokens from an earlier product. Most have no consumer in this app; they are
listed in full so a web implementer who finds one referenced in a sibling chapter can
resolve it, and so nobody invents a *different* green for "success".

| Token | Light value | Dark value (unused) | Notes |
|---|---|---|---|
| `transparentColor` | `transparent` | — | |
| `lightScaffoldBackgroundColor` | `#F5FAFB` | — | **Dead** — the light theme uses `#FFFFFF` (see §2.6) |
| `darkScaffoldBackgroundColor` | — | `#191C1D` | Dead |
| `successColor(context)` | `#006C45` | `#79FFBC` | **Live.** "Free" price label; success-celebration tick + its 12%-alpha medallion |
| `onSuccessColor` | `#FFFFFF` | — | |
| `successContainerColor(context)` | `#BFFFD8` | `#005233` | |
| `onSuccessContainerColor(context)` | `#004329` | `#ACF2C8` | |
| `successContainerFillColor` | `#33D591` | — | |
| `uptrendBackgroundColor` | `#49E59F` | — | |
| `downTrendBackgroundColor` | `#FFB4AB` | — | |
| `downTrendColor(context)` | `#E54800` | `#FFB4AB` | |
| `errorContainerFillColorX` | `#FFB4AB` at 30% alpha | — | |
| `homeBarColor` | `#49E59F` | — | |
| `grayLabelColor` | `#64748B` | — | |
| `infoColor` | `#00176B` | — | |
| `oninfoColor` | `#FFFFFF` | — | |
| `infoContainerColor` | `#DCE1FF` | — | |
| `pendingColor` | `#6B2100` | — | |
| `onPendingColor` | `#6B2100` | — | Same value as `pendingColor` — almost certainly a copy/paste bug, but that is what ships |
| `pendingContainerColor` | `#3E2A22` | — | Written as `Color.fromARGB(255, 62, 42, 34)` |
| `onPendingContainerColor` | `#360F00` | — | |
| `warningColor` | `#6B5300` | — | |
| `onWarningColor` | `#FFFFFF` | — | |
| `warningContainerColor` | `#FFC01E` | — | |
| `onWarningContainerColor` | `#241A00` | — | |
| `grayColor` | `#D2D2D2` | — | |
| `lightGrayColor` | `#D2D2D2` | — | Same value as `grayColor` |
| `gray5D6060` | `#5D6060` | — | |

`AppColors` also exposes `primary(context)`, `onPrimary(context)`, `surface(context)`,
… wrappers that pick the light or dark token off `context.isDarkTheme`. Widget code
normally goes through `context.colors.<role>` (the `ColorScheme`) instead; the wrappers
are a legacy access path. On the web, ignore the wrappers and use the role names.

### 2.5 The dark palette — present, never rendered

`DarkColor` (in the same file) defines a complete M3 dark scheme, and
`darkThemeColorScheme` / `darkTheme()` are wired up. They are unreachable because
`themeMode` is pinned to `ThemeMode.light`. Its primary is `#B3C5FF` (blue) — i.e. it
was never rebranded to pink. **Do not port it.** If the site needs dark mode, derive it
from the pink brand from scratch.

### 2.6 Dead and misleading colour facts worth knowing

- **The scaffold background is `#FFFFFF`, not `#F5FAFB`.** `lightTheme()` passes
  `scaffoldBackgroundColor: LightColor.background` (`#FFFFFF`), so the
  `lightScaffoldBackgroundColor` token (`#F5FAFB`) never renders. Additionally
  `BaseScaffoldWrapper` sets `Scaffold.backgroundColor` to `context.colors.surface`
  (`#FFFFFF`) on every screen, which would win anyway. The page is pure white.
- **`DividerThemeData(color: Colors.transparent)`** is set app-wide
  (`app_theme_layouts.dart`). Therefore a bare `Divider()` / `Divider(height: 1)`
  **draws nothing at all**. Several screens use `separatorBuilder: (_, _) => const
  Divider(height: 1)` (search results, reviews list, sections list, resources list) and
  those separators are invisible 1px gaps, not rules. Screens that want a visible rule
  pass the colour explicitly, always `context.colors.outlineVariant` (e.g. the auth
  "or continue with" divider, transaction detail, forum list). **On the web: reproduce
  what is on screen, not what the code reads like** — those four lists have no visible
  separator line.
- `surfaceTint` is `#E91E64` but every component theme sets `elevation: 0` and its own
  `surfaceTintColor` equal to its background, so M3 elevation tinting never happens.
  Elevation in this app is expressed purely as a soft drop shadow on a handful of
  widgets, never as a tint.
- `appTheme()` takes a `systemUiOverlayStyle` parameter and never uses it; nothing in
  the returned `ThemeData` references it. Irrelevant to the web, but do not go looking
  for a status-bar rule that isn't there.

### 2.7 Ready-to-paste CSS custom properties

Drop this at `:root`. Names mirror the Dart role names so a component spec in this
chapter maps 1:1. Light-only, on purpose (§2.5).

```css
:root {
  /* ── Brand ─────────────────────────────────────────────── */
  --primary: #E91E64;
  --on-primary: #FFFFFF;
  --primary-container: #FFD9E2;
  --on-primary-container: #3E001B;
  --primary-fixed: #FFD9E2;
  --on-primary-fixed: #3E001B;
  --primary-fixed-dim: #FFB1C8;
  --on-primary-fixed-variant: #8E0038;

  /* ── Secondary (black emphasis, not a second brand hue) ── */
  --secondary: #000000;
  --on-secondary: #FFFFFF;
  --secondary-container: #E2E2E6;
  --on-secondary-container: #1B1B1F;
  --secondary-fixed: #E2E2E6;
  --on-secondary-fixed: #1B1B1F;
  --secondary-fixed-dim: #C6C6CA;
  --on-secondary-fixed-variant: #46464A;

  /* ── Tertiary (warm neutral) ────────────────────────────── */
  --tertiary: #685C4F;
  --on-tertiary: #FFFFFF;
  --tertiary-container: #F0E0CE;
  --on-tertiary-container: #221A10;
  --tertiary-fixed: #F0E0CE;
  --on-tertiary-fixed: #221A10;
  --tertiary-fixed-dim: #D4C4B3;
  --on-tertiary-fixed-variant: #504538;

  /* ── Error ──────────────────────────────────────────────── */
  --error: #B3261E;
  --on-error: #FFFFFF;
  --error-container: #FFDAD6;
  --on-error-container: #93000C;

  /* ── Neutrals / surfaces ────────────────────────────────── */
  --background: #FFFFFF;
  --on-background: #1C1D1F;
  --surface: #FFFFFF;
  --on-surface: #1C1D1F;            /* primary text */
  --surface-variant: #E3E3E3;
  --on-surface-variant: #6A6F73;    /* secondary / meta text */
  --outline: #6A6F73;
  --outline-variant: #D1D7DC;       /* THE hairline */
  --surface-tint: #E91E64;
  --shadow: #000000;
  --scrim: #000000;
  --inverse-surface: #303030;       /* snackbar / tooltip bg */
  --on-inverse-surface: #F1F1F1;
  --inverse-primary: #FFB1C8;       /* snackbar action */
  --surface-dim: #DBDBDB;
  --surface-bright: #FCFCFC;
  --surface-container-lowest: #FFFFFF;
  --surface-container-low: #F5F5F5;
  --surface-container: #EFEFEF;
  --surface-container-high: #E9E9E9;
  --surface-container-highest: #E3E3E3;

  /* ── Udemy accents ──────────────────────────────────────── */
  --rating-star: #E59819;
  --rating-text: #B4690E;
  --bestseller-bg: #ECEB98;
  --bestseller-text: #3D3C0A;
  --course-border: #D1D7DC;         /* == --outline-variant */

  /* ── Status (from AppColors; success is the live one) ───── */
  --success: #006C45;
  --on-success: #FFFFFF;
  --success-container: #BFFFD8;
  --on-success-container: #004329;
  --success-container-fill: #33D591;
  --uptrend-bg: #49E59F;
  --downtrend-bg: #FFB4AB;
  --downtrend: #E54800;
  --info: #00176B;
  --on-info: #FFFFFF;
  --info-container: #DCE1FF;
  --pending: #6B2100;
  --pending-container: #3E2A22;
  --on-pending-container: #360F00;
  --warning: #6B5300;
  --on-warning: #FFFFFF;
  --warning-container: #FFC01E;
  --on-warning-container: #241A00;
  --gray: #D2D2D2;
  --gray-label: #64748B;
  --gray-5d6060: #5D6060;

  /* ── Derived alphas the app actually paints ─────────────── */
  --primary-05:  rgba(233, 30, 100, 0.05);
  --primary-06:  rgba(233, 30, 100, 0.06);  /* empty-state medallion, outer */
  --primary-07:  rgba(233, 30, 100, 0.07);  /* class-time pill fill */
  --primary-10:  rgba(233, 30, 100, 0.10);  /* dialog icon medallion */
  --primary-18:  rgba(233, 30, 100, 0.18);  /* empty-state medallion, inner */
  --primary-22:  rgba(233, 30, 100, 0.22);  /* text selection */
  --primary-30:  rgba(233, 30, 100, 0.30);  /* selected category pill glow */
  --primary-45:  rgba(233, 30, 100, 0.45);  /* care FAB inner glow */
  --primary-60:  rgba(233, 30, 100, 0.60);  /* progress-bar gradient end */
  --shadow-05:   rgba(0, 0, 0, 0.05);       /* CustomCard shadow */
  --shadow-12:   rgba(28, 29, 31, 0.12);    /* nav pill shadow */
  --shadow-15:   rgba(0, 0, 0, 0.15);       /* wishlist heart chip */
  --scrim-40:    rgba(0, 0, 0, 0.40);
  --scrim-45:    rgba(0, 0, 0, 0.45);       /* celebration barrier */
  --scrim-55:    rgba(0, 0, 0, 0.55);       /* level badge / Sponsored tag */
  --banner-scrim-end: rgba(0, 0, 0, 0.80);  /* #CC000000 */
}
```

---

## 3. Typography

### 3.1 Two families, and the rule for each

Declared once in `AppNames` (`lib/config/utils/constants/app_names.dart`) and bundled
in `pubspec.yaml`:

| Constant | Family | Role |
|---|---|---|
| `AppNames.fontFamily` | **Inter** | Every UI and body style. The offline-bundled stand-in for Udemy Sans |
| `AppNames.serifFontFamily` | **Lora** | Serif display face, used **only** on the three `display*` styles — large marketing/hero headlines |

`ThemeData.fontFamily` is set to Inter globally, so any `TextStyle` that names no
family renders in Inter. There is exactly one hero use of Lora in the shipped UI: the
Home "Boost your value" headline (`displaySmall`).

Web equivalent — Google Fonts serves both families:

```css
@import url('https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=Lora:wght@400;500;600;700&display=swap');

:root {
  --font-sans:  'Inter', system-ui, -apple-system, 'Segoe UI', Roboto, sans-serif;
  --font-serif: 'Lora', Georgia, 'Times New Roman', serif;
}
body { font-family: var(--font-sans); }
```

### 3.2 The complete type scale

From `lib/config/theme/text_typography.dart`. Sizes are written in `.sp`, which at the
375×812 design frame resolves 1:1 — so **the numbers below are the px values a 375-wide
phone renders**, and they are the right numbers to freeze into CSS (§5.2 explains why
not to reimplement the scaling).

"Height" is Flutter's `height` multiplier (`line-height` as a unitless ratio).
Unset means Flutter uses the font's own metrics; for Inter that lands around
1.21 — on the web, leave `line-height: normal` rather than inventing a number
(`UNVERIFIED` as an exact figure).

| Style | Family | Size | Weight | Letter-spacing | Height | Shipped use |
|---|---|---|---|---|---|---|
| `displayLarge` | Lora | 36 | 700 | −0.5 | 1.10 | (no shipped consumer) |
| `displayMedium` | Lora | 30 | 700 | −0.5 | 1.12 | (no shipped consumer) |
| `displaySmall` | Lora | 26 | 600 | −0.3 | 1.15 | Home serif hero ("Boost your value") |
| `headlineLarge` | Inter | 24 | 800 | −0.4 | unset | |
| `headlineMedium` | Inter | 21 | 800 | −0.4 | unset | |
| `headlineSmall` | Inter | 18 | 700 | −0.3 | unset | `CustomDialog` title (re-bolded to `bold`), success-celebration title |
| `titleLarge` | Inter | 18 | 700 | −0.3 | unset | App-bar title, `SectionHeader` (re-weighted to 800 / −0.4), bottom-sheet title (re-bolded), dialog theme title, care-sheet title (800 / −0.4) |
| `titleMedium` | Inter | 15 | 700 | −0.2 | unset | `PremiumEmptyView` title (re-weighted 800), banner headline (800) |
| `titleSmall` | Inter | 14 | 600 | 0 | unset | Course-card title (re-weighted 700, height 1.25), price, "Free" label, care-tile label (700) |
| `bodyLarge` | Inter | 15 | 400 | 0 | 1.40 | `CustomTextField` input text / label / hint, list-tile title (re-weighted 600) |
| `bodyMedium` | Inter | 14 | 400 | 0 | 1.40 | Default body. Dialog/empty/error message, input label + hint (theme), snackbar text (re-weighted 600), floating label |
| `bodySmall` | Inter | 13 | 400 | 0 | 1.35 | Meta text: instructor name, course length, struck-through original price, care-tile subtitle, "Could not load image" |
| `labelLarge` | Inter | 14 | 700 | 0 | unset | Button text (theme), chip label (re-weighted 600), "See all" (700), category pill, snackbar action |
| `labelMedium` | Inter | 12 | 600 | 0 | unset | Rating number, helper/error text, tooltip text, nav-bar label (600/700) |
| `labelSmall` | Inter | 11 | 600 | 0.2 | unset | Badges: "Bestseller", level badge (700 / +0.3), class-time pill (700), "Sponsored" (700 / +0.4) |

### 3.3 The fluent style helpers — and their letter-spacing trap

`lib/config/theme/text_style_extension.dart` adds chainable helpers on `TextStyle`:
`.fw100` … `.fw900`, `.italic`, `.underlined`, `.withColor(c)`, `.withSize(n)`.

**Every one of them sets `letterSpacing: 0` as a side effect.** So
`context.textTheme.titleLarge.fw700` is 18px/700 with *zero* tracking, not the −0.3
the scale defines. This is why widgets that want to keep the tight tracking write
`copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.4)` by hand (`SectionHeader`,
the care-sheet title) instead of using `.fw800`.

Consequences the web must reproduce:

| Surface | Effective tracking |
|---|---|
| App-bar title (`titleLarge.withColor(...).fw700`) | **0** (the −0.3 is lost) |
| Dialog theme title (`titleLarge...fw700`) | **0** |
| Snackbar text (`bodyMedium.withColor(...).fw600`) | 0 (was already 0) |
| `SectionHeader` title | **−0.4**, explicitly |
| Care-sheet "Customer Care" | **−0.4**, explicitly |
| Everything reading a raw theme style | as per the table in §3.2 |

### 3.4 Bundled weights (and what happens past them)

`pubspec.yaml` bundles **Inter 400/500/600/700/800** and **Lora 400/500/600/700**.
`.fw900` exists as a helper but there is no 900 face; Flutter falls back to the nearest
available (800). On the web, either load 900 or clamp to 800 — do not let a browser
synthesise a faux-bold, which reads visibly different from Inter 800.

### 3.5 CSS and Tailwind equivalents

```css
:root {
  /* size / weight / tracking / line-height, frozen at the 375px design frame */
  --t-display-lg: 700 36px/1.10 var(--font-serif); --ls-display-lg: -0.5px;
  --t-display-md: 700 30px/1.12 var(--font-serif); --ls-display-md: -0.5px;
  --t-display-sm: 600 26px/1.15 var(--font-serif); --ls-display-sm: -0.3px;
  --t-headline-lg: 800 24px/normal var(--font-sans); --ls-headline-lg: -0.4px;
  --t-headline-md: 800 21px/normal var(--font-sans); --ls-headline-md: -0.4px;
  --t-headline-sm: 700 18px/normal var(--font-sans); --ls-headline-sm: -0.3px;
  --t-title-lg:   700 18px/normal var(--font-sans); --ls-title-lg: -0.3px;
  --t-title-md:   700 15px/normal var(--font-sans); --ls-title-md: -0.2px;
  --t-title-sm:   600 14px/normal var(--font-sans); --ls-title-sm: 0;
  --t-body-lg:    400 15px/1.40 var(--font-sans);   --ls-body-lg: 0;
  --t-body-md:    400 14px/1.40 var(--font-sans);   --ls-body-md: 0;
  --t-body-sm:    400 13px/1.35 var(--font-sans);   --ls-body-sm: 0;
  --t-label-lg:   700 14px/normal var(--font-sans); --ls-label-lg: 0;
  --t-label-md:   600 12px/normal var(--font-sans); --ls-label-md: 0;
  --t-label-sm:   600 11px/normal var(--font-sans); --ls-label-sm: 0.2px;
}
.t-display-sm { font: var(--t-display-sm); letter-spacing: var(--ls-display-sm); }
/* …one class per row… */
```

Tailwind (`tailwind.config.js`) — the array form carries line-height, tracking and
weight together, so a single utility reproduces a Flutter style exactly:

```js
theme: {
  extend: {
    fontFamily: {
      sans:  ['Inter', 'system-ui', 'sans-serif'],
      serif: ['Lora', 'Georgia', 'serif'],
    },
    fontSize: {
      'display-lg':  ['36px', { lineHeight: '1.10', letterSpacing: '-0.5px', fontWeight: '700' }],
      'display-md':  ['30px', { lineHeight: '1.12', letterSpacing: '-0.5px', fontWeight: '700' }],
      'display-sm':  ['26px', { lineHeight: '1.15', letterSpacing: '-0.3px', fontWeight: '600' }],
      'headline-lg': ['24px', { letterSpacing: '-0.4px', fontWeight: '800' }],
      'headline-md': ['21px', { letterSpacing: '-0.4px', fontWeight: '800' }],
      'headline-sm': ['18px', { letterSpacing: '-0.3px', fontWeight: '700' }],
      'title-lg':    ['18px', { letterSpacing: '-0.3px', fontWeight: '700' }],
      'title-md':    ['15px', { letterSpacing: '-0.2px', fontWeight: '700' }],
      'title-sm':    ['14px', { letterSpacing: '0px',    fontWeight: '600' }],
      'body-lg':     ['15px', { lineHeight: '1.40', fontWeight: '400' }],
      'body-md':     ['14px', { lineHeight: '1.40', fontWeight: '400' }],
      'body-sm':     ['13px', { lineHeight: '1.35', fontWeight: '400' }],
      'label-lg':    ['14px', { fontWeight: '700' }],
      'label-md':    ['12px', { fontWeight: '600' }],
      'label-sm':    ['11px', { letterSpacing: '0.2px', fontWeight: '600' }],
    },
    colors: { /* mirror §2.7 */ },
    spacing: { xs: '4px', sm: '8px', md: '16px', lg: '24px', xl: '32px' },
    borderRadius: { DEFAULT: '4px', media: '0px', pill: '100px' },
  },
}
```

---

## 4. Spacing, radius, and the rounding knobs

### 4.1 Spacing scale

`AppConstants` (`lib/core/constants/app_constants.dart`):

| Token | Value | Typical use |
|---|---|---|
| `spacingXs` | **4** | Icon↔label micro-gaps, price↔struck-price, "See all" vertical padding |
| `spacingSm` | **8** | Thumbnail↔title, chip gutter, sub-line gaps, carousel↔dots, button icon↔label |
| `spacingMd` | **16** | The workhorse. Screen horizontal padding, card padding, rail gutter, section-header↔content, form field gap |
| `spacingLg` | **24** | Between sections; sheet/dialog side padding; error/empty view padding; gap above a CTA |
| `spacingXl` | **32** | Empty-view padding; the gap above a dialog's button row |

Off-scale values do occur in tight card interiors and are load-bearing (a card in a
fixed-height rail cannot absorb rounding): `3`, `5`, `6`, `10`, `14` appear as literals
in card/badge/pill internals. Where a component spec below quotes such a number, use
it verbatim rather than snapping to the scale.

### 4.2 The two rounding knobs

```
AppConstants.radius      = 4   // interactive surfaces: buttons, chips, cards, fields, badges
AppConstants.radiusImage = 0   // media: thumbnails, banners — Udemy-square
```

The intent (stated in the source) is that these are the only two rounding knobs, so
setting both to 0 squares the whole app and raising `radius` rounds it. That holds for
the hand-written widget layer. The multiples actually derived from `radius` in shipped
code:

| Expression | Value | Where |
|---|---|---|
| `radius` | 4 | `CustomButton`, `CustomCard`, `CustomTextField` (all four borders), `SectionErrorView`, `ShimmerBox` default, `SectionHeader`'s ink ripple, `CourseBestsellerBadge`, `CourseClassTime` pill, `SponsoredTag`, `BillImagePreview` frame, `showCustomSnackbar` (via `AppSize.appBR_4`, same number) |
| `radius + 2` | 6 | `CourseLevelBadge` |
| `radius * 1.5` | 6 | `CustomDialog`, success-celebration dialog |
| `radius + 4` | 8 | Tiles and panels across Learn / My Learning / notifications / course detail (module tiles, resource tiles, announcement, note, assignment, enrollment card, payment slot) |
| `radius * 2` | 8 | "Softer pill" surfaces: Learn screen pills, forum compose card, class countdown |
| `radius * 2 + 4` | 12 | Learn pill radius constant, learn skeleton |
| `radius * 3` | 12 | Chat message bubble |
| `radiusImage` | 0 | Every thumbnail and banner: `AdaptiveImage` default, `CourseCard`, `FeaturedCourseCard`, `CourseListTile`, `BannerCarousel`, home skeleton's banner block |

A handful of literals survive outside that family and are genuinely fixed shapes, not
tokens: `100` (fully-round pills — category pill, nav pill, notification chips/filters,
explore pill), `24`/`28` (sheet top corners), `16`/`14` (care-sheet tile and its icon
box), `20` (continue-learning card, profile header, enrollment card art), `2`/`3`
(drag handle, dot indicator), `12` (in-app video player chrome).

### 4.3 The `AppSize` radius ladder (Material component themes only)

`AppSize` exposes `appGlobalRadius = 8.r`, `appBR_2/4/8/10/12/16/22/28/32/100`. These
are consumed **only** by `app_theme_layouts.dart`. They are written with `.r`
(ScreenUtil radius scaling = `value × min(scaleWidth, scaleHeight)`), which at the
375×812 frame is ×1 — so the numbers below are the rendered px.

`AppSize` also exposes a size ladder (`appSize4/6/8/10/12/14/16/20/24/25/30/32/36/40/
48/56/60/80/85/350`) returning raw unscaled doubles, plus `appHorizontalPadding = 16.h`.
In practice only `appSize16` is used (the scaffold's side padding, via `.w`); the rest
is unreferenced.

### 4.4 Effective radius per component — the table that matters

This is what actually renders. Use it, and ignore the "only two knobs" slogan where it
conflicts.

| Component | Radius | Source |
|---|---|---|
| `CustomButton` (filled / outlined / text) | **4** | Overrides the theme |
| Bare `ElevatedButton` / `FilledButton` / `OutlinedButton` | **16** | `AppSize.appBR_16` |
| Bare `TextButton` / `IconButton` | **12** | `appBR_12` |
| `AppTextInputField` / any bare `TextField` | **16** | `inputDecorationTheme` |
| `CustomTextField` | **4** | Overrides all four borders |
| `CustomCard` | **4** | |
| Bare Material `Card` | **22** | `appBR_22` |
| `CustomDialog`, success celebration | **6** | `radius * 1.5` |
| Bare `AlertDialog` / `Dialog` | **28** | `appBR_28` |
| `CustomBottomSheet.show()` | **24** top corners only | Hardcoded in `show()` |
| Bottom sheet opened directly (e.g. the care sheet) | **28** top corners only | `bottomSheetThemeData` (care sheet hardcodes 28 too) |
| Snackbar via `context.showSnackBar` | **16** | `snackBarThemeData` |
| Snackbar via `showCustomSnackbar` | **4** | `borderRadius ?? appBR_4` |
| Chip (Material) | **100** (pill) | `appBR_100` |
| Tab indicator | **100** | |
| FAB (Material theme) | **16** | Unused in practice — the app's only FAB is a hand-built circle |
| `ListTile`, popup menu, menu | **16** | |
| Tooltip | **8** | |
| Checkbox | **4** | `appBR_4` |
| Images (all) | **0** | `AppConstants.radiusImage` |
| `GradientProgressBar` | **= its own height** (default 6 → fully round) | |
| Category pill, nav pill, notification chips | **100** | Literal |
| Drag handle | **2** | |
| Dot indicator | **3** | |

---

## 5. Layout: the 375×812 design frame and its web translation

### 5.1 Screen padding is applied once

`BaseScaffoldWrapper` wraps every screen's body in
`Padding(horizontal: hPadding ?? 16)` inside a `SafeArea`
(`lib/config/feature_custom_widgets/base_scaffold_wrapper.dart`). **Screens never add
their own left/right padding**, and neither should web page bodies: put the 16px gutter
(desktop: see §5.3) on the page shell, once.

Consequences:

- Anything that must run **full-bleed** (banner carousel, ad strip) is still inside the
  16px gutter in this app — there is no negative-margin escape hatch. So a "full-width"
  banner is 375 − 32 = **343px wide** on a phone, not 375.
- The bottom is handled two ways: pushed routes keep the bottom safe area
  (`SafeArea(bottom: true)`) so CTAs clear the home indicator; the five tab screens
  pass `extendBehindNavBar: true`, which drops the bottom safe area so content shows
  through *around* the floating nav pill, and each of those screens then adds
  `MediaQuery.paddingOf(context).bottom` to its own scroll padding so the last item can
  scroll clear. On the web there is no home indicator, but the equivalent rule holds if
  you keep a floating bottom bar: the scroller needs bottom padding equal to the bar's
  height, added by the scroller, not by the bar.

### 5.2 What ScreenUtil actually computes (and why not to port it)

`App` wraps everything in
`ScreenUtilInit(designSize: Size(375, 812), minTextAdapt: true, splitScreenMode: true)`
(`lib/config/app.dart`), which defines four suffixes
(`flutter_screenutil` 5.9.3):

| Suffix | Formula |
|---|---|
| `.w` | `value × screenWidth / 375` |
| `.h` | `value × max(screenHeight, 700) / 812` |
| `.r` | `value × min(scaleWidth, scaleHeight)` |
| `.sp` | `value × min(scaleWidth, scaleHeight)` — because `minTextAdapt: true` |

On a 375×812 device all four factors are exactly 1, which is why the smoke tests pin
the viewport to `375×812 @ devicePixelRatio 1` (`test/premium_smoke_test.dart`,
`_usePhoneViewport`) — at that size ScreenUtil is the identity and assertions can be
written in design pixels.

**Do not reimplement this on the web.** It is a phone-only trick for keeping a design
proportional between a 360-wide Android and a 430-wide iPhone; applied to a 1440-wide
desktop it would produce 3.8× type. Instead:

1. Freeze every token at its design value (the tables above already are).
2. Lay out with normal responsive CSS — flex/grid, `max-width`, breakpoints.
3. Let type scale in at most one or two deliberate steps at large breakpoints, if at
   all. (**recommendation**)

Note that only a handful of theme values use `.h`/`.w` at all (button padding and min
heights, input content padding, nav-bar height 72, drag handle 44×5, border widths).
Everything in the hand-written widget layer is unscaled constants. So the app is, in
practice, already a fixed-pixel design at the 375 frame — which makes the web port
straightforward.

### 5.3 Recommended breakpoints and content widths **(recommendation)**

Nothing in the repository specifies web breakpoints; this is a proposal, not an
observation. It is chosen so the phone layout is the ≤640 case verbatim.

| Breakpoint | Gutter | Max content width | Card grid | Rails |
|---|---|---|---|---|
| `< 640px` (phone) | 16px | full | 1 column; wishlist stays 2-up | horizontal scroll, snap, no arrows |
| `640–1023px` (tablet) | 24px | 100% | 2–3 columns | horizontal scroll + arrows |
| `1024–1279px` (laptop) | 32px | 1140px, centred | 3 columns | arrow-paged |
| `≥ 1280px` (desktop) | 32px | **1200px**, centred | 4 columns | arrow-paged |

Card sizing to carry across: a rail card is **172px wide** with a 16:9 thumbnail; a
featured card is **300px wide**; the wishlist grid is 2-up with a **0.60 aspect ratio**
(cell height = width ÷ 0.60) and a 16px gutter — i.e. at 375 the cell is
`(375 − 32 − 16) / 2 = 163.5px` wide (`test/premium_smoke_test.dart`, "the wishlist
tile fits its grid cell"). On desktop, keep the 172px card width and let the number of
columns grow rather than stretching cards — the card's internals (two-line title
clamp, schedule pill, price row) are tuned to that width.

Other translations worth stating explicitly:

- **Rails measure themselves.** `CourseRail` is a horizontal scroller containing a row
  of `align-items: flex-start` cards and is exactly as tall as its tallest card — never
  a fixed height. The app learned this the hard way: a `SizedBox(height: 316)` rail
  left **108 logical pixels** of dead space under every card on the live catalogue
  (where no course has a rating yet). On the web: `display: flex; align-items:
  flex-start; overflow-x: auto;` and no height. Pinned by
  `test/premium_smoke_test.dart` → "a rail is exactly as tall as its tallest card".
- **A gap belongs to the widget below it, and a collapsible section owns its own gap.**
  Never emit a spacer as a *sibling* of a section that can render nothing — the spacer
  outlives the section. `/banners` is empty in production and the ad inventory often is,
  so the separators once written around those two Home slots were drawn over nothing
  every single time. Put the gap inside the branch that renders (`padding-top` on the
  rendered block). Pinned by "a promo slot that hides itself leaves no gap behind".
- **Pull-to-refresh has no web equivalent**; the refresh affordances it replaces do.
  Wherever the app supports a pull (Home, My Learning, Wishlist, course detail,
  transactions, notifications), the website needs an explicit refresh control or an
  automatic revalidate — including in the empty and error states, which is exactly why
  `ScrollableStateBody` exists (§7.21).
