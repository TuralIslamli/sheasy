import 'dart:convert';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:dio/dio.dart';

/// Debug-only fake backend (`--dart-define=USE_MOCKS=true`), shapes from
/// OpenAPI 0.5.0. Feature tasks add their endpoints to [_routes].
/// Never referenced outside a `kDebugMode` branch (F-11).
/// Sign-in (UI-21): any email; code `123456` → existing master,
/// `111111` → new master (empty profile until onboarding fills it), anything else → `OTP_INVALID`;
/// the 3rd wrong code → `429 OTP_ATTEMPTS_EXCEEDED` (Retry-After 600).
class MockAdapter implements HttpClientAdapter {
  int _wrongCodes = 0;
  String _newEmail = '';

  static const _accountChallenge = {
    'challengeId': '00000000-0000-0000-0000-0000000000c2',
    'expiresInSeconds': 600,
    'resendAvailableInSeconds': 60,
  };

  late final _routes = <String, _Route>{
    'GET /v1/public/legal': (_) => (
          200,
          {'termsVersion': '2026-12-01', 'privacyPolicyVersion': '2026-12-01'},
          null
        ),
    'POST /v1/auth/email/start': (_) {
      _wrongCodes = 0;
      return (
        202,
        {
          'challengeId': '00000000-0000-0000-0000-0000000000c1',
          'expiresInSeconds': 600,
          'resendAvailableInSeconds': 60,
        },
        null
      );
    },
    'POST /v1/auth/email/verify': (o) {
      final code = (o.data as Map)['code'];
      if (code == '123456' || code == '111111') {
        final isNew = code == '111111';
        (_me['profile'] as Map<String, Object?>)
          ..clear()
          ..addAll(isNew ? _newProfile() : _demoProfile());
        return (200, {..._tokens, 'isNewUser': isNew}, null);
      }
      _wrongCodes++;
      if (_wrongCodes >= 3) {
        return (429, _error('OTP_ATTEMPTS_EXCEEDED'), '600');
      }
      return (
        400,
        {
          ..._error('OTP_INVALID'),
          'details': {'attemptsLeft': 3 - _wrongCodes},
        },
        null
      );
    },
    'GET /v1/me': (_) => (200, _me, null),
    // UI-30: account. Any code except `123456` → OTP_INVALID.
    'POST /v1/auth/logout': (_) => (204, <String, Object>{}, null),
    'POST /v1/auth/logout-all': (_) => (204, <String, Object>{}, null),
    'PATCH /v1/me': (o) {
      _me['locale'] = (o.data as Map)['locale'];
      return (200, _me, null);
    },
    'POST /v1/me/deletion-code': (_) => (202, _accountChallenge, null),
    'DELETE /v1/me': (o) => (o.data as Map)['code'] == '123456'
        ? (204, <String, Object>{}, null)
        : (400, {..._error('OTP_INVALID'), 'details': {'attemptsLeft': 2}}, null),
    'POST /v1/me/email/change': (o) {
      _newEmail = (o.data as Map)['newEmail'] as String;
      return (202, _accountChallenge, null);
    },
    'POST /v1/me/email/verify-current': (o) => (o.data as Map)['code'] == '123456'
        ? (202, _accountChallenge, null)
        : (400, {..._error('OTP_INVALID'), 'details': {'attemptsLeft': 2}}, null),
    'POST /v1/me/email/resend-new': (_) => (202, _accountChallenge, null),
    'POST /v1/me/email/confirm': (o) {
      if ((o.data as Map)['code'] != '123456') {
        return (400, {..._error('OTP_INVALID'), 'details': {'attemptsLeft': 2}}, null);
      }
      _me['email'] = _newEmail;
      return (200, {'me': _me, 'tokens': _tokens}, null);
    },
    'PATCH /v1/me/profile': (o) {
      final b = Map<String, dynamic>.from(o.data as Map);
      // TECH-17: a brand name, for manual QA.
      if ('${b['displayName']}'.toLowerCase().contains('sheasy')) {
        return (400, {
          ..._error('VALIDATION_ERROR'),
          'details': {
            'fields': [
              {'field': 'displayName', 'code': 'reserved'}
            ]
          },
        }, null);
      }
      final profile = _me['profile'] as Map<String, Object?>;
      for (final k in [
        'displayName',
        'contactPhone',
        'address',
        'addressVisibility',
        'sectors',
        'bookingEnabled',
        'bufferMinutes',
      ]) {
        if (b.containsKey(k)) profile[k] = b[k];
      }
      if (b['onboardingCompleted'] == true) {
        profile['onboardingCompletedAt'] ??= clock.now().toUtc().toIso8601String();
      }
      return (200, _me, null);
    },
    'GET /v1/me/working-hours': (_) => (200, _workingHours(), null),
    // UI-28 slug management. A few reserved/taken examples for manual QA.
    'GET /v1/me/profile/slug-availability': (o) {
      final value = o.uri.queryParameters['slug']?.toLowerCase();
      if (value == null) return (400, _error('VALIDATION_ERROR'), null);
      final reason = _slugProblem(value);
      return (200, {
        'slug': value,
        'available': reason == null,
        if (reason != null) 'reason': reason,
      }, null);
    },
    'PUT /v1/me/profile/slug': (o) {
      final slug = ((o.data as Map)['slug'] as String).toLowerCase();
      final profile = _me['profile'] as Map<String, Object?>;
      if (slug == profile['slug']) return (200, _me, null);
      final problem = _slugProblem(slug);
      if (problem != null) {
        return (problem == 'taken' ? 409 : 400,
            _error('SLUG_${problem.toUpperCase()}'), null);
      }
      profile
        ..['slug'] = slug
        ..['slugCustomized'] = true
        ..['publicUrl'] = 'https://sheasy.az/$slug';
      return (200, _me, null);
    },
    'PUT /v1/me/working-hours': (o) => (200, o.data as Object, null),
    // UI-31: one ongoing vacation + one single day; conflicts are fixtures.
    'GET /v1/me/days-off': (_) => (200, {'items': _daysOff}, null),
    'POST /v1/me/days-off': (o) {
      final b = Map<String, Object?>.from(o.data as Map);
      final invalid = _dayOffInvalid(b['startDate'] as String, b['endDate'] as String);
      if (invalid != null) return (400, invalid, null);
      if (_dayOffOverlaps(b['startDate'] as String, b['endDate'] as String, null)) {
        return (409, _error('DAY_OFF_OVERLAP'), null);
      }
      final now = clock.now().toUtc().toIso8601String();
      final d = <String, Object?>{
        'id': '00000000-0000-0000-0001-${(++_dayOffSeq).toString().padLeft(12, '0')}',
        'startDate': b['startDate'],
        'endDate': b['endDate'],
        'label': b['label'],
        'createdAt': now,
        'updatedAt': now,
      };
      _daysOff
        ..add(d)
        ..sort((x, y) => (x['startDate'] as String).compareTo(y['startDate'] as String));
      _dropSpecialDays(b['startDate'] as String, b['endDate'] as String);
      return (201, d, null);
    },
    'PATCH /v1/me/days-off/{id}': (o) {
      final d = _daysOff.where((x) => x['id'] == o.uri.pathSegments.last).firstOrNull;
      if (d == null) return (404, _error('NOT_FOUND'), null);
      final b = Map<String, Object?>.from(o.data as Map);
      final start = (b['startDate'] ?? d['startDate']) as String;
      final end = (b['endDate'] ?? d['endDate']) as String;
      final invalid = _dayOffInvalid(start, end, startKept: start == d['startDate']);
      if (invalid != null) return (400, invalid, null);
      if (_dayOffOverlaps(start, end, d['id'] as String)) {
        return (409, _error('DAY_OFF_OVERLAP'), null);
      }
      d
        ..addAll(b)
        ..['updatedAt'] = clock.now().toUtc().toIso8601String();
      _dropSpecialDays(start, end);
      return (200, d, null);
    },
    'DELETE /v1/me/days-off/{id}': (o) {
      final id = o.uri.pathSegments.last;
      if (!_daysOff.any((x) => x['id'] == id)) return (404, _error('NOT_FOUND'), null);
      _daysOff.removeWhere((x) => x['id'] == id);
      return (204, <String, Object>{}, null);
    },
    // FB-10: rules and their order as in `SpecialDayController` / `-Service`.
    'GET /v1/me/special-days': (_) => (
          200,
          {
            'items': [
              for (final d in _specialDays)
                if ((d['date'] as String).compareTo(_bakuDay()) >= 0) d,
            ],
          },
          null
        ),
    'PUT /v1/me/special-days/{date}': (o) {
      final date = o.uri.pathSegments.last;
      if (!_isYmd(date)) return (400, _invalidFields({'date': 'format'}), null);
      if (date.compareTo(_bakuDay()) < 0) {
        return (400, _invalidFields({'date': 'min'}), null);
      }
      if (date.compareTo(_bakuDay(365)) > 0) {
        return (400, _invalidFields({'date': 'max'}), null);
      }
      final b = Map<String, Object?>.from(o.data as Map);
      final shape = _hoursShape(b);
      if (shape.isNotEmpty) return (400, _invalidFields(shape), null);
      final breaks = [
        for (final p in b['breaks'] as List) Map<String, Object?>.from(p as Map),
      ]..sort((x, y) => (x['start'] as String).compareTo(y['start'] as String));
      final invalid = _hoursInvalid(b['start'] as String, b['end'] as String, breaks);
      if (invalid != null) {
        return (400, {
          ..._error('WORKING_HOURS_INVALID'),
          'details': {'weekday': DateTime.parse(date).weekday, ...invalid},
        }, null);
      }
      final dayOff = _daysOff
          .where((x) =>
              (x['startDate'] as String).compareTo(date) <= 0 &&
              (x['endDate'] as String).compareTo(date) >= 0)
          .firstOrNull;
      if (dayOff != null && dayOff['startDate'] != dayOff['endDate']) {
        return (409, {
          ..._error('DAY_OFF_OVERLAP'),
          'details': {'conflictingDayOffId': dayOff['id']},
        }, null);
      }
      _daysOff.remove(dayOff);
      final now = clock.now().toUtc().toIso8601String();
      final d = <String, Object?>{
        'date': date,
        'start': b['start'],
        'end': b['end'],
        'breaks': breaks,
        'createdAt': now,
        'updatedAt': now,
      };
      _dropSpecialDays(date, date);
      _specialDays
        ..add(d)
        ..sort((x, y) => (x['date'] as String).compareTo(y['date'] as String));
      return (200, d, null);
    },
    'DELETE /v1/me/special-days/{date}': (o) {
      final date = o.uri.pathSegments.last;
      if (!_isYmd(date)) return (400, _invalidFields({'date': 'format'}), null);
      if (date.compareTo(_bakuDay()) < 0 ||
          !_specialDays.any((d) => d['date'] == date)) {
        return (404, _error('NOT_FOUND'), null);
      }
      _dropSpecialDays(date, date);
      return (204, <String, Object>{}, null);
    },
    'GET /v1/me/schedule-conflicts': (o) => (
          200,
          _scheduleConflicts(o.uri.queryParameters['from'] ?? _bakuDay(),
              o.uri.queryParameters['to'] ?? _bakuDay(365)),
          null
        ),
    'POST /v1/auth/refresh': (_) => (200, _tokens, null),
    'GET /v1/services': (_) => (200, {'items': _services}, null),
    'POST /v1/services': (o) {
      final b = Map<String, Object?>.from(o.data as Map);
      if (_nameTaken(b['name'] as String)) return (409, _error('SERVICE_NAME_EXISTS'), null);
      final now = clock.now().toUtc().toIso8601String();
      final s = <String, Object?>{
        'id': '00000000-0000-0000-0000-${(++_serviceSeq).toString().padLeft(12, '0')}',
        'currency': 'AZN',
        'isActive': true,
        'publicVisible': true,
        ...b,
        'createdAt': now,
        'updatedAt': now,
      };
      _services.add(s);
      return (201, s, null);
    },
    'PATCH /v1/services/{id}': (o) {
      final s = _services.where((x) => x['id'] == o.uri.pathSegments.last).firstOrNull;
      if (s == null) return (404, _error('NOT_FOUND'), null);
      final b = Map<String, Object?>.from(o.data as Map);
      if (b['name'] != null && _nameTaken(b['name'] as String, exceptId: s['id'] as String)) {
        return (409, _error('SERVICE_NAME_EXISTS'), null);
      }
      s
        ..addAll(b)
        ..['updatedAt'] = clock.now().toUtc().toIso8601String();
      return (200, s, null);
    },
    'DELETE /v1/services/{id}': (o) {
      _services.removeWhere((x) => x['id'] == o.uri.pathSegments.last);
      return (204, <String, Object>{}, null);
    },
    'GET /v1/appointments': (o) {
      final from = o.uri.queryParameters['from'];
      final to = o.uri.queryParameters['to'];
      final status = o.uri.queryParameters['status'];
      final unseen = o.uri.queryParameters['unseen'] == 'true';
      final items = _appointments.where((a) {
        final d = (a['startsAt'] as String).substring(0, 10);
        return (from == null || d.compareTo(from) >= 0) &&
            (to == null || d.compareTo(to) <= 0) &&
            (status == null || a['status'] == status) &&
            (!unseen || a['unseen'] == true);
      }).toList()
        ..sort((a, b) =>
            (a['startsAt'] as String).compareTo(b['startsAt'] as String));
      return (200, {'items': items}, null);
    },
    'GET /v1/appointments/{id}': (o) {
      final a = _appointments
          .where((x) => x['id'] == o.uri.pathSegments.last)
          .firstOrNull;
      return a == null ? (404, _error('NOT_FOUND'), null) : (200, a, null);
    },
    // UI-26: manual create / edit; overlap with a scheduled one → 409 unless
    // allowOverlap. Clients come from the seeded appointments.
    // UI-27: paged, full `Client` objects built from the seeded appointments.
    'GET /v1/clients': (o) {
      final q = (o.uri.queryParameters['query'] ?? '').toLowerCase();
      final digits = q.replaceAll(RegExp(r'\D'), '');
      final page = int.tryParse(o.uri.queryParameters['page'] ?? '') ?? 0;
      final size = int.tryParse(o.uri.queryParameters['size'] ?? '') ?? 20;
      final seen = <String>{};
      final all = [
        for (final c in _clients)
          if (seen.add(c['id'] as String)) c,
      ]
          .where((c) =>
              (c['name'] as String).toLowerCase().contains(q) ||
              (digits.length >= 3 && '${c['phoneNumber']}'.contains(digits)))
          .map(_clientJson)
          .toList();
      final from = (page * size).clamp(0, all.length).toInt();
      return (
        200,
        {
          'items': all.sublist(from, (from + size).clamp(0, all.length).toInt()),
          'page': page,
          'size': size,
          'totalItems': all.length,
        },
        null
      );
    },
    'GET /v1/clients/{id}': (o) {
      final c = _clientById(o.uri.pathSegments.last);
      return c == null ? (404, _error('NOT_FOUND'), null) : (200, _clientJson(c), null);
    },
    'PATCH /v1/clients/{id}': (o) {
      final c = _clientById(o.uri.pathSegments.last);
      if (c == null) return (404, _error('NOT_FOUND'), null);
      final b = Map<String, Object?>.from(o.data as Map);
      final phone = b['phoneNumber'];
      if (phone != null &&
          _clients.any((other) =>
              other['id'] != c['id'] && other['phoneNumber'] == phone)) {
        return (409, _error('CLIENT_PHONE_EXISTS'), null);
      }
      // The same map is embedded in every appointment of the client.
      for (final cl in _clients) {
        if (cl['id'] == c['id']) cl.addAll(b);
      }
      return (200, _clientJson(c), null);
    },
    // CLIENT-02: the appointments stay without the client.
    'DELETE /v1/clients/{id}': (o) {
      final id = o.uri.pathSegments.last;
      final c = _clientById(id);
      if (c == null) return (404, _error('NOT_FOUND'), null);
      if (_clientJson(c)['nextAppointmentAt'] != null) {
        return (409, _error('CLIENT_HAS_APPOINTMENTS'), null);
      }
      for (final a in _appointments) {
        if ((a['client'] as Map?)?['id'] != id) continue;
        a.addAll({'client': null, 'bookedName': null, 'notes': null});
      }
      return (204, <String, Object>{}, null);
    },
    'GET /v1/clients/{id}/appointments': (o) {
      final id = o.uri.pathSegments[o.uri.pathSegments.length - 2];
      final items = _appointments
          .where((a) => (a['client'] as Map?)?['id'] == id)
          .toList()
        ..sort((a, b) =>
            (b['startsAt'] as String).compareTo(a['startsAt'] as String));
      return (
        200,
        {'items': items, 'page': 0, 'size': 20, 'totalItems': items.length},
        null
      );
    },
    'POST /v1/appointments': (o) {
      final b = Map<String, Object?>.from(o.data as Map);
      final service = _services.where((x) => x['id'] == b['serviceId']).firstOrNull;
      final dur = (b['durationMinutes'] ?? service?['durationMinutes'] ?? 60) as int;
      final start = DateTime.parse(b['startsAt'] as String);
      final end = start.add(Duration(minutes: dur));
      final conflict = b['allowOverlap'] == true ? null : _overlap(start, end, null);
      if (conflict != null) return (409, conflict, null);
      final newClient = b['client'] as Map?;
      if (b['clientId'] != null && _clientById(b['clientId']) == null) {
        return (404, _error('CLIENT_NOT_FOUND'), null);
      }
      final existing = _linkedClient(b);
      final now = clock.now().toUtc().toIso8601String();
      final a = <String, Object?>{
        'id': '00000000-0000-0000-0000-${(900000 + _appointments.length).toString().padLeft(12, '0')}',
        'client': existing ??
            {
              'id': 'c-new-${_appointments.length}',
              'name': newClient?['name'],
              'phoneNumber': newClient?['phoneNumber'],
            },
        'serviceId': service?['id'],
        'serviceName': b['serviceName'] ?? service?['name'],
        'durationMinutes': dur,
        'priceAmount': b['priceAmount'] ?? service?['priceAmount'] ?? '0.00',
        'currency': 'AZN',
        'startsAt': start.toIso8601String(),
        'endsAt': end.toIso8601String(),
        'status': 'scheduled',
        'source': 'manual',
        'bookedName': null,
        'notes': b['notes'],
        'createdAt': now,
        'updatedAt': now,
        'unseen': false,
      };
      _appointments.add(a);
      return (201, a, null);
    },
    'PATCH /v1/appointments/{id}': (o) {
      final a = _appointments
          .where((x) => x['id'] == o.uri.pathSegments.last)
          .firstOrNull;
      if (a == null) return (404, _error('NOT_FOUND'), null);
      final b = Map<String, Object?>.from(o.data as Map);
      // FB-13a: the price alone can be corrected on a completed appointment.
      if (a['status'] == 'completed' &&
          b['priceAmount'] != null &&
          b.keys.every({'priceAmount', 'allowOverlap'}.contains)) {
        final problem = _priceProblem(b['priceAmount']);
        if (problem != null) return (400, problem, null);
        a
          ..['priceAmount'] = _money(b['priceAmount'] as String)
          ..['updatedAt'] = clock.now().toUtc().toIso8601String();
        return (200, a, null);
      }
      if (a['status'] != 'scheduled') return (409, _error('APPOINTMENT_NOT_EDITABLE'), null);
      if (b['clientId'] != null && _clientById(b['clientId']) == null) {
        return (404, _error('CLIENT_NOT_FOUND'), null);
      }
      final start = DateTime.parse((b['startsAt'] ?? a['startsAt']) as String);
      final dur = (b['durationMinutes'] ?? a['durationMinutes']) as int;
      final end = start.add(Duration(minutes: dur));
      final conflict =
          b['allowOverlap'] == true ? null : _overlap(start, end, a['id'] as String);
      if (conflict != null) return (409, conflict, null);
      for (final k in ['serviceId', 'serviceName', 'priceAmount', 'notes']) {
        if (b.containsKey(k)) a[k] = b[k];
      }
      // shortcut: a client left without appointments leaves the mock list
      // (built from appointments), keep a client list when that matters.
      final newClient = b['client'] as Map?;
      final client = _linkedClient(b);
      if (client != null) {
        a['client'] = client;
      } else if (newClient != null) {
        a['client'] = {
          'id': 'c-edit-${++_clientSeq}',
          'name': newClient['name'],
          'phoneNumber': newClient['phoneNumber'],
        };
      }
      a
        ..['durationMinutes'] = dur
        ..['startsAt'] = start.toIso8601String()
        ..['endsAt'] = end.toIso8601String()
        ..['updatedAt'] = clock.now().toUtc().toIso8601String();
      return (200, a, null);
    },
    // BOOK-04: idempotent, a manual one stays as it is.
    'POST /v1/appointments/{id}/seen': (o) {
      final id = o.uri.pathSegments[o.uri.pathSegments.length - 2];
      final a = _appointments.where((x) => x['id'] == id).firstOrNull;
      if (a == null) return (404, _error('NOT_FOUND'), null);
      a['unseen'] = false;
      return (204, <String, Object>{}, null);
    },
    'POST /v1/appointments/{id}/status': (o) {
      final id = o.uri.pathSegments[o.uri.pathSegments.length - 2];
      final a = _appointments.where((x) => x['id'] == id).firstOrNull;
      if (a == null) return (404, _error('NOT_FOUND'), null);
      final next = (o.data as Map)['status'] as String;
      final price = (o.data as Map)['priceAmount'];
      // Checked before the transition, as the server does.
      if (price != null) {
        final problem = next == 'completed' || next == 'scheduled'
            ? _priceProblem(price)
            : _priceError('format');
        if (problem != null) return (400, problem, null);
      }
      final current = a['status'] as String;
      if (!_statusAllowed(current, next, a['startsAt'] as String)) {
        return (
          409,
          {
            ..._error('INVALID_STATUS_TRANSITION'),
            'details': {'from': current, 'to': next},
          },
          null
        );
      }
      if (price != null) a['priceAmount'] = _money(price as String);
      a
        ..['status'] = next
        ..['updatedAt'] = clock.now().toUtc().toIso8601String();
      return (200, a, null);
    },
  };

