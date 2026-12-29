import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The line under an e-mail field (FB-14): the first thing wrong with [raw],
/// or the example. One for sign-in and e-mail change.
String emailReason(AppLocalizations l, String raw) {
  final issue = emailIssue(raw);
  return switch (issue?.kind) {
    null => l.email_example(exampleEmail),
    EmailIssueKind.empty => l.email_need_input(exampleEmail),
    EmailIssueKind.badChar => issue!.char!.trim().isEmpty
        ? l.email_bad_char(l.email_char_space)
        : isInvisibleChar(issue.char!)
            ? l.email_bad_char_invisible
            : l.email_bad_char(issue.char!),
    EmailIssueKind.noAt => l.email_need_at,
    EmailIssueKind.manyAt => l.email_one_at,
    EmailIssueKind.noName => l.email_need_name,
    EmailIssueKind.noDomain => l.email_need_domain,
    EmailIssueKind.tooLong => l.email_too_long,
    EmailIssueKind.invalid => l.err_email_invalid,
    EmailIssueKind.example => l.email_is_example,
  };
}
