import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/features/auth/domain/email_format.dart';
import 'package:sheasy/features/auth/domain/email_reason.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/widgets/auth_banner.dart';
import 'package:sheasy/features/auth/presentation/widgets/code_limit.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/features/auth/presentation/widgets/email_maybe_changed_hint.dart';
import 'package:sheasy/features/auth/presentation/widgets/resend_code.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/core/widgets/code_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

enum _Step { newEmail, currentCode, newCode }

/// F-01: new address → code from the CURRENT address → code from the new
/// address → `confirm`, which returns a new token pair (D-84).
class EmailChangeScreen extends ConsumerStatefulWidget {
  const EmailChangeScreen({super.key});

  @override
  ConsumerState<EmailChangeScreen> createState() => _EmailChangeScreenState();
}

class _EmailChangeScreenState extends ConsumerState<EmailChangeScreen> {
  final _email = TextEditingController();
  final _pin = TextEditingController();
  final _codeFocus = FocusNode();
  final _emailFocus = FocusNode();

  /// The master left the address field or tapped the inactive button: the
  /// reason turns red (TECH-175 item 4).
  bool _touched = false;
  _Step _step = _Step.newEmail;
  String _newEmail = '';
  String? _challengeId;
  DateTime? _resendAt;

  /// Address step only: the server refused an early request (TECH-135 item 9).
  DateTime? _addressRetryAt;

  /// A `429` with its countdown: a banner on the address step, a line under
  /// the field on a code step (TECH-175 item 3).
  CodeLimit? _limit;

  /// The limit also holds for another new address, so it follows Back to the
  /// address step (D-354).
  bool _limitFollows = false;

  /// The limit closed the code field too.
  bool _locked = false;
  bool _busy = false;
  bool _resending = false;
  bool _pinError = false;
  String? _message;

  /// Address step: the server's reason about the address, under the field.
  /// Every other failure there is [_message], a banner above it.
  String? _fieldError;

  /// A `confirm` ended without a clear answer: the change may be done. Kept
  /// until the screen closes, whatever happens next (D-187).
  bool _maybeDone = false;

