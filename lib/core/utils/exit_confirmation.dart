import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../extensions/index.dart';

/// Android's two-step exit for the screens that would otherwise close the app:
/// the first back press asks, a second one within [window] leaves.
///
/// A root tab has nothing to pop, so without this a single stray back gesture
/// — the easiest one on the phone to fire by accident — drops a student
/// straight out of the app, mid-course.
///
/// The armed state is static rather than per-screen on purpose: the tabs are an
/// `IndexedStack`, so pressing back on Home and again on Home is the same
/// gesture repeated, whichever widget happens to receive it.
abstract final class ExitConfirmation {
  const ExitConfirmation._();

  /// How long the first press stays armed. Long enough to press again
  /// deliberately, short enough that a back press minutes later starts over.
  static const Duration window = Duration(seconds: 2);

  static DateTime? _armedAt;

  /// Handles a back press that would otherwise close the app. Returns true
  /// when it actually asked the OS to close, false when it handled the press
  /// some other way.
  static bool handleBack(BuildContext context) {
    // On any tab but the first, back belongs to the tab strip: it walks back
    // to Home the way Android users expect, and only from Home does leaving
    // the app come up at all.
    final shell = StatefulNavigationShell.maybeOf(context);
    if (shell != null && shell.currentIndex != 0) {
      shell.goBranch(0);
      _armedAt = null;
      return false;
    }

    final armedAt = _armedAt;
    if (armedAt != null && DateTime.now().difference(armedAt) <= window) {
      _armedAt = null;
      SystemNavigator.pop();
      return true;
    }

    _armedAt = DateTime.now();
    // The prompt lives exactly as long as the offer it describes.
    context.showSnackBar('Press back again to exit', duration: window);
    return false;
  }

  /// Forgets an armed press. Called between tests; also worth calling if a
  /// screen ever needs to cancel the offer explicitly.
  @visibleForTesting
  static void reset() => _armedAt = null;
}
