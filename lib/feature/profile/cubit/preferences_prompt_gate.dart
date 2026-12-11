import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/logger.dart';
import '../../auth/cubit/auth_cubit.dart';

/// Asks the router to show the interests screen before Home while the
/// signed-in student still has to pick (or skip) interests.
///
/// The server owns the answer: `GET /students/me` carries `needsInterests`,
/// true until the student saves interests or skips. This gate mirrors it:
///
///  * sign-in (email, Google, Apple) awaits [checkFor] *before* the session is
///    handed to the router, so a new account goes straight to interests with
///    no flash of Home;
///  * sign-up OTP verification calls [request] directly — the account was
///    created seconds ago, so the answer is known;
///  * a launch with a stored session is caught by [attach]'s listener, which
///    checks once per signed-in user.
///
/// The preferences screen calls [clear] after a save or a skip.
class PreferencesPromptGate extends ChangeNotifier {
  PreferencesPromptGate({this._fetchNeedsInterests});

  /// Reads `needsInterests` from the server; null when it couldn't tell.
  final Future<bool?> Function()? _fetchNeedsInterests;

  /// Upper bound on how long sign-in waits for the answer. Past it the
  /// student goes Home; the screen can still be reached from Home.
  static const Duration checkTimeout = Duration(seconds: 4);

  StreamSubscription<AuthState>? _authSub;

  /// The user whose `needsInterests` has already been asked about this
  /// session, so every later auth emission doesn't refetch it.
  String? _checkedUserId;

  bool _pending = false;

  /// Whether the interests screen should be shown before Home.
  bool get pending => _pending;

  /// Follows [auth] so a restored session (app launch) is checked too, and a
  /// sign-out drops any pending prompt.
  void attach(AuthCubit auth) {
    _authSub?.cancel();
    _onAuth(auth.state);
    _authSub = auth.stream.listen(_onAuth);
  }

  void _onAuth(AuthState state) {
    if (!state.isAuthenticated) {
      if (state.isResolved) {
        _checkedUserId = null;
        clear();
      }
      return;
    }
    final userId = state.user?.id;
    if (userId == null || userId == _checkedUserId) return;
    unawaited(checkFor(userId));
  }

  /// Asks the server whether [userId] still needs interests, and raises the
  /// prompt if so. Never throws; gives up after [checkTimeout].
  Future<void> checkFor(String userId) async {
    _checkedUserId = userId;
    final fetch = _fetchNeedsInterests;
    if (fetch == null) return;
    try {
      final needs = await fetch().timeout(checkTimeout, onTimeout: () => null);
      // Signed out (or switched account) while the request was out.
      if (_checkedUserId != userId) return;
      if (needs == true) request();
    } catch (e) {
      AppLogger.e('needsInterests check failed: $e', name: 'PREFS');
    }
  }

  /// Ask the router to route to the interests screen. [userId] marks that
  /// user as already checked (sign-up knows the answer without asking).
  void request({String? userId}) {
    if (userId != null) _checkedUserId = userId;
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

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }
}
