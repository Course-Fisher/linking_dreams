import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// The student's appearance choice — System (the default), Light or Dark —
/// kept on this phone across launches.
///
/// [load] is awaited before the first frame so the app never paints in the
/// wrong theme and then flips.
class ThemeModeController extends ValueNotifier<ThemeMode> {
  ThemeModeController({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage(),
      super(ThemeMode.system);

  static const String _key = 'app_theme_mode';
  static const Duration _timeout = Duration(seconds: 2);

  final FlutterSecureStorage _storage;

  Future<void> load() async {
    try {
      final raw = await _storage.read(key: _key).timeout(_timeout);
      value = _fromWire(raw);
    } catch (_) {
      // Unreadable store: follow the system.
    }
  }

  Future<void> set(ThemeMode mode) async {
    if (value == mode) return;
    value = mode;
    try {
      await _storage.write(key: _key, value: mode.name).timeout(_timeout);
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  static ThemeMode _fromWire(String? raw) => switch (raw) {
    'light' => ThemeMode.light,
    'dark' => ThemeMode.dark,
    _ => ThemeMode.system,
  };
}

extension ThemeModeLabel on ThemeMode {
  String get label => switch (this) {
    ThemeMode.system => 'System default',
    ThemeMode.light => 'Light',
    ThemeMode.dark => 'Dark',
  };

  IconData get icon => switch (this) {
    ThemeMode.system => Icons.brightness_auto_outlined,
    ThemeMode.light => Icons.light_mode_outlined,
    ThemeMode.dark => Icons.dark_mode_outlined,
  };
}
