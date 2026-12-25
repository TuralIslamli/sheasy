import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/home/presentation/widgets/home_header.dart';

import '../../core/api/fake_backend.dart';
import '../../test_me.dart';
import '../auth/auth_harness.dart';

void main() {
  test('M-3: initials use Azerbaijani casing for «i» and «ı»', () {
    expect({
      for (final n in ['ilkin məmmədov', 'ılgar', 'irina', 'Ирина', '🌸 Nərmin'])
        n: initialsOf(n)
    }, {
      'ilkin məmmədov': 'İM',
      'ılgar': 'I',
      'irina': 'İ',
      'Ирина': 'И',
      '🌸 Nərmin': '🌸N',
    });
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('M-3: master «ilahə» → avatar «İ» on Home ($lang)', (tester) async {
      await pumpAuth(
        tester,
        FakeBackend((o) async => (404, err('NOT_FOUND'))),
        locale: Locale(lang),
        me: onboardedMe.copyWith(
            profile: onboardedMe.profile.copyWith(displayName: 'ilahə')),
        home: Scaffold(body: HomeHeader(now: DateTime(2026, 12, 22, 10))),
      );
      expect(find.text('İ'), findsOneWidget);
      await drain(tester);
    });
  }
}
