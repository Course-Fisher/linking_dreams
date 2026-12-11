import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../../core/utils/logger.dart';
import '../models/advertisement_model.dart';

/// Remembers, per popup ad id, when this phone last showed it, so a popup
/// honours its `frequency`:
///
/// * `every_open` — once per app session (kept in memory only);
/// * `once_per_day` — once per calendar day;
/// * `once` — once, ever.
abstract interface class PopupFrequencyStore {
  Future<bool> isDue(AdvertisementModel ad, {DateTime? now});

  Future<void> markShown(AdvertisementModel ad, {DateTime? now});
}

class SecurePopupFrequencyStore implements PopupFrequencyStore {
  SecurePopupFrequencyStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _key = 'ad_popup_last_shown';
  static const Duration _timeout = Duration(seconds: 3);

  final FlutterSecureStorage _storage;

  /// Ad ids shown in this run of the app.
  final Set<int> _shownThisSession = {};

  /// id → last shown (ISO), loaded once.
  Map<String, String>? _lastShown;

  Future<Map<String, String>> _load() async {
    if (_lastShown != null) return _lastShown!;
    try {
      final raw = await _storage.read(key: _key).timeout(_timeout);
      final decoded = raw == null ? null : jsonDecode(raw);
      _lastShown = decoded is Map
          ? {for (final e in decoded.entries) '${e.key}': '${e.value}'}
          : {};
    } catch (e) {
      AppLogger.e('Popup history read failed: $e', name: 'ADS');
      _lastShown = {};
    }
    return _lastShown!;
  }

  @override
  Future<bool> isDue(AdvertisementModel ad, {DateTime? now}) async {
    if (_shownThisSession.contains(ad.id)) return false;
    final history = await _load();
    final last = DateTime.tryParse(history['${ad.id}'] ?? '');
    if (last == null) return true;
    final at = (now ?? DateTime.now()).toLocal();
    return switch (ad.frequency) {
      AdFrequency.everyOpen => true,
      AdFrequency.once => false,
      AdFrequency.oncePerDay =>
        last.toLocal().year != at.year ||
            last.toLocal().month != at.month ||
            last.toLocal().day != at.day,
    };
  }

  @override
  Future<void> markShown(AdvertisementModel ad, {DateTime? now}) async {
    _shownThisSession.add(ad.id);
    final history = await _load();
    history['${ad.id}'] = (now ?? DateTime.now()).toUtc().toIso8601String();
    try {
      await _storage
          .write(key: _key, value: jsonEncode(history))
          .timeout(_timeout);
    } catch (e) {
      AppLogger.e('Popup history write failed: $e', name: 'ADS');
    }
  }
}

/// For tests and previews.
class InMemoryPopupFrequencyStore implements PopupFrequencyStore {
  final Map<int, DateTime> _last = {};
  final Set<int> _session = {};

  @override
  Future<bool> isDue(AdvertisementModel ad, {DateTime? now}) async {
    if (_session.contains(ad.id)) return false;
    final last = _last[ad.id];
    if (last == null) return true;
    final at = now ?? DateTime.now();
    return switch (ad.frequency) {
      AdFrequency.everyOpen => true,
      AdFrequency.once => false,
      AdFrequency.oncePerDay =>
        last.year != at.year || last.month != at.month || last.day != at.day,
    };
  }

  @override
  Future<void> markShown(AdvertisementModel ad, {DateTime? now}) async {
    _session.add(ad.id);
    _last[ad.id] = now ?? DateTime.now();
  }
}
