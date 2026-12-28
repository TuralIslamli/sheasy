import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A `429` of the emailed-code requests with its wait (TECH-175 items 3, 11):
/// one reading for sign-in, e-mail change and account deletion.
class CodeLimit {
  const CodeLimit(this.code, this.icon, this.text, this.until);

  /// `ErrorResponse.code`.
  final String code;
  final IconData icon;
  final String text;
  final DateTime until;

  /// The block after wrong codes: the code is dead when it ends.
  bool get attempts => code == 'OTP_ATTEMPTS_EXCEEDED';
}

/// null → [e] is not a limit.
CodeLimit? codeLimit(AppLocalizations l, ApiError e) {
  DateTime until(Duration fallback) => retryDeadline(e.retryAfter, fallback);
  return switch (e.code) {
    'OTP_ATTEMPTS_EXCEEDED' => CodeLimit(e.code, LucideIcons.lock,
        l.err_otp_attempts, until(const Duration(minutes: 10))),
    'OTP_SEND_LIMIT' => CodeLimit(e.code, LucideIcons.clock,
        l.err_otp_send_limit, until(const Duration(hours: 1))),
    'RATE_LIMITED' => CodeLimit(e.code, LucideIcons.clock,
        l.err_rate_limited, until(const Duration(minutes: 1))),
    'OTP_RESEND_TOO_EARLY' => CodeLimit(e.code, LucideIcons.clock,
        apiErrorText(l, e.messageKey), until(const Duration(seconds: 60))),
    _ => null,
  };
}

/// «Try again in {time}», the extra line of an `AuthBanner` and of
/// [CodeLimitNote]. Keep it outside live regions: ticks are silent.
class RetryIn extends StatelessWidget {
  const RetryIn(
      {super.key, required this.until, required this.onDone, this.color});

  final DateTime until;
  final VoidCallback onDone;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Countdown(
      deadline: until,
      onDone: onDone,
      builder: (_, left) => Text(
        l.retry_in(formatRetryTime(l, left)),
        style: AppTextStyles.labelSmStrong()
            .copyWith(color: color ?? t.textPrimary),
      ),
    );
  }
}

/// Under a code field: icon, text, countdown.
class CodeLimitNote extends StatelessWidget {
  const CodeLimitNote({super.key, required this.limit, required this.onDone});

  final CodeLimit limit;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(limit.icon,
              size: AppSize.iconSm,
              applyTextScaling: true,
              color: t.statusError),
          const SizedBox(width: AppSpace.s1),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(
                  container: true,
                  liveRegion: true,
                  child: Text(limit.text,
                      style: AppTextStyles.labelSm()
                          .copyWith(color: t.statusError)),
                ),
                if (limit.attempts)
                  Countdown(
                    deadline: limit.until,
                    onDone: onDone,
                    builder: (_, left) => Text(
                      formatRetryTime(l, left),
                      style: AppTextStyles.labelSmStrong()
                          .copyWith(color: t.statusError),
                    ),
                  )
                else
                  RetryIn(
                      until: limit.until,
                      onDone: onDone,
                      color: t.statusError),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
