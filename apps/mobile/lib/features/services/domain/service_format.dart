import 'package:flutter/services.dart';
import 'package:sheasy/l10n/app_localizations.dart';

const _nb = ' ';

/// API `Money` ("30.00", "6290.50") → «30 ₼», «30,50 ₼», «6 290 ₼» (D-23).
String formatMoney(String amount) {
  final parts = amount.split('.');
  final frac = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
  final whole = parts[0]
      .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => _nb);
  return '${frac == '00' ? whole : '$whole,$frac'}$_nb₼';
}

/// Sums API `Money` strings exactly in minor units (no float drift) and
/// formats the total, e.g. ["30.50", "45.00"] → «75,50 ₼».
String sumMoney(Iterable<String> amounts) {
  var minor = 0;
  for (final a in amounts) {
    final parts = a.split('.');
    final whole = int.tryParse(parts[0]) ?? 0;
    final frac = parts.length > 1 ? int.tryParse(parts[1].padRight(2, '0').substring(0, 2)) ?? 0 : 0;
    minor += whole * 100 + frac;
  }
  final whole = minor ~/ 100;
  final frac = minor % 100;
  return formatMoney('$whole.${frac.toString().padLeft(2, '0')}');
}

/// 45 → «45 dəq», 60 → «1 saat», 90 → «1 saat 30 dəq».
String formatDuration(AppLocalizations l, int minutes) {
  final h = minutes ~/ 60, m = minutes % 60;
  if (h == 0) return l.duration_min(m);
  return m == 0 ? l.duration_h(h) : l.duration_hm(h, m);
}

/// Field text («10,5», «10.50») → API `Money` ("10.50"); null when empty,
/// malformed or outside 0–10000 (UI-23 rule 1).
String? parseMoneyInput(String text) {
  final m = RegExp(r'^(\d{1,5})(?:[.,](\d{0,2}))?$').firstMatch(text.trim());
  if (m == null) return null;
  final whole = int.parse(m[1]!);
  final frac = (m[2] ?? '').padRight(2, '0');
  if (whole > 10000 || (whole == 10000 && frac != '00')) return null;
  return '$whole.$frac';
}

/// API `Money` → text for the field: "30.00" → «30», "30.50" → «30,50».
String moneyToInput(String amount) =>
    amount.replaceFirst(RegExp(r'\.00$'), '').replaceFirst('.', ',');

/// Digits plus one separator («,» or «.»), at most 2 decimals, 5 integer digits.
class MoneyInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue v) {
    final raw = v.text.replaceAll(RegExp(r'[^0-9.,]'), '');
    final i = raw.indexOf(RegExp(r'[.,]'));
    var s = raw;
    if (i < 0) {
      if (raw.length > 5) s = raw.substring(0, 5);
    } else {
      final whole = raw.substring(0, i);
      final frac = raw.substring(i + 1).replaceAll(RegExp(r'[.,]'), '');
      s = '${whole.length > 5 ? whole.substring(0, 5) : whole}${raw[i]}'
          '${frac.length > 2 ? frac.substring(0, 2) : frac}';
    }
    if (s == v.text) return v;
    return TextEditingValue(
        text: s, selection: TextSelection.collapsed(offset: s.length));
  }
}
