import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';

import '../utils/constants/index.dart';
import 'text_style_extension.dart';

WidgetStateProperty<T?> _stateValue<T>({
  T? disabled,
  T? selected,
  T? pressed,
  T? focused,
  T? hovered,
  required T? value,
}) {
  return WidgetStateProperty.resolveWith((states) {
    if (states.contains(WidgetState.disabled)) return disabled;
    if (states.contains(WidgetState.selected)) return selected ?? value;
    if (states.contains(WidgetState.pressed)) return pressed ?? value;
    if (states.contains(WidgetState.focused)) return focused ?? value;
    if (states.contains(WidgetState.hovered)) return hovered ?? value;
    return value;
  });
}

OutlineInputBorder _inputBorder(Color color, {double width = 1.4}) {
  return OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppSize.appBR_16),
    borderSide: BorderSide(color: color, width: width.w),
  );
}

//* ============================ PAGE TRANSITIONS ============================ *//
PageTransitionsTheme pageTransitionsTheme() {
  return const PageTransitionsTheme(
    builders: {
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    },
  );
}

//* ============================ APP BAR ============================ *//
AppBarTheme appBarTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => AppBarTheme(
  elevation: 0,
  backgroundColor: colorScheme.surface,
  surfaceTintColor: colorScheme.surface,
  foregroundColor: colorScheme.onSurface,
  centerTitle: false,
  scrolledUnderElevation: 0,
  // Status-bar icons that contrast with the bar, in either theme.
  systemOverlayStyle: colorScheme.brightness == Brightness.dark
      ? SystemUiOverlayStyle.light
      : SystemUiOverlayStyle.dark,
  iconTheme: IconThemeData(color: colorScheme.onSurface),
  actionsIconTheme: IconThemeData(color: colorScheme.onSurfaceVariant),
  titleTextStyle: textTheme.titleLarge?.withColor(colorScheme.onSurface).fw700,
);

//* ============================ ELEVATED BUTTON ============================ *//
ElevatedButtonThemeData elevatedButtonTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      elevation: 0,
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      textStyle: textTheme.labelLarge,
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
      minimumSize: Size.fromHeight(48.h),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_16),
      ),
    ),
  );
}

//* ============================ FILLED BUTTON ============================ *//
FilledButtonThemeData filledButtonTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return FilledButtonThemeData(
    style: FilledButton.styleFrom(
      elevation: 0,
      backgroundColor: colorScheme.primary,
      foregroundColor: colorScheme.onPrimary,
      textStyle: textTheme.labelLarge?.fw700,
      padding: EdgeInsets.symmetric(horizontal: 20.w, vertical: 14.h),
      minimumSize: Size.fromHeight(48.h),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_16),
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
      foregroundColor: colorScheme.primary,
      padding: EdgeInsets.symmetric(horizontal: 14.w, vertical: 10.h),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_12),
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
        EdgeInsets.symmetric(horizontal: 18.0.w, vertical: 12.0.h),
      ),
      foregroundColor: WidgetStateProperty.all(colorScheme.primary),
      side: _stateValue(
        disabled: BorderSide(color: colorScheme.outlineVariant),
        value: BorderSide(color: colorScheme.primary, width: 1.4.w),
      ),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSize.appBR_16),
        ),
      ),
      minimumSize: WidgetStateProperty.all(Size.fromHeight(48.h)),
    ),
  );
}

//* ============================ ICON BUTTON ============================ *//
IconButtonThemeData iconButtonTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return IconButtonThemeData(
    style: IconButton.styleFrom(
      foregroundColor: colorScheme.onSurfaceVariant,
      backgroundColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSize.appBR_12),
      ),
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
    labelStyle: textTheme.bodyMedium?.withColor(colorScheme.onSurfaceVariant),
    floatingLabelStyle: textTheme.bodySmall
        ?.withColor(colorScheme.primary)
        .fw700,
    hintStyle: textTheme.bodyMedium?.withColor(colorScheme.onSurfaceVariant),
    helperStyle: textTheme.labelMedium?.withColor(colorScheme.onSurfaceVariant),
    errorStyle: textTheme.labelMedium?.withColor(colorScheme.error).fw600,
    prefixIconColor: colorScheme.onSurfaceVariant,
    suffixIconColor: colorScheme.onSurfaceVariant,
    iconColor: colorScheme.onSurfaceVariant,
    fillColor: colorScheme.surfaceContainerLow,
    contentPadding: EdgeInsets.symmetric(horizontal: 16.w, vertical: 16.h),
    enabledBorder: _inputBorder(colorScheme.outlineVariant),
    focusedBorder: _inputBorder(colorScheme.primary, width: 1.8),
    errorBorder: _inputBorder(colorScheme.error),
    focusedErrorBorder: _inputBorder(colorScheme.error, width: 1.8),
    disabledBorder: _inputBorder(
      colorScheme.outlineVariant.withValues(alpha: 0.45),
    ),
    border: _inputBorder(colorScheme.outlineVariant),
    filled: true,
    isDense: false,
  );
}

