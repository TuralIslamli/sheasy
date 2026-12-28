import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// When every widget test starts, so that the real date changes nothing.
/// On another date: `flutter test --dart-define=TEST_NOW=2026-12-31T11:00+04:00`.
const _testNow =
    String.fromEnvironment('TEST_NOW', defaultValue: '2026-12-23T11:00+04:00');
final _clock = Clock.fixed(DateTime.parse(_testNow).toLocal());

/// `testWidgets` starts its fake time from the clock of this zone and moves it
/// on with `pump`. A plain `test` keeps the real clock: `withClock` in it.
class _Binding extends AutomatedTestWidgetsFlutterBinding {
  @override
  Future<void> runTest(
          Future<void> Function() testBody, VoidCallback invariantTester,
          {String description = ''}) =>
      withClock(
          _clock,
          () => super
              .runTest(testBody, invariantTester, description: description));
}

Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  GoogleFonts.config.allowRuntimeFetching = false;
  _Binding();
  // Dates computed in `main` or at the top level are the same day.
  await withClock(_clock, () async => testMain());
}
