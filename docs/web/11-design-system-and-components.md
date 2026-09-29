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
columns grow rather than stretching cards — the card's internals (two-line title clamp,
schedule pill, price row) are tuned to that width.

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

---

## 6. Material component theme — what a bare control looks like

`lib/config/theme/app_theme_layouts.dart` themes every Material component. This matters
to the web because several *shared* components in §7 drop bare Material controls
(`FilledButton` in `AppErrorView` and `PremiumEmptyView`, `TextButton.icon` in
`SectionErrorView`, `OutlinedButton.icon` and `FilledButton.tonalIcon` in
`BillImagePreview`, `AlertDialog` in the failure dialog and the logout dialog), so these
defaults are on screen, not theoretical.

Global `ThemeData`: `useMaterial3: true`, `fontFamily: Inter`,
`visualDensity: standard`, `splashFactory: InkSparkle`,
`dividerTheme: color transparent` (§2.6), `scaffoldBackgroundColor: #FFFFFF`.
Page transitions: `PredictiveBackPageTransitionsBuilder` on Android,
`CupertinoPageTransitionsBuilder` on iOS/macOS — i.e. a horizontal slide-in push. On the
web, a route change should be a plain instant navigation or a short fade
(**recommendation**); do not port a horizontal slide.

| Component | Spec |
|---|---|
| **AppBar** | elevation 0, `scrolledUnderElevation` 0, background + surfaceTint `surface` (#FFFFFF), foreground `onSurface`, `centerTitle: false` (title is **left-aligned**), leading/back icon `onSurface`, action icons `onSurfaceVariant`, title `titleLarge` 700 with tracking flattened to 0 (§3.3) |
| **ElevatedButton** | elevation 0, bg `primary`, fg `onPrimary`, text `labelLarge` (14/700), padding 20×14, min height **48**, radius **16** |
| **FilledButton** | elevation 0, bg `primary`, fg `onPrimary`, text `labelLarge` 700, padding 20×14, min height **48**, radius **16** |
| **TextButton** | fg `primary`, text `labelLarge` coloured `onSurface` (the `foregroundColor` wins for the glyph), padding 14×10, radius **12** |
| **OutlinedButton** | fg `primary`, border `primary` at **1.4px** (disabled: `outlineVariant`), text `labelLarge` in `onSurface`, padding 18×12, min height **48**, radius **16** |
| **IconButton** | fg `onSurfaceVariant`, bg transparent, radius **12** |
| **InputDecoration** | `filled: true`, fill `surfaceContainerLow` (#F5F5F5), content padding **16×16**, `isDense: false`, radius **16**; borders: enabled `outlineVariant` 1.4px, focused `primary` **1.8px**, error `error` 1.4px, focused-error `error` 1.8px, disabled `outlineVariant` at 45% alpha. Label `bodyMedium` in `onSurfaceVariant`; floating label `bodySmall` **in `primary`, 700**; hint `bodyMedium` `onSurfaceVariant`; helper `labelMedium` `onSurfaceVariant`; error `labelMedium` in `error`, 600; prefix/suffix/icon colour `onSurfaceVariant` |
| **Text selection** | cursor `primary`, selection fill `primary` at **22%**, handles `primary` |
| **Card** | elevation 0, fill `surfaceContainerLow`, margin 0, radius **22**, 1px `outlineVariant` border |
| **Dialog** | elevation 0, bg `surfaceContainerLow`, inset padding 24×24, radius **28** with 1px `outlineVariant` border, title `titleLarge` 700 `onSurface` (tracking 0), content `bodyMedium` `onSurfaceVariant` |
| **SnackBar** | floating, elevation 0, bg `inverseSurface` (#303030), text `bodyMedium` 600 in `onInverseSurface`, action text `inversePrimary` (#FFB1C8), radius **16** |
| **Chip** | label `labelLarge` 600 in `onSurfaceVariant`, bg `surfaceContainerLow`, selected `primaryContainer`, checkmark `onPrimaryContainer`, border 1.2px `outlineVariant`, radius **100** |
| **FAB** | bg `primary`, fg `onPrimary`, elevation 0, radius 16 (unused — see §7.14) |
| **Switch** | thumb: off `outline`, on `onPrimary`, disabled `outlineVariant`. Track: off `surfaceContainerHighest`, on `primary`. Track outline: off `outlineVariant`, on `primary`, width 1.2px |
| **Checkbox** | fill: unselected transparent, selected `primary`, disabled `outlineVariant`; check `onPrimary`; side `outline` 1.4px; radius **4** |
| **Radio** | fill: unselected `outline`, selected `primary`, disabled `outlineVariant` |
| **TabBar** | no splash, transparent overlay except on focus, `dividerHeight: 0`, tabs fill the width, indicator covers the whole tab: `primaryContainer` pill at radius **100**; selected label `onPrimaryContainer`, unselected `onSurfaceVariant`, both `labelLarge` |
| **BottomSheet** | drag handle shown, handle colour `outlineVariant`, handle size **44×5**, bg + modal bg `surfaceContainerLow`, top corners radius **28** with 1px `outlineVariant` border, `clipBehavior: hardEdge` |
| **BottomNavigationBar** | elevation 0, bg `surfaceContainerLow`, selected `primary`, unselected `onSurfaceVariant`, selected label `labelMedium` 700, unselected 600, type fixed |
| **NavigationBar** | elevation 0, height **72**, bg `surfaceContainerLow`, indicator `primaryContainer`, selected label `labelMedium` 700 in `primary`, unselected 600 in `onSurfaceVariant`; icons match |
| **ListTile** | icon `onSurfaceVariant`, text `onSurface`, selected `primary`, selected tile `primaryContainer` at 55%, title `bodyLarge` 600 `onSurface`, subtitle `bodyMedium` `onSurfaceVariant`, radius **16** |
| **PopupMenu / Menu** | elevation 0, bg `surfaceContainerLow`, text `bodyMedium` `onSurface`, radius **16** with 1px `outlineVariant` border |
| **ProgressIndicator** | colour `primary`, track `surfaceContainerHighest` |
| **Tooltip** | bg `inverseSurface`, text `labelMedium` in `onInverseSurface`, radius **8**, `waitDuration` **450ms** |

Note the app does **not** override `overlayColor` anywhere except the TabBar (which
sets it transparent). So Flutter's Material 3 state-layer defaults apply for hover,
focus and press on every button, list tile and ink surface — nominally an 8% state
layer on hover and 10% on focus/press, drawn in the control's foreground colour. That
percentage is the framework's, not the repo's, so treat it as the M3 spec rather than a
repo fact (`UNVERIFIED` as a repo value). On the web, implement hover/press as a state
layer in the same spirit: hover = foreground at 8%, active = 10%.

---

## 7. Component catalogue

Everything in `lib/config/feature_custom_widgets/`, one subsection each, in the order of
the barrel (`index.dart`). Import idiom in the app: `import '.../config/index.dart';`.

Two corrections to `CLAUDE.md`'s component table before starting:

- **`AppTextInputField` is dead code.** It is not exported from the barrel and has zero
  call sites; every form in the app uses `CustomTextField`. It is still specified below
  (§7.4) because it is the *only* widget that shows what `inputDecorationTheme` looks
  like unmodified, and because a bare `TextField` anywhere in the app renders exactly
  like it.
- **`LoginRequired`** is the file name; the widget is **`LoginRequiredView`**, and the
  file also exports a `promptLogin(...)` helper for gating *actions* rather than screens.

### 7.1 `AdaptiveImage` — the one image component

`adaptive_image.dart`. **Every** image in the app goes through this: network, asset,
local file, base64 data URI, and SVG in any of those four transports. It handles source
detection, raster-vs-vector, decode downsizing, placeholder, loading, error, fade-in,
clipping, border, shadow, padding, tap and semantics.

**Source and render detection** (static, and overridable per call):

```
resolveRenderType(url):
  url.endsWith('.svg')                -> vector
  url.startsWith('data:image/svg')    -> vector
  otherwise                           -> raster

resolveSourceType(url):
  url.startsWith('data:') || isBase64(url) -> base64
  url.startsWith('http')                    -> network
  url.startsWith('assets')                  -> asset
  otherwise                                 -> file

isBase64(s):
  contains 'base64'                      -> true
  contains '/' or '.' or ' '             -> false
  else: strip whitespace; true iff length >= 8 AND length % 4 == 0
        AND matches ^[A-Za-z0-9+/=]+$
```

Base64 decode strips everything up to and including the first `,` (so a full
`data:image/png;base64,…` URI works), then `base64Decode`s the remainder.

| Prop | Default | Meaning |
|---|---|---|
| `imageUrl` | `null` | Any of the five source kinds. `null` or `''` → the empty branch (placeholder), no request |
| `packageName` | `null` | Asset package (irrelevant on web) |
| `sourceType` / `renderType` | auto | Force detection |
| `httpHeaders` | `null` | Extra request headers |
| `cacheKey` | `null` | Overrides the cache key for network rasters |
| `width` / `height` | `null` | |
| `fit` | `BoxFit.cover` | |
| `alignment` | `center` | |
| `repeat` | `noRepeat` | |
| `matchTextDirection` | `false` | |
| `constraints` | `null` | Applied outside the clip |
| `color` + `blendMode` | `null` | Tint; for vectors becomes a `ColorFilter` with default `srcIn` |
| `borderRadius` | **`radiusImage` (= 0)** | The project default constant `kAdaptiveImageBorderRadius` |
| `border` | `null` | Drawn as a *foreground* decoration (over the image) |
| `backgroundColor`, `boxShadow` | `null` | Drawn behind |
| `padding` | `null` | Outside everything |
| `shape` | `rectangle` | `circle` → `ClipOval`, and `borderRadius` is then ignored |
| `clipBehavior` | `antiAlias` | |
| `resizeForDisplay` | `true` | Decode downsizing (below) |
| `cacheWidth` / `cacheHeight` | `null` | Explicit decode size |
| `placeholderAsset` | `null` | Asset drawn instead of the default glyph placeholder |
| `icon` | `null` | Icon drawn for the empty branch, sized `height ?? width` |
| `placeholderBuilder`, `errorBuilder(context, error)`, `loadingBuilder` | `null` | Full overrides |
| `showLoadingIndicator` | `true` | `false` + no `loadingBuilder` → renders nothing while loading |
| `loadingIndicatorColor` | `null` | |
| `semanticLabel` | `null` | Also gates `excludeFromSemantics` — with no label the image is excluded from semantics |
| `excludeFromSemantics` | `false` | |
| `onTap` | `null` | Wraps in a tap target |
| `fadeInDuration` | **200ms** (`kAdaptiveImageFadeInDuration`) | Zero disables the fade |

**Decode downsizing.** With `resizeForDisplay` and no explicit cache size: if `width` is
finite and (`height` is null or `width >= height`), decode at `width × devicePixelRatio`
and let height follow; else if `height` is finite, decode at `height × dpr`; else no
resize. Web equivalent: `srcset`/`sizes`, or an image CDN width parameter.

**State matrix.**

| State | Rendering |
|---|---|
| `imageUrl` null/empty | `placeholderBuilder` → else `icon` (size `height ?? width`) → else default placeholder |
| Loading (raster) | `loadingBuilder` → else if `showLoadingIndicator` a centred **20×20** `CircularProgressIndicator` at `strokeWidth 2` → else nothing |
| Loading (vector) | Same builder, used as the SVG `placeholderBuilder` |
| Loaded | Fades from 0→1 over **200ms, `easeOut`**, unless the frame was loaded synchronously (bundled assets) in which case it appears instantly |
| Error / throw | `errorBuilder(context, error)` → else `placeholderBuilder` → else default placeholder. A thrown loader error is also logged |
| Default placeholder | `placeholderAsset` image if given; else a `surfaceContainerHighest` (#E3E3E3) box with a centred `image_not_supported_outlined` icon in `onSurfaceVariant`, sized `clamp(min(width, height) × 0.4, 16, 48)`, or **24** when neither dimension is known |

Raster network images use `CachedNetworkImageProvider` with `gaplessPlayback: true`
(the previous frame stays until the new one decodes).

**Decoration order** (matters when composing): `SizedBox` → clip (`ClipOval` for circle,
else `ClipRRect`) → `Container` carrying background/shadow **and** the border as a
foreground decoration → `ConstrainedBox` → `Padding` → tap target → semantics.

**Web equivalent.** A single `<Image>` component: `object-fit: cover`, `border-radius: 0`
by default, `loading="lazy"`, a `srcset`, a 200ms opacity transition on `load`, and an
`onError` swap to the placeholder block (`#E3E3E3` + a grey "no image" glyph at 40% of
the short side, clamped 16–48px). Browsers handle HTTP caching, so `cacheKey` has no
counterpart. Data URIs and SVG work natively; the "is this string base64?" heuristic is
unnecessary on the web — just branch on `data:` and the file extension.

### 7.2 `AnimatedContentSwitcher` — the state-swap transition

`animated_content_switcher.dart`. Cross-fades and gently lifts whenever the child's
**key** changes. This is how every screen moves skeleton → content → empty/error.

| Prop | Default |
|---|---|
| `child` | required — must carry a distinct `ValueKey` per state |
| `expand` | `false`. `true` for full-screen bodies that must fill the parent |
| `duration` | **350ms** |

Transition: `FadeTransition` combined with a `SlideTransition` from
`Offset(0, 0.035)` (3.5% of the child's own height, i.e. it rises into place) to zero.
In curve `easeOutCubic`; out curve `easeInCubic`. The layout is a `Stack` aligned
`topCenter` with the outgoing and incoming children both present
(`StackFit.expand` when `expand`, else `loose`).

Usage rule: give each state a distinct key — `ValueKey('home-loading')` vs
`ValueKey('home-success')` — or the switcher will not animate.

**Web equivalent** — Framer Motion:

```jsx
<AnimatePresence mode="popLayout" initial={false}>
  <motion.div
    key={stateKey}
    initial={{ opacity: 0, y: '3.5%' }}
    animate={{ opacity: 1, y: 0 }}
    exit={{ opacity: 0, y: '3.5%' }}
    transition={{ duration: 0.35, ease: [0.215, 0.61, 0.355, 1] }} /* easeOutCubic */
  >
    {body}
  </motion.div>
</AnimatePresence>
```

Plain CSS: absolutely position both states in a grid cell and transition
`opacity 350ms cubic-bezier(.215,.61,.355,1), transform 350ms` with
`transform: translateY(3.5%)` as the from-state.

### 7.3 `AppErrorView` — full-screen error

`app_error_view.dart`. Driven by a `Failure` (see `01-architecture-and-api-foundation.md`
§5 for the taxonomy; the icon/title mapping is in §12.3 of this chapter).

| Prop | Default |
|---|---|
| `failure` | required |
| `onRetry` | `null` — the retry button renders **iff this is non-null** |

Layout (wrapped in `ScrollableStateBody`, §7.21, so a pull-to-refresh still works while
the error is showing — which is exactly when a user reaches for it):

```
padding 24, column centred, mainAxisSize.min
  Icon(failure.icon)  size 56  colour error (#B3261E)
  gap 16
  Text(failure.title)          titleLarge, centred
  gap 8
  Text(failure.displayMessage) bodyMedium, onSurfaceVariant, centred
  [if onRetry != null]
    gap 24
    FilledButton.icon(Icons.refresh_rounded, "Try again")   // theme: radius 16, 48 tall
```

Note: the widget's own doc comment says the button also appears "when the failure is
retryable"; the code checks only `onRetry != null`. Follow the code.

**Web equivalent.** A centred column that fills the viewport height, is itself
scrollable, and carries a visible Retry control. Copy: `Try again`.

### 7.4 `AppTextInputField` — the unstyled (theme-default) field

`app_text_input_field.dart`. **Not exported, no call sites.** It is a thin
`TextFormField` that adds nothing but prop plumbing, so it renders with
`inputDecorationTheme` exactly as specified in §6: 16px radius, `#F5F5F5` fill, 16×16
content padding, 1.4px `outlineVariant` border going to 1.8px `primary` on focus, label
in `onSurfaceVariant` floating to `primary`/700/13px.

Props: `controller`, `initialValue`, `focusNode`, `labelText`, `hintText`, `helperText`,
`errorText`, `prefixIcon`, `suffixIcon`, `keyboardType`, `textInputAction`,
`textCapitalization` (default none), `obscureText` (false), `enabled` (true),
`readOnly` (false), `autofocus` (false), `maxLines` (1 — **forced to 1 when
`obscureText`**), `minLines`, `maxLength`, `validator`, `onChanged`, `onFieldSubmitted`,
`onTap`.

**Web:** this is the "default input" look. Build it, but know that every real form uses
§7.13 instead.

### 7.5 `BaseScaffoldWrapper<T>` — the screen shell

`base_scaffold_wrapper.dart`. Every screen's outermost widget. Owns safe area, the 16px
horizontal gutter, pull-to-refresh, the default floating support button, and Android
back-press semantics.

| Prop | Default | Behaviour |
|---|---|---|
| `body` | required | |
| `hPadding` | `16` | Horizontal screen padding, applied **once, here** |
| `bottompadding` | `null` | **Declared and never used** |
| `backgroundColor` | `context.colors.surface` (#FFFFFF) | |
| `appBar` | `null` | |
| `floatingActionButton` | **`CustomerCareFab`** | Overriding it removes the support button from that screen |
| `isScreenScrollable` | `false` | **Declared and never used** |
| `bottomSheet`, `bottomNavigationBar`, `persistentButtons` | `null` | Passed straight through to `Scaffold` |
| `onPullToRefresh` | `null` | Non-null wraps the whole scaffold in a `RefreshIndicator` |
| `onPopInvokedWithResult` | `null` | Custom back handler |
| `canPop` | `null` | Defaults to `!isRoot && !hasCustomBackHandler` |
| `extendBehindNavBar` | `false` | `true` drops the bottom safe area so content shows around the floating nav pill |

Scaffold flags: `extendBody: true`, `resizeToAvoidBottomInset: true`,
`SafeArea(bottom: !extendBehindNavBar)`.

Default FAB placement: `padding: only(bottom: MediaQuery.padding.bottom, right: 10)` —
i.e. it clears the device's home indicator, whatever its height, rather than using a
fixed offset.

**Back-press logic** (Android hardware/gesture back; also the browser Back button's
nearest analogue). When a pop is blocked, in order:

1. If the keyboard is open (`viewInsets.bottom > 0`) → dismiss the keyboard and stop.
2. Else if a custom `onPopInvokedWithResult` was supplied → call it with `didPop: false`.
3. Else if this is the root route → `ExitConfirmation.handleBack(context)`.

`ExitConfirmation` (`lib/core/utils/exit_confirmation.dart`) is a **two-step exit**: on
a non-first tab it switches back to tab 0 (Home) and disarms; on Home the first press
shows the snackbar **"Press back again to exit"** for exactly `2 seconds` and arms, and
a second press inside that window closes the app. The armed flag is static (the tabs are
an `IndexedStack`, so "back on Home twice" is one gesture repeated regardless of which
widget receives it).

**Web equivalent.** A `<PageShell>` providing: max-width + gutter, a sticky header slot,
a refresh affordance, and the global support button. The two-step exit has **no web
counterpart** — browsers own Back. Do not attempt a `beforeunload` imitation. What does
carry over: the keyboard rule becomes "Escape closes the open overlay before it
navigates", and "back on a non-first tab returns to Home" becomes ordinary history.

### 7.6 `BillImagePreview` — payment-proof / invoice viewer

`bill_image_preview.dart`. Used wherever a `PaymentTransactionModel`'s
`paymentProofUrl` / `billImage` / `invoiceImage` is shown — the course-detail bill sheet
and the standalone transaction screen. **Directly relevant to the website's manual
bank-QR checkout**: this is how a student re-reads the proof they uploaded.

Props: `url` (required), `title` (required but **not rendered** — kept for callers that
want it as a section label above the preview).

```
Column
  tap target →  opens full-screen viewer
    Container  bg surfaceContainerLow, radius 4, 1px outlineVariant, clip antiAlias
      Image(url)  width: 100%,  height: 180,  fit: CONTAIN
        while loading → ShimmerBox (radius 4) in a 180-tall box
        on error      → 180-tall surfaceContainerHighest box, radius 4, centred:
                        Icon(broken_image_outlined, onSurfaceVariant)
                        gap 4
                        "Could not load image"  bodySmall onSurfaceVariant
  gap 8
  Row
    Expanded OutlinedButton.icon(visibility_outlined 16, "View")
             padding vertical 8, visualDensity compact, theme radius 16
    gap 8
    Expanded FilledButton.tonalIcon(download_rounded 16, "Download")
             padding vertical 8, visualDensity compact
```

`fit: contain` on a neutral mat is deliberate: a bill is a document, and `cover` crops
away exactly the amount and reference number the student opened it to check.

Full-screen viewer: a full-screen dialog holding a pan/zoom viewport
(`InteractiveViewer`) with the image at `fit: contain`, a centred spinner while loading,
a `broken_image_outlined` glyph on failure, and a close `IconButton`
(`close_rounded`, white on `black54`) pinned top-right inside the safe area.

"Download" hands the URL to the OS browser (`LaunchMode.externalApplication`); if the
launch fails it shows the snackbar **"Could not launch URL to download bill image"**.
The URLs are signed and time-limited.

**Web equivalent.** The frame is an `<img>` in a bordered mat with `object-fit: contain`
and a fixed 180px height; "View" opens a lightbox with wheel/pinch zoom and pan;
"Download" is an `<a download>` (or a `target="_blank"` for a signed URL the server
serves with `Content-Disposition`). Same two buttons, same labels.

### 7.7 `ConfettiBurst` — the celebration particles

`confetti_burst.dart`. Dependency-free `CustomPaint`. Plays once on mount, calls
`onComplete` when done, is non-interactive (`IgnorePointer`) and lives in an overlay
above content.

| Prop | Default |
|---|---|
| `particleCount` | **90** (the source notes 60–100 reads premium; more becomes a screensaver) |
| `duration` | **2800ms** |
| `colors` | brand-led mix: `#E91E64` pink, `#FFC107` amber, `#4CAF50` green, `#2196F3` blue, `#FF7043` coral, `#9C27B0` violet |
| `onComplete` | `null` |

Per-flake randomisation (normalised 0–1 coordinates, so it scales to any bounds):

| Field | Range |
|---|---|
| `x0` start x | `0…1` of width |
| `vx` horizontal drift | `(rnd − 0.5) × 0.4` of width over the whole run |
| `vy0` initial fall speed | `0.15 … 0.40` of height |
| `size` longest edge | `6 … 14` px |
| `rotation0` | `0 … 2π` |
| `spin` | `(rnd − 0.5) × 8π` radians over the run |
| `circle` | coin flip — half circles, half rectangles |
| `wobble` sway amplitude | `0.01 … 0.04` of width |
| gravity | constant `1.15` |

Per-frame, with `t` the 0→1 progress:

```
y       = -0.08 + vy0·t + 0.5·1.15·t²     // starts just above the top edge
skip if y > 1.1                            // fully off-screen
sway    = sin(t·3π + rotation0) · wobble
x       = x0 + vx·t + sway
opacity = t < 0.1 ? t/0.1
        : t > 0.7 ? clamp(1 − (t − 0.7)/0.3, 0, 1)
        : 1
rotation = rotation0 + spin·t
shape    = circle ? circle(radius size/2) : rect(width size, height size × 0.5)
```

**Reduce motion:** when `MediaQuery.disableAnimations` is true it renders **nothing** and
fires `onComplete` on the next frame, so the surrounding celebration flow still
completes.

**Web equivalent.** A `<canvas>` sized to the viewport with `pointer-events: none`,
`position: fixed`, a high `z-index`, and a `requestAnimationFrame` loop implementing the
formulas above verbatim. Under `@media (prefers-reduced-motion: reduce)`, skip the canvas
entirely and invoke the completion callback immediately.

### 7.8 `CustomBottomSheet` — the modal sheet

`custom_bottom_sheet.dart`. Open it through the static `show<T>()`; the widget class is
also usable directly.

`CustomBottomSheet.show<T>({context, child, title, showDragHandle = true,
isScrollControlled = true, isDismissible = true, bottomNavBarPadding = 0})`:

| Aspect | Value |
|---|---|
| Barrier | Material default modal scrim, dismissible unless `isDismissible: false` |
| Background | `colorScheme.surface` (**#FFFFFF**, opaque — deliberately not translucent, so there is no see-through gap above the rounded corners) |
| Shape | top corners radius **24** (hardcoded in `show()`, overriding the theme's 28) |
| Drag handle | the **framework's**, themed: `outlineVariant`, **44×5** |
| Height | `isScrollControlled: true` → sizes to content, can exceed half the screen |

There is a deliberate subtlety: the theme sets `showDragHandle: true`, so `show()`
passes `showDragHandle: false` **into the widget** to avoid drawing a second,
hand-rolled handle on top of the framework's. The framework's is the one to keep — it is
themed *and* draggable, where a plain container is only decoration. The widget's own
handle (used only when constructed directly) is `4` tall × `40` wide, colour
`onSurfaceVariant` at **65%**, radius `2`, with `10px` vertical padding.

Body layout:

```
SafeArea(bottom: false)
  Column(min)
    [own drag handle, only when showDragHandle]
    [if title != null]
       Padding(horizontal 24) → Text(title) titleLarge BOLD, centred
       gap 16
    Flexible → SingleChildScrollView
       padding: LTRB(24, 0, 24, keyboardInset + navClearance)
```

`navClearance = bottomNavBarPadding > 0 ? bottomNavBarPadding
: MediaQuery.padding.bottom + 10`. The keyboard term and the safe-area term can never
double up: `MediaQuery.padding.bottom` is what remains of `viewPadding` *after*
`viewInsets`, so it collapses to zero exactly when the keyboard covers the gesture bar.

**Web equivalent.** A bottom-anchored dialog (`<dialog>` or a portal) with
`border-radius: 24px 24px 0 0`, `background: #FFFFFF`, a 44×5 `#D1D7DC` grab bar with
8px radius-2 rounding, 24px side padding, `max-height: 90vh` and an internal scroller.
Dismiss on backdrop click and Escape. Drag-to-dismiss is a nice-to-have, not required.
On desktop, consider centring it as a standard modal instead (**recommendation**).

### 7.9 `CustomButton` — the app's button

`custom_button.dart`. Three variants via `CustomButtonVariant { filled, outlined, text }`,
with named constructors `CustomButton.outlined(...)` and `CustomButton.text(...)`.

| Prop | Default |
|---|---|
| `text` | required |
| `onPressed` | `null` → **disabled** |
| `variant` | `filled` |
| `isLoading` | `false` → also forces disabled |
| `icon` | `null` — any widget, drawn before the label |
| `isFullWidth` | **`true`** |

Geometry and type — the same in all three variants:

- Height **52** always. `isFullWidth: true` additionally sets `width: 100%`;
  `false` only drops the width constraint, the height stays 52.
- Radius **4**, elevation **0**, horizontal padding **24**.
- Label: `fontWeight: w600, fontSize: 16` — a **raw `TextStyle`, not a theme style**.
  It inherits Inter from the global `fontFamily`, and it overrides the theme's
  `labelLarge` (14/700). So a `CustomButton` reads 16px/600 while a bare
  `FilledButton` reads 14px/700. Reproduce both.
- The label is `Flexible` with `maxLines: 1, overflow: ellipsis, textAlign: center`, so
  an icon plus a long label ellipsizes instead of overflowing in a narrow column.

| State | Filled | Outlined | Text |
|---|---|---|---|
| Default | bg `primary`, fg `onPrimary` | 1px `primary` border, fg `primary`, transparent fill | fg `primary`, no fill |
| Disabled (`onPressed == null` or `isLoading`) | bg `primary` at **50%**, fg `onPrimary` | border **and** fg `primary` at 50% | fg `primary` at 50% |
| Loading | 20×20 spinner, `strokeWidth 2`, colour `onPrimary` (filled) or `primary` (outlined/text), then an **8px** gap, then the label; the button is not pressable | same | same |
| With icon (not loading) | icon, 8px gap, label | same | same |
| Hover / press | Flutter M3 default state layer (§6) | | |

**Web equivalent.**

```css
.btn { height: 52px; border-radius: 4px; padding-inline: 24px;
       font: 600 16px/1 var(--font-sans); display: inline-flex;
       align-items: center; justify-content: center; gap: 8px; border: 0;
       cursor: pointer; }
.btn--full     { width: 100%; }
.btn--filled   { background: var(--primary); color: var(--on-primary); }
.btn--filled:disabled  { background: rgba(233,30,100,.5); }
.btn--outlined { background: transparent; color: var(--primary);
                 box-shadow: inset 0 0 0 1px var(--primary); }
.btn--outlined:disabled{ color: rgba(233,30,100,.5);
                 box-shadow: inset 0 0 0 1px rgba(233,30,100,.5); }
.btn--text     { background: transparent; color: var(--primary); }
.btn--text:disabled    { color: rgba(233,30,100,.5); }
```

Loading state: swap the leading slot for a 20px spinner with a 2px stroke, keep the
label, set `disabled` and `aria-busy="true"`.

### 7.10 `CustomCard` — the standard surface

`custom_card.dart`.

| Prop | Default |
|---|---|
| `child` | required |
| `padding` | `EdgeInsets.all(16)` |
| `onTap` | `null` |
| `backgroundColor` | `colorScheme.surface` (#FFFFFF) |
| `hasShadow` | **`true`** |
| `hasBorder` | **`false`** |

Spec: `width: 100%`, radius **4**; border (when on) 1px `outlineVariant`; shadow (on by
default) `shadow` at **5% alpha, blurRadius 10, offset (0, 4)` — i.e.
`box-shadow: 0 4px 10px rgba(0,0,0,0.05)`. With `onTap`, the whole card becomes an ink
surface with a matching 4px ripple clip.

Note the default is **shadow without a border** — the inverse of the Material `Card`
theme (which is border without shadow, at radius 22). Both appear in the app.

**Web:** `.card { width:100%; padding:16px; border-radius:4px; background:var(--surface);
box-shadow: 0 4px 10px var(--shadow-05); }` and `.card--bordered { border:1px solid
var(--outline-variant); }`, `.card--flat { box-shadow:none; }`.

### 7.11 `CustomDialog` — the app's dialog

`custom_dialog.dart`. Static `CustomDialog.show<T>({...,
barrierDismissible = true})`, or construct directly (which is what
`openDeleteAccount` does, so its buttons can pop the dialog's own route).

| Prop | Required? |
|---|---|
| `title`, `description`, `primaryButtonText`, `onPrimaryPressed` | yes |
| `secondaryButtonText`, `onSecondaryPressed` | no — `onSecondaryPressed` defaults to "pop the dialog" |
| `customContent` | no — an arbitrary widget slotted between description and buttons |
| `icon`, `iconColor` | no |

Layout:

```
Dialog  radius 6 (= radius × 1.5), elevation 0, bg surface (#FFFFFF)
  padding 24, Column(min)
    [if icon]
      Container padding 16, circle, bg (iconColor ?? primary) @ 10%
        Icon(icon) size 32, colour iconColor ?? primary
      gap 16
    Text(title)        headlineSmall + fontWeight.bold, onSurface, CENTRED
    gap 8
    Text(description)  bodyMedium, onSurfaceVariant, CENTRED
    [if customContent] gap 16, customContent
    gap 32
    Row
      [if secondaryButtonText] Expanded CustomButton.outlined  +  gap 16
      Expanded CustomButton (filled)
```

Both buttons are `CustomButton`s, so 52 tall at radius 4 with 16px/600 labels.

**Web:** a centred `<dialog>`, `max-width` ~360–420px (**recommendation**), 24px
padding, 6px radius, backdrop = Material's default scrim (`UNVERIFIED` exact alpha for
`showDialog`; the celebration dialog explicitly uses `rgba(0,0,0,0.45)` and that is a
safe match). Buttons side by side, equal width, secondary first. Escape and backdrop
click both cancel when `barrierDismissible`.

### 7.12 Snackbars — two of them, and they differ

Three entry points exist, and they do not look the same. Reproduce both looks.

**(a) `context.showSnackBar(message, {isError = false, duration})`**
(`lib/core/extensions/context_extension.dart`) — the common one.

| Aspect | Value |
|---|---|
| Behaviour | `hideCurrentSnackBar()` then show (animates the previous one out) |
| Content | plain `Text(message)` — inherits the theme's `bodyMedium` 600 in `onInverseSurface` |
| Background | theme `inverseSurface` **#303030**, or `error` **#B3261E** when `isError` |
| Shape | floating, radius **16** |
| Duration | **4 seconds** default |

**(b) `showCustomSnackbar({context, messageTitle, trailingLabel, onPressedTrailing,
margin, backgroundColor, textColor, trailingColor, borderRadius, behavior, duration})`**
(`custom_show_snackbar.dart`) — used where an action button is needed.

| Aspect | Value |
|---|---|
| Behaviour | `removeCurrentSnackBar()` then show (**removes instantly**, no exit animation) |
| Background | `colors.onSurface` **#1C1D1F** by default |
| Text | `bodyMedium` 600 in `onInverseSurface` (#F1F1F1) |
| Trailing | a `TextButton` whose label is `labelLarge` 600 in `inversePrimary` (#FFB1C8) |
| Shape | floating, radius **4** (`AppSize.appBR_4`) |
| Duration | **3 seconds** default |

**(c) `context.showSnackBarThen(message, {required action, isError = false,
delay = 1s})`** — shows the snackbar, waits `delay` so it can be read, then runs
`action` (usually navigation) if the widget is still mounted. Use this instead of firing
a snackbar and navigating in the same frame, which loses the snackbar behind the new
screen. Pinned by `test/premium_smoke_test.dart` → "showSnackBarThen shows the message,
then runs action".

**Web equivalent.** A single toast region, bottom-centre (**recommendation** — Flutter's
floating snackbar is bottom-centre with 16px inset), one toast at a time, replacing any
current toast. Variant A: `#303030` fill, `#F1F1F1` text at 14px/600, 16px radius, 4s.
Variant B: `#1C1D1F` fill, 4px radius, 3s, optional trailing text button in `#FFB1C8`.
Error variant: `#B3261E` fill. For (c), keep the 1s read delay before navigating.

### 7.13 `CustomTextField` — the field every form actually uses

`custom_text_field.dart`. A stateful `TextFormField` that overrides the input theme.

| Prop | Default |
|---|---|
| `labelText`, `hintText` | `null` |
| `controller` | `null` |
| `isPassword` | `false` |
| `keyboardType` | `null` |
| `validator` | `null` |
| `maxLines` | `1` (forced to 1 when `isPassword`) |
| `prefixIcon`, `suffixIcon` | `null` (the suffix is replaced by the eye toggle when `isPassword`) |
| `onChanged`, `onFieldSubmitted` | `null` |
| `inputFormatters` | `null` |
| `enabled` | `true` |
| `textInputAction` | `null` |

Visual spec (all four borders overridden — this is where the 4px radius comes from):

| Part | Value |
|---|---|
| Radius | **4** on every border state |
| Fill | `surface` (#FFFFFF) when enabled; `surfaceContainerHighest` at **30%** when disabled |
| Content padding | **16 × 16** |
| Enabled border | 1px `outlineVariant` |
| Focused border | **1.5px `primary`** |
| Error border | 1px `error` |
| Focused-error border | 1.5px `error` |
| Input text | `bodyLarge` (15/400) in `onSurface`; `onSurface` at 50% when disabled |
| Resting label | `bodyLarge` in `onSurfaceVariant` at **90%** |
| Floating label | `bodyMedium` (14) in **`primary`, weight 600** |
| Hint | `bodyLarge` in `onSurfaceVariant` at **70%** |
| Label behaviour | `FloatingLabelBehavior.auto` — the label sits *inside* the field as a placeholder when empty and unfocused, and rises to become the caption on focus or when it has text. The hint therefore only appears once the label has floated, acting as a format example rather than competing with the label |
| Password toggle | trailing `IconButton`, `Icons.visibility` / `visibility_off` in `onSurfaceVariant`; starts obscured |

This single-field-with-floating-label choice is deliberate: it removes the separate
label line above each field and shrinks total form height.

**Web equivalent.** The floating-label pattern: a relatively positioned wrapper, the
`<input>` with `padding: 16px`, `border: 1px solid #D1D7DC`, `border-radius: 4px`,
`background: #fff`, `font: 400 15px/1.4 Inter`; the `<label>` absolutely positioned and
transitioning to the top edge (scaled to 14px, weight 600, colour `--primary`) on
`:focus-within` and `:not(:placeholder-shown)`. Focus raises the border to
`1.5px var(--primary)`. Error swaps to `var(--error)`. The eye toggle is a button that
switches `type` between `password` and `text` (and should set `aria-pressed`).

### 7.14 `CustomerCareFab` — the global support button

`customer_care_fab.dart`. Rendered by `BaseScaffoldWrapper` **on every screen** unless
that screen supplies its own FAB. It is not the Material FAB (the FAB theme is unused);
it is a hand-built gradient circle.

Button:

| Aspect | Value |
|---|---|
| Size | **52 × 52**, circle |
| Fill | linear gradient, topLeft → bottomRight: `primary` → `primary` darkened by compositing black at 18% (`#E91E64` → ≈ `#BE1852`) |
| Shadow 1 | `primary` at 45%, blur 20, spread 2, offset (0, 6) |
| Shadow 2 | `primary` at 20%, blur 36, spread 6, offset (0, 10) |
| Icon | `Icons.headset_mic_rounded`, white, **24** |
| Idle animation | scale **1.00 ⇄ 1.08**, `easeInOut`, **1600ms** per leg, repeating with reverse — a slow breathing pulse, always on |
| Tap | `HapticFeedback.mediumImpact()`, then opens the care sheet |

Care sheet (opened with `showModalBottomSheet` directly, so the theme's drag handle is
used and no second handle is drawn):

| Aspect | Value |
|---|---|
| Shape / fill | top corners **28**, `colorScheme.surface`, `isScrollControlled: true` |
| Padding | 24 left/right |
| Badge | 56 × 56 gradient circle (same gradient), icon 26 white, shadow `primary` at 30% blur 16 offset (0, 6) |
| Title | **"Customer Care"** — `titleLarge`, weight **800**, tracking **−0.4** |
| Subtitle | **"We're here to help you"** — `bodyMedium`, `onSurfaceVariant`, 6px below the title |
| Gap to tiles | 24 |
| Tile 1 | icon `phone_in_talk_rounded`, label **"Call us"**, subtitle **`9705478100`**, gradient `#4CAF50` → `#2E7D32`, action `tel:9705478100` |
| Tile 2 | icon `chat_rounded`, label **"WhatsApp"**, subtitle **`9705478100`**, gradient `#25D366` → `#128C7E`, action `https://wa.me/9705478100` opened externally |
| Tile gap | 16 |
| Bottom clearance | `keyboardInset + safeAreaBottom + 10` |

Tile anatomy: radius **16**, fill `surfaceContainerLow`, 1px border `outlineVariant` at
**50%**, padding `16 × 14`; leading 48×48 gradient box at radius **14** with a shadow of
the gradient's first colour at 40%, blur 12, offset (0, 4), icon white 22; label
`titleSmall` weight 700; subtitle `bodySmall` `onSurfaceVariant` 2px under it; trailing
a 32px `surfaceContainerHigh` circle holding `arrow_forward_ios_rounded` at 14 in
`onSurfaceVariant`. Tap fires `HapticFeedback.selectionClick()`, closes the sheet, then
launches.

Both actions are fire-and-forget: they check `canLaunchUrl` and do nothing if it is
false (no error message).

**Web equivalent.** A fixed-position circular button, bottom-right, 52px, the same
gradient and double glow, breathing scale animation (suppress under
`prefers-reduced-motion`), opening a bottom sheet / popover with the same two rows.
`tel:` works on mobile browsers and is inert-but-harmless on desktop; the WhatsApp link
should open in a new tab. **Keep the phone number identical: `9705478100`.**

### 7.15 `FadeSlideIn` — the entrance reveal

`fade_slide_in.dart`. Fades in while sliding up. Plays **once on mount**.

| Prop | Default |
|---|---|
| `child` | required |
| `delay` | `Duration.zero` |
| `duration` | **400ms** |
| `offset` | **12** logical px of upward travel |

Curve `easeOutCubic`, applied to both the fade and the translate. When `delay` is zero
the controller starts immediately in `initState`; otherwise it starts after the delay if
still mounted.

**Reduce motion:** returns the child unwrapped, instantly, fully opaque.

**Where to use it, and where not to.** Use it on content that mounts once — headers,
hero blocks, dialogs, above-the-fold rows. **Do not** wrap recycled `ListView`/
`GridView` items: the animation replays whenever a fresh element state is created, so
those items re-animate every time they scroll back into view. (On the web the same trap
appears with virtualised lists and with React keys that change on re-render.)

**Shipped stagger.** The only staggered cascade in the app is the Home hero cluster
(`home_dashboard_view.dart`): welcome header `0ms` → serif hero headline `70ms` →
search field `140ms`. Every other `FadeSlideIn` in the app (course detail, Learn,
Explore, the payment-method sheet, the ad strip, the ad detail page, transaction detail)
uses the default zero delay. So the canonical stagger step is **70ms**, applied to at
most three siblings.

**Web equivalent** — Framer Motion:

```jsx
<motion.div
  initial={{ opacity: 0, y: 12 }}
  animate={{ opacity: 1, y: 0 }}
  transition={{ duration: 0.4, delay: i * 0.07, ease: [0.215, 0.61, 0.355, 1] }}
/>
```

Plain CSS: `@keyframes fadeSlideIn { from { opacity:0; transform: translateY(12px) } to
{ opacity:1; transform:none } }` with `animation: fadeSlideIn .4s
cubic-bezier(.215,.61,.355,1) both` and `animation-delay: 0/70/140ms`. Trigger on entry
with an `IntersectionObserver` for below-the-fold blocks. Under
`prefers-reduced-motion: reduce`, set `animation: none` and no transform.

### 7.16 `GradientProgressBar` — course completion

`gradient_progress_bar.dart`. Used on My Learning cards.

| Prop | Default |
|---|---|
| `value` | required, **clamped to 0…1** |
| `height` | **6** |

Spec: outer `ClipRRect` at radius **= `height`** (so at the default it is a fully-round
capsule). Track fills the full width in `surfaceContainerHighest` (#E3E3E3). Fill is
`width × clampedValue` with a horizontal gradient `primary` → `primary` at **60%**.

**Web:**

```css
.progress { height: 6px; border-radius: 6px; overflow: hidden;
            background: var(--surface-container-highest); }
.progress > i { display:block; height:100%;
                background: linear-gradient(to right, var(--primary), var(--primary-60)); }
```

with `role="progressbar"` and `aria-valuenow`.

### 7.17 `KeyboardAwareFooter` — the pinned CTA bar

`keyboard_aware_footer.dart`. Solves a genuine Flutter layout bug and therefore has a
**partial** web analogue only — read the note at the end.

| Prop | Default |
|---|---|
| `child` | required |
| `padding` | `EdgeInsets.all(16)` — applied as `SafeArea.minimum`, i.e. a **floor**: the device's bottom inset wins when larger |
| `showTopBorder` | `false` → when true, a 1px `outlineVariant` rule along the top edge |
| `backgroundColor` | `colorScheme.surface` |

Mechanism: pad the bar by `MediaQuery.viewInsets.bottom` (the keyboard height), tracked
frame-by-frame as the keyboard animates. Because that padding counts toward the
scaffold's bottom-widgets height, the body shrinks by the same amount — so the CTA is
never under the keyboard and never overlapping the content in either state. The bottom
safe area comes from `SafeArea` rather than being added by hand, because
`MediaQuery.padding.bottom` already collapses to zero once the keyboard covers the
gesture bar, so the two insets cannot double up.

Use for **form CTAs** ("Post", "Save", "Enroll"). **Do not** use for tab bars — a
navigation bar riding on top of the keyboard is wrong; those should stay put and let the
keyboard cover them.

Pinned by `test/keyboard_and_sheet_layout_test.dart`: the CTA must sit above an open
300px keyboard on a 600-tall screen; it must still be pinned to the bottom with no
keyboard; and it must clear a 34px home indicator.

**Web note.** Browsers do not resize the layout viewport for the on-screen keyboard the
way Flutter does, and there is no `viewInsets`. The closest equivalent is
`window.visualViewport` (`height`, `offsetTop`) plus a sticky footer:
`position: sticky; bottom: 0` (or `position: fixed` with a spacer). On desktop this
component is simply a sticky action bar — `background: var(--surface)`, 16px padding,
optional `border-top: 1px solid var(--outline-variant)`. Mark the mobile-keyboard
behaviour as **(recommendation)**; the repo has nothing to say about web keyboards.

### 7.18 `LoginRequiredView` and `promptLogin` — the auth gates

`login_required.dart`. Two gates, for two different situations.

**`LoginRequiredView`** — a whole *screen* that requires a session. It is a
`PremiumEmptyView` with auth-flavoured defaults:

| Prop | Default |
|---|---|
| `title` | **"Sign in to continue"** |
| `message` | required |
| `icon` | `Icons.lock_outline_rounded` |
| action | fixed: label **"Log in"**, navigates to the login route |

Navigation uses `go`, not `push`: the auth flow is redirect-driven, and pushing login
onto the shell leaves it stranded on top after sign-in (the guard swaps the underlying
route to `/home` but cannot pop an imperative page). Replacing the stack lets the
redirect move login → home cleanly. **Web equivalent:** a client-side *replace*
(`history.replaceState` / `router.replace`), not a push, so Back does not return to the
gate.

The five shipped gates, verbatim:

| Screen | Icon | Title | Message |
|---|---|---|---|
| My Learning | `school_outlined` | **Start learning** | Log in to enroll in courses and track your progress here. |
| Wishlist | `favorite_border_rounded` | **Save your favourites** | Log in to add courses to your wishlist and pick up where you left off. |
| Profile | `person_outline_rounded` | **Your profile** | Log in to manage your account, preferences and certificates. |
| Notifications | `notifications_none_rounded` | **Stay in the loop** | Log in to get course announcements, payment updates and Q&A replies. |
| Transactions | `receipt_long_outlined` | **Track your payments** | Log in to see every order and its payment status. |

**`promptLogin(context, {message = 'Log in to continue'})`** — for a login-only
*action* taken by a guest. It shows the message as a snackbar, holds it for **1 second**
so it can be read, then navigates to login (via `showSnackBarThen`, §7.12c). Shipped
call sites:

| Action | Message |
|---|---|
| Tapping the wishlist heart as a guest | **Log in to save courses** |
| Tapping Enroll as a guest | **Log in to enroll in this course** |

Guest behaviour generally: Home, Explore, Search, course detail, instructor profile and
the advertisement pages are all fully browsable without a session; My Learning,
Wishlist, Profile, Notifications and Transactions show the gate above. See
`02-auth-and-account.md` for the session model.

### 7.19 `PremiumEmptyView` — the empty state

`premium_empty_view.dart`.

| Prop | Default |
|---|---|
| `icon` | required |
| `title` | required |
| `message` | `null` |
| `actionLabel` / `onAction` | `null` — the button renders only when **both** are non-null |

Layout (wrapped in `ScrollableStateBody`, so it stays pull-refreshable):

```
padding 32, Column(min), centred
  Container 96 × 96, circle
    gradient topLeft → bottomRight: primary @ 18%  →  primary @ 6%
    Icon(icon) size 44, colour primary
  gap 24
  Text(title)    titleMedium + weight 800, centred
  [if message]
    gap 8
    Text(message) bodyMedium, onSurfaceVariant, centred
  [if onAction && actionLabel]
    gap 24
    FilledButton(actionLabel)   // theme: radius 16, min height 48, bg primary
```

Shipped empty states, verbatim (copy inventory in §12.2):

| Screen | Icon | Title | Message | Action |
|---|---|---|---|---|
| Wishlist | `favorite_rounded` | Your wishlist is empty | Tap the heart on any course to save it here and come back later. | Browse courses |
| My Learning (none) | `school_rounded` | No courses yet | Browse the catalog and enroll to start building your skills. | Explore courses |
| My Learning (filtered) | `filter_list_off_rounded` | Nothing in this tab yet | Switch filters or enroll in a course to see it here. | — |
| Notifications (none) | `notifications_none_rounded` | No notifications yet | Course announcements, payment updates and replies to your questions will land here. | Browse courses |
| Notifications (filtered) | `filter_alt_off_rounded` | Nothing matches these filters | Try a different category, or clear the filters to see everything. | Clear filters |
| Transactions | `receipt_long_outlined` | No transactions yet | Orders you place will show up here, along with their payment status. | — |
| Course chat | `forum_outlined` | No messages yet | Start the conversation — say hello to your classmates. | — |
| Forum (no search) | `forum_outlined` | No discussions yet | Be the first to start a discussion or ask a question. | — |
| Forum (search) | `forum_outlined` | No matching discussions | Try a different search or filter. | — |

**Web:** a centred block, `max-width` ~420px (**recommendation**), 32px padding; the
medallion is `width:96px;height:96px;border-radius:50%;background:linear-gradient(135deg,
var(--primary-18), var(--primary-06))` with a 44px icon in `--primary`.

### 7.20 `PromoCarousel` — the shared paging shell

`promo_carousel.dart`. Extracted so `BannerCarousel` (`GET /banners`) and
`AdvertisementStrip` (`GET /advertisements`) cannot drift apart — they sit on the same
screen, and two hand-rolled carousels with different timings and dot styling would read
as a bug. Callers own what a *page* looks like; this owns paging.

| Prop | Default |
|---|---|
| `itemCount` | required |
| `itemBuilder(context, index)` | required |
| `height` | required — **fixed, not intrinsic**: a paged viewport needs a bounded height, and pages of differing heights would make the strip jump as it advances |
| `autoAdvance` | **4 seconds**. `null`, or a single page, disables it |
| `viewportFraction` | **0.98** — the next page peeks by 2% |

Behaviour:

- `itemCount == 0` → renders **nothing** (`SizedBox.shrink`).
- Dots render only when `itemCount > 1`, separated from the viewport by an **8px** gap.
- Auto-advance: a periodic timer every `autoAdvance`, animating to `(page + 1) %
  itemCount` over **400ms** with `easeOut`. Disabled when `itemCount < 2`.
- The timer is re-synced when `itemCount` or `autoAdvance` changes, because the list can
  arrive after the first build (one ad, then three) and a strip that never starts
  advancing because it was built empty is a silent failure. If the current page index
  is now out of range it resets to 0.

Dot indicator: a centred row; each dot is `height 6`, radius `3`, horizontal margin `3`;
the active dot is **18 wide** and `primary`, inactive dots are **6 wide** and
`outlineVariant`; the width change animates over **200ms**.

**Web equivalent.** A scroll-snap track (`scroll-snap-type: x mandatory`, each page
`scroll-snap-align: center`, `width: 98%`) with a 4s auto-advance interval that pauses
on hover/focus (**recommendation** — the app has no hover), plus the dot row above.
Respect `prefers-reduced-motion` by disabling auto-advance and using instant scroll.

### 7.21 `ScrollableStateBody` — why empty and error states scroll

`scrollable_state_body.dart`. Centres its child in the available space **while keeping it
scrollable**, so a surrounding pull-to-refresh still receives the drag.

The bug it fixes: empty and error states are naturally short, and a non-scrolling body
swallows the pull gesture entirely — meaning pull-to-refresh silently stops working in
exactly the states where a user reaches for it. Pinned by three tests in
`premium_smoke_test.dart` ("keeps a tiny child pullable", "a bare `Center` swallows the
same pull", "falls back to `Center` when height is unbounded").

Implementation: measure the incoming constraints. If the height is **bounded**, render a
`SingleChildScrollView` with `AlwaysScrollableScrollPhysics` around a `ConstrainedBox`
whose `minHeight` equals the viewport height, with the child centred inside. If the
height is **unbounded** (nested inside a `Column`, another scroll view, …) there is no
viewport to fill and no refresh gesture to serve, so it falls back to a plain `Center`
rather than throwing on an infinite constraint.

Used by `AppErrorView` and `PremiumEmptyView` (and therefore by `LoginRequiredView`).

**Web equivalent.** `min-height: 100%` on the state block inside the same scroll
container as the content, so the refresh control / scroll position behaves identically
in every state. Mostly this is a non-issue on the web — but keep the principle: an empty
state must not remove the page's refresh affordance.

### 7.22 `SectionErrorView` — per-section error

`section_error_view.dart`. Compact inline error for a single section of a screen (one
Home rail, say), so the rest of the page keeps working when only one request failed.

| Prop | Required |
|---|---|
| `failure` | yes |
| `onRetry` | **yes** (unlike `AppErrorView`, this is not optional) |

```
Container width 100%, padding 16
  bg surfaceContainerLow (#F5F5F5), radius 4, 1px outlineVariant border
  Column(min), centred
    Icon(failure.icon) size 28, colour error
    gap 8
    Text(failure.displayMessage) bodyMedium, onSurfaceVariant, centred
    gap 8
    TextButton.icon(refresh_rounded size 18, "Try again")   // theme radius 12, fg primary
```

**Web:** a bordered grey panel inline in the section's slot, same three rows, same copy.

### 7.23 `SectionHeader` — the bold title with the pink "See all"

`section_header.dart`. Heads every rail and list across Home, My Learning and Wishlist.

| Prop | Default |
|---|---|
| `title` | required |
| `actionLabel` | `null` |
| `onAction` | `null` — the action renders only when **both** are non-null |

```
Row, crossAxisAlignment centre
  Expanded → Text(title)  titleLarge (18) with weight 800 and tracking −0.4
  [if action]
    ink target, ripple radius 4
      padding horizontal 8, vertical 4
      Text(actionLabel)  labelLarge (14) weight 700, colour PRIMARY (#E91E64)
```

Shipped titles: `Categories`, `Browse categories`, `Top searches`,
`Recommended for you`, `Featured courses`, `Popular courses` — and, when a category
filter is active, that last one becomes `Courses in this category`. The action label is
always **`See all`**.

**Web:**

```css
.section-head { display:flex; align-items:center; gap:8px; }
.section-head h2 { flex:1; font:800 18px/1.2 var(--font-sans); letter-spacing:-0.4px;
                   color: var(--on-surface); }
.section-head a  { font:700 14px/1 var(--font-sans); color: var(--primary);
                   padding:4px 8px; border-radius:4px; text-decoration:none; }
```

### 7.24 `ShimmerBox` — the skeleton primitive

`shimmer_box.dart`. One animated placeholder block; skeletons are built by arranging
several of these in the shape of the content that is loading.

| Prop | Default |
|---|---|
| `width` / `height` | `null` (fill) |
| `borderRadius` | `BorderRadius.circular(4)` (= `AppConstants.radius`) |

Animation: a 3-stop horizontal gradient `[base, highlight, base]` at stops
`[0.35, 0.5, 0.65]`, whose coordinate frame slides by 2 alignment units over a
**1200ms** linear loop (`begin: Alignment(-1 − 2t, 0)`, `end: Alignment(1 − 2t, 0)`,
`repeat()` without reverse). Net effect: the band sweeps **right-to-left** and then
jumps back. Note the direction — most web shimmers sweep left-to-right.

Colours: `base = surfaceContainerHigh` (**#E9E9E9**); `highlight = onSurface at 5%
composited over base`, which computes to **≈ #DFDFDF** — i.e. the travelling band is
very slightly **darker** than the base, not lighter. Reproduce that; a bright white
sweep reads as a different product.

**Web:**

```css
.shimmer { border-radius: 4px; background:
  linear-gradient(to right, #E9E9E9 35%, #DFDFDF 50%, #E9E9E9 65%);
  background-size: 200% 100%; animation: shimmer 1.2s linear infinite; }
@keyframes shimmer { from { background-position: 100% 0 } to { background-position: -100% 0 } }
@media (prefers-reduced-motion: reduce) { .shimmer { animation: none; background: #E9E9E9 } }
```

(The app's shimmer does *not* itself check reduce-motion; adding the guard on the web is
a **recommendation** and an improvement.)

### 7.25 `SoftPulse` — the "look here" heartbeat

`soft_pulse.dart`. A slow opacity heartbeat for something that should catch the eye
without nagging: today's class badge, a "new" dot, an unread marker.

| Prop | Default |
|---|---|
| `child` | required |
| `minOpacity` | **0.2** — how far the fade dips. Higher = subtler; 1.0 would sit still |
| `period` | **620ms** — one half-cycle (bright → dim). A full blink is twice that |

Animates opacity `1 → minOpacity` with `easeInOut`, repeating with reverse. It dips
rather than blinking off, so the label stays legible at every point of the cycle — but
the shipped default swing is wide and quick enough to read as a blink from across the
screen.

Reduce motion: stops the ticker and renders the child plain and fully opaque. The check
is done in `build`, not `initState`, because `disableAnimations` is a `MediaQuery` value
that can flip while the widget is on screen.

Use it on a **single small element** (a pill, a glyph). Pulsing a whole card turns a hint
into a strobe.

Pinned by three tests: it must fade measurably (reaching `minOpacity` exactly after one
full leg), it must never drop below 0.2 at the shipped defaults across two cycles, and
under reduce-motion there must be no fade wrapper at all.

**Web:** `@keyframes softPulse { from { opacity: 1 } to { opacity: .2 } }` with
`animation: softPulse .62s ease-in-out infinite alternate`, disabled under
`prefers-reduced-motion`.

### 7.26 `showSuccessCelebration(...)` — the moment of delight

`success_celebration.dart`. A confetti burst over the whole screen while a success card
springs in with an animated tick. Used for payment verified and free enrolment.

```dart
showSuccessCelebration(context, {
  required String title,
  required String message,
  String ctaLabel = 'Start learning',
  VoidCallback? onCta,
})
```

Mechanism: a `ConfettiBurst` is inserted into the **root overlay** (above the dialog
barrier, so it plays over the whole screen) and removes itself when it finishes or when
the dialog closes, whichever is first. Then a dialog is shown with
`barrierDismissible: true` and a barrier of **`rgba(0,0,0,0.45)`**. The returned future
resolves when the card is dismissed — via the CTA or a barrier tap.

Card:

| Aspect | Value |
|---|---|
| Shape | radius **6** (`radius × 1.5`), elevation 0, bg `surface` |
| Padding | 24 |
| Badge | circle, fill `success` (#006C45) at **12%**, padding 16, `Icons.check_rounded` size **40** in `success` |
| Badge animation | `ScaleTransition` on `Interval(0, 0.7, curve: elasticOut)` of a **650ms** controller |
| Text animation | `FadeTransition` on `Interval(0.2, 1, curve: easeOut)` of the same controller |
| Title | `headlineSmall` + `bold`, `onSurface`, centred |
| Message | `bodyMedium`, `onSurfaceVariant`, centred, 8px below |
| Gap to CTA | 32 |
| CTA | full-width `CustomButton` (52 tall, radius 4, 16/600) — pops the dialog, then runs `onCta` |

Reduce motion: the badge is drawn without the spring and the text without the fade; the
confetti renders nothing (§7.7).

Shipped copy:

| Trigger | Title | Message | CTA |
|---|---|---|---|
| Free enrolment (course detail) | **You're enrolled! 🎉** | You now have full access to this course. | `Start learning` (default) |
| Paid unlock (course detail) | **Payment successful 🎉** | Your course is unlocked and ready to go. | `Start learning` (default) |
| Paid unlock (inside Learn) | **Payment successful 🎉** | Your classes are unlocked and ready to go. | **Back to class** |

**Website relevance.** With manual bank-QR checkout the website will *not* reach these
immediately after submitting a payment proof — a manual payment goes to
`pending`/`under review` and a human approves it later. Use the celebration only when
access is actually granted: a Rs. 0 / free enrolment, or the moment a poll of
`myEnrollmentStatus` on `GET /courses/:id/preview` flips to enrolled. The "still under
review" path gets a snackbar, not confetti (§12.1).

**Web equivalent.** A modal with a 0.45 black backdrop, a spring-in tick badge
(`cubic-bezier` approximation of `elasticOut`, or a keyframed overshoot: scale
0 → 1.15 → 0.95 → 1 over 455ms), text fading in from 130ms to 650ms, and a
fixed-position confetti canvas above the backdrop (§7.7).

---

## 8. Shared visual vocabulary defined inside features

These are not in the component library, but they define the app's look as much as
anything in §7 and are reused across several screens. Composition and data are specified
in `03-catalog-home-explore-search.md`; the **visual spec** is here so the website's
component library can own them.

### 8.1 `CourseRail` — the self-measuring horizontal rail

`lib/feature/home/presentation/widgets/course_rail.dart`.

| Prop | Default |
|---|---|
| `itemCount` | required |
| `itemBuilder(context, index)` | required |
| `spacing` | **16** (`spacingMd`) |

A horizontal scroller containing a `Row` with `crossAxisAlignment: start` and a
`spacing`-wide gap between items. **No height** — the rail is exactly as tall as its
tallest card. `start` alignment (not `center`) so a card with less to say sits at the top
of the rail beside a taller one, which also keeps every thumbnail on one line and is what
makes a rail scannable.

The trade it accepts: a `Row` builds every child up front, where a lazy list builds only
what is on screen. That is correct for a rail — one section's courses, each a thumbnail
and five lines of text. Anything longer belongs behind "See all".

**Web:** `display:flex; gap:16px; align-items:flex-start; overflow-x:auto;
scrollbar-width:none;` plus `scroll-snap-type: x proximity` on mobile
(**recommendation**). Never set a height.

### 8.2 Card anatomy — `CourseCard` (the rail card)

`course_card.dart`. Width **172**, `mainAxisSize: min` (sizes to content — it must not
stretch to fill a grid cell or a `SizedBox`), children top-aligned:

```
172-wide column
  AspectRatio 16:9
    thumbnail, clipped at radius 0
    level badge   pinned left: 6, top: 6
    overlay slot  pinned right: 6, top: 6      (the wishlist heart, when supplied)
  gap 8
  title        titleSmall + weight 700 + height 1.25, maxLines 2, ellipsis
  gap 3
  byline       instructor (left) + course length (right), one row
  [if class schedule]  gap 5  +  class-time pill
  gap 5
  rating chip  (renders nothing when avgRating == null)
  gap 4
  price tag
  [if isFeatured]  gap 6  +  "Bestseller" badge
```

Measured heights on real data: **208** logical px on the live catalogue (no ratings, no
Bestseller), **252** at its tallest. The featured card variant measures **290** and
**334**.

### 8.3 The card sub-components (`course_meta.dart`)

| Component | Spec |
|---|---|
| `CourseThumbnail` | `AdaptiveImage` with `fit: cover`. Placeholder **and** error: a `surfaceContainerHigh` (#E9E9E9) box with a centred `play_circle_outline` glyph in `onSurfaceVariant`. Loading: the same box with a centred `CircularProgressIndicator(strokeWidth: 2)` |
| `CourseLevelBadge` | Renders **nothing** when the level is unknown. Label = the level name with its first letter capitalised ("Beginner"). Padding `8 × 3`, radius **6** (`radius + 2`), fill a topLeft→bottomRight gradient of `black @ 55%` → `black @ 40%`, 0.8px border of `white @ 18%`, text `labelSmall` white weight 700 tracking **+0.3** |
| `CourseDurationText` | Renders nothing when the length is unknown. `Icons.event_rounded` at **12** in `onSurfaceVariant`, a 3px gap, then the label in `bodySmall` weight 600 `onSurfaceVariant`, `maxLines: 1` |
| `CourseByline` | One row: instructor name (`bodySmall`, `onSurfaceVariant`, `maxLines 1`, ellipsis, takes the free space) on the left; course length on the right after an 8px gap. With no instructor the left becomes a spacer; with neither half the whole row **disappears** and the card closes up. Sharing one row is deliberate: these cards sit in fixed-height rails and grid cells, so length on its own line would push the price out the bottom |
| `CourseBestsellerBadge` | Fixed text **"Bestseller"**. Padding `8 × 3`, radius **4**, fill `#ECEB98`, text `labelSmall` weight 700 in `#3D3C0A` |
| `CourseRatingChip` | Renders nothing when `avgRating == null` (which is every course on the live catalogue today). Otherwise: the average to **one decimal** in `labelMedium` weight 700 coloured `#B4690E`, a 3px gap, then five 14px stars in `#E59819` — `star_rounded` where `rating ≥ i+1`, `star_half_rounded` where `rating ≥ i+0.5`, else `star_border_rounded` |
| `CoursePriceTag` | Free course → the word **"Free"** in `titleSmall` weight 700 coloured `success` (#006C45). Otherwise `Rs. <price>` in `titleSmall` weight 700 `onSurface`, and when discounted a 4px gap then `Rs. <original>` in `bodySmall` `onSurfaceVariant` with `line-through`. The whole row is scale-to-fit (`FittedBox`, left-aligned) so both prices survive a narrow 2-up grid cell. **No thousands separator** — see §11.3 |
| `CourseClassTime` | Renders nothing when the course has no schedule. A pill: padding `6 × 2`, radius **4**, fill tint at **7%** (18% on dark), 1px border tint at **18%** (35% on dark), where tint = `primary` normally or **white** when `onDark: true` (cards over a photo). Contents: `Icons.schedule_rounded` at **12**, a 4px gap, then the label in `labelSmall` weight 700, scale-to-fit rather than ellipsized — a half-shown time is worse than a slightly smaller one |

### 8.4 `CategoryChipList` — the category filter pills

`category_chip_list.dart`. A 40-tall horizontal list with an **8px** gutter. Tapping the
already-selected pill clears the filter (the caller decides; the list just reports the id).

Pill: `AnimatedContainer`, **220ms**, `easeInOut`, horizontal padding **18**
(`spacingMd + 2`), centred label, radius **100**.

| State | Fill | Border | Label |
|---|---|---|---|
| Unselected | `surface` (#FFFFFF) | 1.2px `outlineVariant` | `labelLarge` weight **500**, colour `onSurface`, tracking 0 |
| Selected | gradient topLeft→bottomRight `primary` → `primary` darkened by black at 15% (≈ `#E91E64` → `#C61A55`), plus a glow `primary @ 30%`, blur 10, offset (0, 3) | transparent | `labelLarge` weight **700**, **white**, tracking **+0.1** |

Note this is **not** the Material chip theme (which would be `surfaceContainerLow` with a
`primaryContainer` selected fill). The pills are hand-built.

### 8.5 `BannerCarousel` — the editorial promo strip

`banner_carousel.dart`. A `PromoCarousel` at height **180**, each page inset by **4px**
horizontally, clipped at radius **0**.

- Image: `AdaptiveImage` at full width, `borderRadius: zero`.
- Loading: `surfaceContainerHigh` box with a centred `CircularProgressIndicator(strokeWidth: 2)`.
- Placeholder/error fallback: a topLeft→bottomRight gradient `primary` → `primaryContainer`
  with the banner title (or, if absent, the literal string **"Course Fisher"**) centred in
  `titleMedium` weight 700 coloured `onPrimary`, padding 16.
- When the banner has a title, a bottom-up scrim is drawn over the image —
  `linear-gradient(to bottom, transparent 40%, rgba(0,0,0,0.80) 100%)` — and the title
  sits at `left/right/bottom: 16` in `titleMedium`, **white**, weight **800**, height
  1.15, `maxLines 2`, ellipsis, with a text shadow of `black54` at blur 8. A scrim rather
  than a box keeps the headline legible over any image without a boxy background.
- Tap opens `banner.link` in the external browser; a link that cannot be opened shows the
  snackbar **"Could not open this link"**. No link → not tappable.

`/banners` is empty in production, so in practice this strip does not render at all —
which is exactly why its spacing has to live inside the rendered branch (§5.3).

### 8.6 `SponsoredTag` — the paid-placement label

`lib/feature/advertisement/presentation/widgets/advertisement_card.dart`. Fixed text
**"Sponsored"**. Padding `8 × 3`, radius **4**; over a photo: fill `black @ 55%`, text
white; on a themed surface (`onLight: true`): fill `surfaceContainerHigh`, text
`onSurfaceVariant`. Type `labelSmall` weight 700, tracking **+0.4**.

Every paid placement is labelled. This is a product rule, not decoration — carry it to
the web.

### 8.7 `WishlistHeartButton` — the save toggle

`lib/feature/wishlist/presentation/widgets/wishlist_heart_button.dart`.

| Prop | Default |
|---|---|
| `course` | required |
| `size` | **20** (rails pass **18**) |
| `filledBackground` | **true** — sits on a translucent circular chip, for overlaying thumbnails |

Glyph: `Icons.favorite_rounded` when saved, `favorite_border_rounded` when not. Colour:
`primary` when saved; otherwise `onSurface` on the chip variant, `onSurfaceVariant` bare.

Chip (when `filledBackground`): padding 6, circle, fill `surface at 90%`, shadow
`shadow @ 15%`, blur 6, offset (0, 2). Bare variant: padding 4, no chip.

Tap animation: a scale controller bounded **0.85 → 1.0** over **220ms**, played as
`reverse()` then `forward()` — a quick squeeze-and-pop. Guests get `promptLogin` with
**"Log in to save courses"** instead of a toggle. The toggle itself is optimistic (see
`07-my-learning-wishlist-certificates.md`).

### 8.8 The floating navigation pill (shell chrome)

`lib/feature/navigation/presentation/screens/main_navigation_screen.dart`. Not a
component-library widget, but it is the app's most distinctive chrome and the website
needs a decision about it.

Five tabs, in order, with these exact labels: **Home**, **Explore**, **My Learning**,
**Wishlist**, **Profile**. Bar height **60**, inner inset **6** (`spacingXs + 2`),
outer padding `20 / 20 / 16` (left, right, bottom), radius **100**, fill
`surface at 82%` behind a **20px** backdrop blur (frosted glass), 1px `outlineVariant`
border, and a shadow of `onSurface @ 12%`, blur 28, offset (0, 10) drawn outside the clip
so it is not cut off. Tab taps fire `HapticFeedback.selectionClick()`. A long-press or
horizontal drag picks up a "lens" that rides over the icons.

**Web (recommendation):** a top navigation bar is the right call for desktop; keep a
bottom pill only for narrow viewports if you want the app feel. The frosted-glass recipe
translates directly: `background: rgba(255,255,255,0.82); backdrop-filter: blur(20px);
border: 1px solid var(--outline-variant); border-radius: 100px; box-shadow: 0 10px 28px
rgba(28,29,31,0.12);`. The lens gesture has no web analogue — drop it.

---

## 9. Motion

Everything the app animates, in one place. Total vocabulary: five durations, four curves.

### 9.1 The motion table

| Motion | Duration | Curve | Notes |
|---|---|---|---|
| Entrance reveal (`FadeSlideIn`) | **400ms** | `easeOutCubic` | fade 0→1 + translateY 12px→0 |
| Entrance stagger step | **70ms** | — | Home hero only: 0 / 70 / 140ms |
| State swap (`AnimatedContentSwitcher`) | **350ms** | in `easeOutCubic`, out `easeInCubic` | fade + translateY 3.5% of own height |
| Image fade-in (`AdaptiveImage`) | **200ms** | `easeOut` | skipped for synchronously-decoded images |
| Shimmer sweep | **1200ms** | linear, looping | right-to-left |
| Carousel page change | **400ms** | `easeOut` | |
| Carousel auto-advance interval | **4000ms** | — | |
| Dot indicator width change | **200ms** | (implicit) | 6px ⇄ 18px |
| Category pill selection | **220ms** | `easeInOut` | |
| Wishlist heart squeeze | **220ms** | linear, 0.85 ⇄ 1.0 | reverse-then-forward |
| Support FAB breathing | **1600ms** per leg | `easeInOut`, repeat reverse | scale 1.00 ⇄ 1.08 |
| `SoftPulse` heartbeat | **620ms** per leg | `easeInOut`, repeat reverse | opacity 1 ⇄ 0.2 |
| Success badge spring | **650ms** controller, `Interval(0, 0.7)` | `elasticOut` | scale-in with overshoot |
| Success text fade | **650ms** controller, `Interval(0.2, 1)` | `easeOut` | |
| Confetti | **2800ms** | custom physics (§7.7) | 90 particles |
| Tooltip appearance delay | **450ms** wait | — | |
| Exit-confirmation window | **2000ms** | — | not visual, but it is the snackbar's duration |
| Page transition | platform default | `PredictiveBack` (Android) / `Cupertino` (iOS) | do not port to the web |

The house rule the source states: keep durations roughly **200–400ms** and curves
`easeOut*`. Everything above 400ms in the table is either a looping ambience (shimmer,
pulse, FAB) or a one-off celebration.

### 9.2 Curve equivalents

| Flutter | CSS `cubic-bezier` |
|---|---|
| `easeOut` | `cubic-bezier(0.25, 0.1, 0.25, 1)` (CSS `ease-out` is close enough) |
| `easeOutCubic` | `cubic-bezier(0.215, 0.61, 0.355, 1)` |
| `easeInCubic` | `cubic-bezier(0.55, 0.055, 0.675, 0.19)` |
| `easeInOut` | `cubic-bezier(0.42, 0, 0.58, 1)` |
| `elasticOut` | No bezier equivalent. Use a keyframed overshoot (scale `0 → 1.15 → 0.95 → 1.02 → 1`) or Framer Motion `type: 'spring', stiffness: 300, damping: 12` (**recommendation**) |

### 9.3 Reduce motion

Three widgets check `MediaQuery.disableAnimations` and degrade gracefully:

| Widget | Behaviour under reduce-motion |
|---|---|
| `FadeSlideIn` | renders the child instantly, unwrapped, fully opaque |
| `SoftPulse` | stops the ticker, renders the child plain and opaque; re-checked on every build because the setting can flip mid-screen |
| `ConfettiBurst` | renders **nothing** and fires `onComplete` on the next frame, so the celebration flow still completes |
| `showSuccessCelebration` | badge drawn without the spring, text without the fade |

Not guarded: `AnimatedContentSwitcher`, `ShimmerBox`, `PromoCarousel` auto-advance, the
FAB's breathing pulse, the heart squeeze, the category pill. On the web, wrap **all** of
them:

```css
@media (prefers-reduced-motion: reduce) {
  *, *::before, *::after { animation-duration: .01ms !important;
                           animation-iteration-count: 1 !important;
                           transition-duration: .01ms !important; }
}
```

…and additionally disable carousel auto-advance and the confetti canvas explicitly,
since those are JS-driven rather than CSS-driven.

### 9.4 The rule against animating recycled items

Do not apply an entrance reveal to items inside a virtualised list or grid. The
animation replays whenever a fresh element state is created, so items re-animate every
time they scroll back into view. Stated in the source of `FadeSlideIn` and in
`CLAUDE.md` §3. On the web the equivalent traps are: react-window/virtuoso rows, and any
`key` that changes across renders. Animate the section, not the rows.

---

## 10. Skeletons

The principle, stated in `CLAUDE.md` §3 and demonstrated by `HomeSkeleton`
(`lib/feature/home/presentation/widgets/home_skeleton.dart`):

> **A skeleton mirrors the real layout so the swap does not jump** — and it mirrors the
> layout at its *live* height, not its worst-case height.

The second half is the part that is easy to get wrong. `HomeSkeleton` documents the
measurement explicitly: a `CourseCard` rail renders **208** logical px on the live
catalogue and **252** at its tallest; a `FeaturedCourseCard` rail renders **290** and
**334**. The skeleton uses **208** and **290**, the live figures — because a skeleton
sized for the worst case leaves the layout jumping *up* when content arrives, which is
the same dead space the self-measuring rail (§8.1) was built to remove.

### 10.1 The worked example, block by block

`HomeSkeleton` is a vertical list with top padding **8** and bottom padding
`16 + safeAreaBottom`:

| Block | Shimmer geometry |
|---|---|
| Welcome header | Row: a **48 × 48** circle (radius 24), 16px gap, then a column of three bars — **140 × 20**, 8px gap, **200 × 14**, 8px gap, **160 × 14** |
| gap | 24 |
| Banner | full-width bar, height **180**, radius **0** (`radiusImage`) |
| gap | 24 |
| Serif hero title | **240 × 30** |
| gap | 8 |
| Hero subtitle | **260 × 16** |
| gap | 24 |
| Search field | full-width, height **48**, radius 4 |
| gap | 24 |
| "Categories" heading | **140 × 22** |
| gap | 16 |
| Category pills | a 40-tall horizontal list of five **110 × 40** bars at radius 4, 8px gutter |
| gap | 24 |
| "Recommended for you" heading | **180 × 22** |
| gap | 16 |
| Recommended rail | a **208**-tall horizontal list of three **172 × 208** bars, 16px gutter |
| gap | 24 |
| "Featured courses" heading | **160 × 22** |
| gap | 16 |
| Featured rail | a **290**-tall horizontal list of two **300 × 290** bars, 16px gutter |
| gap | 24 |
| "Popular courses" heading | **140 × 22** |
| gap | 16 |
| Popular rail | a **208**-tall horizontal list of three **172 × 208** bars, 16px gutter |

A note preserved in the source: Popular is a *rail* now, so its skeleton must be a rail
too — three stacked 80px rows there would make the page collapse to a third of its
height the moment data landed.

### 10.2 Rules for building the other skeletons

1. Mirror the real block order and the real heights (measure, do not guess).
2. Use the same gaps as the real layout, so the content does not shift sideways or
   vertically on swap.
3. Round skeleton blocks the way the real element is rounded: **0** for images, **4** for
   interactive surfaces, **24** for an avatar circle.
4. Swap in with `AnimatedContentSwitcher` and distinct keys (§7.2) so the change is a
   350ms cross-fade, not a cut.
5. A skeleton is for the *first* load. A refresh keeps the previous content on screen.
6. There is one deliberate exception to skeletons entirely: `AdvertisementStrip` renders
   **nothing** when empty, loading or failed — no skeleton, no retry. "A missing course
   rail is the user's problem; a missing ad is only the advertiser's."

---

## 11. Formatting helpers — exact outputs

The website must format identically or the same data will read as a different product.
All of these are pure functions; port them verbatim. Locale note: the app's `intl`
formatters run on the **device locale** with no explicit locale argument except where
stated, so month/day names come out in English on an English device. On the web, pin the
locale to `en` (or `en-IN` where noted) rather than inheriting the browser's —
`UNVERIFIED` whether the app is ever run in a non-English locale, but pinning avoids the
question.

### 11.1 Dates — `DateTimeExtensions` (`lib/config/utils/extension/date_extension.dart`)

| Member | Pattern | Example output |
|---|---|---|
| `formatToDMY()` | `d MMM yyyy` | `10 Oct 2024` |
| `yyyymmdd` | `yyyy/MM/dd` | `2055/09/23` |
| `yyyymmddDash` | `yyyy-MM-dd` | `2055-09-23` |
| `mmmdd` | `MMM` + day zero-padded to 2 | `Sep 07` |
| `mmmddyyyy` | `DateFormat.yMMMd()` | `Oct 6, 2021` |
| `yyyy` | `yyyy` | `2021` |
| `mmmmyyyy` | `MMMM, yyyy` | `August, 2022` |
| `mmmddyyyyhhmma` | `MMM dd, yyyy, hh:mm a` | `Apr 03, 2022, 12:00 AM` |
| `mmmm` | `MMMM` | `April` |
| `hhmma` | `hh:mm a` (**zero-padded hour**) | `09:41 AM` |
| `isSameDayAs(other)` | — | Compares y/m/d **in whatever zone each carries** — convert to local first if that is the day you mean |
| `isToday` | — | `toLocal().isSameDayAs(DateTime.now())` |
| `formatTimeDifference()` | elapsed **since** this date | `3hrs 4min` |

`formatTimeDifference()` in full: `hours = difference.inHours`,
`minutes = difference.inMinutes % 60`; emit `"{h}hrs {m}min"` when both are non-zero,
`"{h}hrs"` when only hours, `"{m}min"` when only minutes — and the **empty string** when
both are zero (under a minute ago). No pluralisation: 1 hour prints `1hrs`. Reproduce
both quirks.

### 11.2 Durations — `DurationExtension.displayDiff()`

```
if inSeconds < 60            -> "{seconds} sec"
else if days > 0             -> "{days} day{s} {hours} hr"
else if hours > 0            -> "{hours} hr {minutes'} min"
else                         -> "{minutes'} min"

where hours   = inHours.remainder(24)
      minutes = inMinutes.remainder(60)
      seconds = inSeconds.remainder(60)
      minutes' = seconds > 0 ? minutes + 1 : minutes     // rounds the part-minute UP
```

| Input | Output |
|---|---|
| 45s | `45 sec` |
| 5m 0s | `5 min` |
| 5m 20s | `6 min` |
| 3h 11m 30s | `3 hr 12 min` |
| 3h 12m 0s | `3 hr 12 min` |
| 1 day 4h | `1 day 4 hr` |
| 2 days 4h | `2 days 4 hr` |

Note only `day` is pluralised; `hr`, `min` and `sec` never are. The rounding-up of a
part-minute is deliberate-looking and load-bearing for matching output.

### 11.3 Money

There are **two** money renderers and they behave differently. Use the right one per
surface.

**(a) Course prices on cards and detail** (`course_meta.dart`, course detail, Learn,
payment sheet) — a plain template, applied to a `double`:

```
'Rs. ' + value.toStringAsFixed(0)
```

So `1500.0 → "Rs. 1500"`, `999.5 → "Rs. 1000"` (`toStringAsFixed` **rounds**),
`0.0 → "Rs. 0"`. **No thousands separator anywhere.** A free course shows the word
`Free` instead (see `CoursePriceTag`, §8.3). Variants in the same family:
`Unlock for Rs. 1500`, `Pay Rs. 500`, `Save Rs. 501`.

**(b) Transaction/refund amounts** — `rupees(String? amount)` in
`lib/feature/wallet/models/money_format.dart`, applied to the API's decimal strings
(`"1125.00"`):

```dart
String rupees(String? amount) {
  final value = double.tryParse(amount ?? '');
  if (value == null) return 'Rs. ${amount ?? '—'}';  // unparseable passes THROUGH
  if (value == 0)    return 'Free';                  // a Rs. 0 order is a free enrolment
  return 'Rs. ${value.toStringAsFixed(0)}';
}
```

| Input | Output |
|---|---|
| `"1125.00"` | `Rs. 1125` |
| `"0.00"` | `Free` |
| `"0"` | `Free` |
| `null` | `Rs. —` (an em dash) |
| `"abc"` | `Rs. abc` — a surprise from the server stays **visible** rather than being swallowed |

TypeScript port:

```ts
export function rupees(amount: string | null | undefined): string {
  const value = Number.parseFloat(amount ?? '');
  if (Number.isNaN(value)) return `Rs. ${amount ?? '—'}`;
  if (value === 0) return 'Free';
  return `Rs. ${Math.round(value)}`;   // matches toStringAsFixed(0)
}
export const price = (v: number) => `Rs. ${Math.round(v)}`;
```

### 11.4 Compact numbers — `formatTurnOverNotation()`

`lib/config/utils/extension/number_extensions.dart`. Indian-notation compaction.
**No current call sites in the app**, but it is part of the shared vocabulary and a
sibling chapter may reference it.

```
abs >= 1_000_000_000 -> value/1e9  + " Ar"
abs >=    10_000_000 -> value/1e7  + " Cr"
abs >=       100_000 -> value/1e5  + " L"
abs >=         1_000 -> value/1e3  + " K"
otherwise            -> toStringAsFixed(2)     // no suffix
```

The mantissa is **truncated** to 2 decimals (`(v*100).truncate()/100`), not rounded, and
the sign is re-prefixed from the original value. So `12340 → "12.34 K"`,
`120000 → "1.20 L"`, `34000000 → "3.40 Cr"`, `1000000000 → "1.00 Ar"`,
`-12345 → "-12.34 K"`, `999 → "999.00"`.
`double?` → `'-'` when null. `String?` → `'-'` when null/empty; otherwise strips commas,
trims, parses, and **returns the original string unchanged if it will not parse**.

### 11.5 Strings — two title-casers, and they differ

There are two `StringExtension`s and they are not interchangeable.

**`lib/core/extensions/string_extension.dart` (`StringX`)** — the one features use:

| Member | Behaviour | Example |
|---|---|---|
| `capitalized` | Uppercases the first character, **leaves the rest exactly as it is** | `"beginner" → "Beginner"`; `"hELLO" → "HELLO"` (the trailing `ELLO` is preserved, not lowercased) |
| `titleCase` | Splits on `' '`, `capitalized` per word, rejoins | `"the COMPLETE guide" → "The COMPLETE Guide"` |
| `isValidEmail` | `^[\w.+-]+@[\w-]+\.[\w.-]+$` | `"a.b+c@ex-1.co.uk"` → true; `"a@b"` → false |
| `truncate(max)` | `length <= max ? this : substring(0, max).trimRight() + '…'` — a real ellipsis character, and trailing space trimmed before it | `"Hello world".truncate(6) → "Hello…"` |

**`NullableStringX`**: `isNullOrBlank` (null or whitespace-only), `isNotNullOrBlank`,
`orEmpty()`.

**`lib/config/utils/extension/string_extension.dart` (`StringExtension`)** — the older
set:

| Member | Behaviour | Example |
|---|---|---|
| `toTitleCase()` | Splits on `' '`, uppercases the first letter and **lowercases the rest of each word** | `"the COMPLETE guide" → "The Complete Guide"` |
| `formatWithCommas()` | `NumberFormat('#,##,###.##')` — **Indian** grouping (last three, then pairs). Returns the input unchanged on parse failure | `"1234567" → "12,34,567"` |
| `formatWithCommasAndDecimals()` | `en_IN` decimal pattern, min 1 / max 2 fraction digits, applied to the **absolute** value (the sign is dropped), then padded so there are always 2 decimals. Empty / `"0"` / `"0.00"` → `"0.00"` | `"1234.5" → "1,234.50"`; `"-99" → "99.00"`; `"invalid" → "invalid"` |
| `removeLeadingSign()` | Drops a leading `+` or `-` | `"-5" → "5"` |
| `parsePercentValue()` | Strips `%`, trims, parses, returns the **absolute** value, 0.0 on failure | `"-12.5%" → 12.5` |
| `toTwoDecimalPlaces()` | **Truncates** (does not round) to 2 decimals; returns the input unchanged when it has no `.` | `"1.239" → "1.23"` |
| `tryParseDate()` | See below | |
| `toDateTime()` | `tryParseDate() ?? DateTime.now()` — **silently substitutes now** on failure | |
| `toFormattedDMY()` | `d MMM, yyyy`, input unchanged if unparseable | `"2025-05-19 10:10:16" → "19 May, 2025"` |
| `toShortDate()` | `d MMM` | `→ "5 Jun"` |
| `toShortTime()` | `h:mma` **lowercased**; **empty string** if unparseable | `→ "10:10am"` |
| `extractTime()` | Splits on `' '` and returns part [1] | `"2025-05-19 10:10:16" → "10:10:16"` |
| `extractTime12Hour()` | The above converted to 12-hour with seconds | `→ "10:10:16 AM"` |
| `formatToDMY()` | `d MMM yyyy` via `toDateTime()` | `→ "19 May 2025"` |
| `toFormattedTime()` | `hh:mm a` from a strict `DateTime.parse` | `→ "10:10 AM"` |
| `toIsoDateFormat({fromFormat: 'dd MMM yyyy', toFormat: 'yyyy-MM-dd'})` | Reformat; **empty string** on failure | `"10 Apr 2025" → "2025-04-10"` |
| `toIsoDateFormatYMD({fromFormat: 'MMM dd, yyyy', ...})` | Same | `"Aug 30, 2025" → "2025-08-30"` |

`tryParseDate()` tries, in order: collapse all whitespace runs to single spaces and trim;
return null for `''` or `'-'`; then
1. `DateTime.parse` (ISO 8601),
2. strip a trailing parenthesised zone (`"… (India Standard Time)"`) and parse
   `EEE MMM dd yyyy HH:mm:ss 'GMT'Z` if the string contains `GMT`, else
   `EEE MMM dd yyyy HH:mm:ss` — i.e. **JavaScript `Date.toString()` output**,
3. strip everything from `GMT` onward and retry `EEE MMM dd yyyy HH:mm:ss`,
4. try each of `dd MMM yyyy`, `MMM dd, yyyy`, `yyyy/MM/dd`, `dd/MM/yyyy`, `yyyy.MM.dd`,
5. return null.

The JS-date branch exists because the backend has been observed to serialise dates that
way. Keep it on the web — `new Date(s)` handles most of it natively, but the trailing
`(India Standard Time)` form is the one to test.

### 11.6 Iterables — `IterableExtensions`

`maxBy(selector)` / `minBy(selector)`: the max/min of `selector` across the elements,
returning **`0.0` for an empty iterable** (not null, not `-Infinity`). Port that
default exactly if any layout depends on it.

### 11.7 Widget sugar (no web analogue needed)

`lib/core/extensions/widget_extension.dart` adds `paddingAll`, `paddingSymmetric`,
`paddingOnly`, `expanded`, `center()`, `onTap(...)`. Pure ergonomics — nothing to port,
listed only so a reader of the source is not hunting for a component.

`lib/core/extensions/context_extension.dart` also provides `theme`, `textTheme`,
`colors`, `isDarkTheme`/`isLightTheme`, `screenSize`/`screenWidth`/`screenHeight`,
`viewInsets`, `isKeyboardOpen`, `unfocus()`, and `sheetBottomInset`
(`viewInsets.bottom + padding.bottom` — the correct bottom padding for a sheet's own
content, because `showModalBottomSheet` pads for neither the keyboard nor the safe area,
and the two terms can never double up).

---

## 12. Copy inventory

Reuse these words. A website that says "Something went wrong!" where the app says
"Something went wrong. Please try again." is a different product to anyone who uses both.
Copy that belongs to one screen is specified in that screen's chapter; this section
carries everything **shared**, plus the full set of gates, empty states, errors and
toasts because those are library-level.

Note the app's spelling is **British-leaning but inconsistent**: "favourites",
"enrolment"/"enrolments" in some places, "enroll"/"Enroll" in CTAs, "catalog" (US) in one
empty state. Do not normalise — match string for string.

### 12.1 Snackbars and toasts

| String | Context | Error variant? |
|---|---|---|
| `Something went wrong` | Generic checkout failure fallback | via `isError` |
| `Something went wrong. Please try again.` | `UnknownFailure.displayMessage` default, and `AppMessages.genericError` | |
| `No internet connection. Please check your network.` | `NetworkFailure` default, and `AppMessages.noInternet` | |
| `The request timed out. Please try again.` | `TimeoutFailure` default | |
| `Your session has expired. Please sign in again.` | `UnauthorizedFailure` default, and `AppMessages.sessionExpired` | |
| `We couldn't find what you were looking for.` | `NotFoundFailure` default | |
| `Please correct the highlighted fields.` | `ValidationFailure` default | |
| `Request cancelled.` | `CancelledFailure` default | |
| `Couldn't read locally stored data.` | `CacheFailure` default | |
| `No data available.` | `AppMessages.noData` | |
| `Press back again to exit` | First Android back press on Home; shown for exactly 2s | |
| `Copied to clipboard` | Copying a chat message or a forum post | |
| `Preferences saved` | Interests/preferences screen | |
| `Profile updated` | Edit profile | |
| `Please accept the Terms to continue.` | Sign-up | yes |
| `Log in to continue` | `promptLogin` default | |
| `Log in to save courses` | Guest taps the wishlist heart | |
| `Log in to enroll in this course` | Guest taps Enroll | |
| `Payment proof submitted! An admin will review it shortly.` | **Manual bank-QR checkout** — after uploading proof | |
| `Add a payment screenshot` | Manual payment sheet validation | yes |
| `Enter the phone number used to pay` | Manual payment sheet validation | yes |
| `Your payment is still under review. We'll notify you once it's verified.` | Tapping the CTA while a manual payment is pending (two concatenated literals) | |
| `Checking your payment status…` | Re-polling enrolment status | |
| `Payment failed.` | `showCustomSnackbar` with a `Retry` action | |
| `Payment is still processing.` | `showCustomSnackbar` with a `Check again` action | |
| `Assignment submitted!` | Learn → assignment | |
| `Add a note or link before submitting` | Assignment validation | |
| `You're in — we'll be in touch about this.` | Module slot sign-up fallback | |
| `Your review was deleted.` | Deleting a course review | |
| `Thanks — report submitted` | Reporting a post/message | |
| `Could not submit report` | | yes |
| `Could not submit. Please try again.` | | yes |
| `Could not send message` | Chat | yes |
| `Could not delete message` | Chat | yes |
| `Could not post reply` | Forum | yes |
| `Could not delete reply` | Forum | yes |
| `Could not create thread` | Forum | yes |
| `Could not delete` | Generic | yes |
| `Could not open this link` | Banner tap with an unopenable URL | |
| `Couldn't open the link` | Advertisement tap | |
| `Couldn't open this link` | Generic external link | |
| `Couldn't open the live class` | Learn → join class | |
| `Couldn't open this recording` | Learn → recording | |
| `Couldn't open this resource` | Learn → resource | |
| `Couldn't open this video` | Learn → video | |
| `Couldn't open this file` | Resource download | |
| `Couldn't open the signup page` | Instructor signup web link | |
| `Couldn't open the deletion page` | Account deletion web link | yes |
| `Could not launch URL to download bill image` | `BillImagePreview` download failure | |
| `This resource is unavailable` | Resource with no URL | |
| `Sharing coming soon` | Share button on course detail / instructor profile | |
| `Preview coming soon` | Preview lecture with no playable URL | |
| `Video playback coming soon` | | |
| `Download coming soon` | | |
| `<label> is coming soon` | Generic not-implemented menu entry, interpolated | |

### 12.2 Empty states, gates and section labels

All nine empty states are tabulated verbatim in §7.19; all five login gates in §7.18.
Shared labels:

| String | Where |
|---|---|
| `See all` | Every `SectionHeader` action |
| `Try again` | `AppErrorView` button, `SectionErrorView` button, webview error |
| `Retry` | `showCustomSnackbar` action, profile error, Learn error button |
| `Check again` | Payment-processing snackbar action |
| `Log in` | `LoginRequiredView` action, login CTA, sign-up footer, onboarding footer |
| `Sign in to continue` | `LoginRequiredView` default title |
| `OK` | Failure dialog dismiss |
| `Cancel` | Secondary action in every confirm dialog and sheet |
| `Continue` | Primary action (delete-account dialog, OTP for password reset, paid checkout) |
| `View` | `BillImagePreview` |
| `Download` | `BillImagePreview` |
| `Could not load image` | `BillImagePreview` error |
| `Free` | Zero-price label on cards, and `rupees("0.00")` |
| `Bestseller` | Featured-course badge |
| `Sponsored` | Every paid placement |
| `Customer Care` | Support sheet title |
| `We're here to help you` | Support sheet subtitle |
| `Call us` / `WhatsApp` | Support sheet tiles |
| `9705478100` | The support phone number, shown as both tiles' subtitle |
| `Categories`, `Browse categories`, `Top searches`, `Recommended for you`, `Featured courses`, `Popular courses`, `Courses in this category` | Section titles (the last replaces `Popular courses` while a category filter is active) |
| `Boost your value` | Home serif hero headline (fixed marketing copy) |
| `Level up your skills for today and tomorrow.` | Home hero subtitle |
| `Course Fisher` | `AppConstants.appName` / `AppNames.appName`; also the banner fallback text |

### 12.3 `Failure` → icon + title mapping

`lib/core/extensions/failure_extension.dart`. `AppErrorView` and `SectionErrorView`
render the icon; `AppErrorView` and the failure dialog render the title; everything
renders `displayMessage` (defaults in §12.1, or the server's message when one is
supplied).

| Failure | Icon | Title |
|---|---|---|
| `NetworkFailure` | `wifi_off_rounded` | **No connection** |
| `TimeoutFailure` | `timer_off_rounded` | **Timed out** |
| `UnauthorizedFailure` | `lock_outline_rounded` | **Session expired** |
| `NotFoundFailure` | `search_off_rounded` | **Not found** |
| `ValidationFailure` | `rule_rounded` | **Check your input** |
| `CacheFailure` | `sd_card_alert_outlined` | **Storage error** |
| `CancelledFailure` | `cancel_outlined` | **Cancelled** |
| `ServerFailure` | `error_outline_rounded` | **Server error** |
| `UnknownFailure` | `error_outline_rounded` | **Something went wrong** |

`context.showFailureSnackBar(failure)` shows `displayMessage` with `isError: true`.
`context.showFailureDialog(failure)` shows a bare `AlertDialog` (theme radius **28**)
with the failure icon in `error`, the title, the message, and a single `OK` text button.

### 12.4 Dialogs

**Delete account** (`lib/core/utils/delete_account.dart`) — `CustomDialog`, icon
`delete_forever_rounded` in `error`:

> **Delete your account?**
>
> This permanently removes your account and personal data, including your enrolments,
> progress and certificates. It cannot be undone.
>
> You'll finish on our website — we email you a confirmation link to prove it's really
> you.

Buttons: `Cancel` (secondary) / `Continue` (primary). Confirming opens
`https://dashboard.coursefisher.com/delete-account` externally; a barrier tap counts as
cancel. On failure to open: the snackbar `Couldn't open the deletion page` (error
variant). The URL must stay this **exact page**, not the dashboard root.

**Log out** (`profile_screen.dart`) — a bare `AlertDialog` (theme radius 28), not
`CustomDialog`:

> **Log out?**
> `You can sign back in anytime.` — and while the request is in flight the body swaps to
> `Signing you out of this device…`

Buttons: `Cancel` and `Log out`; the primary becomes a spinner in place the moment it is
tapped, the dialog closes only once the session is really gone, and the dialog cannot be
dismissed while signing out. Reproduce that on the web — a logout that dismisses first
leaves the user staring at an unchanged page.

**Success celebration** copy: §7.26.

### 12.5 `AppMessages` — defined, never used

`lib/config/utils/constants/app_messages.dart` defines four strings
(`genericError`, `noInternet`, `noData`, `sessionExpired`). **Nothing in the app
references the class**; the same three of those four strings are hard-coded as the
`Failure.displayMessage` defaults instead. `noData` ("No data available.") appears
nowhere on screen at all. Take the strings from §12.1, not from a port of this class.

### 12.6 iOS purchase-block copy (context for the web's reason to exist)

`lib/core/utils/purchases.dart` gates every in-app purchase path off on iOS and macOS
(App Review guideline 3.1.1 names QR codes specifically as a mechanism apps may not use
to unlock content). When a paid course is reached on a build that cannot sell, the app
says:

> `This course isn't available for enrolment in the app right now.`

It deliberately does **not** say "buy it on our website": guideline 3.1.3(a) bars
steering users to an external purchase without the External Link Account Entitlement,
and that steer is itself a rejection.

**The website is the answer to this.** On the web there is no such gate — the manual
bank-QR flow is the primary checkout, and this string has no web equivalent. It is
documented here only so nobody ports the gate.

---

## 13. Iconography and assets

### 13.1 Icons

The app uses **Material Icons** exclusively (`uses-material-design: true`), almost always
the `_rounded` variants, plus `_outlined` for a few. There is no custom icon set. Every
icon named in this chapter and its siblings is a Material Symbols name, so the web can
use **Material Symbols Rounded** (or Material Icons Round) and get an exact match.

The full set referenced by the shared component library and the card language:

`refresh_rounded`, `image_not_supported_outlined`, `play_circle_outline`,
`broken_image_outlined`, `visibility` / `visibility_off` / `visibility_outlined`,
`download_rounded`, `close_rounded`, `headset_mic_rounded`, `phone_in_talk_rounded`,
`chat_rounded`, `arrow_forward_ios_rounded`, `check_rounded`, `delete_forever_rounded`,
`lock_outline_rounded`, `favorite_rounded` / `favorite_border_rounded`, `star_rounded` /
`star_half_rounded` / `star_border_rounded`, `schedule_rounded`, `event_rounded`,
`school_rounded` / `school_outlined`, `person_outline_rounded`,
`notifications_none_rounded`, `receipt_long_outlined`, `forum_outlined`,
`filter_list_off_rounded`, `filter_alt_off_rounded`, `wifi_off_rounded`,
`timer_off_rounded`, `search_off_rounded`, `rule_rounded`, `sd_card_alert_outlined`,
`cancel_outlined`, `error_outline_rounded`, `delete_forever_outlined`.

Common icon sizes, in use: **12** (inside pills), **14** (rating stars, the trailing
chevron), **16** (button icons), **18** (rail-card wishlist heart, `SectionErrorView`
retry), **20** (default wishlist heart), **22**/**24**/**26** (support tiles/FAB/sheet),
**28** (`SectionErrorView`), **32** (`CustomDialog` medallion), **40** (celebration
tick), **44** (`PremiumEmptyView` medallion), **56** (`AppErrorView`).

### 13.2 The `assets/` directory, complete

```
assets/
├── brands/
│   ├── apple.svg          AppAssets.appleLogo
│   ├── facebook.svg       AppAssets.facebookLogo   (declared; no shipped tile)
│   └── google.svg         AppAssets.googleLogo
├── fonts/
│   ├── Inter-400.ttf  Inter-500.ttf  Inter-600.ttf  Inter-700.ttf  Inter-800.ttf
│   └── Lora-400.ttf   Lora-500.ttf   Lora-600.ttf   Lora-700.ttf
├── icons/
│   ├── Course Fisher main logo.svg   full lock-up (not bundled into the app)
│   ├── favicon.svg                   SOURCE OF TRUTH for the brand mark
│   ├── app_icon.png                  1024², opaque white, mark at 96% width
│   ├── app_icon_foreground.png       1024², transparent, mark at 92% width
│   └── README.md
└── onboarding/
    ├── languages.svg   (+ languages_base, _b1, _b2, _b3, _b4)
    ├── mentors.svg     (+ mentors_base, _cap, _chat, _live, _play)
    └── progress.svg    (+ progress_base, _bars, _check, _medal)
```

Bundled into the app (`pubspec.yaml` → `flutter: assets:`): the whole of
`assets/brands/`, the whole of `assets/onboarding/`, and **only** `assets/icons/app_icon.png`
— deliberately not the icons folder, which also holds the source SVGs and the README.
`app_icon.png` is used in-app as the brand mark in the Profile footer.

Constants (`lib/core/constants/app_assets.dart`): `AppAssets.googleLogo`,
`appleLogo`, `facebookLogo`, `appIcon`, `onboardingLanguages`, `onboardingMentors`,
`onboardingProgress`. The `_base`/`_b1`/`_cap`/… SVGs are the layer decompositions the
onboarding illustration animates; only the three composite files have constants.

**Web:** ship the same SVGs. `favicon.svg` is literally the favicon source — use it.
Prefer the Google Fonts CDN for Inter/Lora over re-hosting the TTFs (§3.1), but the TTFs
are there if a self-hosted build is wanted.

### 13.3 The brand mark and app icon rules

`assets/icons/README.md` is the authority. The mark is a **low-poly dolphin**,
2178 × 1158.81, aspect ratio ≈ **1.88 : 1** — i.e. **wide, not square**. That single fact
drives every sizing rule:

- `app_icon.png`: 1024², **opaque white** background, mark at **96% of the width**. A
  "contain" fit would leave it a stamp adrift in white space at a 60px home-screen size,
  so width is the only dimension that can carry it. iOS rejects icons with an alpha
  channel at submission, so this must stay opaque.
- `app_icon_foreground.png`: 1024², **transparent**, mark at **92% of the width**.
  It is sized differently because the Android adaptive-icon wrapper insets it by 16%,
  leaving the layer at 68%: `0.92 × 0.68 ≈ 63%`, which sits just inside the ~66% width a
  circular mask shows at its equator. Pre-shrinking to a "safe" 66% here would compound
  to ~45% of the final icon. **Do not raise it much past 92%** or the tail and nose clip
  on round-mask launchers.
- Both PNGs are **generated** from `favicon.svg` (headless Chrome render → Pillow
  compose); do not hand-edit them.
- Adaptive-icon background: `#FFFFFF`.

**Web translation.** A favicon set needs a **square** icon, and the mark is 1.88:1 — so
use the same 96%-of-width-on-white composition for the 180×180 Apple touch icon and the
512×512 PWA icon, and `favicon.svg` directly for the modern `<link rel="icon"
type="image/svg+xml">`. Do not "contain" the dolphin inside a square at small sizes.

### 13.4 Notification icon rules (mobile-only, recorded here for completeness)

Not applicable to a website, but the values are brand values and the colour must stay in
step:

- `android/app/src/main/res/values/colors.xml` declares
  `notification_color = #E91E64` — a **mirror of the brand primary**. If the brand pink
  ever changes, both this and `app_colors.dart` change together.
- `ic_stat_notification` is a **white dolphin silhouette on transparent**, shipped at all
  five densities. Android 5+ ignores the RGB of a notification icon and re-tints its
  alpha channel, so a full-colour icon renders as a featureless white square. It was
  generated from `app_icon_foreground.png` by masking on colour saturation, which drops
  the thin grey splash line-art that would be noise at 24px.
- Channel id `course_fisher_default` at `IMPORTANCE_HIGH`, created in `MainActivity.kt`.

---

## 14. Accessibility, focus and input rules

The app is a touch product and has correspondingly little keyboard/focus machinery; most
of this section is therefore the web's job, and is marked as such. What *is* in the repo:

### 14.1 What the app does

| Behaviour | Detail |
|---|---|
| **Reduce motion** | Honoured by `FadeSlideIn`, `SoftPulse`, `ConfettiBurst` and the success card (§9.3) |
| **Tap outside to dismiss the keyboard** | `DismissKeyboardOnTap` sits inside `MaterialApp.builder`, i.e. **above the Navigator**, so it covers every route, dialog and sheet in one place. It uses `HitTestBehavior.translucent` and unfocuses `FocusManager.instance.primaryFocus`. Both it and any inner recogniser enter the gesture arena and the arena resolves in favour of the **innermost**, so buttons and list rows keep working and only taps on inert space dismiss the keyboard. Drags and scrolls never trigger it. Pinned by two tests in `keyboard_and_sheet_layout_test.dart` |
| **Semantics on images** | `AdaptiveImage` adds a `Semantics(label:, image: true)` wrapper **only** when `semanticLabel` is given, and excludes the image from semantics when it is not. So most decorative thumbnails are correctly invisible to a screen reader, and most *meaningful* ones are too — because callers rarely pass a label. **This is a gap, not a pattern to copy** |
| **Semantic labels on nav items** | The nav pill passes each tab's `label` through to semantics even though the visual label may be hidden |
| **Haptics** | `mediumImpact` on the support FAB, `selectionClick` on a support tile and on a nav tab tap |
| **Contrast** | Body text is `#1C1D1F` on `#FFFFFF` (≈ 16.6:1) and meta text `#6A6F73` on white (≈ 4.8:1) — both pass AA. `onPrimary` white on `#E91E64` is ≈ 4.0:1, which **passes AA for large text (18px+/14px bold) and fails for small text**. The app's filled buttons use 16px/600 and 14px/700 labels, so they sit right at the boundary; `UNVERIFIED` whether this was ever audited. On the web, keep button labels ≥14px bold and do not put small pink-on-white or white-on-pink body text anywhere |

### 14.2 What the website must add **(recommendation)**

- **Visible focus rings.** Flutter's touch UI has none. Use a 2px `--primary` outline
  with a 2px offset on `:focus-visible` for every interactive element.
- **Keyboard semantics** for the components in §7: Escape closes dialogs, sheets and the
  lightbox; Tab order follows visual order; focus is trapped in modals and restored on
  close; the carousel's dots are real buttons with `aria-label="Go to slide N"`; the
  category pills are a `role="group"` of toggle buttons with `aria-pressed`.
- **Hover states**, which the app cannot have: an 8% foreground state layer on buttons,
  a `--surface-container-low` fill on card and list-row hover, an underline on the "See
  all" link.
- **Alt text** on every course thumbnail (`alt="<course title>"`) and banner
  (`alt="<banner title>"`), fixing the gap noted above. Decorative gradients and
  medallions get `aria-hidden`.
- **`aria-live="polite"`** on the toast region; `aria-busy` on loading regions;
  `role="status"` for the skeleton container so a screen reader announces "loading"
  rather than reading shimmer boxes.
- **Do not rely on colour alone.** The rating row already pairs colour with the numeral;
  the "Bestseller" and "Sponsored" badges are text; keep it that way.

---

## 15. Traps checklist — do not "fix" these

Every item below is deliberate, was arrived at by fixing a real bug, or is a quirk you
will otherwise silently "correct" into a mismatch.

1. **The brand primary is pink `#E91E64`.** Udemy's purple maps onto it everywhere. Never
   reintroduce purple.
2. **Two rounding systems.** Hand-written widgets round at 4; bare Material controls
   round at 16/22/28/100. Use §4.4, not the "only two knobs" slogan.
3. **`radiusImage = 0`.** Every thumbnail and banner has **square** corners. This is the
   single most recognisable thing about the look.
4. **`Divider()` with no colour is invisible** (`DividerThemeData(color: transparent)`).
   Four lists in the app therefore have no visible separator. Reproduce what renders.
5. **The `.fw*` / `.withColor` / `.withSize` helpers zero out `letterSpacing`.** The
   app-bar title and dialog title have **0** tracking, not −0.3 (§3.3).
6. **`CustomButton` labels are 16px/600**, while a bare `FilledButton` is 14px/700. Both
   ship.
7. **A rail has no fixed height** — it is as tall as its tallest card. A literal height
   left 108px of dead space on live data (§5.3, §8.1).
8. **A gap belongs to the widget below it, and a collapsible section owns its own gap.**
   `/banners` is empty in production and the ad inventory often is; sibling spacers
   outlived both (§5.3).
9. **Skeletons are sized to the *live* height, not the worst case** — 208 and 290, not
   252 and 334 (§10).
10. **Empty and error states must stay scrollable** or the page's refresh gesture dies in
    exactly the states where a user reaches for it (§7.21).
11. **`fit: contain` on a bill image, not `cover`.** `cover` crops away the amount and
    reference number (§7.6).
12. **`showSnackBarThen` holds the message for 1 second before navigating.** Firing a
    snackbar and navigating in the same frame loses the snackbar (§7.12c).
13. **The login gate navigates with *replace*, not push.** A pushed login screen is
    stranded on top after sign-in (§7.18).
14. **One drag handle per sheet.** The theme already draws one; `CustomBottomSheet.show`
    passes `showDragHandle: false` into its own body so a second is not drawn (§7.8).
15. **The logout dialog does its work *inside* itself** — spinner in the button, dialog
    closes only when the session is gone (§12.4).
16. **`CoursePriceTag` prints `Rs. 1500`, with no thousands separator**, and
    `rupees("0.00")` prints `Free`, and an unparseable amount is printed through rather
    than swallowed (§11.3).
17. **`DurationExtension` rounds a part-minute UP** and pluralises only "day" (§11.2).
18. **`formatTimeDifference()` returns the empty string** for anything under a minute, and
    prints `1hrs` for one hour (§11.1).
19. **Two different title-casers exist.** `StringX.titleCase` preserves the rest of each
    word; `StringExtension.toTitleCase()` lowercases it (§11.5).
20. **`maxBy`/`minBy` return `0.0` on an empty iterable** (§11.6).
21. **`AppTextInputField` and `AppMessages` are dead code**, and `AppColors`'
    `lightScaffoldBackgroundColor` never renders. Build from what is on screen.
22. **`AdvertisementStrip` has no skeleton and no retry.** It renders nothing when empty,
    loading or failed — the one section in the app with no error state, on purpose.
23. **The support FAB is on every screen** by default, pulsing. It is `BaseScaffoldWrapper`'s
    default `floatingActionButton`, not something each screen opts into.
24. **Do not port the dark palette.** It exists, it is unreachable, and its primary is
    still the pre-rebrand blue (§2.5).
25. **Do not port ScreenUtil's scaling.** Freeze the tokens at the 375px design frame and
    use ordinary responsive CSS (§5.2).
26. **Do not port the two-step Android exit, the horizontal page transition, or the nav
    pill's long-press lens.** They have no web meaning.
27. **Paid placement is always labelled** with the word `Sponsored` (§8.6).

---

## 16. Gaps, dead tokens and open questions

### 16.1 Backend gaps that shape the visual layer

None of this chapter's contents depend on an endpoint, but three backend gaps decide
whether parts of the design are ever seen. They are specified in full in the chapters
that own them; the design consequence is recorded here so the website does not build a
component it will never populate — or, worse, hide one it should show.

| Gap | Design consequence |
|---|---|
| **No course carries `avgRating` on the live catalogue.** | `CourseRatingChip` renders **nothing**, so the orange rating row — one of the most Udemy-looking elements in the design — is invisible today. Every card is 208px tall rather than 252px, and `HomeSkeleton` is sized for the ratingless case. Build the component; expect it to be empty. |
| **`durationValue` / `durationUnit` are null on every course**, so `CourseDurationText` falls back to measuring `startTime`→`endTime`. | The length label renders from dates. A course with neither hides the label and `CourseByline` closes up. |
| **`startHour` / `endHour` are not documented on the list endpoints** (`/courses`, `/courses/recommended`, `/wishlist`, `/enrollments`) even though the cards need them. | `CourseClassTime` hides itself per card, so a rail can show the schedule pill on some cards and not others — which is correct behaviour, not a bug to paper over. Ask the backend to send the pair on the list shapes. |

See `03-catalog-home-explore-search.md` §18 and `04-course-detail-and-curriculum.md` for
the complete gap list, and `05-enrollment-payments-transactions-refunds.md` for the
manual-checkout state machine that the celebration (§7.26) and the proof preview (§7.6)
plug into.

### 16.2 Dead or contradictory tokens, consolidated

| Item | Status |
|---|---|
| `AppColors.lightScaffoldBackgroundColor` (`#F5FAFB`) | Never rendered — the scaffold is `#FFFFFF` |
| `AppColors.darkScaffoldBackgroundColor`, all of `DarkColor` | Unreachable (`themeMode: light`) |
| `AppColors.onPendingColor` | Identical to `pendingColor` (`#6B2100`) — looks like a copy/paste bug |
| `AppColors.lightGrayColor` | Identical to `grayColor` (`#D2D2D2`) |
| `AppColors.courseBorder` | Identical to `outlineVariant` (`#D1D7DC`) — two names, one value |
| `appTheme(systemUiOverlayStyle:)` | Accepted and never applied |
| `AppSize.appSize4…appSize350` (except `appSize16`) | Unreferenced |
| `AppSize.appGlobalRadius` | Unreferenced |
| `AppConstants.spacing*` vs `AppSize.appSize*` | Two spacing vocabularies; only `AppConstants` is used in widget code |
| `AppTextInputField` | Not exported, zero call sites |
| `AppMessages` | Zero call sites; its strings are duplicated as `Failure` defaults |
| `BaseScaffoldWrapper.isScreenScrollable` | Declared, never read |
| `BaseScaffoldWrapper.bottompadding` | Declared, never read |
| `BillImagePreview.title` | Required, never rendered |
| `formatTurnOverNotation()` (all three variants) | Zero call sites |
| `AppAssets.facebookLogo` | Asset ships; no Facebook sign-in tile does |
| `AppColors` status palette (info / pending / warning / trend) | No call sites found in this app; retained from an earlier product |
| `textTheme.displayLarge` / `displayMedium` | No shipped consumer — only `displaySmall` is used (the Home hero) |
| `AppErrorView`'s doc comment ("retryable") | Stale; the code checks `onRetry != null` only |
| `ShimmerBox`, `AnimatedContentSwitcher`, `PromoCarousel` auto-advance, FAB pulse, heart squeeze | Do **not** check reduce-motion; adding the guard on the web is an improvement, not a deviation |

### 16.3 Open questions / `UNVERIFIED`

1. **Web breakpoints, max content widths and desktop grid counts** are not specified
   anywhere in the repository. §5.3 is a proposal and needs product sign-off.
2. **Hover, focus-visible and active state layers** have no repo source — the app never
   overrides `overlayColor`, so Flutter's M3 defaults (nominally 8% hover, 10%
   focus/press) apply. The percentages are the framework's, not the product's.
3. **Desktop type scaling.** The scale is frozen at the 375px frame; whether hero/display
   sizes should step up at ≥1024px is a product decision. No repo answer.
4. **`prefers-color-scheme`.** The app forces light. Whether the website offers dark mode
   is open; if it does, it is a new palette (§2.5).
5. **Exact modal scrim alpha for `showDialog`** is Flutter's default (`black54`,
   i.e. 54%) rather than an app value; the success celebration explicitly sets
   **45%**. Treat 45% as the product value and 54% as the framework's.
6. **Natural line-height for the styles with no `height`** (all headline/title/label
   styles) is whatever Inter's metrics give — roughly 1.21 but not asserted anywhere.
   Use `line-height: normal` rather than a number.
7. **Locale.** All `intl` formatters run on the device locale with no explicit argument
   (except `formatWithCommasAndDecimals`, which pins `en_IN`). Whether the app is ever
   run non-English is untested; the website should pin `en`.
8. **Accessibility has never been audited.** In particular: most images carry no
   semantic label, white-on-pink at small sizes is borderline for AA, and there is no
   focus-visible treatment anywhere. The website should do better, and that is a
   deviation worth making deliberately rather than by accident.
9. **Snackbar position and inset.** Flutter's floating snackbar sits bottom-centre with
   a default margin; the app never overrides `margin` except by passing it through
   `showCustomSnackbar`. The exact default inset is the framework's — `UNVERIFIED` as a
   product value.
