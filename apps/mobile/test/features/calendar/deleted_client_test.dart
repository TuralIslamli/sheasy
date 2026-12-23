import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as models;
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/storage/secure_cache.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/calendar_screen.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_card.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/features/calendar/presentation/widgets/contact_actions.dart';
import 'package:sheasy/features/calendar/presentation/widgets/price_sheet.dart';
import 'package:sheasy/features/home/presentation/home_screen.dart';
import 'package:sheasy/features/home/presentation/widgets/today_summary_card.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/l10n/app_localizations.dart';

import '../../core/widgets/visual_check.dart';
import '../../test_me.dart';
import '../schedule/schedule_harness.dart' show conflict;
import 'appointments_harness.dart';

class _MemoryCache extends SecureCache {
  final data = <dynamic, Object?>{};
  @override
  Future<Box<T>> open<T>(String name) async => _MapBox<T>(data);
}

class _MapBox<T> implements Box<T> {
  _MapBox(this._data);
  final Map<dynamic, Object?> _data;
  @override
  T? get(dynamic key, {T? defaultValue}) => _data[key] as T? ?? defaultValue;
  @override
  Future<void> putAll(Map<dynamic, T> entries) async => _data.addAll(entries);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// CLIENT-02 M8, M11, M14, M15: an appointment whose client was deleted.
void main() {
  setUpAll(initBakuTime);

  // Friday 5 Jun 2026, 13:00 Baku.
  final clock = DateTime.utc(2026, 6, 5, 9);
  final today = DateTime(2026, 6, 5);
  const deleted = 'Silinmiş müştəri';
  const tall = Size(390, 1400);

  Map<String, Object?> pending({String source = 'manual'}) => appt(
      id: 'next',
      startsAt: '2026-06-05T10:00:00Z',
      endsAt: '2026-06-05T11:00:00Z',
      clientName: null,
      source: source);
  Map<String, Object?> unclosed({String status = 'scheduled'}) => appt(
      id: 'past',
      startsAt: '2026-06-05T07:00:00Z',
      endsAt: '2026-06-05T08:00:00Z',
      clientName: null,
      status: status,
      priceAmount: '40.50');
  Appointment parse(Map<String, Object?> json) =>
      Appointment.fromApi(models.Appointment.fromJson(json));

  /// «Silinmiş müştəri», «?», no number and no way to contact.
  void expectDeleted(WidgetTester tester, Finder root) {
    Finder inRoot(Finder f) => find.descendant(of: root, matching: f);
    expect(inRoot(find.text(deleted)), findsOneWidget);
    expect(inRoot(find.text('?')), findsOneWidget);
    expect(inRoot(find.byType(IconButton)), findsNothing);
    expect(inRoot(find.byIcon(LucideIcons.phone)), findsNothing);
    expect(inRoot(find.byIcon(LucideIcons.messageCircle)), findsNothing);
    expect(inRoot(find.textContaining('+994')), findsNothing);
    final t = tester.element(root).tokens;
    expect(textColor(tester, inRoot(find.text(deleted))), t.textSecondary);
    expect(textColor(tester, inRoot(find.text('?'))), t.textPrimary);
  }

  test('client: null parses to no id, no name, «?»', () {
    final a = parse(pending());
    expect((a.clientId, a.clientName, a.clientPhone), (null, null, null));
    expect(a.initials, '?');
  });

  for (final dark in [true, false]) {
    testWidgets('Home: pending and unclosed cards, dark: $dark', (tester) async {
      await pumpScreen(tester,
          api: AppointmentsApi([pending(), unclosed()]),
          overrides: [bookedMe],
          dark: dark,
          size: tall,
          home: HomeScreen(clock: clock));
      expectDeleted(tester, find.byType(AppointmentCard));
      expect(
          find.descendant(
              of: find.byKey(const ValueKey('past')), matching: find.text(deleted)),
          findsOneWidget);
      // Not dimmed: the income is real.
      expect(
          find.descendant(
              of: find.byType(AppointmentCard), matching: find.byType(Opacity)),
          findsNothing);
    });

    testWidgets('Calendar card, then the sheet, dark: $dark', (tester) async {
      await pumpScreen(tester,
          api: AppointmentsApi([unclosed(status: 'completed')]),
          dark: dark,
          size: tall,
          home: CalendarScreen(clock: clock));
      expectDeleted(tester, find.byType(AppointmentCard));
      await tester.tap(find.text(deleted));
      await tester.pumpAndSettle();
      final sheet = find.byType(AppointmentDetailSheet);
      expectDeleted(tester, sheet);
      expect(find.byType(ContactActions), findsNothing);
      expect(find.descendant(of: sheet, matching: find.text('Zəng et')), findsNothing);
      expect(find.text('Nömrə yoxdur'), findsNothing);
      // The correction of its price names it too.
      await tester.tap(find.descendant(
          of: sheet, matching: find.byIcon(LucideIcons.pencil)));
      await tester.pumpAndSettle();
      expect(
          find.descendant(
              of: find.byType(PriceSheet),
              matching: find.text('$deleted · Manikür · 5 iyun, 11:00')),
          findsOneWidget);
    });
  }

  testWidgets('Home reads it from the phone cache without a network',
      (tester) async {
    final cache = _MemoryCache();
    final api = AppointmentsApi([pending()]);
    Future<void> open() => pumpScreen(tester,
        api: api,
        overrides: [bookedMe, secureCacheProvider.overrideWithValue(cache)],
        size: tall,
        home: HomeScreen(clock: clock));
    await open();
    await tester.pumpWidget(const SizedBox());
    api.offline = true;
    await open();
    expect(cache.data, isNotEmpty);
    expectDeleted(tester, find.byType(AppointmentCard));
  });

  testWidgets('M11: «Tamamlandı» on Home closes it and «Məbləğ» counts it',
      (tester) async {
    final api = AppointmentsApi([unclosed()]);
    await pumpScreen(tester,
        api: api,
        overrides: [bookedMe],
        size: tall,
        home: HomeScreen(clock: clock));
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('past')), matching: find.text('Tamamlandı')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(api.statusBodies(), [
      {'status': 'completed', 'priceAmount': '40.50'}
    ]);
    expect(
        find.descendant(
            of: find.byType(TodaySummaryCard),
            matching: find.textContaining('40,50')),
        findsOneWidget);
  });