  late final List<Map<String, Object?>> _daysOff = _seedDaysOff();
  int _dayOffSeq = 2;
  final List<Map<String, Object?>> _specialDays = [];
  int _clientSeq = 0;

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Today + [days] in Asia/Baku.
  static String _bakuDay([int days = 0]) =>
      _ymd(clock.now().toUtc().add(Duration(days: days, hours: 4)));

  /// `DateTime` rolls 2026-02-30 over to March: the text must survive.
  static bool _isYmd(String s) =>
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(s) &&
      _ymd(DateTime.parse('${s}T00:00:00Z')) == s;

  static Map<String, Object> _invalidFields(Map<String, String> fields) => {
        ..._error('VALIDATION_ERROR'),
        'details': {
          'fields': [
            for (final e in fields.entries) {'field': e.key, 'code': e.value},
          ],
        },
      };

  /// `SpecialDayRequest.checkShape`: every wrong field with its code.
  static Map<String, String> _hoursShape(Map<String, Object?> b) {
    String? time(Object? v) => v == null
        ? 'required'
        : RegExp(r'^([01][0-9]|2[0-3]):[0-5][0-9]$').hasMatch('$v')
            ? null
            : 'pattern';
    final breaks = b['breaks'] as List?;
    final codes = {
      'start': time(b['start']),
      'end': time(b['end']),
      'breaks': breaks == null ? 'required' : null,
      for (final (i, p) in (breaks ?? const []).indexed) ...{
        'breaks[$i]': p == null ? 'required' : null,
        if (p is Map) ...{
          'breaks[$i].start': time(p['start']),
          'breaks[$i].end': time(p['end']),
        },
      },
    };
    return {
      for (final e in codes.entries)
        if (e.value != null) e.key: e.value!,
    };
  }

