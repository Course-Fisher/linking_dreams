import 'package:flutter/foundation.dart';

import '../../core/utils/logger.dart';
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

  /// Hard deadline on the whole load. Deliberately longer than the store's own
  /// read timeout so this only fires if the store itself misbehaves.
  static const Duration _loadTimeout = Duration(seconds: 5);

  /// Read the persisted flag once at startup.
  ///
  /// The router holds on the splash screen until [loaded] flips true, so this
  /// must never leave it false. Two things could strand it, and both are
  /// handled here (defense in depth — the store is expected to swallow its own
  /// storage errors and enforce its own deadline):
  ///  - [OnboardingStore.hasCompleted] *throws* → fall back to "not completed";
  ///  - it never *returns* (a wedged platform channel is a real failure mode on
  ///    Android's Keystore) → the timeout resolves it the same way.
  /// Either way the app launches; the worst case is re-showing the tour.
  Future<void> load() async {
    try {
      _completed = await _store.hasCompleted().timeout(_loadTimeout);
    } catch (e) {
      AppLogger.e('OnboardingGate.load FAILED: $e', name: 'ONBOARDING');
      _completed = false;
    }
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
