import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../utils/constants/index.dart';
import 'text_style_extension.dart';

//* ============================ APP BAR ============================ *//
AppBarTheme appBarTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    AppBarTheme(
      elevation: 0,
      backgroundColor: colorScheme.surface,
      surfaceTintColor: colorScheme.surface,
      titleTextStyle:
          textTheme.titleLarge?.withColor(colorScheme.onSurface).fw600,
    );

//* ============================ ELEVATED BUTTON ============================ *//
ElevatedButtonThemeData elevatedButtonTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      elevation: 4.0,
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      textStyle: textTheme.labelLarge,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_8),
      ),
    ),
  );
}

//* ============================ TEXT BUTTON ============================ *//
TextButtonThemeData textButtonTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return TextButtonThemeData(
    style: TextButton.styleFrom(
      textStyle: textTheme.labelLarge?.copyWith(color: colorScheme.onSurface),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_8),
      ),
    ),
  );
}

//* ============================ OUTLINED BUTTON ============================ *//
OutlinedButtonThemeData outlinedButtonThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return OutlinedButtonThemeData(
    style: ButtonStyle(
      textStyle: WidgetStateProperty.all(
        textTheme.labelLarge?.withColor(colorScheme.onSurface),
      ),
      padding: WidgetStateProperty.all(
        EdgeInsets.symmetric(horizontal: 16.0.w, vertical: 8.0.h),
      ),
      side: WidgetStateProperty.all(BorderSide(color: colorScheme.primary)),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSize.appBR_8),
        ),
      ),
      minimumSize: WidgetStateProperty.all(Size.fromHeight(48.h)),
      maximumSize: WidgetStateProperty.all(Size(double.infinity, 48.h)),
    ),
  );
}

//* ============================ INPUT DECORATION ============================ *//
InputDecorationTheme inputDecorationTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return InputDecorationTheme(
    labelStyle: textTheme.bodySmall?.withColor(colorScheme.secondary).fw600,
    hintStyle: textTheme.bodySmall?.withColor(colorScheme.onSurface),
    enabledBorder: OutlineInputBorder(borderSide: BorderSide(width: 2.w)),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_8),
      borderSide: BorderSide(color: colorScheme.secondary, width: 2.w),
    ),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_8),
      borderSide: BorderSide(color: colorScheme.outline, width: 2.0),
    ),
    filled: true,
    isDense: true,
  );
}

//* ============================ SNACKBAR ============================ *//
SnackBarThemeData snackBarThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    SnackBarThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(AppSize.appBR_4)),
      ),
      behavior: SnackBarBehavior.floating,
      backgroundColor: colorScheme.inverseSurface,
    );

//* ============================ CHIP ============================ *//
ChipThemeData chipThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    ChipThemeData(
      labelStyle: textTheme.labelLarge?.copyWith(
        color: colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_8),
      ),
      side: BorderSide(width: 2.0.w, color: colorScheme.outlineVariant),
    );

//* ============================ FAB ============================ *//
FloatingActionButtonThemeData floatingActionButtonThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    FloatingActionButtonThemeData(
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      elevation: 4,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_8),
      ),
    );

//* ============================ SWITCH ============================ *//
SwitchThemeData switchThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    SwitchThemeData(
      thumbColor: WidgetStateProperty.all(colorScheme.outline),
      trackOutlineColor: WidgetStateProperty.all(colorScheme.outline),
      trackColor: WidgetStateProperty.all(colorScheme.surfaceContainerHighest),
      trackOutlineWidth: WidgetStateProperty.all(2.0.w),
    );

//* ============================ TAB BAR ============================ *//
TabBarThemeData tabBarTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    TabBarThemeData(
      splashFactory: NoSplash.splashFactory,
      overlayColor: WidgetStateProperty.resolveWith<Color?>(
        (states) =>
            states.contains(WidgetState.focused) ? null : Colors.transparent,
      ),
      dividerHeight: 0,
      tabAlignment: TabAlignment.fill,
      indicatorSize: TabBarIndicatorSize.tab,
      labelStyle: textTheme.labelLarge,
      unselectedLabelStyle: textTheme.labelLarge,
      labelColor: colorScheme.onSecondaryContainer,
    );

//* ============================ BOTTOM SHEET ============================ *//
BottomSheetThemeData bottomSheetThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) =>
    BottomSheetThemeData(
      showDragHandle: true,
      dragHandleColor: colorScheme.outline,
      backgroundColor: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppSize.appBR_28),
          topRight: Radius.circular(AppSize.appBR_28),
        ),
      ),
      clipBehavior: Clip.hardEdge,
      surfaceTintColor: colorScheme.surfaceContainerLow,
    );
