import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

final themeProvider = NotifierProvider<ThemeController, ThemeMode>(
  ThemeController.new,
);

final themePreferencesProvider = Provider((ref) => ThemePreferences());

class ThemePreferences {
  late final _preferences = SharedPreferencesAsync();
  Future<String?> load() => _preferences.getString('theme_mode');
  Future<void> save(String value) =>
      _preferences.setString('theme_mode', value);
}

class ThemeController extends Notifier<ThemeMode> {
  int _revision = 0;
  @override
  ThemeMode build() {
    _load();
    return ThemeMode.system;
  }

  Future<void> _load() async {
    final revision = _revision;
    try {
      final value = await ref.read(themePreferencesProvider).load();
      if (ref.mounted && revision == _revision) {
        state = ThemeMode.values.firstWhere(
          (mode) => mode.name == value,
          orElse: () => ThemeMode.system,
        );
      }
    } catch (_) {
      /* System theme remains usable if local storage is unavailable. */
    }
  }

  Future<void> setMode(ThemeMode value) async {
    _revision++;
    state = value;
    await ref.read(themePreferencesProvider).save(value.name);
  }
}
