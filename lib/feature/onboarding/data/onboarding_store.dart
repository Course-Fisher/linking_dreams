import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/utils/logger.dart';

/// Persists whether the user has already been through the onboarding tour, so
/// the beautiful welcome flow is shown once (on first launch) and never again.
///
/// Kept behind an interface so the backing store can change (or be swapped for
/// an in-memory fake in tests) without touching the gate or the router.
abstract interface class OnboardingStore {
  /// Whether the onboarding tour has been completed before.
  Future<bool> hasCompleted();

  /// Marks the onboarding tour as completed.
  Future<void> markCompleted();
}

/// In-memory implementation — handy for tests. The flag is lost on restart.
class InMemoryOnboardingStore implements OnboardingStore {
  bool _completed = false;

  @override
  Future<bool> hasCompleted() async => _completed;

  @override
  Future<void> markCompleted() async => _completed = true;
}

/// Keychain/Keystore-backed implementation via `flutter_secure_storage`.
///
/// Uses its **own** Android preferences file (`sharedPreferencesName`) so the
/// token store's `clearAll()` (a `deleteAll` on the default file, fired on
/// explicit sign-out) never wipes this flag — a returning, signed-out student
/// won't be dragged back through onboarding. (On iOS the keychain is app-wide,
/// so a full sign-out there re-shows the tour, which is acceptable for a
/// deliberate "start fresh" action.)
class SecureOnboardingStore implements OnboardingStore {
  SecureOnboardingStore({FlutterSecureStorage? storage})
    : _storage =
          storage ??
          const FlutterSecureStorage(
            aOptions: AndroidOptions(
              encryptedSharedPreferences: true,
              sharedPreferencesName: 'ld_onboarding',
            ),
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock,
            ),
          );

  static const String _completedKey = 'onboarding_completed';

  /// Upper bound on the platform read. `OnboardingGate.load()` awaits this to
  /// unblock the splash screen, and the Android Keystore/EncryptedSharedPrefs
  /// channel can *block* (not throw) when its keyset is unreadable — a
  /// try/catch can't rescue that, only a deadline can.
  static const Duration _readTimeout = Duration(seconds: 3);

  final FlutterSecureStorage _storage;
  bool? _cached;

  @override
  Future<bool> hasCompleted() async {
    if (_cached != null) return _cached!;
    // Neither a failure nor a hang may propagate: an uncaught error — or a read
    // that never returns — leaves the router stuck on splash forever. Default
    // to "not completed" on either; worst case a returning user sees the tour
    // again, instead of the app never launching.
    try {
      _cached =
          (await _storage.read(key: _completedKey).timeout(_readTimeout)) ==
          'true';
    } catch (e) {
      AppLogger.e(
        'Onboarding flag read FAILED (storage error/timeout): $e',
        name: 'ONBOARDING',
      );
      _cached = false;
    }
    return _cached!;
  }

  @override
  Future<void> markCompleted() async {
    _cached = true;
    await _storage.write(key: _completedKey, value: 'true');
  }
}
