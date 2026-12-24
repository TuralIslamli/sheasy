// FB-03 QA (Idrak): A-onboarding §3 / §7 cases not covered by
// onboarding_flow_test.dart — offline + retry, saving state, fixed order with
// 5 incl. «Digər», semantics, touch targets, light theme, RU / EN, icons.
import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/app_theme.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/onboarding/presentation/name_step.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/api/fake_backend.dart';
import '../auth/auth_harness.dart';
import 'onboarding_flow_test.dart' show blankMe, bodies, enabled, pumpFlow, tapText;

Finder chip(String label) => find.widgetWithText(SectorChip, label);

Future<void> pick(WidgetTester tester, String label) async {
  await tester.ensureVisible(chip(label));
  await tester.tap(chip(label));
  await settle(tester, 6);
}

List<String?> tagTexts(WidgetTester tester) => [
      for (final w in tester.widgetList<Text>(find.descendant(
          of: find.byType(BookingPagePreview), matching: find.byType(Text))))
        w.data
    ].skip(2).toList(); // URL pill + «Sizin səhifəniz»

Future<FakeBackend> pumpWith(WidgetTester tester, Handler h, {bool dark = true}) async {
  final fake = FakeBackend(h);
  await pumpAuth(tester, fake,
      home: const OnboardingFlow(), me: blankMe, dark: dark, size: const Size(390, 1000));
  return fake;
}

