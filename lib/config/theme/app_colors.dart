import 'package:flutter/material.dart';

import '../../core/index.dart';

/// Semantic, theme-aware colour accessors. Most getters take a [BuildContext]
/// and resolve to the light/dark token via `context.isDarkTheme`. Raw tokens
/// live in [LightColor] / [DarkColor].
class AppColors {
  AppColors._();

  static const Color transparentColor = Colors.transparent;

  static const Color lightScaffoldBackgroundColor = Color(0xFFF5FAFB);
  static const Color darkScaffoldBackgroundColor = Color(0xFF191C1D);

  static const Color uptrendBackgroundColor = Color(0xff49E59F);
  static const Color downTrendBackgroundColor = Color(0xFFFFB4AB);
  static const Color lightDownTrendColor = Color(0xFFE54800);
  static const Color darkDownTrendColor = Color(0xFFFFB4AB);
  static Color downTrendColor(BuildContext context) =>
      context.isDarkTheme ? darkDownTrendColor : lightDownTrendColor;

  static const Color lightSuccessColor = Color(0xFF006C45);
  static const Color darkSuccessColor = Color(0xFF79FFBC);
  static Color successColor(BuildContext context) =>
      context.isDarkTheme ? darkSuccessColor : lightSuccessColor;

  static const Color onSuccessColor = Color(0xFFFFFFFF);

  static const Color lightSuccessContainerColor = Color(0xFFBFFFD8);
  static const Color darkSuccessContainerColor = Color(0xFF005233);
  static Color successContainerColor(BuildContext context) =>
      context.isDarkTheme
      ? darkSuccessContainerColor
      : lightSuccessContainerColor;

  static const Color lightOnSuccessContainerColor = Color(0xFF004329);
  static const Color darkOnSuccessContainerColor = Color(0xFFACF2C8);
  static Color onSuccessContainerColor(BuildContext context) =>
      context.isDarkTheme
      ? darkOnSuccessContainerColor
      : lightOnSuccessContainerColor;

  static Color errorContainerFillColorX = AppColors.downTrendBackgroundColor
      .withValues(alpha: 0.3);
  static Color successContainerFillColor = const Color(0xFF33D591);
  static const Color homeBarColor = Color(0xFF49E59F);
  static const Color grayLabelColor = Color(0xFF64748B);

  static const Color infoColor = Color(0xFF00176B);
  static const Color oninfoColor = Color(0xFFFFFFFF);
  static const Color infoContainerColor = Color(0xFFDCE1FF);
  static const Color pendingColor = Color(0xFF6B2100);
  static const Color onPendingColor = Color(0xFF6B2100);
  static const Color pendingContainerColor = Color.fromARGB(255, 62, 42, 34);
  static const Color onPendingContainerColor = Color(0xFF360F00);
  static const Color warningColor = Color(0xFF6B5300);
  static const Color onWarningColor = Color(0xFFFFFFFF);
  static const Color warningContainerColor = Color(0xFFFFC01E);
  static const Color onWarningContainerColor = Color(0xFF241A00);
  static const Color grayColor = Color(0xFFD2D2D2);
  static const Color lightGrayColor = Color(0xFFD2D2D2);
  static const Color gray5D6060 = Color(0xFF5D6060);

  // ── Udemy accent tokens ────────────────────────────────────────────────────
  // Fixed brand-neutral accents copied from Udemy's design language (badges
  // keep their own light fill in both themes). The primary hue is
  // deliberately NOT touched here — it stays the app's own pink brand colour.
  /// Filled star glyph colour in rating rows.
  static const Color ratingStar = Color(0xFFE59819);

  /// Bold numeric rating text ("4.7") beside the stars.
  static const Color ratingText = Color(0xFFB4690E);

  /// "Bestseller" / "Highest rated" badge background + text.
  static const Color bestsellerBackground = Color(0xFFECEB98);
  static const Color bestsellerText = Color(0xFF3D3C0A);