  for (final gone in [true, false]) {
    testWidgets('M14: hint after cancelling an online one, deleted: $gone',
        (tester) async {
      final json = gone
          ? pending(source: 'online')
          : appt(
              id: 'next',
              startsAt: '2026-06-05T10:00:00Z',
              endsAt: '2026-06-05T11:00:00Z',
              source: 'online');
      final range = DateRange(today, today);
      await pumpScreen(tester,
          api: AppointmentsApi([json]),
          home: Consumer(builder: (context, ref, _) {
            ref.watch(appointmentsProvider(range));
            return TextButton(
                onPressed: () => showAppointmentDetail(context,
                    appointment: parse(json), range: range, clock: clock),
                child: const Text('open'));
          }));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ləğv et'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ləğv et').last);
      await tester.pumpAndSettle();
      expect(find.text('Ləğv edildi'), findsOneWidget);
      expect(find.textContaining('Müştəriyə xəbər verin'),
          gone ? findsNothing : findsOneWidget);
    });
  }

  testWidgets('conflict row: the name in the line and in the label, no call',
      (tester) async {
    final semantics = tester.ensureSemantics();
    final c = ScheduleConflict.fromJson(conflict('a1', name: null));
    expect((c.clientId, c.clientName, c.clientPhone), (null, null, null));
    await pumpScreen(tester,
        api: AppointmentsApi([]),
        home: ConflictListItem(conflict: c, onOpen: () {}));
    expect(find.text('12:00 – 12:45 · $deleted'), findsOneWidget);
    expect(find.text('Zəng et'), findsNothing);
    expect(find.bySemanticsLabel(RegExp(', $deleted, Manikür, ')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('screen reader: the card and the sheet say «$deleted», not «?»',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await pumpScreen(tester,
        api: AppointmentsApi([unclosed(status: 'completed')]),
        size: tall,
        home: CalendarScreen(clock: clock));
    Finder label(String s) => find.bySemanticsLabel(RegExp(RegExp.escape(s)));
    expect(label(deleted), findsWidgets);
    expect(label('?'), findsNothing);
    await tester.tap(find.text(deleted));
    await tester.pumpAndSettle();
    expect(label(deleted), findsWidgets);
    expect(label('?'), findsNothing);
    semantics.dispose();
  });

  for (final lang in ['az', 'ru', 'en']) {
    testWidgets('320×568 $lang: the card fits; text ×2 does not overflow',
        (tester) async {
      final name = lookupAppLocalizations(Locale(lang)).client_deleted;
      final a =
          parse({...unclosed(status: 'completed'), 'priceAmount': '45.00'});
      Future<void> pump() => pumpScreen(tester,
          api: AppointmentsApi([]),
          locale: Locale(lang),
          size: const Size(320, 568),
          home: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(children: [
                AppointmentCard(appointment: a, onTap: () {}),
                ConflictListItem(
                    conflict: ScheduleConflict.fromJson(conflict('a1', name: null)),
                    onOpen: () {}),
              ])));
      await pump();
      await loadInter(tester);
      expect(
          tester
              .renderObject<RenderParagraph>(find.descendant(
                  of: find.text(name), matching: find.byType(RichText)))
              .didExceedMaxLines,
          isFalse);
      useTextScale(tester, 2);
      await pump();
      expect(tester.takeException(), isNull);
      expectNotCut(tester, find.byType(ConflictListItem));
    });
  }
}
