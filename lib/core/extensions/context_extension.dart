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

  /// Bottom padding a bottom sheet's own content needs so its last row — a CTA,
  /// usually — clears both the keyboard and the device's gesture bar.
  ///
  /// `showModalBottomSheet` adds neither: it doesn't pad for the keyboard, and
  /// `useSafeArea` defaults to false. Padding by only `viewInsets.bottom` (the
  /// common shortcut) leaves the button under the home indicator on every
  /// device that has one.
  ///
  /// The two terms can't double up: `MediaQuery.padding` is what's left of
  /// `viewPadding` *after* `viewInsets`, so the safe-area term collapses to
  /// zero exactly when the keyboard covers it.
  double get sheetBottomInset =>
      MediaQuery.viewInsetsOf(this).bottom + MediaQuery.paddingOf(this).bottom;

  void showSnackBar(
    String message, {
    bool isError = false,
    Duration? duration,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    ScaffoldMessenger.of(this)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? colors.error : null,
          behavior: SnackBarBehavior.floating,
          duration: duration ?? const Duration(seconds: 4),
          action: actionLabel != null && onAction != null
              ? SnackBarAction(
                  label: actionLabel,
                  textColor: isError ? colors.onError : null,
                  onPressed: onAction,
                )
              : null,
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
