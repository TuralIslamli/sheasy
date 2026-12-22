import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' show MeResponse;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/appointment_form_sheet.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/profile/presentation/profile_edit_screen.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';
import 'appointment_form_test.dart' show api, pumpForm, sent, tap;

/// QA (Idrak): edge cases of PR #202.
void main() {
  setUpAll(initBakuTime);

  const nameError = 'Ad 2–60 simvoldan ibarət olmalıdır';
  const generic = 'Xəta baş verdi. Yenidən cəhd edin';

  Future<void> newClient(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField).first, query);
    await settle(tester, 6);
    await tap(tester, find.text('Yeni müştəri: «$query»'));
  }

  (int, Object) invalid(List<(String, String)> fields) => (
        400,
        {
          ...err('VALIDATION_ERROR'),
          'details': {
            'fields': [
              for (final (f, c) in fields) {'field': f, 'code': c}
            ]
          }
        }
      );

  for (final (what, name) in [
    ('1 character', 'A'),
    ('61 characters', 'a' * 61),
    ('spaces only', '     '),
  ]) {
    testWidgets('new client name of $what: error under the name, nothing sent',
        (tester) async {
      final fake = api();
      await pumpForm(tester, fake);
      await newClient(tester, 'Aysel');
      await tester.enterText(find.byType(TextField).first, name);
      await tap(tester, find.text('Manikür'));
      await tap(tester, find.text('Saxla'));
      expect(find.text(nameError), findsOneWidget);
      expect(find.text(generic), findsNothing);
      expect(sent(fake, 'POST'), isEmpty);
      await drain(tester);
    });
  }

  testWidgets('server errors for phone and price are shown at those fields',
      (tester) async {
    await pumpForm(
        tester,
        api(
            saveReply: invalid(
                [('client.phoneNumber', 'pattern'), ('priceAmount', 'max')])));
    await newClient(tester, 'Aysel');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Bu nömrəni yadda saxlamaq olmur. Yoxlayıb yenidən cəhd edin'),
        findsOneWidget);
    expect(find.text('0 – 10 000 ₼'), findsOneWidget);
    expect(find.text(generic), findsNothing);
    await drain(tester);
  });

  testWidgets('a known and an unknown field together: both the field text and '
      'the general line', (tester) async {
    await pumpForm(tester,
        api(saveReply: invalid([('client.name', 'format'), ('somethingNew', 'x')])));
    await newClient(tester, 'Aysel');
    await tap(tester, find.text('Manikür'));
    await tap(tester, find.text('Saxla'));
    expect(find.text('Adda görünməyən simvol var. Silib yenidən yazın'), findsOneWidget);
    expect(find.text(generic), findsOneWidget);
    await drain(tester);
  });

  test('fieldErrors: odd entries are skipped, other codes give nothing', () {
    Map<String, String> of(String code, Map<String, dynamic>? details) =>
        ApiError(code, status: 400, details: details).fieldErrors;
    expect(of('VALIDATION_ERROR', null), isEmpty);
    expect(
        of('VALIDATION_ERROR', {
          'fields': [
            'x',
            {'code': 'min'},
            {'field': 'name', 'code': 'too_short'}
          ]
        }),
        {'name': 'too_short'});
    expect(
        of('INTERNAL_ERROR', {
          'fields': [
            {'field': 'name', 'code': 'x'}
          ]
        }),
        isEmpty);
  });

  testWidgets('a very long emoji search is cut to 60 units, no broken emoji',
      (tester) async {
    final fake = api();
    await pumpForm(tester, fake);
    await tester.enterText(find.byType(TextField).first, 'a${'🌸' * 200}');
    await settle(tester, 6);
    final query = fake.requests
        .lastWhere((r) => r.path == '/v1/clients')
        .uri
        .queryParameters['query'];
    expect(query, 'a${'🌸' * 29}');
    expect(tester.takeException(), isNull);
    await drain(tester);
  });

  testWidgets('a name that starts with a flag does not break the initials',
      (tester) async {
    await tester.pumpWidget(MaterialApp(home: Text(initialsOf('🇦🇿 Leyla'))));
    expect(tester.takeException(), isNull);
    expect(initialsOf('🇦🇿 Leyla'), endsWith('L'));
  });

  testWidgets('swipe down and a tap outside do not lose the typed data',
      (tester) async {
    await pumpForm(tester, api());
    await tap(tester, find.text('Manikür'));
    await tester.fling(find.text('Yeni qeyd'), const Offset(0, 700), 3000);
    await settle(tester, 8);
    expect(find.byType(AppointmentFormSheet), findsOneWidget);

    await tester.tapAt(const Offset(195, 5));
    await settle(tester, 6);
    expect(find.text('Dəyişikliklər saxlanılmasın?'), findsOneWidget);
    await tap(tester, find.text('Geri'));
    expect(find.byType(AppointmentFormSheet), findsOneWidget);
    await drain(tester);
  });

  testWidgets('profile edit shows no form until /v1/me arrives', (tester) async {
    final me = Completer<MeResponse>();
    final fake = FakeBackend((o) async => (404, err('NOT_FOUND')));
    await pumpAuth(tester, fake,
        home: const ProfileEditScreen(),
        overrides: [meProvider.overrideWith((ref) => me.future)]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Saxla'), findsNothing);

    me.complete(onboardedMe);
    await settle(tester, 6);
    expect(tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        'Əli M.');
    await drain(tester);
  });
}