  /// "Hot & New" badge. A tint of the brand pink rather than Udemy's purple,
  /// which §1 of CLAUDE.md rules out — the three label badges have to read as
  /// one family, and this is the family's own accent.
  static const Color hotNewBackground = Color(0xFFFBD9E5);
  static const Color hotNewText = Color(0xFF8A0B36);

  /// "Value for money" badge — the one price-led label, so it gets the
  /// money-green that no other badge in the app uses.
  static const Color valueForMoneyBackground = Color(0xFFD3EDE0);
  static const Color valueForMoneyText = Color(0xFF0C4D34);

  /// Hairline border around cards, category pills and bordered panels — the
  /// light theme's `outlineVariant`. Widgets should prefer
  /// `colorScheme.outlineVariant`, which follows dark mode too.
  static const Color courseBorder = Color(0xFFD1D7DC);

  static Color primary(BuildContext context) =>
      context.isDarkTheme ? DarkColor.primary : LightColor.primary;
  static Color onPrimary(BuildContext context) =>
      context.isDarkTheme ? DarkColor.onPrimary : LightColor.onPrimary;
  static Color primaryContainer(BuildContext context) => context.isDarkTheme
      ? DarkColor.primaryContainer
      : LightColor.primaryContainer;
  static Color onPrimaryContainer(BuildContext context) => context.isDarkTheme
      ? DarkColor.onPrimaryContainer
      : LightColor.onPrimaryContainer;
  static Color secondary(BuildContext context) =>
      context.isDarkTheme ? DarkColor.secondary : LightColor.secondary;
  static Color onSecondary(BuildContext context) =>
      context.isDarkTheme ? DarkColor.onSecondary : LightColor.onSecondary;
  static Color secondaryContainer(BuildContext context) => context.isDarkTheme
      ? DarkColor.secondaryContainer
      : LightColor.secondaryContainer;
  static Color onSecondaryContainer(BuildContext context) => context.isDarkTheme
      ? DarkColor.onSecondaryContainer
      : LightColor.onSecondaryContainer;
  static Color tertiary(BuildContext context) =>
      context.isDarkTheme ? DarkColor.tertiary : LightColor.tertiary;
  static Color error(BuildContext context) =>
      context.isDarkTheme ? DarkColor.error : LightColor.error;
  static Color onError(BuildContext context) =>
      context.isDarkTheme ? DarkColor.onError : LightColor.onError;
  static Color errorContainer(BuildContext context) => context.isDarkTheme
      ? DarkColor.errorContainer
      : LightColor.errorContainer;
  static Color background(BuildContext context) =>
      context.isDarkTheme ? DarkColor.background : LightColor.background;
  static Color surface(BuildContext context) =>
      context.isDarkTheme ? DarkColor.surface : LightColor.surface;
  static Color onSurface(BuildContext context) =>
      context.isDarkTheme ? DarkColor.onSurface : LightColor.onSurface;
  static Color onSurfaceVariant(BuildContext context) => context.isDarkTheme
      ? DarkColor.onSurfaceVariant
      : LightColor.onSurfaceVariant;
  static Color outline(BuildContext context) =>
      context.isDarkTheme ? DarkColor.outline : LightColor.outline;
  static Color outlineVariant(BuildContext context) => context.isDarkTheme
      ? DarkColor.outlineVariant
      : LightColor.outlineVariant;
  static Color surfaceContainerLow(BuildContext context) => context.isDarkTheme
      ? DarkColor.surfaceContainerLow
      : LightColor.surfaceContainerLow;
  static Color surfaceContainerHighest(BuildContext context) =>
      context.isDarkTheme
      ? DarkColor.surfaceContainerHighest
      : LightColor.surfaceContainerHighest;
}

class DarkColor {
  const DarkColor._();