  /// `WorkingHoursValidator.validateHours`: the first error as `details`.
  /// [breaks] are sorted by start; `HH:mm` compares as text.
  static Map<String, Object>? _hoursInvalid(
      String start, String end, List<Map<String, Object?>> breaks) {
    bool onGrid(String t) => int.parse(t.substring(3)) % 15 == 0;
    if (!onGrid(start) || !onGrid(end)) return {'reason': 'not_on_grid'};
    if (start.compareTo(end) >= 0) return {'reason': 'start_not_before_end'};
    if (breaks.length > 3) return {'reason': 'too_many_breaks'};
    for (final (i, p) in breaks.indexed) {
      final from = p['start'] as String, to = p['end'] as String;
      final reason = !onGrid(from) || !onGrid(to)
          ? 'not_on_grid'
          : from.compareTo(to) >= 0
              ? 'break_start_not_before_end'
              : from.compareTo(start) <= 0 || to.compareTo(end) >= 0
                  ? 'break_outside_hours'
                  : i > 0 && (breaks[i - 1]['end'] as String).compareTo(from) > 0
                      ? 'break_overlap'
                      : null;
      if (reason != null) return {'reason': reason, 'breakIndex': i};
    }
    return null;
  }

  /// `DayOffService.checkRange`.
  static Map<String, Object>? _dayOffInvalid(String start, String end,
      {bool startKept = false}) {
    final days = DateTime.parse('${end}T00:00:00Z')
        .difference(DateTime.parse('${start}T00:00:00Z'))
        .inDays;
    final reason = !startKept && start.compareTo(_bakuDay()) < 0
        ? 'start_in_past'
        : days < 0
            ? 'end_before_start'
            : days > 365
                ? 'too_long'
                : end.compareTo(_bakuDay(365)) > 0
                    ? 'beyond_horizon'
                    : null;
    return reason == null
        ? null
        : {..._error('DAY_OFF_INVALID'), 'details': {'reason': reason}};
  }

