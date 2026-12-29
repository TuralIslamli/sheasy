import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/domain/contact_links.dart';

void main() {
  setUpAll(() async {
    initBakuTime();
    await initializeDateFormatting();
  });

  group('WhatsAppLink.build', () {
    test('no text → digits only, no query', () {
      expect(WhatsAppLink.build('+994501234567').toString(),
          'https://wa.me/994501234567');
    });

    test('encodes & ? # space newline and Azerbaijani letters; decode = input', () {
      const text = 'a&b?c#d e\nə ş ç ğ ı ö ü + %';
      final uri = WhatsAppLink.build('+994501234567', text);
      expect(uri.toString(),
          'https://wa.me/994501234567?text=${Uri.encodeComponent(text)}');
      expect(uri.queryParameters['text'], text);
      expect(uri.queryParameters.length, 1);
    });
  });

  group('ReminderText.build', () {
    // 14:30 in Baku. The instant is the same whatever the device zone.
    final utc = DateTime.utc(2026, 12, 5, 10, 30);

    String build(String locale, {String? master = 'Aynur', DateTime? at}) =>
        ReminderText.build(
          locale: locale,
          clientName: 'Aysel',
          serviceName: 'Manikür',
          startsAt: at ?? utc,
          masterName: master,
        );

    test('AZ with the master name', () {
      expect(build('az'),
          'Salam, Aysel! Qeydinizi xatırladıram: 5 dekabr, şənbə, saat 14:30, Manikür. Görüşənədək! Aynur');
    });

    test('AZ without displayName ends at «Görüşənədək!»', () {
      expect(build('az', master: null),
          'Salam, Aysel! Qeydinizi xatırladıram: 5 dekabr, şənbə, saat 14:30, Manikür. Görüşənədək!');
      expect(build('az', master: ''), build('az', master: null));
    });

    test('RU', () {
      expect(build('ru'),
          'Здравствуйте, Aysel! Напоминаю о записи: 5 декабря, суббота, в 14:30, Manikür. До встречи! Aynur');
      expect(build('ru', master: null),
          'Здравствуйте, Aysel! Напоминаю о записи: 5 декабря, суббота, в 14:30, Manikür. До встречи!');
    });

    test('EN', () {
      expect(build('en'),
          'Hi Aysel! A reminder of your appointment: 5 December, Saturday at 14:30, Manikür. See you! Aynur');
      expect(build('en', master: null),
          'Hi Aysel! A reminder of your appointment: 5 December, Saturday at 14:30, Manikür. See you!');
    });

    test('TECH-54: ordinary names keep the greeting', () {
      for (final name in [
        'Aysel 2',
        'Leyla (qonşu)',
        'Ayşə-Nur',
        'Əli',
        'Aysel',
        'Əli Məmmədov',
        'Aysel (2) 1234',
        'Aysel 🌸',
        'Aysel 123456',
        'Dr. Leyla',
      ]) {
        expect(ReminderText.looksLikeContact(name), isFalse, reason: name);
      }
    });

    test('TECH-54: names that look like a link or number are left out', () {
      for (final name in [
        'win.az',
        't.me/x',
        'win/az',
        'a@b',
        'A.Məmmədova',
        'Aysel 055 123 45 67',
        '0551234567',
        '+994-55-123-45-67',
        '055–123–45–67',
        '٠٥٥١٢٣٤',
        'win．az',
        'win。az',
        'win｡az',
        'ali＠x',
        'win／az',
        '050(12)34(56)78',
      ]) {
        expect(ReminderText.looksLikeContact(name), isTrue, reason: name);
      }
    });

    test('TECH-54: greeting without the name, the rest unchanged', () {
      for (final (locale, named, plain) in [
        ('az', 'Salam, Aysel!', 'Salam!'),
        ('ru', 'Здравствуйте, Aysel!', 'Здравствуйте!'),
        ('en', 'Hi Aysel!', 'Hi!'),
      ]) {
        for (final master in ['Aynur', null]) {
          final withName = build(locale, master: master);
          expect(withName, startsWith('$named '));
          expect(
              ReminderText.build(
                  locale: locale,
                  clientName: 'win.az',
                  serviceName: 'Manikür',
                  startsAt: utc,
                  masterName: master),
              withName.replaceFirst(named, plain));
        }
      }
    });

    test('time is Baku time for any input zone, also across midnight', () {
      expect(build('az', at: DateTime.parse('2026-12-05T14:30:00+04:00')),
          build('az'));
      // 21:30Z on the 5th is 01:30 on the 6th in Baku.
      expect(build('az', at: DateTime.utc(2026, 12, 5, 21, 30)),
          contains('6 dekabr, bazar, saat 01:30'));
    });
  });
}
