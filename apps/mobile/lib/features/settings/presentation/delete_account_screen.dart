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
  bool _codeError = false;
  String? _message;

  @override
  void dispose() {
    _code.dispose();
    _codeFocus.dispose();
    super.dispose();
  }

  /// After the frame: a disabled field cannot take the focus.
  void _focusCode() => WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _codeFocus.requestFocus();
      });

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
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _message = _errorText(l, e);
      });
    } catch (_) {
      _failed(l);
    }
  }

  /// Not the server: the phone failed (e.g. it could not wipe the cache).
  void _failed(AppLocalizations l) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = l.error_generic;
    });
  }

  Future<void> _delete() async {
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
      final left = e.details?['attemptsLeft'];
      if (e.code == 'OTP_INVALID') {
        _code.clear();
        _focusCode();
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
    final ready = _code.text.length == 6 && !_busy;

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
                      enabled: !_busy,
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
                    child: Semantics(
                      liveRegion: true,
                      child: Row(children: [
                        Icon(LucideIcons.circleAlert,
                            size: AppSize.iconSm, color: t.statusError),
                        const SizedBox(width: AppSpace.s1),
                        Expanded(
                          child: Text(_message!,
                              style: AppTextStyles.labelSm()
                                  .copyWith(color: t.statusError)),
                        ),
                      ]),
                    ),
                  ),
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
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onPressed: _busy
                    ? null
                    : codeStage
                        ? (ready ? _delete : null)
                        : _sendCode,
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
