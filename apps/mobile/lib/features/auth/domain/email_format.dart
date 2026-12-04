/// release-1 §6.2 rule 1 (hint only; the server decides).
final _email = RegExp(r'^[a-z0-9._%+-]{1,64}@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}$');

String normalizeEmail(String raw) => raw.trim().toLowerCase();

bool isEmailFormatValid(String raw) {
  final e = normalizeEmail(raw);
  return e.length <= 254 && _email.hasMatch(e);
}
