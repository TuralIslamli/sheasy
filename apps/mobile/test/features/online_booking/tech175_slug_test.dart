// TECH-175 item 2 (a pasted link) and item 5 (the changes are used up).
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/online_booking/domain/slug_input.dart';
import 'package:sheasy/features/online_booking/presentation/widgets/slug_edit_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'online_booking_harness.dart';

final _az = lookupAppLocalizations(const Locale('az'));

late List<String> _checked;

/// The sheet of the link «gunel-m»; [after] is `Retry-After` of the refusal.
Future<FakeBackend> _open(WidgetTester t,
    {String lang = 'az', int putStatus = 200, int? after}) async {
  _checked = [];
  final base = bookingBackend(meInitial: readyMe, slugPutStatus: putStatus);
  final fake = FakeBackend((o) async {
    if (o.path.endsWith('slug-availability')) {
      _checked.add(o.uri.queryParameters['slug']!);
    }
    return base.handler(o);
  });
  if (after != null) fake.headers['retry-after'] = '$after';
  await pumpAuth(t, fake,
      locale: Locale(lang),
      home: Builder(
          builder: (c) => Scaffold(
              body: TextButton(
                  onPressed: () => showSlugEditSheet(c,
                      currentSlug: 'gunel-m',
                      publicUrl: 'http://172.20.10.3:3000/gunel-m'),
                  child: const Text('open')))));
  await t.tap(find.text('open'));
  await settle(t);
  return fake;
}

TextEditingController _ctrl(WidgetTester t) =>
    t.widget<TextField>(find.byType(TextField)).controller!;

Future<void> _type(WidgetTester t, String v) async {
  await t.enterText(find.byType(TextField), v);
  await t.pump(const Duration(seconds: 1));
  await settle(t, 3);
}

bool _canSave(WidgetTester t) =>
    t.widget<FilledButton>(find.byType(FilledButton)).onPressed != null;

