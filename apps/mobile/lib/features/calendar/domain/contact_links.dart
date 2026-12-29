import 'package:intl/intl.dart';
import 'package:flutter/widgets.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// `https://wa.me/<digits>[?text=…]` (UI-32 rule 3).
abstract final class WhatsAppLink {
  static Uri build(String phoneE164, [String? text]) {
    final digits = phoneE164.replaceAll(RegExp(r'\D'), '');
    final base = 'https://wa.me/$digits';
    return Uri.parse(
        text == null ? base : '$base?text=${Uri.encodeComponent(text)}');
  }
}

/// The reminder the master edits in WhatsApp (UI-32 rule 5). Date and time
/// are Asia/Baku whatever the device zone.
abstract final class ReminderText {
  /// The client types their own name in online booking: one that reads like a
  /// link, address or number must not go out from the master's WhatsApp
  /// (TECH-54). The digit rule is the one of the booking page and the server,
  /// plus round brackets. Full-width `．。｡＠／` work as links too (TECH-65).
  static final _contact = RegExp(
      r'[/@／＠]|\S[.．。｡]\S|\p{Nd}(?:[\s\p{Pd}()]*\p{Nd}){6,}',
      unicode: true);

  static bool looksLikeContact(String name) => _contact.hasMatch(name);

  static String greeting(String locale, String clientName) {
    final l = lookupAppLocalizations(Locale(locale));
    return looksLikeContact(clientName)
        ? l.wa_greeting_no_name
        : l.wa_greeting(clientName);
  }

  static String build({
    required String locale,
    required String clientName,
    required String serviceName,
    required DateTime startsAt,
    String? masterName,
  }) {
    final l = lookupAppLocalizations(Locale(locale));
    final baku = toBaku(startsAt);
    final date = DateFormat('d MMMM, EEEE', locale).format(baku);
    final time = formatBakuTime(startsAt);
    final greeting = ReminderText.greeting(locale, clientName);
    return masterName == null || masterName.isEmpty
        ? l.wa_reminder_no_name(greeting, date, time, serviceName)
        : l.wa_reminder(greeting, date, time, serviceName, masterName);
  }
}
