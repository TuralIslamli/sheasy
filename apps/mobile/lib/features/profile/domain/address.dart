/// FB-11: the client copy of the server's address rules (the server decides).
library;

const addressMaxLength = 200;

enum AddressError { format, link, tooLong, tooShort }

final _spaces = RegExp(r'\p{White_Space}+', unicode: true);
final _edgeSpace = RegExp(r'^ | $');
final _emojiZwj =
    RegExp('[\\p{So}\\p{Sk}\u{FE0F}]\u{200D}(?=\\p{So})', unicode: true);
final _invisible =
    RegExp(r'[\p{Cf}\p{Cc}\u115F\u1160\u3164\uFFA0]', unicode: true);
final _letterOrDigit = RegExp(r'[\p{L}\p{Nd}]', unicode: true);
final _link = RegExp(r'://|www\.|@|\p{Nd}(?:[\s\p{Pd}()]*\p{Nd}){8,}',
    caseSensitive: false, unicode: true);

/// One line: every run of whitespace is one space. Not `trim()`, which would
/// silently drop an invisible U+FEFF.
String normalizeAddress(String raw) =>
    raw.replaceAll(_spaces, ' ').replaceAll(_edgeSpace, '');

/// The error to show, in the priority of M11-settings. «Too short» and «no
/// letter or digit» wait until the field was left ([left]).
AddressError? addressError(String raw, {bool left = true}) {
  final a = normalizeAddress(raw);
  if (a.isEmpty) return null;
  if (_invisible.hasMatch(a.replaceAll(_emojiZwj, '')) ||
      (left && !_letterOrDigit.hasMatch(a))) {
    return AddressError.format;
  }
  if (_link.hasMatch(a)) return AddressError.link;
  final length = a.runes.length;
  if (length > addressMaxLength) return AddressError.tooLong;
  return left && length < 5 ? AddressError.tooShort : null;
}

/// `details.fields[].code` of the server for `address`.
AddressError addressErrorFromCode(String code) => switch (code) {
      'too_short' => AddressError.tooShort,
      'too_long' => AddressError.tooLong,
      'pattern' => AddressError.link,
      _ => AddressError.format,
    };
