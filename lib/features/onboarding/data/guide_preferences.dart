import 'package:shared_preferences/shared_preferences.dart';

class GuidePreferences {
  static const completedKey = 'welcome_guide_completed_v1';
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();

  Future<bool> isCompleted() async =>
      await _preferences.getBool(completedKey) ?? false;

  Future<void> complete() => _preferences.setBool(completedKey, true);
}
