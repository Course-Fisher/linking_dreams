import 'package:flutter/foundation.dart';

/// In-session flag asking the router to show the category-preferences
/// onboarding once, right after sign-up.
///
/// Set by the sign-up OTP verification the moment the new account is
/// authenticated, folded into the router's `refreshListenable`, and cleared by
/// the preferences screen when the student saves or skips ("Save & exit").
///
/// Deliberately NOT persisted: it only lives for the session in which the
/// account was created — which is exactly "once, after sign-up". Logging in
/// later never re-triggers it; preferences stay editable any time from Home
/// ("Edit occupation and interests") and Profile → Learning preferences.
class PreferencesPromptGate extends ChangeNotifier {
  bool _pending = false;

  /// Whether the one-time preferences onboarding should be shown.
  bool get pending => _pending;

  /// Ask the router to route to the preferences onboarding.
  void request() {
    if (_pending) return;
    _pending = true;
    notifyListeners();
  }

  /// Done (saved or skipped) — let the router move on to Home.
  void clear() {
    if (!_pending) return;
    _pending = false;
    notifyListeners();
  }
}