  /// A day off or a new special day replaces the special days of its dates.
  void _dropSpecialDays(String from, String to) => _specialDays.removeWhere((d) =>
      (d['date'] as String).compareTo(from) >= 0 &&
      (d['date'] as String).compareTo(to) <= 0);

  /// Ongoing vacation «Məzuniyyət» (started 3 days ago) and a single day.
  static List<Map<String, Object?>> _seedDaysOff() {
    final n = clock.now().toUtc().add(const Duration(hours: 4)); // Baku
    final today = DateTime.utc(n.year, n.month, n.day);
    Map<String, Object?> make(int i, DateTime start, DateTime end, String? label) => {
          'id': '00000000-0000-0000-0001-${i.toString().padLeft(12, '0')}',
          'startDate': _ymd(start),
          'endDate': _ymd(end),
          'label': label,
          'createdAt': '2026-12-01T08:00:00Z',
          'updatedAt': '2026-12-01T08:00:00Z',
        };
    return [
      make(1, today.subtract(const Duration(days: 3)),
          today.add(const Duration(days: 10)), 'Məzuniyyət'),
      make(2, today.add(const Duration(days: 20)),
          today.add(const Duration(days: 20)), null),
    ];
  }

  bool _dayOffOverlaps(String start, String end, String? exceptId) => _daysOff.any((x) =>
      x['id'] != exceptId &&
      (x['startDate'] as String).compareTo(end) <= 0 &&
      (x['endDate'] as String).compareTo(start) >= 0);

