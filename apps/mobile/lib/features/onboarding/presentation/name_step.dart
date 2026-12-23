import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/info_line.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A-onboarding §4, step 2/3: name + contact phone (`err_phone_not_allowed`
/// is for client phones only — landlines are allowed here, D-91).
class NameStep extends ConsumerStatefulWidget {
  const NameStep({
    super.key,
    required this.onDone,
    required this.onBack,
    this.initialName,
    this.initialPhone,
  });

  /// Saved profile (or null when skipped).
  final ValueChanged<MeResponse?> onDone;
  final VoidCallback onBack;

  /// Name from the profile, later also from Google / Apple (D-89, D-91).
  final String? initialName;

  /// `+994XXXXXXXXX` from the profile.
  final String? initialPhone;

  @override
  ConsumerState<NameStep> createState() => _NameStepState();
}

class _NameStepState extends ConsumerState<NameStep> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  late final _phone = TextEditingController(
      text: formatPhoneDigits(phoneDigits(widget.initialPhone ?? '')));
  final _nameFocus = FocusNode();
  final _phoneFocus = FocusNode();
  bool _nameTouched = false;
  bool _phoneTouched = false;

  /// The last paste was no Azerbaijani number: `err_phone_not_az`.
  bool _phoneRefused = false;
  String? _nameServerError;
  String? _phoneServerError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) setState(() => _nameTouched = true);
    });
    _phoneFocus.addListener(() {
      if (!_phoneFocus.hasFocus) setState(() => _phoneTouched = true);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _nameFocus.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String get _digits => phoneDigits(_phone.text);
  bool get _nameOk => _nameText.isEmpty || isNameValid(_nameText);
  bool get _phoneOk => _digits.isEmpty || isPhoneComplete(_digits);
  bool get _canContinue =>
      (_nameText.isNotEmpty || _digits.isNotEmpty) &&
      _nameOk &&
      _phoneOk &&
      _nameServerError == null &&
      _phoneServerError == null;

  Future<void> _save() async {
    final l = AppLocalizations.of(context);
    setState(() => _saving = true);
    try {
      final me = await ref.read(onboardingRepositoryProvider).updateProfile({
        if (_nameText.isNotEmpty) 'displayName': _nameText,
        if (_digits.isNotEmpty) 'contactPhone': '+994$_digits',
      });
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onDone(me);
    } on ApiError catch (e) {
      if (!mounted) return;
      final fields = e.fieldErrors;
      setState(() {
        _saving = false;
        if (e.code == 'VALIDATION_ERROR' && fields.isNotEmpty) {
          if (fields.containsKey('displayName')) {
            _nameServerError = fields['displayName'] == 'reserved'
                ? l.err_name_reserved
                : l.err_name_invalid;
          }
          if (fields.containsKey('contactPhone')) {
            _phoneServerError = l.err_phone_invalid;
            _phoneRefused = false;
          }
        }
      });
      if (e.code != 'VALIDATION_ERROR' || fields.isEmpty) {
        showRetrySnack(context, e, _save);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final nameError = _nameServerError ??
        (_nameTouched && !_nameOk ? l.err_name_invalid : null);
    final phoneError = _phoneRefused
        ? l.err_phone_not_az
        : _phoneServerError ??
            (_phoneTouched && !_phoneFocus.hasFocus && !_phoneOk
                ? l.err_phone_incomplete
                : null);
    final phoneComplete = isPhoneComplete(_digits) && phoneError == null;

    return OnboardingShell(
      step: 2,
      title: l.onb_name_title,
      subtitle: l.onb_name_sub,
      primaryLabel: l.onb_continue,
      busy: _saving,
      onBack: widget.onBack,
      onPrimary: _canContinue ? _save : null,
      onSkip: () => widget.onDone(null),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            label: l.onb_name_label,
            help: l.onb_name_hint,
            error: nameError,
            child: TextField(
              controller: _name,
              focusNode: _nameFocus,
              readOnly: _saving,
              keyboardType: TextInputType.name,
              contextMenuBuilder: flutterTextContextMenu,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              textInputAction: TextInputAction.next,
              onChanged: (_) => setState(() => _nameServerError = null),
              style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
              decoration: _decoration(context,
                  hint: l.onb_name_placeholder, error: nameError != null),
            ),
          ),
          const SizedBox(height: AppSpace.s5),
          _Field(
            label: l.onb_phone_label,
            help: l.onb_phone_hint,
            error: phoneError,
            child: Semantics(
              label: '${l.onb_phone_label}, +994',
              child: TextField(
                controller: _phone,
                focusNode: _phoneFocus,
                readOnly: _saving,
                keyboardType: TextInputType.phone,
                contextMenuBuilder: flutterTextContextMenu,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                textInputAction: TextInputAction.done,
                inputFormatters: [
                  AzPhoneInputFormatter(
                      onInsert: ({required refused}) =>
                          setState(() => _phoneRefused = refused)),
                ],
                onChanged: (_) => setState(() {
                  _phoneServerError = null;
                  _phoneRefused = false;
                }),
                style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
                decoration: _decoration(
                  context,
                  hint: '50 123-45-67',
                  error: phoneError != null,
                  success: phoneComplete,
                  prefix: Padding(
                    padding: const EdgeInsets.only(left: AppSpace.s4, right: AppSpace.s3),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Text('+994',
                          style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary)),
                      const SizedBox(width: AppSpace.s3),
                      Container(width: 1, height: 24, color: t.borderStrong),
                    ]),
                  ),
                  suffix: phoneComplete
                      ? Icon(LucideIcons.check, size: AppSize.iconMd, color: t.statusSuccess)
                      : null,
                ),
              ),
            ),
          ),
          if (phoneError == null && startsWithCountryCode(_digits))
            InfoLine(l.phone_starts_994_hint),
        ],
      ),
    );
  }
}

InputDecoration _decoration(
  BuildContext context, {
  required String hint,
  bool error = false,
  bool success = false,
  Widget? prefix,
  Widget? suffix,
}) {
  final t = context.tokens;
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        borderSide: BorderSide(color: c, width: w),
      );
  final idle = error ? t.statusError : success ? t.statusSuccess : t.borderStrong;
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
    filled: true,
    fillColor: t.bgSurface,
    constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
    contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 18),
    prefixIcon: prefix,
    prefixIconConstraints: const BoxConstraints(minHeight: 24),
    suffixIcon: suffix,
    enabledBorder: b(idle, error || success ? 2 : 1),
    focusedBorder: b(error ? t.statusError : t.borderFocus, 2),
  );
}

/// Upper-case label, the field, then help or error (icon + text, live region).
class _Field extends StatelessWidget {
  const _Field(
      {required this.label, required this.help, required this.error, required this.child});

  final String label;
  final String help;
  final String? error;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, label),
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s2),
        child,
        const SizedBox(height: AppSpace.s2),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert, size: AppSize.iconSm, color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Text(error!,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ]),
          )
        else
          Text(help, style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
      ],
    );
  }
}
