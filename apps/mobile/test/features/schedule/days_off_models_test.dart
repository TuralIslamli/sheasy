import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';

void main() {
  final today = DateTime(2026, 12, 6);

  group('validateDayOff (UI-31 rule 2)', () {
    test('a valid range', () {
      expect(validateDayOff(today, DateTime(2026, 12, 20), DateTime(2027, 1, 5)), isNull);
    });

    test('today as start is fine', () {
      expect(validateDayOff(today, today, today), isNull);
    });

    test('end before start', () {
      expect(validateDayOff(today, DateTime(2026, 12, 20), DateTime(2026, 12, 19)),
          DayOffError.endBeforeStart);
    });

    test('start in the past', () {
      expect(validateDayOff(today, DateTime(2026, 12, 5), DateTime(2026, 12, 9)),
          DayOffError.past);
    });

    test('an ongoing range may keep its past start', () {
      expect(
          validateDayOff(today, DateTime(2026, 11, 20), DateTime(2026, 12, 10),
              startLocked: true),
          isNull);
    });

    test('exactly 365 days between start and end is allowed, 366 is too long', () {
      expect(validateDayOff(today, today, DateTime(2027, 12, 6)), isNull);
      expect(validateDayOff(today, today, DateTime(2027, 12, 7)), DayOffError.tooLong);
    });

    test('end beyond today + 365', () {
      expect(validateDayOff(today, DateTime(2027, 12, 6), DateTime(2027, 12, 7)),
          DayOffError.beyondHorizon);
    });
  });

  test('server reasons map to the same errors', () {
    expect(dayOffErrorFromReason('start_in_past'), DayOffError.past);
    expect(dayOffErrorFromReason('end_before_start'), DayOffError.endBeforeStart);
    expect(dayOffErrorFromReason('too_long'), DayOffError.tooLong);
    expect(dayOffErrorFromReason('beyond_horizon'), DayOffError.beyondHorizon);
    expect(dayOffErrorFromReason('new_reason'), isNull);
  });

  group('DayOff', () {
    DayOff parse(String start, String end, {String? label}) => DayOff.fromJson({
          'id': 'd1',
          'startDate': start,
          'endDate': end,
          'label': label,
        });

    test('ongoing: started before today and not over', () {
      expect(parse('2026-11-20', '2026-12-10').isOngoing(today), isTrue);
      expect(parse('2026-11-20', '2026-12-06').isOngoing(today), isTrue);
      expect(parse('2026-12-06', '2026-12-10').isOngoing(today), isFalse);
      expect(parse('2026-12-31', '2026-12-31').isOngoing(today), isFalse);
    });

    test('single day and length', () {
      final d = parse('2026-12-20', '2027-01-05');
      expect(d.isSingle, isFalse);
      expect(d.days, 17);
      expect(parse('2026-12-31', '2026-12-31').isSingle, isTrue);
    });

    test('an empty label reads as no label', () {
      expect(parse('2026-12-31', '2026-12-31', label: '  ').label, isNull);
      expect(parse('2026-12-31', '2026-12-31', label: 'Toy').label, 'Toy');
    });
  });

  test('formatYmd and parseYmd round-trip with zero padding', () {
    expect(formatYmd(DateTime(2027, 1, 5)), '2027-01-05');
    expect(parseYmd('2027-01-05'), DateTime(2027, 1, 5));
  });

  test('daysBetween counts calendar days', () {
    expect(daysBetween(DateTime(2026, 12, 6), DateTime(2027, 12, 6)), 365);
    expect(addDays(DateTime(2026, 12, 6), 365), DateTime(2027, 12, 6));
  });

  test('ScheduleConflicts.hidden = total beyond the first page', () {
    ScheduleConflict item() => ScheduleConflict.fromJson({
          'appointmentId': 'a1',
          'startsAt': '2026-12-15T08:00:00Z',
          'endsAt': '2026-12-15T08:45:00Z',
          'localDate': '2026-12-15',
          'localTime': '12:00',
          'serviceName': 'Manikür',
          'source': 'manual',
          'client': {'id': 'c1', 'name': 'Leyla', 'phoneNumber': null},
          'reason': 'day_off',
        });
    expect(ScheduleConflicts(total: 120, items: [for (var i = 0; i < 100; i++) item()]).hidden, 20);
    expect(ScheduleConflicts(total: 3, items: [item(), item(), item()]).hidden, 0);
    expect(item().clientPhone, isNull);
    expect(item().reason, ConflictReason.dayOff);
  });
}