  /// The first two future scheduled appointments of the dates, one per reason.
  /// shortcut: not compared with the hours; do it when a demo needs real ones.
  Map<String, Object?> _scheduleConflicts(String from, String to) {
    final now = clock.now().toUtc();
    final next = _appointments
        .where((a) =>
            a['status'] == 'scheduled' &&
            DateTime.parse(a['startsAt'] as String).isAfter(now))
        .where((a) {
          final day = _ymd(DateTime.parse(a['startsAt'] as String)
              .toUtc()
              .add(const Duration(hours: 4)));
          return day.compareTo(from) >= 0 && day.compareTo(to) <= 0;
        })
        .take(2)
        .toList();
    final items = <Object>[
      for (var i = 0; i < next.length; i++)
        () {
          final a = next[i];
          final startsAt = DateTime.parse(a['startsAt'] as String).toUtc();
          final c = a['client'] as Map?;
          final baku = startsAt.add(const Duration(hours: 4));
          String hhmm(DateTime t) =>
              '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
          return {
            'appointmentId': a['id'],
            'startsAt': a['startsAt'],
            'endsAt': a['endsAt'],
            'localDate': _ymd(baku),
            'localTime': hhmm(baku),
            'serviceName': a['serviceName'],
            'source': a['source'],
            'client': c == null
                ? null
                : {
                    'id': c['id'],
                    'name': c['name'],
                    'phoneNumber': c['phoneNumber'],
                  },
            'reason': i == 0 ? 'day_off' : 'outside_working_hours',
          };
        }(),
    ];
    return {
      'from': from,
      'to': to,
      'total': items.length,
      'items': items,
    };
  }

