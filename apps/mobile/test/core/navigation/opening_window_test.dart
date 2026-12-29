import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/navigation/opening_window.dart';

/// TECH-114: a tap on the dimmed area while the window is still coming in.
void main() {
  const window = Key('window');
  const box = SizedBox(key: window, width: 200, height: 200);

  final openers = <String, Future<void> Function(BuildContext)>{
    'sheet': (c) => showModalBottomSheet<void>(context: c, builder: (_) => box),
    'dialog': (c) =>
        showDialog<void>(context: c, builder: (_) => const Dialog(child: box)),
  };

  Future<void> pump(
      WidgetTester t, Future<void> Function(BuildContext) open) async {
    final opening = OpeningWindow();
    await t.pumpWidget(MaterialApp(
      navigatorObservers: [opening],
      builder: (_, child) => opening.guard(child!),
      home: Align(
        alignment: Alignment.topLeft,
        child: Builder(
            builder: (c) =>
                TextButton(onPressed: () => open(c), child: const Text('open'))),
      ),
    ));
  }

  for (final MapEntry(key: name, value: open) in openers.entries) {
    for (final gap in [0, 50, 140]) {
      testWidgets('$name: a second tap after $gap ms leaves it open, '
          'a later tap closes it', (t) async {
        await pump(t, open);
        final at = t.getCenter(find.text('open'));
        await t.tapAt(at);
        await t.pump();
        await t.pump(Duration(milliseconds: gap));
        await t.tapAt(at);
        await t.pumpAndSettle();
        expect(find.byKey(window), findsOneWidget);

        await t.tapAt(at);
        await t.pumpAndSettle();
        expect(find.byKey(window), findsNothing);
      });
    }

    for (final how in ['closed', 'removed']) {
      testWidgets('$name: $how while coming in, the screen works again',
          (t) async {
        await pump(t, open);
        await t.tap(find.text('open'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 50));
        final nav = t.state<NavigatorState>(find.byType(Navigator));
        if (how == 'closed') {
          nav.pop();
        } else {
          nav.removeRoute(ModalRoute.of(t.element(find.byKey(window)))!);
        }
        await t.pumpAndSettle();
        await t.tap(find.text('open'));
        await t.pumpAndSettle();
        expect(find.byKey(window), findsOneWidget);
      });
    }
  }

  testWidgets('a sheet pulled down and let go takes touches at once', (t) async {
    await pump(t, openers['sheet']!);
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.drag(find.byKey(window), const Offset(0, 60));
    await t.pump();
    await t.pump(const Duration(milliseconds: 20));
    expect(t.widget<AbsorbPointer>(find.byType(AbsorbPointer).first).absorbing,
        isFalse);
    await t.pumpAndSettle();
    expect(find.byKey(window), findsOneWidget);
  });
}
