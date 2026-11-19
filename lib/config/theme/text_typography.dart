import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../utils/constants/index.dart';

/// The app's Material [TextTheme] — a Udemy-flavoured type scale. Font sizes
/// scale with screen size via screenutil (`.sp`) — so this must be read inside a
/// `ScreenUtilInit` subtree (it is, since the theme is built inside the
/// `ScreenUtilInit` builder).
///
/// Two families are used, globally and consistently:
///  • [AppNames.serifFontFamily] (Lora) on the `display*` styles — the large
///    marketing/hero headlines, mirroring Udemy's serif display face.
///  • [AppNames.fontFamily] (Inter) everywhere else — the offline match for
///    Udemy Sans used across every UI and body style.
final TextTheme textThemeStyle = TextTheme(
  // ── Serif display (hero / marketing headlines) ─────────────────────────────
  // Sizes are tuned to Udemy's mobile scale — the large end of the scale reads
  // noticeably smaller than a naive Material scale, so headlines/hero don't
  // dwarf the content the way an oversized type ramp does.
  displayLarge: TextStyle(
    fontFamily: AppNames.serifFontFamily,
    fontSize: 36.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.1,
  ),
  displayMedium: TextStyle(
    fontFamily: AppNames.serifFontFamily,
    fontSize: 30.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    height: 1.12,
  ),
  displaySmall: TextStyle(
    fontFamily: AppNames.serifFontFamily,
    fontSize: 26.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    height: 1.15,
  ),
  // ── Sans headlines / section titles ────────────────────────────────────────
  headlineLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 24.sp,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
  ),
  headlineMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 21.sp,
    fontWeight: FontWeight.w800,
    letterSpacing: -0.4,
  ),
  headlineSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 18.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  ),
  titleLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 18.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.3,
  ),
  titleMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 15.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
  ),
  titleSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  // ── Body ───────────────────────────────────────────────────────────────────
  bodyLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 15.sp,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.4,
  ),
  bodyMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.4,
  ),
  bodySmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 13.sp,
    fontWeight: FontWeight.w400,
    letterSpacing: 0,
    height: 1.35,
  ),
  // ── Labels (buttons, chips, badges) ────────────────────────────────────────
  labelLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  ),
  labelMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 12.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  labelSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 11.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: 0.2,
  ),
);
