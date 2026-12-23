import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/email_code_screen.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_app_bar.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_banner.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/features/auth/presentation/widgets/email_maybe_changed_hint.dart';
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
  bool _serverRejected = false;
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
        _serverRejected = false;
        if (_banner != null && !_banner!.perDevice) _banner = null;
      });

  /// «Send» or a tap on the disabled button with a bad address (FB-14 rule 4).
  void _showReason() {
    _focus.requestFocus();
    HapticFeedback.selectionClick();
    setState(() => _touched = true);
  }

  void _onSubmitted(String _) {
    if (!_valid) return _showReason();
    setState(() => _touched = true);
    if (_canSend) _send();
  }

  String _reason(AppLocalizations l) {
    final issue = emailIssue(_controller.text);
    return switch (issue?.kind) {
      null => l.email_example,
      EmailIssueKind.empty => l.email_need_input,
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
    };
  }

  Future<void> _send() async {
    if (_sending) return; // two taps in one frame: one request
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
      // The server is the source of truth (FB-14 rule 6): shown at the field.
      final rejected = e.fieldErrors.containsKey('email');
      final banner = rejected ? null : _bannerFor(l, e, email);
      setState(() {
        _sending = false;
        _serverRejected = rejected;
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
    final showError = _serverRejected || (_touched && !_valid);
    final hint = _serverRejected ? l.err_email_invalid : _reason(l);
    final hintColor = showError ? t.statusError : t.textSecondary;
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
                    Text(upperFor(context, l.email_label),
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                    const SizedBox(height: AppSpace.s2),
                    TextField(
                      controller: _controller,
                      focusNode: _focus,
                      autofocus: true,
                      enabled: !_sending,
                      keyboardType: TextInputType.emailAddress,
                      contextMenuBuilder: flutterTextContextMenu,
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
                    const SizedBox(height: AppSpace.s2),
                    // Announced only when the text, i.e. the reason, changes.
                    Semantics(
                      liveRegion: true,
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                              showError
                                  ? LucideIcons.circleAlert
                                  : LucideIcons.info,
                              size: AppSize.iconSm,
                              color: hintColor),
                          const SizedBox(width: AppSpace.s1),
                          Expanded(
                            child: Text(hint,
                                style: AppTextStyles.labelSm()
                                    .copyWith(color: hintColor)),
                          ),
                        ],
                      ),
                    ),
                    if (ref.watch(emailChangeUncertainProvider))
                      const EmailMaybeChangedHint(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, AppSpace.s4, AppSpace.screenX, AppSpace.s4),
              // A disabled button gets no taps: catch them here to say why.
              child: MergeSemantics(
                child: Semantics(
                  hint: _valid ? null : hint,
                  onTap: _valid ? null : _showReason,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: _valid ? null : _showReason,
                    child: PrimaryButton(
                      label: l.email_send_code,
                      busy: _sending,
                      onPressed: _canSend ? _send : null,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