//* ============================ TEXT SELECTION ============================ *//
TextSelectionThemeData textSelectionThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return TextSelectionThemeData(
    cursorColor: colorScheme.primary,
    selectionColor: colorScheme.primary.withValues(alpha: 0.22),
    selectionHandleColor: colorScheme.primary,
  );
}

//* ============================ CARD ============================ *//
CardThemeData cardThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return CardThemeData(
    elevation: 0,
    color: colorScheme.surfaceContainerLow,
    surfaceTintColor: colorScheme.surfaceContainerLow,
    margin: EdgeInsets.zero,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_22),
      side: BorderSide(color: colorScheme.outlineVariant),
    ),
  );
}

//* ============================ DIALOG ============================ *//
DialogThemeData dialogThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return DialogThemeData(
    elevation: 0,
    backgroundColor: colorScheme.surfaceContainerLow,
    surfaceTintColor: colorScheme.surfaceContainerLow,
    insetPadding: EdgeInsets.symmetric(horizontal: 24.w, vertical: 24.h),
    titleTextStyle: textTheme.titleLarge
        ?.withColor(colorScheme.onSurface)
        .fw700,
    contentTextStyle: textTheme.bodyMedium?.withColor(
      colorScheme.onSurfaceVariant,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_28),
      side: BorderSide(color: colorScheme.outlineVariant),
    ),
  );
}

//* ============================ SNACKBAR ============================ *//
SnackBarThemeData snackBarThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => SnackBarThemeData(
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(AppSize.appBR_16)),
  ),
  behavior: SnackBarBehavior.floating,
  backgroundColor: colorScheme.inverseSurface,
  contentTextStyle: textTheme.bodyMedium
      ?.withColor(colorScheme.onInverseSurface)
      .fw600,
  actionTextColor: colorScheme.inversePrimary,
  elevation: 0,
);

//* ============================ CHIP ============================ *//
ChipThemeData chipThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => ChipThemeData(
  labelStyle: textTheme.labelLarge?.copyWith(
    color: colorScheme.onSurfaceVariant,
    fontWeight: FontWeight.w600,
  ),
  backgroundColor: colorScheme.surfaceContainerLow,
  selectedColor: colorScheme.primaryContainer,
  checkmarkColor: colorScheme.onPrimaryContainer,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppSize.appBR_100),
  ),
  side: BorderSide(width: 1.2.w, color: colorScheme.outlineVariant),
);

//* ============================ FAB ============================ *//
FloatingActionButtonThemeData floatingActionButtonThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => FloatingActionButtonThemeData(
  backgroundColor: colorScheme.primary,
  foregroundColor: colorScheme.onPrimary,
  elevation: 0,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(AppSize.appBR_16),
  ),
);

//* ============================ SWITCH ============================ *//
SwitchThemeData switchThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => SwitchThemeData(
  thumbColor: _stateValue(
    disabled: colorScheme.outlineVariant,
    selected: colorScheme.onPrimary,
    value: colorScheme.outline,
  ),
  trackOutlineColor: _stateValue(
    selected: colorScheme.primary,
    value: colorScheme.outlineVariant,
  ),
  trackColor: _stateValue(
    selected: colorScheme.primary,
    value: colorScheme.surfaceContainerHighest,
  ),
  trackOutlineWidth: WidgetStateProperty.all(1.2.w),
);

//* ============================ SELECTION CONTROLS ============================ *//
CheckboxThemeData checkboxThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return CheckboxThemeData(
    fillColor: _stateValue(
      disabled: colorScheme.outlineVariant,
      selected: colorScheme.primary,
      value: Colors.transparent,
    ),
    checkColor: WidgetStateProperty.all(colorScheme.onPrimary),
    side: BorderSide(color: colorScheme.outline, width: 1.4.w),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_4),
    ),
  );
}

RadioThemeData radioThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return RadioThemeData(
    fillColor: _stateValue(
      disabled: colorScheme.outlineVariant,
      selected: colorScheme.primary,
      value: colorScheme.outline,
    ),
  );
}