void main() {
  test('175-AC5 the table of links', () {
    for (final (typed, shown) in [
      ('https://sheasy.az/gunel-m', 'gunel-m'),
      ('http://www.sheasy.az/gunel-m/', 'gunel-m'),
      ('www.sheasy.az/gunel-m', 'gunel-m'),
      ('sheasy.az/gunel-m', 'gunel-m'),
      ('HTTPS://Sheasy.AZ/Gunel-M', 'gunel-m'),
      ('https://sheasy.az/ru/gunel-m?x=1#a', 'gunel-m'),
      ('Yazılın: https://sheasy.az/gunel-m\n', 'gunel-m'),
      ('gunel-mhttps://sheasy.az/aynur', 'aynur'),
      ('sheasy.az/günel məmmədova', 'gunel'),
      ('https://sheasy.az/', ''),
      ('http://172.20.10.3:3000/gunel-m', 'gunel-m'),
      ('aynur/nails', 'aynurnails'),
      ('günel məmmədova', 'gunel-memmedova'),
    ]) {
      expect(foldSlugInput(typed, ['sheasy.az', '172.20.10.3:3000']), shown,
          reason: typed);
    }
  });

  testWidgets('175-AC6 a link pasted over the whole text', (t) async {
    await _open(t);
    await t.showKeyboard(find.byType(TextField));
    _ctrl(t).selection = const TextSelection(baseOffset: 0, extentOffset: 7);
    const link = 'https://sheasy.az/aynur-nails';
    t.testTextInput.updateEditingValue(const TextEditingValue(
        text: link, selection: TextSelection.collapsed(offset: link.length)));
    await t.pump(const Duration(seconds: 1));
    expect(_ctrl(t).text, 'aynur-nails');
    expect(_ctrl(t).selection, const TextSelection.collapsed(offset: 11));
    expect(_checked, ['aynur-nails']);
    await drain(t);
  });

  testWidgets('175 item 2: a link pasted into the middle keeps what is after '
      'the cursor', (t) async {
    await _open(t);
    await _type(t, 'gunel');
    const before = 'guhttps://sheasy.az/aynur';
    t.testTextInput.updateEditingValue(const TextEditingValue(
        text: '${before}nel',
        selection: TextSelection.collapsed(offset: before.length)));
    await t.pump(const Duration(seconds: 1));
    expect(_ctrl(t).text, 'aynurnel');
    expect(_ctrl(t).selection, const TextSelection.collapsed(offset: 5));
    await drain(t);
  });

  for (final link in [
    'https://sheasy.az/aynur',
    'http://172.20.10.3:3000/aynur',
  ]) {
    testWidgets('175-AC7 typed letter by letter: $link', (t) async {
      await _open(t);
      await t.enterText(find.byType(TextField), '');
      for (final char in link.split('')) {
        await t.enterText(find.byType(TextField), _ctrl(t).text + char);
      }
      expect(_ctrl(t).text, 'aynur');
      await drain(t);
    });
  }

  testWidgets('175-AC8 the own link pasted: nothing to save', (t) async {
    await _open(t);
    await _type(t, 'https://sheasy.az/gunel-m');
    expect(_ctrl(t).text, 'gunel-m');
    expect(_checked, isEmpty);
    expect(_canSave(t), isFalse);
    await t.tap(find.byTooltip(_az.close));
    await settle(t);
    expect(find.byType(TextField), findsNothing);
    await drain(t);
  });

  Future<void> refused(WidgetTester t) async {
    await _type(t, 'yeni-link');
    await t.tap(find.byType(FilledButton));
    await settle(t);
  }

  // 28.12.2026 12:00 in Baku + 15 days 3 h 40 min.
  final noon = DateTime.parse('2026-12-28T12:00+04:00');
  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('175-AC26 $lang: the date of the next change',
        (t) => withClock(Clock.fixed(noon.toLocal()), () async {
      final l = lookupAppLocalizations(Locale(lang));
      final until = noon.add(const Duration(seconds: 1309200));
      await _open(t, lang: lang, putStatus: 429, after: 1309200);
      await refused(t);
      final shown = t
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data ?? '')
          .singleWhere((s) => s.contains('15:40'));
      expect(shown, l.err_slug_limit_until('${clientDate(l, until)}, 15:40'));
      if (lang == 'az') expect(shown, contains('12 yanvar, 15:40'));
      expect(_canSave(t), isFalse);
      await drain(t);
    }));
  }

  testWidgets('175-AC27 edits keep the date, nothing is checked', (t) async {
    await _open(t, putStatus: 429, after: 1309200);
    await refused(t);
    final line = find.textContaining('tarixindən');
    expect(line, findsOneWidget);
    final sent = _checked.length;
    for (final typed in ['basqa-link', 'gunel-m', 'x']) {
      await _type(t, typed);
      expect(line, findsOneWidget, reason: typed);
      expect(_checked, hasLength(sent));
      expect(find.byIcon(LucideIcons.circleCheck), findsNothing);
      expect(find.text(_az.ob_slug_old_works), findsNothing);
      expect(find.text(_az.err_slug_limit), findsNothing);
      expect(_canSave(t), isFalse);
    }
    await drain(t);
  });

  testWidgets('175-AC28 the moment passed: checked again', (t) async {
    await _open(t, putStatus: 429, after: 60);
    await refused(t);
    expect(find.textContaining('tarixindən'), findsOneWidget);
    await t.pump(const Duration(minutes: 2));
    await _type(t, 'bos-link');
    expect(_checked.last, 'bos-link');
    expect(_canSave(t), isTrue);
    await drain(t);
  });

  testWidgets('175-AC29 no Retry-After: closed until the sheet closes',
      (t) async {
    await _open(t, putStatus: 429);
    await refused(t);
    await _type(t, 'basqa-link');
    expect(find.text(_az.err_slug_limit), findsOneWidget);
    expect(_canSave(t), isFalse);
    await drain(t);
  });

  testWidgets('175-AC30 reopened: no old refusal', (t) async {
    await _open(t, putStatus: 429, after: 1309200);
    await refused(t);
    const storage = FlutterSecureStorage();
    final before = await storage.readAll();
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs.getKeys().toSet();
    await _type(t, 'gunel-m'); // the current link closes without a question
    await t.tap(find.byTooltip(_az.close));
    await settle(t);
    expect(await storage.readAll(), before);
    expect(prefs.getKeys(), keys);
    await t.tap(find.text('open'));
    await settle(t);
    expect(find.textContaining('tarixindən'), findsNothing);
    await drain(t);
  });
}
