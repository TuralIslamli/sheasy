import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/features/services/presentation/service_edit_sheet.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
import 'package:sheasy/features/services/presentation/widgets/duration_picker.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../../core/widgets/unsaved_close.dart';
import '../../core/widgets/visual_check.dart';
import '../auth/auth_harness.dart';

const _nb = ' ';

Map<String, Object> svc(String id, String name, int minutes, String price,
        {bool visible = true}) =>
    {
      'id': id,
      'name': name,
      'durationMinutes': minutes,
      'priceAmount': price,
      'currency': 'AZN',
      'isActive': true,
      'publicVisible': visible,
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };

/// In-memory `/v1/services`; [taken] names answer `409 SERVICE_NAME_EXISTS`.
class ServicesApi {
  ServicesApi(this.items, {this.taken = const {}});

  final List<Map<String, Object>> items;
  final Set<String> taken;
  late final fake = FakeBackend((o) async {
    final id = o.path.split('/').last;
    switch (o.method) {
      case 'GET':
        return (200, {'items': items});
      case 'POST':
        final b = Map<String, Object>.from(o.data as Map);
        if (taken.contains(b['name'])) return (409, err('SERVICE_NAME_EXISTS'));
        final s = svc('new-${items.length}', b['name']! as String,
            b['durationMinutes']! as int, b['priceAmount']! as String,
            visible: b['publicVisible']! as bool);
        items.add(s);
        return (201, s);
      case 'PATCH':
        final s = items.firstWhere((x) => x['id'] == id)
          ..addAll(Map<String, Object>.from(o.data as Map));
        return (200, s);
      case 'DELETE':
        items.removeWhere((x) => x['id'] == id);
        return (204, <String, Object>{});
    }
    return (404, err('NOT_FOUND'));
  });

  List<Object?> bodies(String method) =>
      [for (final r in fake.requests) if (r.method == method) r.data];
}

Future<void> pumpServices(WidgetTester tester, ServicesApi api,
    {bool dark = true}) async {
  await pumpAuth(tester, api.fake,
      home: const ServicesScreen(), dark: dark, size: const Size(390, 1000));
}

Future<void> tapText(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await settle(tester, 6);
}

bool saveEnabled(WidgetTester t) =>
    t.widget<FilledButton>(find.widgetWithText(FilledButton, 'Saxla')).onPressed != null;

Future<void> fill(WidgetTester tester, {String? name, String? price}) async {
  if (name != null) await tester.enterText(find.byType(TextField).at(0), name);
  if (price != null) await tester.enterText(find.byType(TextField).at(1), price);
  await settle(tester, 2);
}

String priceText(WidgetTester t) =>
    t.widget<TextField>(find.byType(TextField).at(1)).controller!.text;