  // ── Brand ────────────────────────────────────────────────────────────────
  // The same brand pink as light mode, not a pastel: white-on-primary
  // surfaces (buttons, the profile header, selected chips) stay legible and
  // the app reads as itself in both themes.
  static const Color primary = Color(0xFFE91E64);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFF8E0038);
  static const Color onPrimaryContainer = Color(0xFFFFD9E2);

  // Secondary: white — the dark-mode mirror of light mode's black emphasis.
  static const Color secondary = Color(0xFFFFFFFF);
  static const Color onSecondary = Color(0xFF000000);
  static const Color secondaryContainer = Color(0xFF3E4143);
  static const Color onSecondaryContainer = Color(0xFFE2E2E6);

  static const Color tertiary = Color(0xFFD4C4B3);
  static const Color onTertiary = Color(0xFF382F23);
  static const Color tertiaryContainer = Color(0xFF504538);
  static const Color onTertiaryContainer = Color(0xFFF0E0CE);

  static const Color error = Color(0xFFFFB4AB);
  static const Color onError = Color(0xFF690005);
  static const Color errorContainer = Color(0xFF93000A);
  static const Color onErrorContainer = Color(0xFFFFDAD6);

  // ── Neutrals ─────────────────────────────────────────────────────────────
  // Udemy's dark neutrals: near-black surfaces, off-white text, a cool mid
  // grey for meta text.
  static const Color background = Color(0xFF121214);
  static const Color onBackground = Color(0xFFF7F9FA);
  static const Color surface = Color(0xFF121214);
  static const Color onSurface = Color(0xFFF7F9FA);
  static const Color surfaceVariant = Color(0xFF3E4143);
  static const Color onSurfaceVariant = Color(0xFFB8BEC2);
  static const Color outline = Color(0xFF8A9096);
  static const Color outlineVariant = Color(0xFF3E4143);
  static const Color surfaceTint = Color(0xFFE91E64);
  static const Color shadow = Color(0xFF000000);
  static const Color scrim = Color(0xFF000000);
  static const Color inverseSurface = Color(0xFFF1F1F1);
  static const Color inverseOnSurface = Color(0xFF303030);
  static const Color inversePrimary = Color(0xFFE91E64);

  // ── Fixed roles (identical in both themes by definition) ─────────────────
  static const Color primaryFixed = Color(0xFFFFD9E2);
  static const Color onPrimaryFixed = Color(0xFF3E001B);
  static const Color primaryFixedDim = Color(0xFFFFB1C8);
  static const Color onPrimaryFixedVariant = Color(0xFF8E0038);
  static const Color secondaryFixed = Color(0xFFE2E2E6);
  static const Color onSecondaryFixed = Color(0xFF1B1B1F);
  static const Color secondaryFixedDim = Color(0xFFC6C6CA);
  static const Color onSecondaryFixedVariant = Color(0xFF46464A);
  static const Color tertiaryFixed = Color(0xFFF0E0CE);
  static const Color onTertiaryFixed = Color(0xFF221A10);
  static const Color tertiaryFixedDim = Color(0xFFD4C4B3);
  static const Color onTertiaryFixedVariant = Color(0xFF504538);

  // ── Surface containers ───────────────────────────────────────────────────
  static const Color surfaceDim = Color(0xFF121214);
  static const Color surfaceBright = Color(0xFF38393C);
  static const Color surfaceContainerLowest = Color(0xFF0C0C0E);
  static const Color surfaceContainerLow = Color(0xFF1C1D1F);
  static const Color surfaceContainer = Color(0xFF232427);
  static const Color surfaceContainerHigh = Color(0xFF2D2F31);
  static const Color surfaceContainerHighest = Color(0xFF36383B);
}

class LightColor {
  const LightColor._();

