import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/locale_provider.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/auth/domain/sign_in_providers.dart';
import 'package:sheasy/features/auth/presentation/widgets/countdown.dart';
import 'package:sheasy/features/auth/presentation/widgets/resend_code.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/settings/domain/account_providers.dart';
import 'package:sheasy/features/settings/presentation/session_exit.dart';
import 'package:sheasy/core/widgets/code_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// D-46: one confirmation. Warning → «Kodu göndər» → 6-digit code →
/// «Hesabı həmişəlik sil». No password, no second dialog. The Apple variant
/// is not built (D-85).
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _code = TextEditingController();
  final _codeFocus = FocusNode();
  String? _challengeId;
  bool _busy = false;
  bool _resending = false;

  /// Before this the server refuses a new code.
  DateTime? _resendAt;

  /// Set after the 3rd wrong code.
  DateTime? _lockedUntil;
  bool _codeError = false;
  String? _message;

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  String _errorText(AppLocalizations l, ApiError e) {
    if (e.isOffline) return l.err_network;
    if (e.code == 'DELETE_LOCKED_RECENT_EMAIL_CHANGE') {
      final until = DateTime.tryParse('${e.details?['lockedUntil']}');
      if (until != null) {
        return l.err_delete_locked_email_until(
            '${clientDate(l, until)}, ${formatBakuTime(until)}');
      }
    }
    return apiErrorText(l, e.messageKey);
  }

  Future<void> _sendCode() async {
    if (_busy) return; // two taps in one frame: one request
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final c = await ref
          .read(accountRepositoryProvider)
          .requestDeletionCode(ref.read(localeProvider).languageCode);
      if (!mounted) return;
      setState(() {
        _busy = false;
        _challengeId = c.challengeId;
        _resendAt = _after(c.resendAvailableInSeconds);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (e.code == 'OTP_RESEND_TOO_EARLY') {
          _resendAt = _retryAt(e);
        } else {
          _message = _errorText(l, e);
        }
      });
    } catch (_) {
      _failed(l);
    }
  }

  DateTime _after(int seconds) => clock.now().add(Duration(seconds: seconds));

  DateTime _retryAt(ApiError e) =>
      retryDeadline(e.retryAfter, const Duration(seconds: 60));

  /// Only by a tap: every request spends the daily limit of codes.
  Future<void> _resend() async {
    if (_busy || _resending) return;
    final l = AppLocalizations.of(context);
    setState(() {
      _resending = true;
      _codeError = false;
      _message = null;
    });
    try {
      final c = await ref
          .read(accountRepositoryProvider)
          .requestDeletionCode(ref.read(localeProvider).languageCode);
      if (!mounted) return;
      _code.clear(); // the old code is dead now
      _codeFocus.requestFocus();
      setState(() {
        _resending = false;
        _challengeId = c.challengeId;
        _resendAt = _after(c.resendAvailableInSeconds);
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      // The previous code may still work: the id and the digits stay.
      setState(() {
        _resending = false;
        if (e.code == 'OTP_RESEND_TOO_EARLY') {
          _resendAt = _retryAt(e);
        } else if (e.code != 'OTP_ATTEMPTS_EXCEEDED') {
          _message = _errorText(l, e);
        }
      });
      if (e.code == 'OTP_ATTEMPTS_EXCEEDED') _lock(l, e);
    } catch (_) {
      _failed(l);
    }
  }

  void _lock(AppLocalizations l, ApiError e) {
    _code.clear();
    _codeFocus.unfocus();
    setState(() {
      _busy = false;
      _lockedUntil = retryDeadline(e.retryAfter, const Duration(minutes: 10));
      _message = l.err_otp_attempts;
    });
  }

  /// The code is dead: a new one can be asked for at once.
  void _expire(AppLocalizations l) {
    _code.clear();
    _codeFocus.unfocus();
    setState(() {
      _busy = false;
      _lockedUntil = null;
      _resendAt = clock.now();
      _message = l.err_otp_expired;
    });
  }

  /// Not the server: the phone failed (e.g. it could not wipe the cache).
  void _failed(AppLocalizations l) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _resending = false;
      _message = l.error_generic;
    });
  }

  Future<void> _delete() async {
    if (_busy || _resending) return;
    final l = AppLocalizations.of(context);
    setState(() {
      _busy = true;
      _message = null;
      _codeError = false;
    });
    final session = ref.read(sessionProvider.notifier);
    final uncertain = ref.read(emailChangeUncertainProvider.notifier);
    try {
      await ref
          .read(accountRepositoryProvider)
          .deleteAccount(_challengeId!, _code.text);
      uncertain.state = false; // about the deleted account
      await session.signOutLocally(forgetEmail: true);
      if (!mounted) return;
      openSignIn(context, message: l.account_deleted);
    } on ApiError catch (e) {
      if (!mounted) return;
      if (e.code == 'OTP_ATTEMPTS_EXCEEDED') return _lock(l, e);
      if (e.code == 'OTP_EXPIRED') return _expire(l);
      final left = e.details?['attemptsLeft'];
      if (e.code == 'OTP_INVALID') {
        _code.clear();
        _codeFocus.requestFocus();
      }
      setState(() {
        _busy = false;
        _codeError = e.code == 'OTP_INVALID';
        _message = e.code == 'OTP_INVALID' && left is int
            ? l.err_otp_attempts_left(left)
            : _errorText(l, e);
      });
    } catch (_) {
      _failed(l);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final email = ref.watch(currentMeProvider)?.email ?? '';
    final codeStage = _challengeId != null;
    final ready = _code.text.length == 6 && !_busy && !_resending;
    final locked = _lockedUntil != null;
    // Left the screen and came back: the server still refuses a new code.
    final waiting = !codeStage && (_resendAt?.isAfter(clock.now()) ?? false);

    return Scaffold(
      backgroundColor: t.bgScreen,
      appBar: AppBar(
        backgroundColor: t.bgScreen,
        elevation: 0,
        leading: BackButton(color: t.textPrimary),
        title: Text(l.delete_account,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, AppSpace.s4, AppSpace.screenX, AppSpace.s6),
              children: [
                Container(
                  width: 64,
                  height: 64,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      shape: BoxShape.circle, color: t.statusErrorSubtle),
                  child: Icon(LucideIcons.trash2, size: 28, color: t.statusError),
                ),
                const SizedBox(height: AppSpace.s4),
                Text(l.delete_warning,
                    style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary)),
                if (codeStage) ...[
                  const SizedBox(height: AppSpace.s6),
                  Text(l.delete_code_sent(email),
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary)),
                  const SizedBox(height: AppSpace.s4),
                  Center(
                    child: CodeField(
                      controller: _code,
                      focusNode: _codeFocus,
                      enabled: !locked,
                      busy: _busy || _resending,
                      error: _codeError,
                      onChanged: (_) => setState(() {
                        _codeError = false;
                        _message = null;
                      }),
                    ),
                  ),
                ],
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(top: AppSpace.s4),
                    child: Row(
                        crossAxisAlignment: locked
                            ? CrossAxisAlignment.start
                            : CrossAxisAlignment.center,
                        children: [
                          Icon(
                              locked
                                  ? LucideIcons.lock
                                  : LucideIcons.circleAlert,
                              size: AppSize.iconSm,
                              color: t.statusError),
                          const SizedBox(width: AppSpace.s1),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Semantics(
                                  container: true,
                                  liveRegion: true,
                                  child: Text(_message!,
                                      style: AppTextStyles.labelSm()
                                          .copyWith(color: t.statusError)),
                                ),
                                // Outside the live region, which is a node of
                                // its own (`container`): ticks are silent.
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
                        ]),
                  ),
                if (codeStage && !locked) ...[
                  const SizedBox(height: AppSpace.s4),
                  ResendCode(
                    resendAt: _resendAt,
                    sending: _resending,
                    onResend: _busy ? null : _resend,
                  ),
                ],
                if (waiting) ...[
                  const SizedBox(height: AppSpace.s4),
                  ResendCountdown(
                      deadline: _resendAt!, onDone: () => setState(() {})),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
                AppSpace.screenX, 0, AppSpace.screenX, AppSpace.s4),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(AppSize.buttonHeight),
                  backgroundColor:
                      codeStage ? AppStatusFill.error : t.accentFill,
                  foregroundColor:
                      codeStage ? AppStatusFill.onFill : t.textOnAccent,
                  disabledForegroundColor: t.textOnAccentDisabled,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: _busy
                    ? null
                    : codeStage
                        ? (ready ? _delete : null)
                        : (waiting ? null : _sendCode),
                child: _busy
                    ? const SizedBox.square(
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(
                        codeStage ? l.delete_confirm_btn : l.delete_send_code,
                        style: AppTextStyles.buttonTitle()),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}
