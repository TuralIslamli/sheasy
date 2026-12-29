import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Picked in Settings on this phone.
const _chosenKey = 'sheasy_locale';

/// Taken from the account. Apart from the choice, so that it never goes to the
/// server, where it could overwrite the language of another account or phone.
const _accountKey = 'sheasy_account_locale';

final localeProvider =
    StateNotifierProvider<LocaleNotifier, Locale>((ref) => LocaleNotifier());

/// The app language: the one picked in Settings on this phone, else the last
/// account's `locale` from `/v1/me` ([adoptAccountLocale]), else AZ.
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
    final prefs = await SharedPreferences.getInstance();
    final code = _saved(prefs, _chosenKey) ?? _saved(prefs, _accountKey);
    if (mounted && code != null) state = Locale(code);
  }

  static String? _saved(SharedPreferences prefs, String key) {
    final code = prefs.getString(key);
    return code != null && _supported(code) ? code : null;
  }

  static bool _supported(String code) =>
      _locales.any((l) => l.languageCode == code);

  Future<void> setLocale(Locale locale) async {
    state = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chosenKey, locale.languageCode);
  }

  /// `/v1/me.locale`, used only when nothing was picked on this phone, so the
  /// app speaks the language of the emails. Returns the picked one, null if none.
  Future<String?> adoptAccountLocale(String code) async {
    final prefs = await SharedPreferences.getInstance();
    final chosen = _saved(prefs, _chosenKey);
    if (chosen == null && _supported(code)) {
      if (state.languageCode != code) state = Locale(code);
      await prefs.setString(_accountKey, code);
    }
    return chosen;
  }

  void cycleLanguage() {
    final index =
        _locales.indexWhere((l) => l.languageCode == state.languageCode);
    setLocale(_locales[(index + 1) % _locales.length]);
  }
}
