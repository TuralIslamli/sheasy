// TECH-153 rules 10–12: next to a retry button the text names the cause only.
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/presentation/clients_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../core/api/fake_backend.dart';
import 'appointment_form/appointment_form_test.dart' as form;
import 'auth/auth_harness.dart';
import 'clients/clients_test.dart' show client;

const _langs = ['az', 'ru', 'en'];

(int, Object) _fail(String how, RequestOptions o) => switch (how) {
      'unreadable' => (200, 'not json'),
      '429' => (429, err('RATE_LIMITED')),
      'offline' =>
        throw DioException.connectionError(requestOptions: o, reason: 'x'),
      _ => (500, err('INTERNAL')),
    };

String _expected(AppLocalizations l, String how, String place) => switch (how) {
      '429' => l.err_rate_limited_wait,
      'offline' => l.err_network,
      _ => place,
    };

/// 40 clients in two pages; [broken] says which requests fail.
FakeBackend _api(String how, bool Function(RequestOptions o) broken) {
  final base = form.api();
  return FakeBackend((o) async {
    if (broken(o)) return _fail(how, o);
    if (o.uri.path != '/v1/clients') return base.handler(o);
    final page = int.parse(o.uri.queryParameters['page'] ?? '0');
    return (
      200,
      {
        'items': [
          for (var i = page * 20; i < page * 20 + 20; i++)
            client('c$i', 'Client $i')
        ],
        'page': page,
        'size': 20,
        'totalItems': 40,
      }
    );
  });
}

Future<void> _toEnd(WidgetTester t) async {
  await t.drag(find.byType(CustomScrollView), const Offset(0, -5000));
  await settle(t, 6);
}

void _expectText(String text) {
  expect(find.text(text), findsOneWidget);
  // The stale notice above the list may have a retry of its own.
  expect(find.widgetWithText(TextButton, _retry), findsAtLeastNWidgets(1));
}

var _retry = '';

void main() {
  for (final lang in _langs) {
    final l = lookupAppLocalizations(Locale(lang));
    for (final how in ['500', 'unreadable', '429', 'offline']) {
      setUp(() => _retry = l.retry);

      testWidgets('153-AC8: the next page of clients, $how, $lang', (t) async {
        _retry = l.retry;
        await pumpAuth(
            t, _api(how, (o) => o.uri.queryParameters['page'] == '1'),
            home: const Scaffold(body: ClientsScreen()), locale: Locale(lang));
        await _toEnd(t);
        _expectText(_expected(l, how, l.clients_more_failed));
        await drain(t);
      });

      testWidgets('153-AC8: a failed reload with more to load, $how, $lang',
          (t) async {
        _retry = l.retry;
        var down = false;
        final c = await pumpAuth(t, _api(how, (o) => down),
            home: const Scaffold(body: ClientsScreen()), locale: Locale(lang));
        down = true;
        c.invalidate(clientsListProvider);
        await settle(t, 6);
        await _toEnd(t);
        _expectText(_expected(l, how, l.clients_more_failed));
        await drain(t);
      });

      testWidgets('153-AC8: the client search of the form, $how, $lang',
          (t) async {
        _retry = l.retry;
        await form.pumpForm(
            t, _api(how, (o) => o.uri.queryParameters['query'] != null),
            locale: Locale(lang));
        await t.enterText(find.byType(TextField).first, 'Ley');
        await settle(t, 6);
        _expectText(_expected(l, how, l.client_search_failed));
        await drain(t);
      });

      testWidgets('153-AC8: the services of the form, $how, $lang', (t) async {
        _retry = l.retry;
        await form.pumpForm(t, _api(how, (o) => o.uri.path == '/v1/services'),
            locale: Locale(lang));
        _expectText(_expected(l, how, l.services_load_failed));
        await drain(t);
      });
    }

    test('153-AC9: no «try again» in any text next to the button, $lang', () {
      for (final code in [
        'UNKNOWN',
        'INTERNAL',
        'RATE_LIMITED',
        'OTP_RESEND_TOO_EARLY',
        'VALIDATION_ERROR',
        ApiError.network,
      ]) {
        for (final place in [
          l.clients_more_failed,
          l.client_search_failed,
          l.services_load_failed,
        ]) {
          final text = apiErrorCause(l, ApiError(code), place);
          for (final word in ['cəhd edin', 'Попробуйте', 'Try again']) {
            expect(text, isNot(contains(word)), reason: code);
          }
        }
      }
      expect(apiErrorCause(l, const ApiError('UNAUTHORIZED'), 'x'),
          l.session_expired);
      expect(apiErrorCause(l, StateError('x'), 'x'), 'x');
    });
  }
}
