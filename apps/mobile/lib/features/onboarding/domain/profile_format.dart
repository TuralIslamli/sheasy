import 'package:flutter/services.dart';

/// UI-22: 2–60 characters after trim; letters, space, `-'.`.
final _name = RegExp(r"^[\p{L} \-'.]{2,60}$", unicode: true);

bool isNameValid(String raw) => _name.hasMatch(raw.trim());

/// Digits of the editable part after the fixed `+994` (max 9).
String phoneDigits(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  // Pasted full numbers: «+994 50 …» or «050 …».
  if (d.length > 9 && d.startsWith('994')) d = d.substring(3);
  if (d.length > 9 && d.startsWith('0')) d = d.substring(1);
  return d.length > 9 ? d.substring(0, 9) : d;
}

/// FB-06 rule 6: a number from the phone's contacts → 9 national digits, or
/// `null` if it is not a `+994` number. Strict: never truncates (unlike
/// [phoneDigits], which is for typing).
String? azPhoneFromContact(String raw) {
  final s = raw.replaceAll(
      RegExp(r'[\s\-().\u200E\u200F\u202A-\u202E\u2066-\u2069]'), '');
  return RegExp(r'^(?:\+994|00994|994|0)?([1-9]\d{8})$').firstMatch(s)?.group(1);
}

/// `XX XXX-XX-XX`.
String formatPhoneDigits(String d) {
  final b = StringBuffer();
  for (var i = 0; i < d.length; i++) {
    if (i == 2) b.write(' ');
    if (i == 5 || i == 7) b.write('-');
    b.write(d[i]);
  }
  return b.toString();
}

/// Contact phone: any `+994` + 9 digits, landlines included (release-1 §6.1 rule 2).
class AzPhoneInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final nonDigit = RegExp(r'\D');
    final raw = newValue.text.replaceAll(nonDigit, '');
    // D-218: a 10th digit is refused, not traded for another one. Only a full
    // number may be longer, by its «994» or «0».
    if (raw.length > 9 && !RegExp(r'^(994|0|9940)\d{9}$').hasMatch(raw)) {
      return oldValue;
    }
    final digits = phoneDigits(raw);
    final text = formatPhoneDigits(digits);
    final end = newValue.selection.end;
    var offset = text.length;
    if (end >= 0) {
      final before =
          newValue.text.substring(0, end).replaceAll(nonDigit, '').length;
      // The dropped prefix stood in front of the cursor.
      final kept =
          (before - (raw.length - digits.length)).clamp(0, digits.length);
      offset = formatPhoneDigits(digits.substring(0, kept)).length;
    }
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: offset));
  }
}
