import 'package:flutter/services.dart';

/// UI-22: 2–60 characters after trim; letters, space, `-'.`.
final _name = RegExp(r"^[\p{L} \-'.]{2,60}$", unicode: true);

bool isNameValid(String raw) => _name.hasMatch(raw.trim());

/// Digits of a phone field's text, or of a stored `+994XXXXXXXXX`, without the
/// country code. Never cut; whether they are a number is for [parseAzPhone]
/// and [isPhoneComplete].
String phoneDigits(String raw) => raw.replaceAll(RegExp(r'^\+994|\D'), '');

/// 9 digits, the first not 0. `994501234` is a number of the operator code 99.
bool isPhoneComplete(String digits) => RegExp(r'^[1-9]\d{8}$').hasMatch(digits);

/// The country code may have been typed after the fixed `+994`: such numbers
/// exist (code 99), so it is only a hint (TECH-75 rule 44).
bool startsWithCountryCode(String digits) => digits.startsWith('994');

/// What does not count in a number: spaces, hyphens, dashes and the minus sign,
/// round brackets, dots and the invisible text-direction marks iOS puts around
/// it.
const _separators =
    r'[\s\-\u2010-\u2015\u2212().\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]';

/// The one phone rule of the app (TECH-75 rule 33): the national digits of a
/// full Azerbaijani number or, as typed, of an unfinished one; `null` if it is
/// not an Azerbaijani number. Never cuts.
///
/// [trunkZero]: also takes `+994 (0) 50 …`, as the input fields do.
String? parseAzPhone(String raw, {bool trunkZero = false}) {
  final s = raw.replaceAll(RegExp(_separators), '');
  final full = RegExp(
      '^(?:(?:\\+|00)?994${trunkZero ? '0?' : ''}|0)?([1-9]\\d{8})\$');
  final match = full.firstMatch(s);
  if (match != null) return match[1];
  return RegExp(r'^(?!00)(?:\d{0,8}|0\d{8})$').hasMatch(s) ? s : null;
}

/// A text of the client search that is a number, not a name (rule 34).
bool looksLikePhone(String text) =>
    text.replaceAll(RegExp('$_separators|\\+'), '').contains(RegExp(r'^\d{3,}$'));

/// FB-06 rule 6: a number from the phone's contacts → 9 national digits, or
/// `null` if it is not a full Azerbaijani number.
String? azPhoneFromContact(String raw) {
  final digits = parseAzPhone(raw);
  return digits != null && isPhoneComplete(digits) ? digits : null;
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

/// Input of the four phone fields (TECH-75 rules 35–38): a number goes in whole
/// or not at all, and a full one does not change by adding digits, except when
/// the country code is typed again by hand. A full number that comes at once
/// replaces the whole field (TECH-140).
class AzPhoneInputFormatter extends TextInputFormatter {
  AzPhoneInputFormatter({required this.onInsert});

  /// More than one character came at once (paste, autofill, keyboard
  /// suggestion). `refused` → show `err_phone_not_az`; `onChanged` is not
  /// called then, the text stays.
  final void Function({required bool refused}) onInsert;

  static final _digit = RegExp(r'\d');

  /// A country code and an unfinished number after it.
  static final _code = RegExp(r'^(?:00)?994(?:0?[1-9]\d{0,7}|0)?$');

  /// The digits of the field while all of them were typed one by one. Only then
  /// `994501234` may be the start of `994501234567`; a number that came whole
  /// (saved, pasted, a contact) is of the operator code 99.
  String _typed = '';

  @override
  TextEditingValue formatEditUpdate(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final (:removed, :inserted) = _edit(oldValue, newValue);
    var digits = newValue.text.replaceAll(RegExp(r'\D'), '');
    final rawLength = digits.length;
    final old = phoneDigits(oldValue.text);
    final many = inserted.runes.length > 1;
    final byHand = !many && (rawLength <= 1 || old == _typed);
    final pasted = many ? parseAzPhone(inserted, trunkZero: true) : null;
    if (pasted != null && isPhoneComplete(pasted)) {
      onInsert(refused: false);
      _typed = '';
      final text = formatPhoneDigits(pasted);
      return TextEditingValue(
          text: text, selection: TextSelection.collapsed(offset: text.length));
    }
    if (inserted.isNotEmpty) {
      final codeGoesOn = byHand &&
          startsWithCountryCode(old) &&
          newValue.text == oldValue.text + inserted;
      final addsToFull = isPhoneComplete(old) &&
          !removed.contains(_digit) &&
          !codeGoesOn;
      final parsed = !inserted.contains(_digit) || addsToFull
          ? null
          : many
              ? parseAzPhone(newValue.text, trunkZero: true)
              // Typed: any 9 digits, or a full number with its «0» or country
              // code, which may be unfinished.
              : rawLength <= 9
                  ? digits
                  : parseAzPhone(digits, trunkZero: true) ??
                      (_code.hasMatch(digits) ? digits : null);
      if (many) onInsert(refused: parsed == null);
      if (parsed == null) return oldValue;
      digits = parsed;
    }
    _typed = byHand && digits.length == rawLength ? digits : '';
    final text = formatPhoneDigits(digits);
    final end = newValue.selection.end;
    var offset = text.length;
    if (end >= 0) {
      final before = newValue.text.substring(0, end).replaceAll(RegExp(r'\D'), '').length;
      // The dropped prefix stood in front of the cursor.
      final kept =
          (before - (rawLength - digits.length)).clamp(0, digits.length);
      offset = formatPhoneDigits(digits.substring(0, kept)).length;
    }
    return TextEditingValue(
        text: text, selection: TextSelection.collapsed(offset: offset));
  }

  /// What the edit took out and put in. An edit that is neither at the old
  /// cursor or selection nor a deletion replaces the whole text (autofill).
  static ({String removed, String inserted}) _edit(
      TextEditingValue oldValue, TextEditingValue newValue) {
    final before = oldValue.text, after = newValue.text;
    final s = oldValue.selection;
    if (s.isValid) {
      final tail = before.length - s.end;
      if (after.length >= s.start + tail &&
          after.startsWith(before.substring(0, s.start)) &&
          after.endsWith(before.substring(s.end))) {
        return (
          removed: s.textInside(before),
          inserted: after.substring(s.start, after.length - tail)
        );
      }
    }
    var same = 0;
    while (same < after.length &&
        same < before.length &&
        after[same] == before[same]) {
      same++;
    }
    return after.length < before.length && before.endsWith(after.substring(same))
        ? (removed: before, inserted: '')
        : (removed: before, inserted: after);
  }
}
