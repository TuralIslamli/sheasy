import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/phone_field.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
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
    this.savedName,
  });

  /// Saved profile (or null when skipped).
  final ValueChanged<MeResponse?> onDone;
  final VoidCallback onBack;

  /// Name from the profile, later also from Google / Apple (D-89, D-91).
  final String? initialName;

  /// `+994XXXXXXXXX` from the profile.
  final String? initialPhone;

  /// The name in the profile; [initialName] may not be saved yet.
  final String? savedName;

  @override
  ConsumerState<NameStep> createState() => _NameStepState();
}

class _NameStepState extends ConsumerState<NameStep> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  late final _phone = PhoneController(widget.initialPhone);
  final _nameFocus = FocusNode();
  final _nameKey = GlobalKey();
  final _phoneKey = GlobalKey();

  /// The server may have a value: an erased field is then sent as «».
  late bool _nameSaved = widget.savedName?.isNotEmpty ?? false;
  late bool _phoneSaved = widget.initialPhone?.isNotEmpty ?? false;
  bool _nameTouched = false;

  /// «Davam et» was pressed with both fields empty.
  bool _askEither = false;
  String? _nameServerError;
  String? _phoneServerError;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _nameFocus.addListener(() {
      if (!_nameFocus.hasFocus) setState(() => _nameTouched = true);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String get _digits => _phone.digits;
  bool get _nameOk => _nameText.isEmpty || isNameValid(_nameText);
  bool get _empty => _nameText.isEmpty && _digits.isEmpty;
  bool get _canContinue =>
      !_empty &&
      _nameOk &&
      !_phone.incomplete &&
      _nameServerError == null &&
      _phoneServerError == null;

  void _showReason() {
    final toName = _empty || !_nameOk || _nameServerError != null;
    setState(() {
      _askEither = _empty;
      // The first letter after «name or number» is not an error yet.
      if (!_empty) _nameTouched = true;
      _phone.ask(first: !toName);
    });
    toName
        ? goToField(_nameFocus, _nameKey)
        : goToField(_phone.focus, _phoneKey);
  }

  Future<void> _save() async {
    if (_saving) return; // the snackbar's retry, or the button after it
    final l = AppLocalizations.of(context);
    setState(() => _saving = true);
    final body = {
      if (_nameText.isNotEmpty || _nameSaved) 'displayName': _nameText,
      if (_digits.isNotEmpty || _phoneSaved)
        'contactPhone': _digits.isEmpty ? '' : '+994$_digits',
    };
    // Before the answer: the server may save it and the answer get lost.
    _nameSaved |= _nameText.isNotEmpty;
    _phoneSaved |= _digits.isNotEmpty;
    try {
      final me =
          await ref.read(onboardingRepositoryProvider).updateProfile(body);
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
            _phone.refused = false;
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

    return OnboardingShell(
      step: 2,
      title: l.onb_name_title,
      subtitle: l.onb_name_sub,
      primaryLabel: l.onb_continue,
      busy: _saving,
      onBack: widget.onBack,
      onPrimary: _canContinue ? _save : null,
      onSkip: () => widget.onDone(null),
      onBlocked: _showReason,
      blockedReason: _empty
          ? l.onb_name_or_phone
          : !_nameOk || _nameServerError != null
              ? _nameServerError ?? l.err_name_invalid
              : _phoneServerError ?? l.err_phone_incomplete,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Field(
            label: l.onb_name_label,
            key: _nameKey,
            help: _askEither ? l.onb_name_or_phone : l.onb_name_hint,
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
              onChanged: (_) => setState(() {
                _nameServerError = null;
                _askEither = false;
              }),
              style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
              decoration: _decoration(context,
                  hint: l.onb_name_placeholder, error: nameError != null),
            ),
          ),
          const SizedBox(height: AppSpace.s5),
          PhoneField(
            key: _phoneKey,
            label: l.onb_phone_label,
            controller: _phone,
            readOnly: _saving,
            error: _phoneServerError,
            help: l.onb_phone_hint,
            showComplete: true,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            onChanged: () => setState(() {
              _phoneServerError = null;
              _askEither = false;
            }),
          ),
        ],
      ),
    );
  }
}

InputDecoration _decoration(
  BuildContext context, {
  required String hint,
  bool error = false,
}) {
  final t = context.tokens;
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
    filled: true,
    fillColor: t.bgSurface,
    constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
    contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 18),
    enabledBorder: b(error ? t.statusError : t.borderStrong, error ? 2 : 1),
    focusedBorder: b(error ? t.statusError : t.borderFocus, 2),
  );
}

/// Upper-case label, the field, then help or error (icon + text, live region).
class _Field extends StatelessWidget {
  const _Field(
      {super.key, required this.label, required this.help, required this.error, required this.child});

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
        MergeSemantics(
          child: Semantics(hint: error == null ? help : null, child: child),
        ),
        const SizedBox(height: AppSpace.s2),
        if (error != null)
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert, size: AppSize.iconSm, applyTextScaling: true, color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Text(error!,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ]),
          )
        else
          // Read with the field.
          ExcludeSemantics(
            child: Text(help,
                style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
          ),
      ],
    );
  }
}