//* ============================ TAB BAR ============================ *//
TabBarThemeData tabBarTheme(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => TabBarThemeData(
  splashFactory: NoSplash.splashFactory,
  overlayColor: WidgetStateProperty.resolveWith<Color?>(
    (states) =>
        states.contains(WidgetState.focused) ? null : Colors.transparent,
  ),
  dividerHeight: 0,
  tabAlignment: TabAlignment.fill,
  indicatorSize: TabBarIndicatorSize.tab,
  indicator: BoxDecoration(
    color: colorScheme.primaryContainer,
    borderRadius: BorderRadius.circular(AppSize.appBR_100),
  ),
  labelStyle: textTheme.labelLarge,
  unselectedLabelStyle: textTheme.labelLarge,
  labelColor: colorScheme.onPrimaryContainer,
  unselectedLabelColor: colorScheme.onSurfaceVariant,
);

//* ============================ BOTTOM SHEET ============================ *//
BottomSheetThemeData bottomSheetThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) => BottomSheetThemeData(
  showDragHandle: true,
  dragHandleColor: colorScheme.outlineVariant,
  dragHandleSize: Size(44.w, 5.h),
  backgroundColor: colorScheme.surfaceContainerLow,
  modalBackgroundColor: colorScheme.surfaceContainerLow,
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.only(
      topLeft: Radius.circular(AppSize.appBR_28),
      topRight: Radius.circular(AppSize.appBR_28),
    ),
    side: BorderSide(color: colorScheme.outlineVariant),
  ),
  clipBehavior: Clip.hardEdge,
  surfaceTintColor: colorScheme.surfaceContainerLow,
);

//* ============================ NAVIGATION ============================ *//
BottomNavigationBarThemeData bottomNavigationBarThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return BottomNavigationBarThemeData(
    elevation: 0,
    backgroundColor: colorScheme.surfaceContainerLow,
    selectedItemColor: colorScheme.primary,
    unselectedItemColor: colorScheme.onSurfaceVariant,
    selectedLabelStyle: textTheme.labelMedium?.fw700,
    unselectedLabelStyle: textTheme.labelMedium?.fw600,
    type: BottomNavigationBarType.fixed,
  );
}

NavigationBarThemeData navigationBarThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return NavigationBarThemeData(
    elevation: 0,
    height: 72.h,
    backgroundColor: colorScheme.surfaceContainerLow,
    indicatorColor: colorScheme.primaryContainer,
    labelTextStyle: _stateValue(
      selected: textTheme.labelMedium?.withColor(colorScheme.primary).fw700,
      value: textTheme.labelMedium
          ?.withColor(colorScheme.onSurfaceVariant)
          .fw600,
    ),
    iconTheme: _stateValue(
      selected: IconThemeData(color: colorScheme.primary),
      value: IconThemeData(color: colorScheme.onSurfaceVariant),
    ),
  );
}

//* ============================ LISTS AND MENUS ============================ *//
ListTileThemeData listTileThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return ListTileThemeData(
    iconColor: colorScheme.onSurfaceVariant,
    textColor: colorScheme.onSurface,
    selectedColor: colorScheme.primary,
    selectedTileColor: colorScheme.primaryContainer.withValues(alpha: 0.55),
    titleTextStyle: textTheme.bodyLarge?.withColor(colorScheme.onSurface).fw600,
    subtitleTextStyle: textTheme.bodyMedium?.withColor(
      colorScheme.onSurfaceVariant,
    ),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_16),
    ),
  );
}

PopupMenuThemeData popupMenuThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return PopupMenuThemeData(
    elevation: 0,
    color: colorScheme.surfaceContainerLow,
    surfaceTintColor: colorScheme.surfaceContainerLow,
    textStyle: textTheme.bodyMedium?.withColor(colorScheme.onSurface),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSize.appBR_16),
      side: BorderSide(color: colorScheme.outlineVariant),
    ),
  );
}

MenuThemeData menuThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return MenuThemeData(
    style: MenuStyle(
      elevation: WidgetStateProperty.all(0),
      backgroundColor: WidgetStateProperty.all(colorScheme.surfaceContainerLow),
      surfaceTintColor: WidgetStateProperty.all(
        colorScheme.surfaceContainerLow,
      ),
      shape: WidgetStateProperty.all(
        RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppSize.appBR_16),
          side: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
    ),
  );
}

//* ============================ FEEDBACK ============================ *//
ProgressIndicatorThemeData progressIndicatorThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return ProgressIndicatorThemeData(
    color: colorScheme.primary,
    linearTrackColor: colorScheme.surfaceContainerHighest,
    circularTrackColor: colorScheme.surfaceContainerHighest,
  );
}

TooltipThemeData tooltipThemeData(
  BuildContext context,
  ColorScheme colorScheme,
  TextTheme textTheme,
) {
  return TooltipThemeData(
    decoration: BoxDecoration(
      color: colorScheme.inverseSurface,
      borderRadius: BorderRadius.circular(AppSize.appBR_8),
    ),
    textStyle: textTheme.labelMedium?.withColor(colorScheme.onInverseSurface),
    waitDuration: const Duration(milliseconds: 450),
  );
}