  // ── Brand ────────────────────────────────────────────────────────────────
  // Primary: brand pink (#E91E64) used as-is, with a Material 3 tonal family
  // (container / on-colours / inverse) derived around it for accessible
  // contrast on buttons, FABs, selection and accents.
  static const Color primary = Color(0xFFE91E64);
  static const Color onPrimary = Color(0xFFFFFFFF);
  static const Color primaryContainer = Color(0xFFFFD9E2);
  static const Color onPrimaryContainer = Color(0xFF3E001B);

  // Secondary: black, with neutral container tones so it reads as an emphasis
  // colour (input focus, labels) rather than a second brand hue.
  static const Color secondary = Color(0xFF000000);
  static const Color onSecondary = Color(0xFFFFFFFF);
  static const Color secondaryContainer = Color(0xFFE2E2E6);
  static const Color onSecondaryContainer = Color(0xFF1B1B1F);

  // Tertiary: a restrained warm-neutral accent that harmonises with pink+black.
  static const Color tertiary = Color(0xFF685C4F);
  static const Color onTertiary = Color(0xFFFFFFFF);
  static const Color tertiaryContainer = Color(0xFFF0E0CE);
  static const Color onTertiaryContainer = Color(0xFF221A10);

  // ── Error ────────────────────────────────────────────────────────────────
  static const Color error = Color(0xFFB3261E);
  static const Color onError = Color(0xFFFFFFFF);
  static const Color errorContainer = Color(0xFFFFDAD6);
  static const Color onErrorContainer = Color(0xFF93000C);

  // ── Neutrals ─────────────────────────────────────────────────────────────
  // Udemy's neutral palette: pure-white surfaces, near-black primary text and a
  // mid grey for secondary/meta text, so the pink brand stays the only accent.
  static const Color background = Color(0xFFFFFFFF);
  static const Color onBackground = Color(0xFF1C1D1F);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color onSurface = Color(0xFF1C1D1F);
  static const Color surfaceVariant = Color(0xFFE3E3E3);
  static const Color onSurfaceVariant = Color(0xFF6A6F73);
  static const Color outline = Color(0xFF6A6F73);
  static const Color outlineVariant = Color(0xFFD1D7DC);
  static const Color surfaceTint = Color(0xFFE91E64);
  static const Color shadow = Color(0xFF000000);
  static const Color scrim = Color(0xFF000000);
  static const Color inverseSurface = Color(0xFF303030);
  static const Color inverseOnSurface = Color(0xFFF1F1F1);
  static const Color inversePrimary = Color(0xFFFFB1C8);

  // ── Fixed roles ──────────────────────────────────────────────────────────
  static const Color primaryFixed = Color(0xFFFFD9E2);
  static const Color onPrimaryFixed = Color(0xFF3E001B);
  static const Color primaryFixedDim = Color(0xFFFFB1C8);
  static const Color onPrimaryFixedVariant = Color(0xFF8E0038);
  static const Color secondaryFixed = Color(0xFFE2E2E6);
  static const Color onSecondaryFixed = Color(0xFF1B1B1F);
  static const Color secondaryFixedDim = Color(0xFFC6C6CA);
  static const Color onSecondaryFixedVariant = Color(0xFF46464A);
  static const Color tertiaryFixed = Color(0xFFF0E0CE);
  static const Color onTertiaryFixed = Color(0xFF221A10);
  static const Color tertiaryFixedDim = Color(0xFFD4C4B3);
  static const Color onTertiaryFixedVariant = Color(0xFF504538);

  // ── Surface containers (low → highest elevation tint) ────────────────────
  static const Color surfaceDim = Color(0xFFDBDBDB);
  static const Color surfaceBright = Color(0xFFFCFCFC);
  static const Color surfaceContainerLowest = Color(0xFFFFFFFF);
  static const Color surfaceContainerLow = Color(0xFFF5F5F5);
  static const Color surfaceContainer = Color(0xFFEFEFEF);
  static const Color surfaceContainerHigh = Color(0xFFE9E9E9);
  static const Color surfaceContainerHighest = Color(0xFFE3E3E3);
}
