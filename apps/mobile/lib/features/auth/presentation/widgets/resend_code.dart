import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «You can resend in {seconds} s», ticking until [deadline].
class ResendCountdown extends StatelessWidget {
  const ResendCountdown(
      {super.key, required this.deadline, required this.onDone});

  final DateTime deadline;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Countdown(
      deadline: deadline,
      onDone: onDone,
      builder: (_, left) => Text(
        l.code_resend_in((left.inMilliseconds / 1000).ceil()),
        style: AppTextStyles.bodySm().copyWith(
            color: t.textSecondary,
            fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    );
  }
}

/// Under an emailed-code field (TECH-101): the «Spam» hint, then a spinner
/// while [sending], the countdown until [resendAt], or the resend button.
class ResendCode extends StatefulWidget {
  const ResendCode({
    super.key,
    required this.resendAt,
    required this.sending,
    required this.onResend,
  });

  final DateTime? resendAt;
  final bool sending;

  /// null → the button is inactive (another request is running).
  final VoidCallback? onResend;

  @override
  State<ResendCode> createState() => _ResendCodeState();
}

class _ResendCodeState extends State<ResendCode> {
  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final at = widget.resendAt;
    final Widget resend;
    if (widget.sending) {
      resend = const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: SizedBox.square(
            dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    } else if (at != null && clock.now().isBefore(at)) {
      resend = ResendCountdown(deadline: at, onDone: () => setState(() {}));
    } else {
      resend = TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, AppSize.touchTargetMin),
          foregroundColor: t.textAccent,
        ),
        onPressed: widget.onResend,
        child: Text(l.code_resend, style: AppTextStyles.buttonTitle()),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.code_check_spam,
            style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s2),
        resend,
      ],
    );
  }
}
