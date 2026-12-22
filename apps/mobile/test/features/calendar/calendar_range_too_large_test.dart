import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';

import '../../core/api/fake_backend.dart';
import 'appointments_harness.dart';

/// The list endpoint always answers with [error]; days-off stay empty.
class _FailingListApi extends AppointmentsApi {
  _FailingListApi(this.status, this.error) : super(const []);
  final int status;
  final Map<String, Object?> error;

  late final _fake = FakeBackend((o) async {
    if (o.uri.path == '/v1/me/days-off') return (200, {'items': <Object>[]});
    return (status, error);
  });

  @override
  FakeBackend get fake => _fake;
}

void main() {
  setUpAll(initBakuTime);
  final clock = DateTime(2026, 4, 23, 10);

  Map<String, Object?> validation(String code) => {
        ...err('VALIDATION_ERROR'),
        'details': {
          'fields': [
            {'field': 'to', 'code': code},
          ],
        },
      };

  const texts = {
    'az': ('Bu dövrdə göstərmək üçün çox qeyd var. Bizə yazın, kömək edək.', 'Yüklənmədi'),
    'ru': ('В этом периоде слишком много записей для показа. Напишите нам — поможем.', 'Не удалось загрузить'),
    'en': ("Too many appointments to show for this period. Contact us and we'll help.", "Couldn't load"),
  };

  for (final MapEntry(key: locale, value: (rangeText, genericTitle)) in texts.entries) {
    testWidgets('TECH-44 [$locale] 400 range_too_large → err_range_too_large title',
        (tester) async {
      await pumpScreen(tester,
          api: _FailingListApi(400, validation('range_too_large')),
          home: CalendarScreen(clock: clock),
          locale: Locale(locale));
      expect(find.text(rangeText), findsOneWidget);
      expect(find.text(genericTitle), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('TECH-44 [$locale] other VALIDATION_ERROR keeps cal_error_title',
        (tester) async {
      await pumpScreen(tester,
          api: _FailingListApi(400, validation('max')),
          home: CalendarScreen(clock: clock),
          locale: Locale(locale));
      expect(find.text(genericTitle), findsOneWidget);
      expect(find.text(rangeText), findsNothing);
    });
  }

  testWidgets('TECH-44 500 keeps cal_error_title', (tester) async {
    await pumpScreen(tester,
        api: _FailingListApi(500, err('INTERNAL_ERROR')),
        home: CalendarScreen(clock: clock));
    expect(find.text('Yüklənmədi'), findsOneWidget);
  });

  testWidgets('TECH-44 AZ range text fits on a small phone (320 px)',
      (tester) async {
    await pumpScreen(tester,
        api: _FailingListApi(400, validation('range_too_large')),
        home: CalendarScreen(clock: clock),
        size: const Size(320, 640));
    expect(find.text(texts['az']!.$1), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
