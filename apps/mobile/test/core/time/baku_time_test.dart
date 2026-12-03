import 'package:flutter_test/flutter_test.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  setUpAll(initBakuTime);

  test('2026-12-02T06:00:00Z is 10:00 in Baku with device tz Europe/London', () {
    tz.setLocalLocation(tz.getLocation('Europe/London'));
    final t = DateTime.parse('2026-12-02T06:00:00Z');
    expect(t.isUtc, isTrue);
    expect(formatBakuTime(t), '10:00');
    expect(toBaku(t).day, 2);
  });

  test('a local DateTime is converted by its instant, not its wall clock', () {
    final utc = DateTime.utc(2026, 12, 2, 22, 30);
    expect(formatBakuTime(utc.toLocal()), '02:30');
  });
}
