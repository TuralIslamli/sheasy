/// release-1 §6.2 rule 1 (hint only; the server decides).
final _email =
    RegExp(r'^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$');

/// The address the hints show. Not accepted as input: a code must not go to
/// someone else's mailbox (TECH-119).
const exampleEmail = 'tural@sheasy.az';

String normalizeEmail(String raw) => raw.trim().toLowerCase();

final _badChar = RegExp(r'[^a-zA-Z0-9._%+@-]', unicode: true);
final _letter = RegExp('[a-z]');

bool isEmailFormatValid(String raw) => emailIssue(raw) == null;

enum EmailIssueKind {
  empty,
  badChar,
  noAt,
  manyAt,
  noName,
  noDomain,
  tooLong,
  invalid,
  example,
}

/// FB-14 rule 2: the first check that fails, `null` for a good address.
/// `char` is set for [EmailIssueKind.badChar] only.
({EmailIssueKind kind, String? char})? emailIssue(String raw) {
  ({EmailIssueKind kind, String? char}) issue(EmailIssueKind k, [String? c]) =>
      (kind: k, char: c);
  final typed = raw.trim();
  if (typed.isEmpty) return issue(EmailIssueKind.empty);
  // Before lower-casing, so the hint names the character as typed.
  final bad = _badChar.firstMatch(typed);
  if (bad != null) return issue(EmailIssueKind.badChar, bad[0]);
  final e = normalizeEmail(raw);
  final parts = e.split('@');
  if (parts.length == 1) return issue(EmailIssueKind.noAt);
  if (parts.length > 2) return issue(EmailIssueKind.manyAt);
  final [name, domain] = parts;
  if (name.isEmpty) return issue(EmailIssueKind.noName);
  if (name.length > 64) return issue(EmailIssueKind.tooLong);
  final dot = domain.lastIndexOf('.');
  if (dot < 0 || _letter.allMatches(domain.substring(dot + 1)).length < 2) {
    return issue(EmailIssueKind.noDomain);
  }
  if (e.length > 254) return issue(EmailIssueKind.tooLong);
  if (!_email.hasMatch(e)) return issue(EmailIssueKind.invalid);
  if (e == exampleEmail) return issue(EmailIssueKind.example);
  return null;
}

/// A character that would leave the quotes of the hint looking empty, or
/// reorder its words (TECH-64 M-12). Spaces are handled by the caller.
bool isInvisibleChar(String char) => _invisible.hasMatch(char);

final _invisible = RegExp(
    r'[\p{Cf}\p{Cc}\p{Mn}\p{Me}\u115F\u1160\u3164\uFFA0\u2800]',
    unicode: true);