  Map<String, Object>? _overlap(DateTime start, DateTime end, String? exceptId) {
    final hit = _appointments.where((x) =>
        x['id'] != exceptId &&
        x['status'] == 'scheduled' &&
        DateTime.parse(x['startsAt'] as String).isBefore(end) &&
        DateTime.parse(x['endsAt'] as String).isAfter(start)).firstOrNull;
    if (hit == null) return null;
    return {
      ..._error('APPOINTMENT_OVERLAP'),
      'details': {
        'conflicts': [
          {'id': hit['id'], 'startsAt': hit['startsAt'], 'endsAt': hit['endsAt']}
        ]
      },
    };
  }

  static Map<String, Object> _priceError(String code) => {
        ..._error('VALIDATION_ERROR'),
        'details': {
          'fields': [
            {'field': 'priceAmount', 'code': code}
          ]
        },
      };

  /// OpenAPI `Money`, 0.00–10000.00; null when fine.
  static Map<String, Object>? _priceProblem(Object? price) {
    if (price is! String) return _priceError('format');
    if (!RegExp(r'^\d{1,5}(\.\d{1,2})?$').hasMatch(price)) {
      return _priceError('pattern');
    }
    return double.parse(price) > 10000 ? _priceError('max') : null;
  }

  static String _money(String price) => double.parse(price).toStringAsFixed(2);

  // scheduled→completed|no_show (only if started), scheduled→cancelled,
  // completed↔no_show, completed|no_show→scheduled; cancelled terminal;
  // same status is a no-op (OpenAPI changeAppointmentStatus).
  static bool _statusAllowed(String from, String to, String startsAt) {
    if (from == to) return true;
    final started = !DateTime.parse(startsAt).isAfter(clock.now().toUtc());
    return switch (from) {
      'scheduled' => to == 'cancelled' ||
          ((to == 'completed' || to == 'no_show') && started),
      'completed' => to == 'no_show' || to == 'scheduled',
      'no_show' => to == 'completed' || to == 'scheduled',
      _ => false, // cancelled is terminal
    };
  }

