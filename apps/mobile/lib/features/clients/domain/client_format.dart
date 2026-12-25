import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Client name (Tural, 22.12): any visible characters — digits, brackets,
/// emoji — 2–60 after trimming and collapsing spaces, counted in code points
/// like the server.
bool isClientNameValid(String raw) {
  final n = raw.trim().replaceAll(RegExp(r'\s+'), ' ').runes.length;
  return n >= 2 && n <= 60;
}

/// The same name to the eye (TECH-75 rule 25): case, extra spaces and the kind
/// of apostrophe do not count.
bool isSameClientName(String a, String b) {
  String plain(String s) => s
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .replaceAll(RegExp('[\u2018\u2019\u02BC]'), "'")
      .toLowerCase();
  return plain(a) == plain(b);
}

/// Text for a server field code of a client name (`client.name`, `name`).
String clientNameError(AppLocalizations l, String code) => switch (code) {
      'format' => l.err_name_chars, // an invisible character (TECH-06)
      'pattern' => l.err_name_invalid, // the old letters-only rule
      _ => l.err_client_name,
    };

/// «LM» — first letters of the first two words, upper case. A whole code
/// point, not a UTF-16 unit: «🌸 Nərmin» must not become half an emoji.
String initialsOf(String name) => name
    .trim()
    .split(RegExp(r'\s+'))
    .take(2)
    .map(initialOf)
    .join();

/// First letter of [word] in Azerbaijani upper case, whatever the app language:
/// «i» → «İ» (`toUpperCase` gives «I»; «ı» → «I» is already right).
String initialOf(String word) {
  if (word.isEmpty) return '';
  final first = String.fromCharCode(word.runes.first);
  return first == 'i' ? 'İ' : first.toUpperCase();
}

/// The search `query` is at most 60 UTF-16 units (API); a cut there must
/// not split an emoji's surrogate pair.
String cutSearchQuery(String q) {
  if (q.length <= 60) return q;
  final last = q.codeUnitAt(59);
  return q.substring(0, last >= 0xD800 && last <= 0xDBFF ? 59 : 60);
}

/// `+994559876543` → «+994 55 987-65-43».
String formatClientPhone(String e164) =>
    '+994 ${formatPhoneDigits(phoneDigits(e164))}';

/// «26 Noyabr» in Asia/Baku.
String clientDate(AppLocalizations l, DateTime t) =>
    CalendarLabels(l).dayMonth(toBaku(t));

/// «3 vizit · son: 26 Noyabr», or «Hələ vizit yoxdur».
String clientVisitsLine(AppLocalizations l, api.Client c) {
  final last = c.lastVisitAt;
  if (c.visitsCount == 0 || last == null) return l.client_no_visits;
  return '${l.client_visits(c.visitsCount)} · ${l.client_last_visit(clientDate(l, last))}';
}
