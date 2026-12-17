import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPrefsState extends ChangeNotifier {
  static const _themeKey = 'ascs_ui_theme_mode';
  static const _localeKey = 'ascs_ui_locale';

  ThemeMode _themeMode = ThemeMode.dark;
  Locale _locale = const Locale('ar');

  ThemeMode get themeMode => _themeMode;
  Locale get locale => _locale;
  bool get isDark => _themeMode == ThemeMode.dark;
  bool get isArabic => _locale.languageCode == 'ar';
  TextDirection get textDirection => isArabic ? TextDirection.rtl : TextDirection.ltr;

  String tr(String ar, String en) => isArabic ? ar : en;

  Future<void> restore() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedTheme = prefs.getString(_themeKey);
      if (savedTheme == 'light') {
        _themeMode = ThemeMode.light;
      } else if (savedTheme == 'dark') {
        _themeMode = ThemeMode.dark;
      }
      final savedLocale = prefs.getString(_localeKey);
      if (savedLocale == 'en') {
        _locale = const Locale('en');
      } else if (savedLocale == 'ar') {
        _locale = const Locale('ar');
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<void> toggleTheme() async {
    _themeMode = isDark ? ThemeMode.light : ThemeMode.dark;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themeKey, isDark ? 'dark' : 'light');
    } catch (_) {}
  }

  Future<void> toggleLocale() async {
    _locale = isArabic ? const Locale('en') : const Locale('ar');
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_localeKey, _locale.languageCode);
    } catch (_) {}
  }
}

extension AppPrefsContextX on BuildContext {
  AppPrefsState? get maybePrefs {
    try {
      return Provider.of<AppPrefsState>(this, listen: true);
    } catch (_) {
      return null;
    }
  }

  String tr(String ar, String en) => maybePrefs?.tr(ar, en) ?? ar;
}
