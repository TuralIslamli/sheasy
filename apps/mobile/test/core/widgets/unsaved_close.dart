import 'package:flutter_test/flutter_test.dart';

/// The ways to close a form sheet that must ask «Dəyişikliklər saxlanılmasın?»
/// once something was changed: ✕, a tap outside the sheet, the system Back.
final sheetCloseWays = <(String, Future<void> Function(WidgetTester))>[
  ('✕', (t) => t.tap(find.byTooltip('Bağla').last)),
  ('a tap outside', (t) => t.tapAt(const Offset(195, 12))),
  ('Back', (t) => t.binding.handlePopRoute()),
];

/// A fast swipe down on [sheet]: form sheets have no drag dismiss, because a
/// drag closes a sheet past its PopScope.
Future<void> swipeDown(WidgetTester t, Finder sheet) =>
    t.fling(sheet, const Offset(0, 500), 2000);
