import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../utils/constants/index.dart';

/// The app's Material [TextTheme]. Font sizes scale with screen size via
/// screenutil (`.sp`) — so this must be read inside a `ScreenUtilInit` subtree
/// (it is, since the theme is built inside the `ScreenUtilInit` builder).
final TextTheme textThemeStyle = TextTheme(
  displayLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 57.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  displayMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 45.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  displaySmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 36.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  headlineLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 32.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  headlineMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 28.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  headlineSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 24.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  titleLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 22.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  titleMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 16.sp,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  ),
  titleSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  ),
  bodyLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 16.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  bodyMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.normal,
    letterSpacing: 0,
  ),
  bodySmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 12.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  labelLarge: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 14.sp,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
  ),
  labelMedium: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 12.sp,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  ),
  labelSmall: TextStyle(
    fontFamily: AppNames.fontFamily,
    fontSize: 11.sp,
    fontWeight: FontWeight.w500,
    letterSpacing: 0,
  ),
);
