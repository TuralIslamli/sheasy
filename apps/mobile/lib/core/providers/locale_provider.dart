import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _prefsKey = 'sheasy_locale';

final localeProvider =
    StateNotifierProvider<LocaleNotifier, Locale>((ref) => LocaleNotifier());

/// The app language: the one chosen on this phone (SharedPreferences), else
/// the account's `locale` from `/v1/me` ([adoptAccountLocale]), else AZ.
class LocaleNotifier extends StateNotifier<Locale> {
  static const _locales = [
    Locale('az'),
    Locale('ru'),
    Locale('en'),
  ];

  LocaleNotifier() : super(const Locale('az')) {
    _load();
  }

  Future<void> _load() async {
    final code = (await SharedPreferences.getInstance()).getString(_prefsKey);
    if (mounted && code != null && _supported(code)) state = Locale(code);
  }

  static bool _supported(String code) =>
      _locales.any((l) => l.languageCode == code);

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, locale.languageCode);
  }

  /// `/v1/me.locale`, used only when nothing was chosen on this phone (a new
  /// phone or a reinstall), so the app speaks the language of the emails.
  /// Returns the language that was chosen, null if none.
  Future<String?> adoptAccountLocale(String code) async {
    final chosen = (await SharedPreferences.getInstance()).getString(_prefsKey);
    if (chosen == null && _supported(code)) await setLocale(Locale(code));
    return chosen;
  }

  void cycleLanguage() {
    final index =
        _locales.indexWhere((l) => l.languageCode == state.languageCode);
    setLocale(_locales[(index + 1) % _locales.length]);
  }
}