  @override
  void initState() {
    super.initState();
    _emailFocus.addListener(() {
      if (mounted && !_emailFocus.hasFocus && !_touched) {
        setState(() => _touched = true);
      }
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _pin.dispose();
    _codeFocus.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  String _errorText(AppLocalizations l, ApiError e) {
    if (e.isOffline) return l.err_network;
    if (e.code == 'VALIDATION_ERROR') {
      return e.fieldErrors['newEmail'] == 'same_as_current'
          ? l.err_email_same
          : l.err_email_invalid;
    }
    return apiErrorText(l, e.messageKey);
  }

  /// After the frame: the first code step has no field yet.
  void _focusCode() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeFocus.requestFocus();
      });

  void _fail(ApiError e) {
    final l = AppLocalizations.of(context);
    final left = e.details?['attemptsLeft'];
    final wrongCode = e.code == 'OTP_INVALID';
    final expired = e.code == 'OTP_EXPIRED';
    if (wrongCode) {
      _pin.clear();
      _focusCode();
    } else if (expired) {
      _pin.clear();
      _codeFocus.unfocus();
    }
    // D-90: a resend that came too early only restarts the countdown.
    final tooEarly = _resending && e.code == 'OTP_RESEND_TOO_EARLY';
    final addressTooEarly =
        _step == _Step.newEmail && e.code == 'OTP_RESEND_TOO_EARLY';
    final limit = tooEarly || addressTooEarly ? null : codeLimit(l, e);
    // After a refused resend the previous code may still work (not after the
    // block for wrong codes).
    final locks = limit != null &&
        _step != _Step.newEmail &&
        (!_resending || limit.attempts);
    // The check of the current code first tests the letter to the NEW address:
    // its OTP_SEND_LIMIT is about that address.
    final follows = _step == _Step.currentCode &&
        limit != null &&
        (limit.attempts ||
            e.code == 'RATE_LIMITED' ||
            (e.code == 'OTP_SEND_LIMIT' && _resending));
    if (locks) {
      _pin.clear();
      _codeFocus.unfocus();
    }
    setState(() {
      _busy = false;
      _resending = false;
      _pinError = wrongCode;
      _message = wrongCode && left is int
          ? l.err_otp_attempts_left(left)
          : _errorText(l, e);
      if (_step == _Step.newEmail &&
          (e.code == 'VALIDATION_ERROR' || e.code == 'EMAIL_TAKEN')) {
        _fieldError = _message;
        _message = null;
      }
      if (limit != null) {
        _limit = limit;
        _locked = locks;
        _limitFollows = follows;
        _message = null;
      }
      if (tooEarly) {
        _message = null;
        _resendAt = retryDeadline(e.retryAfter, const Duration(seconds: 60));
      }
      if (addressTooEarly) {
        _message = null;
        _addressRetryAt =
            retryDeadline(e.retryAfter, const Duration(seconds: 60));
      }
      if (expired) {
        _resendAt = clock.now();
        // `resend-new` takes only a live code: start over from the address.
        if (_step == _Step.newCode) {
          _step = _Step.newEmail;
          _limit = null;
        }
      }
    });
  }

  void _limitDone() {
    final l = AppLocalizations.of(context);
    final dead = _step != _Step.newEmail && (_limit?.attempts ?? false);
    if (dead) _pin.clear();
    setState(() {
      _limit = null;
      _locked = false;
      if (!dead) return;
      // The code died with the block.
      _message = l.err_otp_expired;
      _resendAt = clock.now();
      if (_step == _Step.newCode) _step = _Step.newEmail;
    });
  }

  /// Anything that is not an [ApiError] (secure storage, an unexpected body).
  /// Never logged: it may carry the address, the code or a token.
  void _crash() => setState(() {
        _busy = false;
        _resending = false;
        _message = AppLocalizations.of(context).error_generic;
      });

  void _toCode(_Step step, String challengeId, int resendIn) {
    _pin.clear();
    _focusCode();
    setState(() {
      _busy = false;
      _resending = false;
      _pinError = false;
      _message = null;
      _fieldError = null;
      _limit = null;
      _locked = false;
      _step = step;
      _challengeId = challengeId;
      _resendAt = clock.now().add(Duration(seconds: resendIn));
    });
  }

  void _showReason() {
    _emailFocus.requestFocus();
    setState(() => _touched = true);
  }

  /// Step 1, and «resend» of step 2 (the same call again).
  Future<void> _start() async {
    if (_busy) return; // two taps in one frame: one request
    if (_step == _Step.newEmail &&
        (_addressRetryAt != null || _limit != null)) {
      return;
    }
    final email = normalizeEmail(_email.text);
    if (!isEmailFormatValid(email)) return;
    setState(() {
      _busy = true;
      _resending = _step == _Step.currentCode;
      _message = null;
      _fieldError = null;
    });
    try {
      final c = await ref
          .read(accountRepositoryProvider)
          .startEmailChange(email, ref.read(localeProvider).languageCode);
      if (!mounted) return;
      _newEmail = email;
      _toCode(_Step.currentCode, c.challengeId, c.resendAvailableInSeconds);
    } on ApiError catch (e) {
      if (mounted) _fail(e);
    } catch (_) {
      if (mounted) _crash();
    }
  }

  Future<void> _verifyCurrent(String code) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final c = await ref
          .read(accountRepositoryProvider)
          .verifyCurrent(_challengeId!, code);
      if (!mounted) return;
      _toCode(_Step.newCode, c.challengeId, c.resendAvailableInSeconds);
    } on ApiError catch (e) {
      if (mounted) _fail(e);
    } catch (_) {
      if (mounted) _crash();
    }
  }

  Future<void> _resendNew() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _resending = true;
      _message = null;
    });
    try {
      final c = await ref.read(accountRepositoryProvider).resendNew(_challengeId!);
      if (!mounted) return;
      // The newest challenge id is the one to confirm.
      _toCode(_Step.newCode, c.challengeId, c.resendAvailableInSeconds);
    } on ApiError catch (e) {
      if (mounted) _fail(e);
    } catch (_) {
      if (mounted) _crash();
    }
  }

  Future<void> _confirm(String code) async {
    if (_busy) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    final store = ref.read(sessionStoreProvider);
    // The answer can come after this screen is closed (the session expired
    // meanwhile), but not after the next sign-in: that is another account.
    final uncertain = ref.read(emailChangeUncertainProvider.notifier);
    final epoch = ref.read(accountEpochProvider.notifier);
    final account = epoch.state;
    void maybeDone() {
      _maybeDone = true;
      if (epoch.state == account) uncertain.state = true;
    }

    try {
      final refresh = await store.refreshToken();
      if (refresh == null) {
        setState(() {
          _busy = false;
          _message = l.error_generic;
        });
        return;
      }
      final r = await ref.read(accountRepositoryProvider).confirmEmailChange(
            challengeId: _challengeId!,
            code: code,
            refreshToken: refresh,
            deviceId: await store.deviceId(),
          );
      // The old tokens are dead: store the new pair before any other request.
      await store.replaceTokens(r.tokens);
      try {
        await store.saveLastEmail(r.me.email);
      } catch (_) {} // only a pre-fill for the next sign-in; the change is done
      uncertain.state = false;
      ref.invalidate(meProvider);
      showMessage(messenger, l.email_changed_toast);
      nav.pop();
    } on ApiError catch (e) {
      if (e.isOffline || e.code == ApiError.unknown || (e.status ?? 0) >= 500) {
        maybeDone();
      }
      if (mounted) _fail(e);
    } catch (_) {
      maybeDone();
      if (mounted) _crash();
    }
  }

  /// While confirming, leaving would let the success close one screen more; a
  /// late answer of any code step would bring the master back to a code step.
  bool get _backBlocked => _busy && _step != _Step.newEmail;

  void _back() {
    if (_backBlocked) return;
    if (_step == _Step.newEmail) {
      Navigator.of(context).pop();
    } else {
      // A new step-1 code is needed to come back to the code screens.
      _pin.clear();
      setState(() {
        if (!_limitFollows) _limit = null;
        _locked = false;
        _step = _Step.newEmail;
        _message = null;
        _pinError = false;
      });
    }
  }

  /// Address step only: the limit, or a failure that is not about the address.
  Widget _banner(AppLocalizations l) {
    final limit = _limit;
    final text = limit?.text ?? _message;
    if (text == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.s4),
      child: AuthBanner(
        kind: AuthBannerKind.error,
        icon: limit?.icon ??
            (text == l.err_network
                ? LucideIcons.wifiOff
                : LucideIcons.circleAlert),
        text: text,
        extra: limit == null
            ? null
            : RetryIn(until: limit.until, onDone: _limitDone),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final current = ref.watch(currentMeProvider)?.email ?? '';
    final isCode = _step != _Step.newEmail;
    final valid = isEmailFormatValid(_email.text);
    final reason = emailReason(l, _email.text);
    final fieldError = _fieldError ?? (_touched && !valid ? reason : null);
    final waiting = _addressRetryAt != null || _limit != null;

    return PopScope(
      canPop: _step == _Step.newEmail,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: t.bgScreen,
        appBar: AppBar(
          backgroundColor: t.bgScreen,
          elevation: 0,
          // `BackButton` without `onPressed` pops the route: it has no
          // disabled state.
          leading: _backBlocked
              ? IconButton(
                  icon: const BackButtonIcon(),
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  disabledColor: t.textTertiary,
                  onPressed: null,
                )
              : BackButton(color: t.textPrimary, onPressed: _back),
          title: Text(isCode ? l.code_title : l.email_new_title,
              style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.all(AppSpace.screenX),
            children: [
              if (!isCode) ...[
                // Always a child: the field below keeps its state.
                _banner(l),
                LabeledTextField(
                  label: l.email_label,
                  controller: _email,
                  hint: exampleEmail,
                  keyboardType: TextInputType.emailAddress,
                  focusNode: _emailFocus,
                  autofocus: true,
                  readOnly: _busy,
                  help: reason,
                  helpLive: true,
                  error: fieldError,
                  onChanged: (_) => setState(() {
                    _message = null;
                    _fieldError = null;
                  }),
                ),
                if (_maybeDone) const EmailMaybeChangedHint(),
                const SizedBox(height: AppSpace.s6),
                PrimaryButton(
                  label: l.email_send_code,
                  busy: _busy,
                  onPressed: valid && !waiting ? _start : null,
                  onBlocked: valid || waiting ? null : _showReason,
                  blockedReason: reason,
                ),
                if (_addressRetryAt case final at?) ...[
                  const SizedBox(height: AppSpace.s3),
                  ResendCountdown(
                      deadline: at,
                      onDone: () => setState(() => _addressRetryAt = null)),
                ],
              ] else ...[
                Text(
                  _step == _Step.currentCode
                      ? l.email_change_code_current(current)
                      : l.email_change_code_new(_newEmail),
                  style: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
                ),
                const SizedBox(height: AppSpace.s6),
                Center(
                  child: CodeField(
                    controller: _pin,
                    focusNode: _codeFocus,
                    enabled: !_locked,
                    busy: _busy,
                    error: _pinError,
                    onChanged: (_) => setState(() {
                      _pinError = false;
                      _message = null;
                    }),
                    onCompleted:
                        _step == _Step.currentCode ? _verifyCurrent : _confirm,
                  ),
                ),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4),
                    child: Semantics(
                      liveRegion: true,
                      child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(LucideIcons.circleAlert,
                                size: AppSize.iconSm,
                                applyTextScaling: true,
                                color: t.statusError),
                            const SizedBox(width: AppSpace.s1),
                            Expanded(
                              child: Text(_message!,
                                  style: AppTextStyles.labelSm()
                                      .copyWith(color: t.statusError)),
                            ),
                          ]),
                    ),
                  ),
                if (_limit case final limit?)
                  CodeLimitNote(limit: limit, onDone: _limitDone),
                if (_maybeDone) const EmailMaybeChangedHint(),
                if (_limit == null) ...[
                  const SizedBox(height: AppSpace.s4),
                  ResendCode(
                    resendAt: _resendAt,
                    sending: _resending,
                    onResend: _busy
                        ? null
                        : (_step == _Step.currentCode ? _start : _resendNew),
                  ),
                ],
                if (_step == _Step.currentCode) ...[
                  const SizedBox(height: AppSpace.s4),
                  InkWell(
                    onTap: () =>
                        launchUrl(Uri(scheme: 'mailto', path: supportEmail)),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
                      child: Text(l.email_change_no_access(supportEmail),
                          style: AppTextStyles.bodySm().copyWith(
                              color: t.textAccent,
                              decoration: TextDecoration.underline,
                              decorationColor: t.textAccent)),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
