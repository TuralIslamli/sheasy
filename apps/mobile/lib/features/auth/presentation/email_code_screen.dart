import 'dart:math';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/navigation/main_shell.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_app_bar.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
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
  DateTime? _lockedUntil;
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
      case 'OTP_ATTEMPTS_EXCEEDED':
        _pin.clear();
        _focus.unfocus();
        setState(() {
          _lockedUntil =
              retryDeadline(e.retryAfter, const Duration(minutes: 10));
          _message = _Message(LucideIcons.lock, l.err_otp_attempts);
        });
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
      _lockedUntil = null;
      _message = _Message(LucideIcons.circleAlert, l.err_otp_expired);
    });
  }

  Future<void> _resend() async {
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
      });
      _focus.requestFocus();
    } on ApiError catch (e) {
      if (!mounted) return;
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
        } else {
          _message = _Message(
              e.isOffline ? LucideIcons.wifiOff : LucideIcons.circleAlert,
              e.isOffline ? l.err_network : apiErrorText(l, e.messageKey));
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final challenge = ref.watch(pendingChallengeProvider);
    final locked = _lockedUntil != null;
    final message = _message;

    PinTheme cell(Color bg, Color border, {double ring = 0}) => PinTheme(
          width: 48,
          height: 56,
          textStyle: AppTextStyles.titleLg().copyWith(color: t.textPrimary),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: border, width: AppSize.borderWidth),
            boxShadow: ring == 0
                ? null
                : [BoxShadow(color: border, spreadRadius: ring)],
          ),
        );

    final pinput = AnimatedBuilder(
      animation: _shake,
      // ±8 pt, 2 cycles (A2 §5).
      builder: (_, child) => Transform.translate(
          offset: Offset(8 * sin(_shake.value * 4 * pi), 0), child: child),
      child: Semantics(
        label: l.a11y_code_field,
        child: Pinput(
          length: 6,
          controller: _pin,
          focusNode: _focus,
          autofocus: true,
          enabled: !_verifying && !locked,
          onChanged: _onChanged,
          onCompleted: _verify,
          contextMenuBuilder: flutterTextContextMenu,
          closeKeyboardWhenCompleted: false,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          separatorBuilder: (_) => const SizedBox(width: AppSpace.s2),
          forceErrorState: _cellsError,
          errorBuilder: (_, __) => const SizedBox.shrink(),
          defaultPinTheme: cell(t.bgSurface, t.borderStrong),
          focusedPinTheme: cell(t.bgSurface, t.borderFocus, ring: 1),
          errorPinTheme: cell(t.bgSurface, t.statusError, ring: 1),
          disabledPinTheme: cell(t.bgSurfaceRaised, t.borderDefault),
        ),
      ),
    );

    final resendAt = challenge?.resendAt;
    Widget resend;
    if (_resending) {
      resend = const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: SizedBox.square(
            dimension: 20, child: CircularProgressIndicator(strokeWidth: 2.5)),
      );
    } else if (resendAt != null && clock.now().isBefore(resendAt)) {
      resend = Countdown(
        deadline: resendAt,
        onDone: () => setState(() {}),
        builder: (_, left) => Text(
          l.code_resend_in((left.inMilliseconds / 1000).ceil()),
          style: AppTextStyles.bodySm().copyWith(
              color: t.textSecondary,
              fontFeatures: const [FontFeature.tabularFigures()]),
        ),
      );
    } else {
      resend = TextButton(
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(0, AppSize.touchTargetMin),
          foregroundColor: t.textAccent,
        ),
        onPressed: _resend,
        child: Text(l.code_resend, style: AppTextStyles.buttonTitle()),
      );
    }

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
                                size: AppSize.iconSm, color: t.statusError),
                            const SizedBox(width: AppSpace.s1),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Semantics(
                                    liveRegion: true,
                                    child: Text(message.text,
                                        style: AppTextStyles.labelSm()
                                            .copyWith(color: t.statusError)),
                                  ),
                                  if (locked)
                                    Countdown(
                                      deadline: _lockedUntil!,
                                      onDone: () => _expire(l),
                                      builder: (_, left) => Text(
                                        formatRetryTime(l, left),
                                        style: AppTextStyles.labelSmStrong()
                                            .copyWith(color: t.statusError),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    if (!locked) ...[
                      const SizedBox(height: AppSpace.s4),
                      Text(l.code_check_spam,
                          style: AppTextStyles.bodySm()
                              .copyWith(color: t.textSecondary)),
                      const SizedBox(height: AppSpace.s2),
                      resend,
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
