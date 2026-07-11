import 'package:flutter/foundation.dart';

import 'data/onboarding_store.dart';

/// The single source of truth for *whether onboarding is done*.
///
/// A [Listenable] (like [AuthCubit]'s stream) so the router can fold it into its
/// `refreshListenable` and re-run the redirect the moment onboarding completes.
///
/// [loaded] mirrors the auth cubit's "resolved" idea: until the persisted flag
/// has been read, the router holds on the splash screen so a returning user
/// never sees a flash of onboarding before it's known they've already seen it.
class OnboardingGate extends ChangeNotifier {
  OnboardingGate(this._store);

  final OnboardingStore _store;

  bool _loaded = false;
  bool _completed = false;

  /// Whether the persisted flag has been read yet.
  bool get loaded => _loaded;

  /// Whether the user has finished (or skipped) the onboarding tour.
  bool get completed => _completed;

  /// Read the persisted flag once at startup.
  Future<void> load() async {
    _completed = await _store.hasCompleted();
    _loaded = true;
    notifyListeners();
  }

  /// Mark onboarding as done and let the router move on. Notifies immediately
  /// for a snappy transition, then persists in the background.
  Future<void> complete() async {
    if (_completed) return;
    _completed = true;
    notifyListeners();
    await _store.markCompleted();
  }
}
