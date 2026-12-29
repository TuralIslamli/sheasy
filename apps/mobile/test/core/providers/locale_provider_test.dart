import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Audit №8: the language survives a restart.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<ProviderContainer> start(Map<String, Object> prefs) async {
    SharedPreferences.setMockInitialValues(prefs);
    final c = ProviderContainer();
    addTearDown(c.dispose);
    c.read(localeProvider);
    await Future<void>.delayed(Duration.zero); // the saved value loads
    return c;
  }

  test('no saved language → AZ', () async {
    final c = await start({});
    expect(c.read(localeProvider).languageCode, 'az');
  });

  test('RU chosen in Settings stays RU after a restart', () async {
    final first = await start({});
    await first.read(localeProvider.notifier).setLocale(const Locale('ru'));
    final saved = (await SharedPreferences.getInstance()).getString('sheasy_locale');
    expect(saved, 'ru');

    final restarted = await start({'sheasy_locale': saved!});
    expect(restarted.read(localeProvider).languageCode, 'ru');
  });

  test('nothing saved on this phone → the account locale from /v1/me', () async {
    final c = await start({});
    await c.read(localeProvider.notifier).adoptAccountLocale('ru');
    expect(c.read(localeProvider).languageCode, 'ru');
    // Remembered for the next start, but not as a choice.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('sheasy_locale'), isNull);
    final saved = prefs.getString('sheasy_account_locale');
    final restarted = await start({'sheasy_account_locale': saved!});
    expect(restarted.read(localeProvider).languageCode, 'ru');
  });

  test('a stored code outside the list counts as not chosen', () async {
    final c = await start({'sheasy_locale': 'tr', 'sheasy_account_locale': 'ru'});
    expect(c.read(localeProvider).languageCode, 'ru');
    expect(await c.read(localeProvider.notifier).adoptAccountLocale('en'), isNull);
    expect(c.read(localeProvider).languageCode, 'en');
  });

  test('a language chosen on this phone wins over /v1/me; unknown codes are '
      'ignored', () async {
    final c = await start({'sheasy_locale': 'en'});
    await c.read(localeProvider.notifier).adoptAccountLocale('ru');
    expect(c.read(localeProvider).languageCode, 'en');

    final fresh = await start({});
    await fresh.read(localeProvider.notifier).adoptAccountLocale('tr');
    expect(fresh.read(localeProvider).languageCode, 'az');
  });
}
