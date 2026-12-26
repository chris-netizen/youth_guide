import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FontSizeProvider with ChangeNotifier {
  static const String _fontSizeKey = 'fontSize';

  /// Bounds match the slider on the settings screen. Clamping here keeps a
  /// stale or hand-edited stored value from breaking text layout.
  static const double minFontSize = 12.0;
  static const double maxFontSize = 20.0;
  static const double defaultFontSize = 16.0;

  double _fontSize = defaultFontSize;

  /// Set once the user picks a size, so a slow disk read cannot overwrite a
  /// choice that was made while it was still in flight.
  bool _userHasChosen = false;

  /// Completes when any stored preference has been applied. Startup code and
  /// tests can await this instead of racing the initial load.
  late final Future<void> loaded;

  FontSizeProvider() {
    loaded = _loadFromPrefs();
  }

  double get fontSize => _fontSize;

  void setFontSize(double size) {
    _userHasChosen = true;
    final clamped = size.clamp(minFontSize, maxFontSize).toDouble();
    if (_fontSize == clamped) return;
    _fontSize = clamped;
    notifyListeners();
    _saveToPrefs();
  }

  void resetFontSize() => setFontSize(defaultFontSize);

  Future<void> _loadFromPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (_userHasChosen) return;

    final stored = prefs.getDouble(_fontSizeKey);
    if (stored == null) return;

    final clamped = stored.clamp(minFontSize, maxFontSize).toDouble();
    if (clamped == _fontSize) return;

    _fontSize = clamped;
    notifyListeners();
  }

  Future<void> _saveToPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_fontSizeKey, _fontSize);
  }
}
