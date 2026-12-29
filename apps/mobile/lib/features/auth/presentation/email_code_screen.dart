import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/code_field.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_app_bar.dart';
import 'package:sheasy/features/auth/presentation/widgets/code_limit.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/features/auth/presentation/widgets/resend_code.dart';
import 'package:sheasy/features/onboarding/presentation/onboarding_flow.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A2 §5: 6-digit code → `POST /v1/auth/email/verify` → onboarding or Home.
/// Reads the challenge from [pendingChallengeProvider].
class EmailCodeScreen extends ConsumerStatefulWidget {
  const EmailCodeScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<EmailCodeScreen> createState() => _EmailCodeScreenState();
}

class _Message {
  const _Message(this.icon, this.text);
  final IconData icon;
  final String text;
}

class _EmailCodeScreenState extends ConsumerState<EmailCodeScreen>
    with SingleTickerProviderStateMixin {
  final _pin = TextEditingController();
  final _focus = FocusNode();
  late final _shake = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 400));

  bool _verifying = false;
  bool _resending = false;
  bool _cellsError = false;
  _Message? _message;
  CodeLimit? _limit;

  /// The limit closed the code field too.
  bool _locked = false;
  String? _submitted;

  @override
  void dispose() {
    _pin.dispose();
    _focus.dispose();
    _shake.dispose();
    super.dispose();
  }

  PendingChallenge? get _challenge => ref.read(pendingChallengeProvider);

  void _onChanged(String value) {
    if (value.isNotEmpty && (_message != null || _cellsError)) {
      setState(() {
        _message = null;
        _cellsError = false;
      });
    }
    if (value.length < 6) _submitted = null;
  }

  Future<void> _verify(String code) async {
    final challenge = _challenge;
    if (_verifying || code == _submitted || challenge == null) {
      return;
    }
    _submitted = code;
    final l = AppLocalizations.of(context);
    setState(() => _verifying = true);
    try {
      final session = await ref.read(authRepositoryProvider).verifyEmail(
            challengeId: challenge.challengeId,
            code: code,
            locale: ref.read(localeProvider).languageCode,
          );
      final onboarding =
          await ref.read(completeSignInProvider)(widget.email, session);
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        MaterialPageRoute<void>(
            builder: (_) =>
                onboarding ? const OnboardingFlow() : const MainShell()),
        (_) => false,
      );
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _verifying = false);
      _onVerifyError(l, e);
    } catch (_) {
      // Not the server: the phone could not wipe the cache or save the tokens.
      if (!mounted) return;
      setState(() => _verifying = false);
      _onVerifyError(l, const ApiError(ApiError.unknown));
    }
  }

  void _onVerifyError(AppLocalizations l, ApiError e) {
    switch (e.code) {
      case 'OTP_INVALID':
        final left = e.details?['attemptsLeft'];
        HapticFeedback.heavyImpact();
        setState(() {
          _cellsError = true;
          _message = _Message(LucideIcons.circleAlert,
              left is int ? l.err_otp_attempts_left(left) : l.err_otp_invalid);
        });
        final reduceMotion = MediaQuery.of(context).disableAnimations;
        (reduceMotion ? Future<void>.value() : _shake.forward(from: 0))
            .whenComplete(() {
          if (!mounted) return;
          _pin.clear();
          _submitted = null;
          _focus.requestFocus();
        });
      case 'OTP_EXPIRED':
        _expire(l);
      case 'OTP_ATTEMPTS_EXCEEDED' || 'RATE_LIMITED':
        _lock(l, e);
      case 'LEGAL_VERSION_MISMATCH':
        // New account only; the challenge stays valid (UI-21).
        ref.read(legalProvider.notifier).mismatch();
        Navigator.of(context).popUntil((r) => r.isFirst);
      case ApiError.network:
        // Digits stay; editing a digit or resending retries.
        _submitted = null;
        setState(() => _message = _Message(LucideIcons.wifiOff, l.err_network));
      default:
        _submitted = null;
        setState(() => _message =
            _Message(LucideIcons.circleAlert, apiErrorText(l, e.messageKey)));
    }
  }

  void _lock(AppLocalizations l, ApiError e) {
    _pin.clear();
    _submitted = null;
    _focus.unfocus();
    setState(() {
      _limit = codeLimit(l, e);
      _locked = true;
      _message = null;
      _cellsError = false;
    });
  }

  void _limitDone(AppLocalizations l) {
    if (_limit?.attempts ?? false) return _expire(l);
    setState(() {
      _limit = null;
      _locked = false;
    });
  }

  void _expire(AppLocalizations l) {
    _pin.clear();
    _submitted = null;
    _focus.unfocus();
    final c = _challenge;
    if (c != null) {
      // A new code is needed: resend is available at once.
      ref.read(pendingChallengeProvider.notifier).state = PendingChallenge(
          email: c.email,
          challengeId: c.challengeId,
          expiresAt: clock.now(),
          resendAt: clock.now());
    }
    setState(() {
      if (_limit?.attempts ?? false) _limit = null;
      _locked = false;
      _message = _Message(LucideIcons.circleAlert, l.err_otp_expired);
    });
  }

  Future<void> _resend() async {
    // Two taps in one frame: one request. A new code would replace the one
    // the server is checking.
    if (_resending || _verifying) return;
    final l = AppLocalizations.of(context);
    setState(() => _resending = true);
    try {
      final r = await ref
          .read(authRepositoryProvider)
          .startEmail(widget.email, ref.read(localeProvider).languageCode);
      if (!mounted) return;
      ref.read(pendingChallengeProvider.notifier).state =
          PendingChallenge.from(widget.email, r);
      _pin.clear();
      _submitted = null;
      setState(() {
        _resending = false;
        _message = null;
        _cellsError = false;
        _limit = null;
      });
      _focus.requestFocus();
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'OTP_ATTEMPTS_EXCEEDED') {
        setState(() => _resending = false);
        return _lock(l, e);
      }
      final c = _challenge;
      setState(() {
        _resending = false;
        if (e.code == 'OTP_RESEND_TOO_EARLY' && c != null) {
          // D-90: no message, restart the countdown from Retry-After.
          ref.read(pendingChallengeProvider.notifier).state = PendingChallenge(
              email: c.email,
              challengeId: c.challengeId,
              expiresAt: c.expiresAt,
              resendAt:
                  retryDeadline(e.retryAfter, const Duration(seconds: 60)));
        } else if (e.code == 'OTP_SEND_LIMIT' || e.code == 'RATE_LIMITED') {
          // The previous code may still work: the field and the digits stay.
          _limit = codeLimit(l, e);
          _message = null;
        } else {
          _message = _Message(
              e.isOffline ? LucideIcons.wifiOff : LucideIcons.circleAlert,
              e.isOffline ? l.err_network : apiErrorText(l, e.messageKey));
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _resending = false;
        _message = _Message(LucideIcons.circleAlert, l.error_generic);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final challenge = ref.watch(pendingChallengeProvider);
    final message = _message;

    final pinput = AnimatedBuilder(
      animation: _shake,
      // ±8 pt, 2 cycles (A2 §5).
      builder: (_, child) => Transform.translate(
          offset: Offset(8 * sin(_shake.value * 4 * pi), 0), child: child),
      child: CodeField(
        controller: _pin,
        focusNode: _focus,
        enabled: !_locked,
        busy: _verifying || _resending,
        error: _cellsError,
        onChanged: _onChanged,
        onCompleted: _verify,
      ),
    );

    final sentTo = l.code_sent_to('\u0001').split('\u0001');

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AuthAppBar(onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppSpace.s4),
                    Text(l.code_title,
                        style: AppTextStyles.titleXl()
                            .copyWith(color: t.textPrimary)),
                    const SizedBox(height: AppSpace.s2),
                    Text.rich(
                      TextSpan(
                        style: AppTextStyles.bodyMd()
                            .copyWith(color: t.textSecondary),
                        children: [
                          TextSpan(text: sentTo.first),
                          TextSpan(
                              text: widget.email,
                              style: TextStyle(
                                  color: t.textPrimary,
                                  fontWeight: FontWeight.w600)),
                          if (sentTo.length > 1) TextSpan(text: sentTo.last),
                        ],
                      ),
                    ),
                    const SizedBox(height: AppSpace.s6),
                    Center(child: pinput),
                    if (_verifying)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.s4),
                        child: Semantics(
                          label: l.a11y_verifying,
                          child: SizedBox.square(
                            dimension: 16,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: t.textSecondary),
                          ),
                        ),
                      ),
                    if (message != null)
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpace.s4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(message.icon,
                                size: AppSize.iconSm,
                                applyTextScaling: true,
                                color: t.statusError),
                            const SizedBox(width: AppSpace.s1),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(message.text,
                                    style: AppTextStyles.labelSm()
                                        .copyWith(color: t.statusError)),
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (_limit case final limit?)
                      CodeLimitNote(limit: limit, onDone: () => _limitDone(l)),
                    if (_limit == null) ...[
                      const SizedBox(height: AppSpace.s4),
                      ResendCode(
                        resendAt: challenge?.resendAt,
                        sending: _resending,
                        onResend: _verifying ? null : _resend,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, 0, AppSpace.screenX, AppSpace.s4),
              child: SizedBox(
                width: double.infinity,
                child: TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size.fromHeight(AppSize.touchTargetMin),
                    foregroundColor: t.textAccent,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l.code_change_email,
                      textAlign: TextAlign.center,
                      style: AppTextStyles.buttonTitle()),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
