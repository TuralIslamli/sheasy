import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

TimeOfDayMinutes _t(String s) => TimeOfDayMinutes.tryParse(s)!;
WorkBreak _b(String a, String z) => WorkBreak(start: _t(a), end: _t(z));

DayState _day({
  bool on = true,
  String start = '10:00',
  String end = '19:00',
  List<WorkBreak> breaks = const [],
}) =>
    DayState(isWorking: on, start: _t(start), end: _t(end), breaks: [...breaks]);

/// Fixture W: Mon–Sat 10:00–19:00, no breaks, Sun off.
WeekState _w({Map<int, DayState> override = const {}}) =>
    [for (var i = 0; i < 7; i++) override[i] ?? _day(on: i < 6)];

void main() {
  group('commonBreak', () {
    test('none without breaks', () => expect(commonBreak(_w()), isNull));

    test('majority wins', () {
      final w = _w(override: {
        for (var i = 0; i < 4; i++) i: _day(breaks: [_b('13:00', '14:00')]),
        4: _day(breaks: [_b('12:00', '12:30')]),
      });
      expect(commonBreak(w), _b('13:00', '14:00'));
      expect(daysWith(w, _b('13:00', '14:00')), {0, 1, 2, 3});
    });

    test('tie -> earliest start (AC-C9)', () {
      final w = _w(override: {
        0: _day(breaks: [_b('13:00', '14:00')]),
        1: _day(breaks: [_b('13:00', '14:00')]),
        2: _day(breaks: [_b('12:00', '12:30')]),
        3: _day(breaks: [_b('12:00', '12:30')]),
      });
      expect(commonBreak(w), _b('12:00', '12:30'));
    });

    test('one break on 1 of 6 working days is not common (AC-C10)', () {
      final w = _w(override: {0: _day(breaks: [_b('13:00', '14:00')])});
      expect(commonBreak(w), isNull);
    });

    test('single working day with a break is common (AC-C10)', () {
      final w = [
        _day(breaks: [_b('13:00', '14:00')]),
        for (var i = 1; i < 7; i++) _day(on: false),
      ];
      expect(commonBreak(w), _b('13:00', '14:00'));
    });

    test('days off are ignored', () {
      final off = _day(on: false, breaks: [_b('13:00', '14:00')]);
      final w = _w(override: {6: off, 5: off});
      expect(commonBreak(w), isNull);
    });
  });

  group('applyCommonBreak', () {
    test('adds to selected working days only', () {
      final out = applyCommonBreak(_w(),
          next: _b('13:00', '14:00'), days: {0, 1, 6});
      expect(out[0].breaks, [_b('13:00', '14:00')]);
      expect(out[1].breaks, [_b('13:00', '14:00')]);
      expect(out[2].breaks, isEmpty);
      expect(out[6].breaks, isEmpty); // day off untouched
    });

    test('replaces old, keeps other breaks sorted (AC-C6)', () {
      final w = _w(override: {
        0: _day(breaks: [_b('11:00', '11:15'), _b('13:00', '14:00')]),
        1: _day(breaks: [_b('13:00', '14:00')]),
      });
      final out = applyCommonBreak(w,
          old: _b('13:00', '14:00'), next: _b('13:15', '14:15'), days: {0, 1});
      expect(out[0].breaks, [_b('11:00', '11:15'), _b('13:15', '14:15')]);
      expect(out[1].breaks, [_b('13:15', '14:15')]);
    });

    test('does not mutate the input week', () {
      final w = _w();
      applyCommonBreak(w, next: _b('13:00', '14:00'), days: {0});
      expect(w[0].breaks, isEmpty);
    });

    test('same value -> sameWeek', () {
      final w = _w(override: {0: _day(breaks: [_b('13:00', '14:00')])});
      final out = applyCommonBreak(w,
          old: _b('13:00', '14:00'), next: _b('13:00', '14:00'), days: {0});
      expect(sameWeek(out, w), isTrue);
    });
  });

  group('removeBreak', () {
    test('removes only from selected days', () {
      final w = _w(override: {
        for (var i = 0; i < 6; i++) i: _day(breaks: [_b('13:00', '14:00')]),
      });
      final out = removeBreak(w, _b('13:00', '14:00'), {0, 1, 2, 3, 4});
      expect(out[4].breaks, isEmpty);
      expect(out[5].breaks, [_b('13:00', '14:00')]);
    });
  });

  group('notFitting', () {
    final c = _b('13:00', '14:00');

    test('outside hours (AC-V3)', () {
      final w = _w(override: {5: _day(end: '13:00')});
      expect(notFitting(w, next: c, days: {0, 5}), {5});
    });

    test('break touching the day edge does not fit', () {
      final w = _w(override: {0: _day(end: '14:00')});
      expect(notFitting(w, next: c, days: {0}), {0});
    });

    test('overlap with another break (AC-V4)', () {
      final w = _w(override: {0: _day(breaks: [_b('12:30', '13:30')])});
      expect(notFitting(w, next: c, days: {0, 1}), {0});
    });

    test('touching another break is accepted (AC-V8)', () {
      final w = _w(override: {0: _day(breaks: [_b('12:00', '13:00')])});
      expect(notFitting(w, next: c, days: {0}), isEmpty);
    });

    test('4th break (AC-V6)', () {
      final w = _w(override: {
        0: _day(breaks: [_b('11:00', '11:15'), _b('12:00', '12:15'), _b('16:00', '16:15')]),
      });
      expect(notFitting(w, next: c, days: {0}), {0});
    });

    test('replacing the old value does not overlap itself (AC-V5)', () {
      final w = _w(override: {0: _day(breaks: [c])});
      expect(notFitting(w, old: c, next: _b('13:00', '13:30'), days: {0}), isEmpty);
    });

    // A day that already has exactly [next] keeps one copy, not a duplicate:
    // e.g. only Monday has 13:00–14:00 (no common break, AC-C10) and the
    // master applies the default 13:00–14:00 to all days.
    test('day that already has the new value fits, no duplicate', () {
      final w = _w(override: {0: _day(breaks: [c])});
      expect(notFitting(w, next: c, days: {0, 1}), isEmpty);
      expect(applyCommonBreak(w, next: c, days: {0, 1})[0].breaks, [c]);
    });

    test('old replaced by a value the day already has: one copy', () {
      final n = _b('12:00', '12:30');
      final w = _w(override: {0: _day(breaks: [n, c])});
      expect(notFitting(w, old: c, next: n, days: {0}), isEmpty);
      expect(applyCommonBreak(w, old: c, next: n, days: {0})[0].breaks, [n]);
    });
  });

  group('copyDay', () {
    test('replaces hours and breaks, day off becomes working (AC-C13..C15)', () {
      final w = _w(override: {
        0: _day(start: '09:00', end: '18:00', breaks: [_b('13:00', '14:00')]),
        1: _day(breaks: [_b('11:00', '11:15'), _b('16:00', '16:30')]),
      });
      final out = copyDay(w, 0, {1, 6});
      for (final i in [1, 6]) {
        expect(out[i].isWorking, isTrue);
        expect(out[i].start, _t('09:00'));
        expect(out[i].end, _t('18:00'));
        expect(out[i].breaks, [_b('13:00', '14:00')]);
      }
      expect(out[2].start, _t('10:00')); // not selected
    });

    test('copies are independent lists', () {
      final w = _w(override: {0: _day(breaks: [_b('13:00', '14:00')])});
      final out = copyDay(w, 0, {1});
      out[1].breaks.clear();
      expect(out[0].breaks, hasLength(1));
    });
  });
}
