import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class ThemeProvider extends ChangeNotifier {
  static const String _themeModeKey = 'themeMode';

  ThemeMode _themeMode = ThemeMode.system;

  /// Set once the user picks a mode, so a slow disk read cannot overwrite a
  /// choice that was made while it was still in flight.
  bool _userHasChosen = false;

  /// Completes when any stored preference has been applied. Startup code and
  /// tests can await this instead of racing the initial load.
  late final Future<void> loaded;

  ThemeProvider() {
    loaded = _loadFromPrefs();
  }

  ThemeMode get themeMode => _themeMode;

  bool get isDarkMode {
    if (_themeMode == ThemeMode.system) {
      final brightness =
          WidgetsBinding.instance.platformDispatcher.platformBrightness;
      return brightness == Brightness.dark;
    }
    return _themeMode == ThemeMode.dark;
  }

  void toggleTheme(bool isOn) {
    setTheme(isOn ? ThemeMode.dark : ThemeMode.light);
  }

  void setTheme(ThemeMode mode) {
    _userHasChosen = true;
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    _saveToPrefs();
  }

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userHasChosen) return;

    final restored = _parseThemeMode(prefs.getString(_themeModeKey));
    if (restored == null || restored == _themeMode) return;

    _themeMode = restored;
    notifyListeners();
  }

  Future<void> _saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeModeKey, _themeMode.name);
  }

  static ThemeMode? _parseThemeMode(String? name) {
    for (final mode in ThemeMode.values) {
      if (mode.name == name) return mode;
    }
    return null;
  }
}