void main() {
  group('formatting', () {
    test('money: D-23 grouping, comma decimals, no «.00»', () {
      expect(formatMoney('30.00'), '30$_nb₼');
      expect(formatMoney('30.50'), '30,50$_nb₼');
      expect(formatMoney('6290.00'), '6${_nb}290$_nb₼');
    });

    test('parseMoneyInput: ≤ 2 decimals, 0–10000, comma or dot', () {
      expect(parseMoneyInput('45'), '45.00');
      expect(parseMoneyInput('10,5'), '10.50');
      expect(parseMoneyInput('0'), '0.00');
      expect(parseMoneyInput('10000'), '10000.00');
      expect(parseMoneyInput('10000,01'), isNull);
      expect(parseMoneyInput('10001'), isNull);
      expect(parseMoneyInput(''), isNull);
      expect(parseMoneyInput('1,234'), isNull);
    });
  });

  testWidgets('loading skeleton, then the list', (tester) async {
    final gate = Completer<(int, Object)>();
    final fake = FakeBackend((o) => gate.future);
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    expect(
        find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Yüklənir'),
        findsOneWidget);
    gate.complete((200, {'items': <Object>[]}));
    await settle(tester);
    expect(find.text('Hələ xidmət yoxdur'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('empty state: hint and «İlk xidməti əlavə edin» opens the sheet',
      (tester) async {
    await pumpServices(tester, ServicesApi([]));
    expect(find.text('Hələ xidmət yoxdur'), findsOneWidget);
    expect(find.text('Müştərilər online qeyddə bu siyahıdan seçəcək.'), findsOneWidget);
    await tapText(tester, 'İlk xidməti əlavə edin');
    expect(find.text('Yeni xidmət'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('error state: «Yenidən cəhd et» reloads', (tester) async {
    var calls = 0;
    final fake = FakeBackend((o) async =>
        ++calls == 1 ? (500, err('INTERNAL')) : (200, {'items': [svc('a', 'Manikür', 45, '30.00')]}));
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    await tapText(tester, 'Yenidən cəhd et');
    expect(find.text('Manikür'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('offline list error → err_network', (tester) async {
    final fake = FakeBackend((o) async =>
        throw DioException.connectionError(requestOptions: o, reason: 'offline'));
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    expect(find.text(lookupAppLocalizations(const Locale('az')).err_network),
        findsOneWidget);
    await drain(tester);
  });

  testWidgets('TECH-80: price without a name says why «Saxla» is off',
      (tester) async {
    const why = 'Ad daxil edin';
    await pumpServices(tester, ServicesApi([svc('a', 'Manikür', 45, '30.00')]));
    await tester.tap(find.byIcon(LucideIcons.plus).first);
    await settle(tester, 6);
    expect(find.text(why), findsNothing);
    await fill(tester, price: '30');
    expect(find.text(why), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    await fill(tester, name: '   ');
    expect(find.text(why), findsOneWidget);
    await fill(tester, name: 'Masaj');
    expect(find.text(why), findsNothing);
    await drain(tester);
  });

  testWidgets('TECH-80: an erased name in the edit form is explained',
      (tester) async {
    await pumpServices(tester, ServicesApi([svc('a', 'Manikür', 45, '30.00')]));
    await tapText(tester, 'Manikür');
    await fill(tester, name: '');
    expect(find.text('Ad daxil edin'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    await drain(tester);
  });

  testWidgets('a non-409 save error is shown above «Saxla»; the sheet stays',
      (tester) async {
    final fake = FakeBackend((o) async => o.method == 'GET'
        ? (200, {'items': <Object>[]})
        : (500, err('INTERNAL')));
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Masaj', price: '30');
    await tapText(tester, 'Saxla');
    final error = find.text('Xəta baş verdi. Yenidən cəhd edin');
    expect(error, findsOneWidget);
    expect(tester.getBottomLeft(error).dy,
        lessThan(tester.getTopLeft(find.text('Saxla')).dy));
    expect(find.text('Yeni xidmət'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    await drain(tester);
  });

  testWidgets('VALIDATION_ERROR whose `fields` is not a list → the general '
      'error, «Saxla» works again (Leyla, PR #202)', (tester) async {
    final fake = FakeBackend((o) async => o.method == 'GET'
        ? (200, {'items': <Object>[]})
        : (
            400,
            {
              ...err('VALIDATION_ERROR'),
              'details': {
                'fields': {'field': 'name', 'code': 'format'}
              }
            }
          ));
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Masaj', price: '30');
    await tapText(tester, 'Saxla');
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsOneWidget);
    expect(saveEnabled(tester), isTrue);
    await tapText(tester, 'Saxla');
    expect(fake.requests.where((r) => r.method == 'POST'), hasLength(2));
    await drain(tester);
  });

  testWidgets('AC1: «Pedikür», 60, 45 is saved and shown as 1 saat · 45 ₼',
      (tester) async {
    final api = ServicesApi([]);
    await pumpServices(tester, api);
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Pedikür', price: '45');
    await tapText(tester, 'Saxla');
    expect(api.bodies('POST'), [
      {'name': 'Pedikür', 'durationMinutes': 60, 'priceAmount': '45.00', 'publicVisible': true}
    ]);
    expect(find.text('Pedikür'), findsOneWidget);
    expect(find.text('1 saat · 45$_nb₼'), findsOneWidget);
    expect(find.text('Yeni xidmət'), findsNothing);
    await drain(tester);
  });

  testWidgets('AC2: price input stops at 2 decimals', (tester) async {
    await pumpServices(tester, ServicesApi([]));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, price: '10,555');
    expect(priceText(tester), '10,55');
    await fill(tester, price: '12.3456');
    expect(priceText(tester), '12.34');
    await drain(tester);
  });

  testWidgets('price above 10 000 keeps «Saxla» disabled', (tester) async {
    await pumpServices(tester, ServicesApi([]));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Masaj', price: '10000,5');
    expect(saveEnabled(tester), isFalse);
    await fill(tester, price: '10000');
    expect(saveEnabled(tester), isTrue);
    await drain(tester);
  });

  testWidgets('AC3: duplicate name → err_service_exists under the name',
      (tester) async {
    final api = ServicesApi([svc('a', 'Manikür', 45, '30.00')], taken: {'Manikür 2'});
    await pumpServices(tester, api);
    await tapText(tester, 'Xidmət əlavə et');
    await fill(tester, name: 'Manikür 2', price: '30');
    await tapText(tester, 'Saxla');
    expect(find.text('Bu adda xidmət artıq var'), findsOneWidget);
    expect(saveEnabled(tester), isFalse);
    // Editing the name clears the error.
    await fill(tester, name: 'Manikür 3');
    expect(find.text('Bu adda xidmət artıq var'), findsNothing);
    expect(saveEnabled(tester), isTrue);
    await drain(tester);
  });

  testWidgets('AC4/AC31: hidden (publicVisible=false) service shows «Gizli»', (tester) async {
    await pumpServices(
        tester,
        ServicesApi([
          svc('a', 'Manikür', 45, '30.00'),
          svc('b', 'Gel-lak', 60, '40.50', visible: false),
        ]));
    expect(find.text('Gizli'), findsOneWidget);
    expect(find.text('45 dəq · 30$_nb₼'), findsOneWidget);
    expect(find.text('1 saat · 40,50$_nb₼'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Gel-lak, .*, Gizli$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp(r'^Manikür, .*₼$')), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC5: 60 services exist, the add button works for the 61st (D-45)',
      (tester) async {
    final api = ServicesApi([for (var i = 0; i < 60; i++) svc('s$i', 'Xidmət $i', 30, '10.00')]);
    await pumpServices(tester, api);
    final add = find.ancestor(
        of: find.text('Xidmət əlavə et'), matching: find.bySubtype<FilledButton>());
    await tester.ensureVisible(add);
    expect(tester.widget<FilledButton>(add).onPressed, isNotNull);
    await tapText(tester, 'Xidmət əlavə et');
    await fill(tester, name: 'Altmış birinci', price: '5');
    await tapText(tester, 'Saxla');
    expect(api.items, hasLength(61));
    expect(api.bodies('POST'), hasLength(1));
    await drain(tester);
  });

  testWidgets('AC6: delete asks for confirmation; «Geri» keeps, «Sil» removes',
      (tester) async {
    final api = ServicesApi([svc('a', 'Manikür', 45, '30.00')]);
    await pumpServices(tester, api);
    await tapText(tester, 'Manikür');
    await tapText(tester, 'Sil');
    expect(find.text('Xidmət silinsin?'), findsOneWidget);
    expect(find.text('Mövcud qeydlər dəyişməyəcək.'), findsOneWidget);
    expectConfirmDialog(tester);

    await tapText(tester, 'Geri');
    expect(api.bodies('DELETE'), isEmpty);
    expect(find.text('Xidmət silinsin?'), findsNothing);

    await tapText(tester, 'Sil');
    await tester.tap(find.descendant(of: find.byType(Dialog), matching: find.text('Sil')));
    await settle(tester, 10);
    expect(api.bodies('DELETE'), hasLength(1));
    expect(api.items, isEmpty);
    expect(find.text('Hələ xidmət yoxdur'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('edit sends only the changed field; «Online qeyddə göstər» off',
      (tester) async {
    final api = ServicesApi([svc('a', 'Manikür', 45, '30.00')]);
    await pumpServices(tester, api);
    await tapText(tester, 'Manikür');
    expect(priceText(tester), '30');
    await tapText(tester, 'Online qeyddə göstər');
    await tapText(tester, 'Saxla');
    expect(api.bodies('PATCH'), [
      {'publicVisible': false}
    ]);
    expect(find.text('Gizli'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('AC32: turning «Online qeyddə göstər» on sends only publicVisible',
      (tester) async {
    final api = ServicesApi([svc('a', 'Manikür', 45, '30.00', visible: false)]);
    await pumpServices(tester, api);
    expect(find.text('Gizli'), findsOneWidget);
    await tapText(tester, 'Manikür');
    expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isFalse);
    // AC34
    expect(find.text('Söndürsəniz, müştərilər onu görməyəcək. Qeyd formasında qalır.'),
        findsOneWidget);
    await tapText(tester, 'Online qeyddə göstər');
    await tapText(tester, 'Saxla');
    expect(api.bodies('PATCH'), [
      {'publicVisible': true}
    ]);
    expect(find.text('Gizli'), findsNothing);
    await drain(tester);
  });

  testWidgets('«Başqa…» opens the wheel (15–480, step 5)', (tester) async {
    final api = ServicesApi([]);
    await pumpServices(tester, api);
    await tapText(tester, 'İlk xidməti əlavə edin');
    expect(find.byType(DurationPicker), findsNothing);
    await tapText(tester, 'Başqa…');
    expect(find.byType(DurationPicker), findsOneWidget);
    expect(DurationPicker.values.first, 15);
    expect(DurationPicker.values.last, 480);
    expect(DurationPicker.values.every((m) => m % 5 == 0), isTrue);

    await tester.drag(find.byType(CupertinoPicker), const Offset(0, -120));
    await settle(tester, 15);
    await fill(tester, name: 'Uzun', price: '1');
    await tapText(tester, 'Saxla');
    // 60 min + 3 wheel items of 5 min.
    expect((api.bodies('POST').single! as Map)['durationMinutes'], 75);
    await drain(tester);
  });

  testWidgets('light theme renders the list', (tester) async {
    await pumpServices(
        tester, ServicesApi([svc('a', 'Manikür', 45, '30.00', visible: false)]),
        dark: false);
    expect(find.text('Gizli'), findsOneWidget);
    await drain(tester);
  });

  testWidgets('name stops at 60 characters (rule 1)', (tester) async {
    await pumpServices(tester, ServicesApi([]));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'a' * 61);
    expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
        'a' * 60);
    await drain(tester);
  });

  testWidgets('TECH-73 B-1: 13 family emoji → 12 whole ones are saved',
      (tester) async {
    final api = ServicesApi([]);
    await pumpServices(tester, api);
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: '👩‍👩‍👧' * 13, price: '30');
    await tapText(tester, 'Saxla');
    expect((api.bodies('POST').single! as Map)['name'], '👩‍👩‍👧' * 12);
    await drain(tester);
  });

  testWidgets('TECH-73 B-3: the server refuses the name → err_service_name',
      (tester) async {
    final api = ServicesApi([]);
    await pumpServices(tester, api);
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Masaj', price: '30');
    api.fake.write = Completer()
      ..complete((
        400,
        {
          ...err('VALIDATION_ERROR'),
          'details': {
            'fields': [
              {'field': 'name', 'code': 'too_long'}
            ]
          }
        }
      ));
    await tapText(tester, 'Saxla');
    expect(
        find.text('Ad 1–60 simvoldan ibarət olmalıdır. '
            'Bir emoji bir neçə simvol sayıla bilər'),
        findsOneWidget);
    expect(find.textContaining('görünməyən simvol'), findsNothing);
    await drain(tester);
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('TECH-73 L-1: 320 pt, text ×2, $lang: err_service_name fits',
        (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final l = lookupAppLocalizations(Locale(lang));
      final api = ServicesApi([]);
      await pumpAuth(tester, api.fake,
          home: Scaffold(
              body: Builder(
                  builder: (context) => TextButton(
                      onPressed: () => showServiceEditSheet(context),
                      child: const Text('open')))),
          locale: Locale(lang),
          size: const Size(320, 568));
      await tapText(tester, 'open');
      await fill(tester, name: 'Masaj', price: '30');
      api.fake.write = Completer()
        ..complete((
          400,
          {
            ...err('VALIDATION_ERROR'),
            'details': {
              'fields': [
                {'field': 'name', 'code': 'too_long'}
              ]
            }
          }
        ));
      await tapText(tester, l.save);
      expect(find.text(l.err_service_name), findsOneWidget);
      expect(tester.takeException(), isNull);
      await drain(tester);
    });
  }

  testWidgets('audit №15: name without a price → «Qiymət daxil edin» says why '
      '«Saxla» is off', (tester) async {
    await pumpServices(tester, ServicesApi([]));
    await tapText(tester, 'İlk xidməti əlavə edin');
    expect(find.text('Qiymət daxil edin'), findsNothing); // nothing typed yet
    await fill(tester, name: 'Masaj');
    expect(saveEnabled(tester), isFalse);
    expect(find.text('Qiymət daxil edin'), findsOneWidget);
    await fill(tester, price: '30');
    expect(find.text('Qiymət daxil edin'), findsNothing);
    expect(saveEnabled(tester), isTrue);
    await drain(tester);
  });

  testWidgets('VALIDATION_ERROR priceAmount → shown at the price, no generic '
      'error', (tester) async {
    final fake = FakeBackend((o) async => o.method == 'GET'
        ? (200, {'items': <Object>[]})
        : (
            400,
            {
              ...err('VALIDATION_ERROR'),
              'details': {
                'fields': [
                  {'field': 'priceAmount', 'code': 'max'}
                ]
              }
            }
          ));
    await pumpAuth(tester, fake,
        home: const ServicesScreen(), size: const Size(390, 1000));
    await tapText(tester, 'İlk xidməti əlavə edin');
    await fill(tester, name: 'Masaj', price: '30');
    await tapText(tester, 'Saxla');
    expect(find.text('Xəta baş verdi. Yenidən cəhd edin'), findsNothing);
    // The price help turns into the error line (icon + text) under the field.
    expect(
        find.ancestor(
            of: find.text('0 – 10 000 ₼'),
            matching: find.widgetWithIcon(Row, LucideIcons.circleAlert)),
        findsOneWidget);
    await drain(tester);
  });

  group('criterion 5: the service sheet asks before losing changes', () {
    for (final (how, close) in sheetCloseWays) {
      testWidgets('changed + $how → the dialog; «Geri» keeps the input, '
          '«Saxlama» closes', (tester) async {
        final api = ServicesApi([]);
        await pumpServices(tester, api);
        await tapText(tester, 'İlk xidməti əlavə edin');
        await fill(tester, name: 'Masaj');
        await close(tester);
        await settle(tester, 6);
        expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
        await tapText(tester, 'Geri');
        expect(find.text('Masaj'), findsOneWidget);

        await close(tester);
        await settle(tester, 6);
        await tapText(tester, 'Saxlama');
        expect(find.text('Yeni xidmət'), findsNothing);
        expect(api.bodies('POST'), isEmpty);
        await drain(tester);
      });
    }

    testWidgets('an edited price + ✕ asks too', (tester) async {
      await pumpServices(tester, ServicesApi([svc('a', 'Manikür', 45, '30.00')]));
      await tapText(tester, 'Manikür');
      await fill(tester, price: '35');
      await sheetCloseWays.first.$2(tester);
      await settle(tester, 6);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('a changed «visible to clients» switch + ✕ asks too',
        (tester) async {
      await pumpServices(tester, ServicesApi([svc('a', 'Manikür', 45, '30.00')]));
      await tapText(tester, 'Manikür');
      await tester.tap(find.byType(Switch));
      await settle(tester, 2);
      await sheetCloseWays.first.$2(tester);
      await settle(tester, 6);
      expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('changed + a swipe down → stays open with the input',
        (tester) async {
      await pumpServices(tester, ServicesApi([]));
      await tapText(tester, 'İlk xidməti əlavə edin');
      await fill(tester, name: 'Masaj');
      await swipeDown(tester, find.text('Yeni xidmət'));
      await settle(tester, 6);
      expect(find.text('Masaj'), findsOneWidget);
      await drain(tester);
    });

    testWidgets('unchanged, new or saved: ✕, a tap outside and Back close at '
        'once', (tester) async {
      await pumpServices(tester, ServicesApi([svc('a', 'Manikür', 45, '30.00')]));
      for (final open in ['Xidmət əlavə et', 'Manikür']) {
        for (final (how, close) in sheetCloseWays) {
          await tapText(tester, open);
          await close(tester);
          await settle(tester, 6);
          expect(find.text('Dəyişikliklər saxlanılmasın?'), findsNothing,
              reason: '$open, $how');
          expect(find.byType(BottomSheet), findsNothing, reason: '$open, $how');
        }
      }
      await drain(tester);
    });
  });
}
