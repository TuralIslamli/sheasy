import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/email_code_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_app_bar.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_banner.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A2 §4: email field → `POST /v1/auth/email/start` → Code screen.
class EmailEntryScreen extends ConsumerStatefulWidget {
  const EmailEntryScreen({super.key, required this.initialEmail});

  final String initialEmail;

  @override
  ConsumerState<EmailEntryScreen> createState() => _EmailEntryScreenState();
}

class _Banner {
  const _Banner(this.icon, this.text, {this.until, this.perDevice = false});

  final IconData icon;
  final String text;

  /// Countdown; the button stays disabled until then.
  final DateTime? until;

  /// RATE_LIMITED is per device: editing the email does not clear it.
  final bool perDevice;
}

class _EmailEntryScreenState extends ConsumerState<EmailEntryScreen> {
  late final _controller = TextEditingController(text: widget.initialEmail);
  final _focus = FocusNode();
  bool _touched = false;
  bool _sending = false;
  _Banner? _banner;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && !_touched) setState(() => _touched = true);
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  bool get _valid => isEmailFormatValid(_controller.text);
  bool get _canSend => _valid && !_sending && _banner?.until == null;

  void _onChanged(String _) => setState(() {
        if (_banner != null && !_banner!.perDevice) _banner = null;
      });

  void _onSubmitted(String _) {
    setState(() => _touched = true);
    if (_canSend) _send();
  }

  Future<void> _send() async {
    final l = AppLocalizations.of(context);
    final email = normalizeEmail(_controller.text);
    setState(() => _sending = true);
    try {
      final r = await ref
          .read(authRepositoryProvider)
          .startEmail(email, ref.read(localeProvider).languageCode);
      if (!mounted) return;
      ref.read(pendingChallengeProvider.notifier).state =
          PendingChallenge.from(email, r);
      setState(() => _sending = false);
      Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => EmailCodeScreen(email: email)));
    } on ApiError catch (e) {
      if (!mounted) return;
      final banner = _bannerFor(l, e, email);
      setState(() {
        _sending = false;
        _banner = banner;
      });
    }
  }

  _Banner? _bannerFor(AppLocalizations l, ApiError e, String email) {
    DateTime until(Duration fallback) => retryDeadline(e.retryAfter, fallback);
    switch (e.code) {
      case 'OTP_SEND_LIMIT':
        return _Banner(LucideIcons.clock, l.err_otp_send_limit,
            until: until(const Duration(hours: 1)));
      case 'RATE_LIMITED':
        return _Banner(LucideIcons.clock, l.err_rate_limited,
            until: until(const Duration(minutes: 1)), perDevice: true);
      case 'OTP_ATTEMPTS_EXCEEDED':
        return _Banner(LucideIcons.lock, l.err_otp_attempts,
            until: until(const Duration(minutes: 10)));
      case 'OTP_RESEND_TOO_EARLY':
        // A code for this address was just sent: go to the Code screen of
        // that challenge if we have it (A2 open question 2).
        final pending = ref.read(pendingChallengeProvider);
        if (pending != null && pending.email == email && !pending.isExpired) {
          Navigator.of(context).push(MaterialPageRoute<void>(
              builder: (_) => EmailCodeScreen(email: email)));
          return null;
        }
        return _Banner(LucideIcons.clock, l.err_rate_limited,
            until: until(const Duration(minutes: 1)));
      case 'VALIDATION_ERROR':
        return _Banner(LucideIcons.circleAlert, l.err_email_invalid);
      case ApiError.network:
        return _Banner(LucideIcons.wifiOff, l.err_network);
      default:
        return _Banner(LucideIcons.circleAlert, apiErrorText(l, e.messageKey));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final showError = _touched && _controller.text.isNotEmpty && !_valid;
    final banner = _banner;

    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: c, width: w),
        );

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AuthAppBar(onBack: () => Navigator.of(context).pop()),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppSpace.s4),
                    Text(l.email_title,
                        style: AppTextStyles.titleXl()
                            .copyWith(color: t.textPrimary)),
                    const SizedBox(height: AppSpace.s2),
                    Text(l.email_hint,
                        style: AppTextStyles.bodyMd()
                            .copyWith(color: t.textSecondary)),
                    const SizedBox(height: AppSpace.s6),
                    if (banner != null) ...[
                      AuthBanner(
                        kind: AuthBannerKind.error,
                        icon: banner.icon,
                        text: banner.text,
                        extra: banner.until == null
                            ? null
                            : Countdown(
                                deadline: banner.until!,
                                onDone: () => setState(() => _banner = null),
                                builder: (_, left) => Text(
                                  l.retry_in(formatRetryTime(l, left)),
                                  style: AppTextStyles.labelSmStrong()
                                      .copyWith(color: t.textPrimary),
                                ),
                              ),
                      ),
                      const SizedBox(height: AppSpace.s4),
                    ],
                    Text(l.email_label.toUpperCase(),
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                    const SizedBox(height: AppSpace.s2),
                    TextField(
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: true,
                      enabled: !_sending,
                      keyboardType: TextInputType.emailAddress,
                      autofillHints: const [AutofillHints.email],
                      textInputAction: TextInputAction.send,
                      autocorrect: false,
                      enableSuggestions: false,
                      textCapitalization: TextCapitalization.none,
                      onChanged: _onChanged,
                      onSubmitted: _onSubmitted,
                      style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
                      decoration: InputDecoration(
                        hintText: l.email_placeholder,
                        hintStyle: AppTextStyles.bodyMd()
                            .copyWith(color: t.textTertiary),
                        filled: true,
                        fillColor: t.bgSurface,
                        constraints: const BoxConstraints(
                            minHeight: AppSize.buttonHeight),
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.s4, vertical: 18),
                        enabledBorder: border(
                            showError ? t.statusError : t.borderStrong,
                            showError ? 2 : 1),
                        disabledBorder: border(t.borderDefault, 1),
                        focusedBorder: border(
                            showError ? t.statusError : t.borderFocus, 2),
                      ),
                    ),
                    if (showError) ...[
                      const SizedBox(height: AppSpace.s2),
                      Semantics(
                        liveRegion: true,
                        child: Row(
                          children: [
                            Icon(LucideIcons.circleAlert,
                                size: AppSize.iconSm, color: t.statusError),
                            const SizedBox(width: AppSpace.s1),
                            Expanded(
                              child: Text(l.err_email_invalid,
                                  style: AppTextStyles.labelSm()
                                      .copyWith(color: t.statusError)),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, AppSpace.s4, AppSpace.screenX, AppSpace.s4),
              child: _PrimaryButton(
                label: l.email_send_code,
                busy: _sending,
                onPressed: _canSend ? _send : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrimaryButton extends StatelessWidget {
  const _PrimaryButton(
      {required this.label, required this.busy, required this.onPressed});

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSize.buttonHeight),
          backgroundColor: t.accentFill,
          foregroundColor: t.textOnAccent,
          disabledBackgroundColor: t.accentFill.withValues(alpha: 0.38),
          disabledForegroundColor: t.textOnAccent.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg)),
        ),
        // Busy: not tappable, but keeps the full colour.
        onPressed: busy ? () {} : onPressed,
        child: busy
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(
                    strokeWidth: 2.5, color: t.textOnAccent),
              )
            : Text(label, style: AppTextStyles.buttonTitle()),
      ),
    );
  }
}