  // Appointments spread around "now" so the calendar and home show data in
  // debug. Today = two scheduled (one online) in the future, one started.
  late final List<Map<String, Object?>> _appointments = _seedAppointments();

  /// One per appointment that still has a client.
  Iterable<Map> get _clients => _appointments.map((a) => a['client']).whereType<Map>();

  /// The existing client of a create or edit body. TECH-56: a known number is
  /// that client, its name stays.
  Map? _linkedClient(Map body) {
    final phone = (body['client'] as Map?)?['phoneNumber'];
    return _clients
        .where((c) =>
            c['id'] == body['clientId'] ||
            (phone != null && c['phoneNumber'] == phone))
        .firstOrNull;
  }

  Map? _clientById(Object? id) => _clients.where((c) => c['id'] == id).firstOrNull;

  /// OpenAPI `Client`: visits = completed, next = earliest future scheduled.
  Map<String, Object?> _clientJson(Map c) {
    final mine = _appointments.where((a) => (a['client'] as Map?)?['id'] == c['id']);
    final done = mine.where((a) => a['status'] == 'completed').toList();
    final now = clock.now().toUtc().toIso8601String();
    final upcoming = mine
        .where((a) => a['status'] == 'scheduled' && (a['startsAt'] as String).compareTo(now) > 0)
        .map((a) => a['startsAt'] as String)
        .toList()
      ..sort();
    final spent = done.fold<int>(
        0, (sum, a) => sum + (double.parse(a['priceAmount'] as String) * 100).round());
    final last = done.map((a) => a['startsAt'] as String).toList()..sort();
    return {
      'id': c['id'],
      'name': c['name'],
      'phoneNumber': c['phoneNumber'],
      'notes': c['notes'],
      'visitsCount': done.length,
      'lastVisitAt': last.isEmpty ? null : last.last,
      'nextAppointmentAt': upcoming.isEmpty ? null : upcoming.first,
      'totalSpentAmount': (spent / 100).toStringAsFixed(2),
      'currency': 'AZN',
      'createdAt': '2026-12-01T08:00:00Z',
      'updatedAt': '2026-12-01T08:00:00Z',
    };
  }

  static List<Map<String, Object?>> _seedAppointments() {
    final now = clock.now().toUtc();
    final today = DateTime.utc(now.year, now.month, now.day);
    String at(int dayOffset, int h, int m) =>
        today.add(Duration(days: dayOffset, hours: h, minutes: m))
            .toIso8601String();
    var seq = 0;
    Map<String, Object?> make({
      required int dayOffset,
      required int startH,
      required int startM,
      required int dur,
      required String clientName,
      String? phone,
      required String service,
      required String price,
      required String status,
      String source = 'manual',
      String? bookedName,
      String? notes,
    }) {
      seq++;
      final start = at(dayOffset, startH, startM);
      final end = at(dayOffset, startH, startM + dur);
      final stamp = '00000000-0000-0000-0000-${seq.toString().padLeft(12, '0')}';
      return {
        'id': stamp,
        'client': {
          'id': 'c$stamp',
          'name': clientName,
          'phoneNumber': phone,
        },
        'serviceId': null,
        'serviceName': service,
        'durationMinutes': dur,
        'priceAmount': price,
        'currency': 'AZN',
        'startsAt': start,
        'endsAt': end,
        'status': status,
        'source': source,
        'bookedName': bookedName,
        'notes': notes,
        'createdAt': start,
        'updatedAt': start,
        'unseen': source == 'online',
      };
    }

    return [
      // Hours in the 6–14 UTC window so the UTC date matches the Baku date
      // (+4) for these demo rows (10:00–18:00 Baku).
      make(
        dayOffset: 0, startH: 6, startM: 0, dur: 90,
        clientName: 'Könül Rəhimova', phone: '+994500000001',
        service: 'Manikür + gel-lak', price: '60.00', status: 'scheduled',
        notes: 'Açıq çəhrayı rəng istəyir',
      ),
      make(
        dayOffset: 0, startH: 8, startM: 30, dur: 45,
        clientName: 'Leyla Məmmədova', phone: '+994500000002',
        service: 'Manikür', price: '30.00', status: 'scheduled',
        source: 'online', bookedName: 'Leyla M.',
      ),
      make(
        dayOffset: 0, startH: 12, startM: 0, dur: 60,
        clientName: 'Murad Əliyev', phone: '+994500000003',
        service: 'Kişi saç kəsimi', price: '20.00', status: 'scheduled',
      ),
      make(
        dayOffset: -1, startH: 10, startM: 0, dur: 60,
        clientName: 'Aysel Hüseynova', phone: '+994500000004',
        service: 'Pedikür', price: '45.00', status: 'completed',
      ),
      make(
        dayOffset: -1, startH: 12, startM: 30, dur: 30,
        clientName: 'Rəşad Quliyev',
        service: 'Saqqal düzəltmə', price: '20.00', status: 'cancelled',
      ),
      make(
        dayOffset: -2, startH: 15, startM: 0, dur: 60,
        clientName: 'Nigar Əliyeva', phone: '+994500000005',
        service: 'Kirpik uzatma', price: '70.00', status: 'no_show',
      ),
      make(
        dayOffset: 1, startH: 11, startM: 0, dur: 90,
        clientName: 'Tural İsmayılov',
        service: 'Üz təmizliyi', price: '60.00', status: 'scheduled',
      ),
    ];
  }

