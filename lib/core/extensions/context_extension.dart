import 'package:flutter/material.dart';

/// Ergonomic shortcuts on [BuildContext] for theme, media query and snackbars.
extension BuildContextX on BuildContext {
  ThemeData get theme => Theme.of(this);
  TextTheme get textTheme => theme.textTheme;
  ColorScheme get colors => theme.colorScheme;

  bool get isDarkTheme => theme.brightness == Brightness.dark;
  bool get isLightTheme => theme.brightness == Brightness.light;

  Size get screenSize => MediaQuery.sizeOf(this);
  double get screenWidth => screenSize.width;
  double get screenHeight => screenSize.height;
  EdgeInsets get viewInsets => MediaQuery.viewInsetsOf(this);
  bool get isKeyboardOpen => viewInsets.bottom > 0;

  void showSnackBar(String message, {bool isError = false}) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colors.error : null,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  /// Shows [message], keeps it on screen for [delay] so the user can read it,
  /// then runs [action] (e.g. navigation). No-op if this widget is gone by the
  /// time the delay elapses. Use this instead of firing a snackbar and
  /// navigating in the same frame — otherwise the snackbar is lost behind the
  /// new screen.
  Future<void> showSnackBarThen(
    String message, {
    required VoidCallback action,
    bool isError = false,
    Duration delay = const Duration(seconds: 1),
  }) async {
    showSnackBar(message, isError: isError);
    await Future<void>.delayed(delay);
    if (mounted) action();
  }

  void unfocus() => FocusScope.of(this).unfocus();
}
