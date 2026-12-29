import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Codes listed in `ErrorResponse.code` of specs/api.openapi.yaml.
List<String> openApiErrorCodes() {
  final yaml = File('../../specs/api.openapi.yaml').readAsStringSync();
  final block = RegExp(r'Stable machine code\. Full list:([\s\S]*?)\n\s+message:')
      .firstMatch(yaml)!
      .group(1)!;
  return RegExp(r'[A-Z][A-Z_]+').allMatches(block).map((m) => m[0]!).toList();
}

ApiError errorFor(int status, Object? body, {Map<String, List<String>>? headers}) {
  final req = RequestOptions(path: '/v1/x');
  return ApiError.from(DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: req,
      statusCode: status,
      data: body,
      headers: Headers.fromMap(headers ?? {}),
    ),
  ));
}

void main() {
  test('TECH-175: Retry-After of an impossible size is 31 days', () {
    for (final (header, wait) in [
      ('86399', const Duration(seconds: 86399)),
      ('9000000000000', const Duration(days: 31)),
      ('9223372036854775807', const Duration(days: 31)),
    ]) {
      final got = errorFor(429, {'code': 'RATE_LIMITED'}, headers: {
        'retry-after': [header]
      }).retryAfter;
      expect(got, wait, reason: header);
      expect(() => DateTime.now().add(got!), returnsNormally);
    }
  });

  test('TECH-73 A-4, A-5: a refusal from «scheduled» means «not started yet»',
      () {
    String key(Object? details) => errorFor(409, {
          'code': 'INVALID_STATUS_TRANSITION',
          if (details != null) 'details': details,
        }).messageKey;
    expect(key({'from': 'scheduled', 'to': 'completed'}), 'err_appt_not_started');
    expect(key({'from': 'scheduled', 'to': 'no_show'}), 'err_appt_not_started');
    expect(key({'from': 'cancelled', 'to': 'completed'}),
        'err_appt_status_changed');
    expect(key(null), 'err_appt_status_changed');
  });

  test('TECH-73 L-1: the new texts match the spec table', () {
    final texts = [
      for (final lang in ['az', 'ru', 'en'])
        for (final l in [lookupAppLocalizations(Locale(lang))]) ...[
          l.err_appt_not_editable,
          l.err_appt_status_changed,
          l.err_appt_not_started,
          l.err_service_gone,
          l.err_client_gone,
          l.err_service_name,
          l.err_appt_date_range,
        ]
    ];
    expect(texts, [
      'Qeydin statusu dəyişib. Onu redaktə etmək olmaz',
      'Qeydin statusu artıq dəyişib. Yeni statusa baxın',
      'Qeydin vaxtı hələ çatmayıb',
      'Bu xidmət silinib. Başqasını seçin',
      'Bu müştəri silinib. Başqasını seçin',
      'Ad 1–60 simvoldan ibarət olmalıdır. Bir emoji bir neçə simvol sayıla bilər',
      'Tarix bu gündən ən çox 1 il əvvəl və ya sonra ola bilər',
      'Статус записи изменился. Редактировать её нельзя',
      'Статус записи уже изменился. Проверьте новый статус',
      'Время записи ещё не наступило',
      'Эта услуга удалена. Выберите другую',
      'Этот клиент удалён. Выберите другого',
      'Название: от 1 до 60 символов. Один эмодзи может считаться за несколько',
      'Дата может быть не дальше 1 года от сегодня',
      "The appointment's status has changed. It can't be edited",
      "The appointment's status has already changed. Check the new status",
      "The appointment hasn't started yet",
      'This service was deleted. Choose another one',
      'This client was deleted. Choose another one',
      'Name must be 1–60 characters. One emoji can count as several',
      'The date must be within 1 year of today',
    ]);
  });

  test('plural texts show the number: gen-l10n prints «#» as it is', () {
    for (final lang in ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(lang));
      for (final n in [1, 2, 5]) {
        for (final text in [
          l.wh_common_break_days('13:00', '14:00', n),
          l.calendar_day_off_info(n),
          l.err_otp_attempts_left(n),
        ]) {
          expect(text, allOf(contains('$n'), isNot(contains('#'))));
        }
      }
    }
  });

  test('OpenAPI list is read (guards the parser)', () {
    final codes = openApiErrorCodes();
    expect(codes, containsAll(['VALIDATION_ERROR', 'IDEMPOTENCY_CONFLICT']));
    expect(codes.length, greaterThan(40));
  });

  test('every ErrorResponse.code maps to a localized key in az/ru/en', () {
    for (final locale in const ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(locale));
      for (final code in openApiErrorCodes()) {
        final key = apiErrorMessageKey(code);
        final text = apiErrorText(l, key);
        expect(text, isNotEmpty, reason: '$code → $key');
        if (key != 'error_generic') {
          expect(text, isNot(l.error_generic),
              reason: '$code → $key falls back to error_generic in $locale');
        }
      }
    }
  });

  test('every mapped code exists in OpenAPI (no typos)', () {
    final codes = openApiErrorCodes().toSet()..add(ApiError.network);
    expect(codes, containsAll(apiErrorMessageKeys.keys));
  });

  test('RATE_LIMITED → err_rate_limited; web-only codes → error_generic', () {
    expect(apiErrorMessageKey('RATE_LIMITED'), 'err_rate_limited');
    expect(apiErrorMessageKey('BOOKING_LIMIT_REACHED'), 'error_generic');
    expect(apiErrorMessageKey('CAPTCHA_INVALID'), 'error_generic');
    expect(apiErrorMessageKey('SOMETHING_NEW'), 'error_generic');
  });

  test('ApiError.from reads code, details and Retry-After', () {
    final e = errorFor(429, {
      'code': 'RATE_LIMITED',
      'message': 'x',
      'traceId': 't',
      'details': {'a': 1},
    }, headers: {
      'retry-after': ['30'],
    });
    expect(e.code, 'RATE_LIMITED');
    expect(e.status, 429);
    expect(e.details, {'a': 1});
    expect(e.retryAfter, const Duration(seconds: 30));
    expect(e.messageKey, 'err_rate_limited');
  });

  test('TECH-44 limits map to their texts in az/ru/en', () {
    final limit = errorFor(422, {'code': 'APPOINTMENT_LIMIT'});
    final range = errorFor(400, {
      'code': 'VALIDATION_ERROR',
      'details': {
        'fields': [
          {'field': 'to', 'code': 'range_too_large'},
        ],
      },
    });
    expect(limit.messageKey, 'err_appointment_limit');
    expect(range.messageKey, 'err_range_too_large');
    expect(errorFor(400, {'code': 'VALIDATION_ERROR'}).messageKey,
        'error_generic');
    for (final locale in const ['az', 'ru', 'en']) {
      final l = lookupAppLocalizations(Locale(locale));
      expect(apiErrorText(l, limit.messageKey), l.err_appointment_limit);
      expect(apiErrorText(l, range.messageKey), l.err_range_too_large);
    }
  });

  test('non-JSON body → UNKNOWN → error_generic', () {
    final e = errorFor(502, '<html>bad gateway</html>');
    expect(e.code, ApiError.unknown);
    expect(e.messageKey, 'error_generic');
  });

  test('no response → offline', () {
    final e = ApiError.from(DioException(
      requestOptions: RequestOptions(path: '/v1/me'),
      type: DioExceptionType.connectionError,
    ));
    expect(e.isOffline, isTrue);
    expect(e.messageKey, 'offline');
  });

  test('fieldErrors: `fields` that is not a list → empty, no throw '
      '(Leyla, PR #202)', () {
    for (final fields in [{'field': 'name'}, 'name', 1, null]) {
      expect(ApiError('VALIDATION_ERROR', details: {'fields': fields}).fieldErrors,
          isEmpty);
    }
    expect(
        const ApiError('VALIDATION_ERROR', details: {
          'fields': [
            {'field': 'name', 'code': 'format'},
            'junk',
          ]
        }).fieldErrors,
        {'name': 'format'});
  });
}
