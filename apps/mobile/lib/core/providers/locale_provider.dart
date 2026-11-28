import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final localeProvider =
    StateNotifierProvider<LocaleNotifier, Locale>((ref) => LocaleNotifier());

class LocaleNotifier extends StateNotifier<Locale> {
  static const _locales = [
    Locale('az'),
    Locale('ru'),
    Locale('en'),
  ];

  LocaleNotifier() : super(const Locale('az'));

  void setLocale(Locale locale) => state = locale;

  void cycleLanguage() {
    final index =
        _locales.indexWhere((l) => l.languageCode == state.languageCode);
    state = _locales[(index + 1) % _locales.length];
  }
}
