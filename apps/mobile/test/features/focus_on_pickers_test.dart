import 'package:flutter/material.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';

import '../core/widgets/unsaved_close.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'schedule/schedule_harness.dart';
import 'services/services_screen_test.dart' as services;

/// TECH-84 B: opening a date / time / list choice takes the focus off the
/// text field, and it does not come back.
bool textFocused() =>
    FocusManager.instance.primaryFocus?.context
        ?.findAncestorWidgetOfExactType<EditableText>() !=
    null;

Future<void> focus(WidgetTester t, Finder field) async {
  await t.ensureVisible(field);
  await t.tap(field);
  await settle(t, 4);
  expect(textFocused(), isTrue);
  expect(t.testTextInput.isVisible, isTrue);
}

void expectNoKeyboard(WidgetTester t) {
  expect(textFocused(), isFalse);
  expect(t.testTextInput.isVisible, isFalse);
}

void main() {
  setUpAll(initBakuTime);

  // The edit form of an existing client: the first field is the price.
  Future<void> priceFocused(WidgetTester t) async {
    await form.pumpForm(t, form.api(), appointment: form.editable());
    await focus(t, find.byType(TextField).first);
  }

  testWidgets('B-1: «Tarix», a day picked', (t) async {
    await priceFocused(t);
    await form.tap(t, find.text('Tarix'));
    expectNoKeyboard(t);
    await form.tap(t,
        find.descendant(of: find.byType(DateRangePicker), matching: find.text('15')));
    expectNoKeyboard(t);
    await drain(t);
  });

  testWidgets('B-1: «Tarix», the sheet closed without a pick', (t) async {
    await priceFocused(t);
    await form.tap(t, find.text('Tarix'));
    await sheetCloseWays.first.$2(t);
    await settle(t, 6);
    expect(find.byType(DateRangePicker), findsNothing);
    expectNoKeyboard(t);
    await drain(t);
  });

  for (final caption in ['Vaxt', 'Müddət']) {
    testWidgets('B-2: «$caption» hides the keyboard', (t) async {
      await priceFocused(t);
      await form.tap(t, find.text(caption));
      expectNoKeyboard(t);
      await drain(t);
    });
  }

  testWidgets('B-4: the contacts list', (t) async {
    await form.pumpForm(t, form.api(), overrides: [
      contactPickerProvider.overrideWithValue(() async => null as Contact?),
    ]);
    await focus(t, find.byType(TextField).first);
    await form.tap(t, find.text('Kontaktlardan seç'));
    expectNoKeyboard(t);
    await drain(t);
  });

  testWidgets('B-3: day off sheet, a date tap', (t) async {
    await pumpSchedule(t, ScheduleApi());
    await t.ensureVisible(find.text('İstirahət günü əlavə et'));
    await tapText(t, 'İstirahət günü əlavə et');
    await focus(t, find.byType(TextField));
    await t.tap(gridDay(15));
    await settle(t, 6);
    expectNoKeyboard(t);
    await drain(t);
  });

  testWidgets('B-4: service sheet, «Başqa…» duration', (t) async {
    await services.pumpServices(
        t, services.ServicesApi([services.svc('s1', 'Manikür', 60, '30.00')]));
    await services.tapText(t, 'Manikür');
    await focus(t, find.byType(TextField).first);
    await form.tap(t, find.text('Başqa…'));
    expectNoKeyboard(t);
    await drain(t);
  });
}
