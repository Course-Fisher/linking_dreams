import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/constants/index.dart';
import 'app_colors.dart';
import 'app_theme_layouts.dart';
import 'color_schemes.dart';
import 'text_typography.dart';

/// Assembles the full [ThemeData] from the colour scheme, typography and the
/// per-component theme builders in `app_theme_layouts.dart`.
ThemeData appTheme({
  required BuildContext context,
  required ColorScheme colorScheme,
  required TextTheme textTheme,
  required SystemUiOverlayStyle systemUiOverlayStyle,
  required Color scaffoldBackgroundColor,
}) {
  return ThemeData(
    colorScheme: colorScheme,
    useMaterial3: true,
    fontFamily: AppNames.fontFamily,
    scaffoldBackgroundColor: scaffoldBackgroundColor,
    textTheme: textTheme,
    visualDensity: VisualDensity.standard,
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: pageTransitionsTheme(),
    elevatedButtonTheme: elevatedButtonTheme(context, colorScheme, textTheme),
    filledButtonTheme: filledButtonTheme(context, colorScheme, textTheme),
    outlinedButtonTheme: outlinedButtonThemeData(
      context,
      colorScheme,
      textTheme,
    ),
    textButtonTheme: textButtonTheme(context, colorScheme, textTheme),
    iconButtonTheme: iconButtonTheme(context, colorScheme, textTheme),
    inputDecorationTheme: inputDecorationTheme(context, colorScheme, textTheme),
    textSelectionTheme: textSelectionThemeData(context, colorScheme, textTheme),
    dividerTheme: const DividerThemeData(color: Colors.transparent),
    appBarTheme: appBarTheme(context, colorScheme, textTheme),
    cardTheme: cardThemeData(context, colorScheme, textTheme),
    dialogTheme: dialogThemeData(context, colorScheme, textTheme),
    snackBarTheme: snackBarThemeData(context, colorScheme, textTheme),
    chipTheme: chipThemeData(context, colorScheme, textTheme),
    floatingActionButtonTheme: floatingActionButtonThemeData(
      context,
      colorScheme,
      textTheme,
    ),
    switchTheme: switchThemeData(context, colorScheme, textTheme),
    checkboxTheme: checkboxThemeData(context, colorScheme, textTheme),
    radioTheme: radioThemeData(context, colorScheme, textTheme),
    tabBarTheme: tabBarTheme(context, colorScheme, textTheme),
    bottomSheetTheme: bottomSheetThemeData(context, colorScheme, textTheme),
    bottomNavigationBarTheme: bottomNavigationBarThemeData(
      context,
      colorScheme,
      textTheme,
    ),
    navigationBarTheme: navigationBarThemeData(context, colorScheme, textTheme),
    listTileTheme: listTileThemeData(context, colorScheme, textTheme),
    popupMenuTheme: popupMenuThemeData(context, colorScheme, textTheme),
    menuTheme: menuThemeData(context, colorScheme, textTheme),
    progressIndicatorTheme: progressIndicatorThemeData(
      context,
      colorScheme,
      textTheme,
    ),
    tooltipTheme: tooltipThemeData(context, colorScheme, textTheme),
  );
}

ThemeData lightTheme(BuildContext context) {
  return appTheme(
    context: context,
    scaffoldBackgroundColor: LightColor.background,
    colorScheme: lightThemeColorScheme,
    textTheme: textThemeStyle,
    systemUiOverlayStyle: SystemUiOverlayStyle.dark,
  );
}

ThemeData darkTheme(BuildContext context) {
  return appTheme(
    context: context,
    scaffoldBackgroundColor: DarkColor.background,
    colorScheme: darkThemeColorScheme,
    textTheme: textThemeStyle,
    systemUiOverlayStyle: SystemUiOverlayStyle.light,
  );
}