void main() {
  testWidgets('§3.7 offline: «İnternet bağlantısı yoxdur», selection kept; '
      '«Yenidən cəhd et» repeats the same PATCH → Name', (tester) async {
    var offline = true;
    final fake = await pumpWith(tester, (o) async {
      if (offline) {
        throw DioException.connectionError(requestOptions: o, reason: 'offline');
      }
      return (200, blankMe.toJson());
    });
    await pick(tester, 'Masaj / SPA');
    await pick(tester, 'Kirpik / Qaş');
    await tapText(tester, 'Davam et · 2 seçilib');
    expect(find.text('İnternet bağlantısı yoxdur'), findsOneWidget);
    expect(find.byType(SectorStep), findsOneWidget);
    expect(tagTexts(tester), ['Kirpik / Qaş', 'Masaj / SPA']);
    expect(enabled(tester, 'Davam et · 2 seçilib'), isTrue);

    offline = false;
    await tester.tap(find.text('Yenidən cəhd et'));
    await settle(tester, 10);
    expect(bodies(fake, 'PATCH', '/v1/me/profile'), [
      {'sectors': ['eyelash', 'massage']},
      {'sectors': ['eyelash', 'massage']},
    ]);
    expect(find.byType(NameStep), findsOneWidget);
    await drain(tester);
  });

  testWidgets('§3.7 saving: spinner, «Keç» disabled, chip taps ignored, '
      'second tap on primary sends nothing', (tester) async {
    final gate = Completer<void>();
    final fake = await pumpWith(tester, (o) async {
      await gate.future;
      return (200, blankMe.toJson());
    });
    await pick(tester, 'Bərbər');
    await tester.tap(find.text('Davam et · 1 seçilib'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Davam et · 1 seçilib'), findsNothing, reason: 'label hidden');
    expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Keç')).onPressed,
        isNull);
    await tester.tap(chip('Digər'));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.widget<SectorChip>(chip('Digər')).selected, isFalse);
    expect(tagTexts(tester), ['Bərbər']);
    await tester.tap(find.byType(FilledButton));
    await tester.pump(const Duration(milliseconds: 50));
    expect(bodies(fake, 'PATCH', '/v1/me/profile'), hasLength(1));

    gate.complete();
    await settle(tester, 10);
    expect(find.byType(NameStep), findsOneWidget);
    await drain(tester);
  });

  testWidgets('§3.7 «many»: 5 incl. «Digər» tapped in reverse order → '
      'tags and PATCH in fixed sector order', (tester) async {
    final fake = await pumpFlow(tester);
    for (final l in ['Digər', 'Döymə / Piersinq', 'Kosmetologiya', 'Saç boyama', 'Manikür / Pedikür']) {
      await pick(tester, l);
    }
    const ordered = ['Manikür / Pedikür', 'Saç boyama', 'Kosmetologiya', 'Döymə / Piersinq', 'Digər'];
    expect(tagTexts(tester), ordered);
    expect(find.text('5 seçilib'), findsOneWidget);
    await tapText(tester, 'Davam et · 5 seçilib');
    expect(bodies(fake, 'PATCH', '/v1/me/profile'), [
      {'sectors': ['manicure', 'hair_color', 'cosmetology', 'tattoo', 'other']}
    ]);
    await drain(tester);
  });

  testWidgets('§3.8 preview is one node: label «önbaxış», value = labels / placeholder; '
      'primary label = visible text, disabled exposed', (tester) async {
    final h = tester.ensureSemantics();
    await pumpFlow(tester);
    final preview = find.byType(BookingPagePreview);
    expect(
        tester.getSemantics(preview),
        matchesSemantics(
            label: 'Online qeyd səhifənizin önbaxışı',
            value: 'İxtisas seçin — burada görünəcək'));
    expect(find.bySemanticsLabel('Ən azı birini seçin'), findsOneWidget);
    expect(tester.getSemantics(find.byType(FilledButton)),
        containsSemantics(label: 'Ən azı birini seçin', isEnabled: false, isButton: true));

    await pick(tester, 'Bərbər');
    await pick(tester, 'Manikür / Pedikür');
    expect(
        tester.getSemantics(preview),
        matchesSemantics(
            label: 'Online qeyd səhifənizin önbaxışı',
            value: 'Manikür / Pedikür, Bərbər'));
    expect(tester.getSemantics(find.byType(FilledButton)),
        containsSemantics(label: 'Davam et · 2 seçilib', isEnabled: true));
    h.dispose();
    await drain(tester);
  });

  testWidgets('§2/§3.8: no Back on Sector; every chip ≥ 44 × 44; «Keç» ≥ 44; '
      'one brand gradient (preview strip)', (tester) async {
    await pumpFlow(tester);
    expect(find.byType(IconButton), findsNothing);
    for (final e in find.byType(SectorChip).evaluate()) {
      final s = tester.getSize(find.byWidget(e.widget));
      expect(s.height, greaterThanOrEqualTo(44));
      expect(s.width, greaterThanOrEqualTo(44));
    }
    expect(find.byType(SectorChip), findsNWidgets(13));
    expect(tester.getSize(find.widgetWithText(TextButton, 'Keç')).height,
        greaterThanOrEqualTo(44));
    final gradients = tester
        .widgetList<DecoratedBox>(find.byType(DecoratedBox))
        .where((d) => d.decoration is BoxDecoration && (d.decoration as BoxDecoration).gradient != null);
    expect(gradients, hasLength(1));
    expect((gradients.single.decoration as BoxDecoration).gradient, AppGradient.brand);
    await drain(tester);
  });

  testWidgets('light theme: selected chip = accent.fill + text.onAccent, '
      'unselected = bg.surface + border.strong', (tester) async {
    await pumpWith(tester, (o) async => (200, blankMe.toJson()), dark: false);
    await pick(tester, 'Bərbər');
    const t = AppTokens.light;
    BoxDecoration deco(String l) => tester
        .widget<DecoratedBox>(find.descendant(of: chip(l), matching: find.byType(DecoratedBox)).first)
        .decoration as BoxDecoration;
    expect(deco('Bərbər').color, t.accentFill);
    expect(deco('Digər').color, t.bgSurface);
    expect((deco('Digər').border as Border).top.color, t.borderStrong);
    final label = tester.widget<DefaultTextStyle>(find
        .ancestor(of: find.text('Bərbər').last, matching: find.byType(DefaultTextStyle))
        .first);
    expect(label.style.color, t.textOnAccent);
    await drain(tester);
  });

  testWidgets('§3.3 at 320 pt × text scale 1.3 no chip label is truncated', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpAuth(tester, FakeBackend((o) async => (200, blankMe.toJson())),
        home: const OnboardingFlow(), me: blankMe, size: const Size(320, 640));
    for (final e in find.byType(SectorChip).evaluate()) {
      final label = (e.widget as SectorChip).label;
      final p = tester.renderObject<RenderParagraph>(
          find.descendant(of: find.byWidget(e.widget), matching: find.text(label)));
      expect(p.didExceedMaxLines, isFalse, reason: label);
    }
    expect(tester.takeException(), isNull);
    await drain(tester);
  });

  for (final (locale, none, multi, cta, count, empty, url) in [
    ('ru', 'Выберите хотя бы одну', 'Можно несколько', 'Продолжить · выбрано 1',
        'Выбрано: 1', 'Выберите специализацию — она появится здесь', 'sheasy.az/vashe-imya'),
    ('en', 'Pick at least one', 'Multiple choice', 'Continue · 1 selected', '1 selected',
        'Pick a specialization — it will show here', 'sheasy.az/your-name'),
  ]) {
    testWidgets('§7 texts in $locale', (tester) async {
      tester.view
        ..physicalSize = const Size(390, 1000)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          theme: AppTheme.dark,
          locale: Locale(locale),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: SectorStep(onDone: () {}),
        ),
      ));
      await settle(tester, 3);
      expect(find.text(none), findsOneWidget);
      expect(find.text(multi), findsOneWidget);
      expect(find.text(empty), findsOneWidget);
      expect(find.text(url), findsOneWidget);
      final first = (tester.widget<SectorChip>(find.byType(SectorChip).first)).label;
      await pick(tester, first);
      expect(find.text(cta), findsOneWidget);
      expect(find.text(count), findsOneWidget);
    });
  }

  test('§3.5 sectorIcon matches the icon table', () {
    expect({for (final c in sectorCodes) c: sectorIcon(c)}, {
      'manicure': LucideIcons.paintbrushVertical,
      'hair_cut': LucideIcons.scissors,
      'hair_color': LucideIcons.droplet,
      'eyelash': LucideIcons.eye,
      'cosmetology': LucideIcons.pipette,
      'massage': LucideIcons.stone,
      'makeup': LucideIcons.brush,
      'barber': LucideIcons.armchair,
      'tattoo': LucideIcons.anchor,
      'fitness': LucideIcons.dumbbell,
      'yoga': LucideIcons.flower2,
      'pilates': LucideIcons.personStanding,
      'other': LucideIcons.sparkle,
    });
  });
}