  // Mutable so the services screen (UI-23) can be exercised in debug.
  int _serviceSeq = 3;
  final List<Map<String, Object?>> _services = [
    for (final (i, s) in [
      ('Manikür', 45, '30.00', true),
      ('Pedikür', 60, '45.00', true),
      ('Gel-lak örtük', 60, '40.50', false),
    ].indexed)
      {
        'id': '00000000-0000-0000-0000-${(i + 1).toString().padLeft(12, '0')}',
        'name': s.$1,
        'durationMinutes': s.$2,
        'priceAmount': s.$3,
        'currency': 'AZN',
        'isActive': true,
        'publicVisible': s.$4,
        'createdAt': '2026-12-01T08:0$i:00Z',
        'updatedAt': '2026-12-01T08:0$i:00Z',
      }
  ];

  // shortcut: plain lower-case compare; the server folds az diacritics (D-70).
  bool _nameTaken(String name, {String? exceptId}) => _services.any((x) =>
      x['id'] != exceptId &&
      (x['name'] as String).toLowerCase() == name.trim().toLowerCase());

  // Mutable so onboarding (UI-22) can be walked through in debug.
  final Map<String, Object?> _me = {
          'id': '00000000-0000-0000-0000-000000000001',
          'email': 'demo@sheasy.az',
          'emailIsPrivateRelay': false,
          'signInMethods': ['email'],
          'locale': 'az',
          'subscriptionTier': 'free',
          'createdAt': '2026-12-01T08:00:00Z',
          'profile': _demoProfile(),
          'bookingReadiness': {'ready': true, 'missing': <String>[]},
        };

  static Map<String, Object?> _demoProfile() => <String, Object?>{
            'displayName': 'Əli M.',
            'contactPhone': '+994500000000',
            'sectors': ['barber'],
            'slug': 'ali-m',
            'slugCustomized': false,
            'publicUrl': 'https://sheasy.az/ali-m',
            'timezone': 'Asia/Baku',
            'bookingEnabled': true,
            'bufferMinutes': 0,
            'onboardingCompletedAt': '2026-12-01T08:05:00Z',
            'onlineBookingCount': 0,
          };

  /// Right after sign-up: nothing filled, onboarding not done (UI-22).
  static Map<String, Object?> _newProfile() => {
        ..._demoProfile(),
        'displayName': null,
        'contactPhone': null,
        'sectors': <String>[],
        'onboardingCompletedAt': null,
      };

  static const _tokens = {
    'accessToken': 'mock-access',
    'refreshToken': 'mock-refresh',
    'tokenType': 'Bearer',
    'expiresInSeconds': 900,
    'refreshExpiresInSeconds': 2592000,
  };

  /// Mock fixture: Mon–Sat 10:00–19:00, break 13:00–14:00; Sun off (UI-24).
  static Map<String, Object> _workingHours() => {
        'days': <Object>[
          for (var wd = 1; wd <= 7; wd++)
            if (wd <= 6)
              {
                'weekday': wd,
                'isWorking': true,
                'start': '10:00',
                'end': '19:00',
                'breaks': <Object>[
                  {'start': '13:00', 'end': '14:00'},
                ],
              }
            else
              {
                'weekday': wd,
                'isWorking': false,
                'start': null,
                'end': null,
                'breaks': <Object>[],
              },
        ],
      };

  /// `SlugService`: the format, then a few reserved / taken examples.
  static String? _slugProblem(String slug) {
    if (!RegExp(r'^[a-z0-9](?:[a-z0-9]|-(?!-)){1,28}[a-z0-9]$').hasMatch(slug)) {
      return 'invalid';
    }
    if (['admin', 'sheasy', 'api', 'www'].contains(slug)) return 'reserved';
    return slug == 'taken' ? 'taken' : null;
  }

  static Map<String, Object> _error(String code) =>
      {'code': code, 'message': code, 'traceId': 'mock'};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    final path = options.uri.path
        .replaceFirst(RegExp(r'^/v1/services/[^/]+$'), '/v1/services/{id}')
        .replaceFirst(RegExp(r'^/v1/me/days-off/[^/]+$'), '/v1/me/days-off/{id}')
        .replaceFirst(
            RegExp(r'^/v1/me/special-days/[^/]+$'), '/v1/me/special-days/{date}')
        .replaceFirst(
            RegExp(r'^/v1/appointments/[^/]+/status$'),
            '/v1/appointments/{id}/status')
        .replaceFirst(RegExp(r'^/v1/appointments/[^/]+/seen$'),
            '/v1/appointments/{id}/seen')
        .replaceFirst(
            RegExp(r'^/v1/appointments/[^/]+$'), '/v1/appointments/{id}')
        .replaceFirst(RegExp(r'^/v1/clients/[^/]+/appointments$'),
            '/v1/clients/{id}/appointments')
        .replaceFirst(RegExp(r'^/v1/clients/[^/]+$'), '/v1/clients/{id}');
    final route = _routes['${options.method} $path'];
    final (status, body, retryAfter) =
        route?.call(options) ?? (404, _error('NOT_FOUND'), null);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (retryAfter != null) 'retry-after': [retryAfter],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

typedef _Route = (int, Object, String?) Function(RequestOptions o);
