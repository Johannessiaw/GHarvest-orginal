import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Controls app-wide dark/light theme and persists the choice.
class ThemeController extends ChangeNotifier {
  ThemeController() {
    _load();
  }

  static const _prefKey = 'dark_mode_enabled';

  bool _isDark = true;
  bool get isDark => _isDark;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(_prefKey) ?? true;
      if (saved != _isDark) {
        _isDark = saved;
        notifyListeners();
      }
    } catch (_) {
      // Ignore persistence errors; default to light mode.
    }
  }

  Future<void> toggle() async {
    _isDark = !_isDark;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, _isDark);
    } catch (_) {
      // Ignore persistence errors.
    }
  }

  Future<void> setDark(bool value) async {
    if (_isDark == value) return;
    _isDark = value;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, _isDark);
    } catch (_) {
      // Ignore persistence errors.
    }
  }
}
