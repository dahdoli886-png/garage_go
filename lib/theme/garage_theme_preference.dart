import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class GarageThemePreference extends ChangeNotifier {
  GarageThemePreference._(this._preferences, this._mode);

  static const _key = 'garagego_light_mode';
  final SharedPreferences? _preferences;
  ThemeMode _mode;
  bool _saving = false;

  ThemeMode get mode => _mode;

  static Future<GarageThemePreference> load() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      final mode = preferences.get(_key) == true
          ? ThemeMode.light
          : ThemeMode.dark;
      return GarageThemePreference._(preferences, mode);
    } catch (_) {
      return GarageThemePreference._(null, ThemeMode.dark);
    }
  }

  Future<bool> toggle() async {
    if (_saving) return true;
    _saving = true;
    final previous = _mode;
    _mode = previous == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      final preferences = _preferences;
      if (preferences != null &&
          await preferences.setBool(_key, _mode == ThemeMode.light)) {
        return true;
      }
    } catch (_) {
      // A failed preference write must not be reported as saved.
    } finally {
      _saving = false;
    }
    _mode = previous;
    notifyListeners();
    return false;
  }
}
