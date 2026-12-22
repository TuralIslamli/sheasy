import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Minimal profile editor so the master can set the name and contact phone
/// required for online booking readiness (UI-28 checklist shortcuts). This is
/// the small slice of UI-30 needed to reach the ready state; the full settings
/// screen lands with UI-30.
class ProfileEditScreen extends ConsumerStatefulWidget {
  const ProfileEditScreen({super.key, this.focusPhone = false});

  /// When true, the phone field is focused on open (contact_phone shortcut).
  final bool focusPhone;

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  late final TextEditingController _name;
  late final TextEditingController _phone;
  final _phoneFocus = FocusNode();
  late final Set<String> _sectors;
  late final Set<String> _initialSectors;
  late final String _initialName;
  late final String _initialDigits;

  bool _saving = false;
  bool _nameTouched = false;
  bool _phoneTouched = false;
  String? _nameServerError;
  String? _phoneServerError;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(profileNotifierProvider).me?.profile;
    _name = TextEditingController(text: profile?.displayName ?? '');
    _initialSectors = {...?profile?.sectors};
    _sectors = {..._initialSectors};
    final phone = profile?.contactPhone ?? '';
    // Strip the fixed +994 so the editable field holds the 9 national digits.
    _phone = TextEditingController(
        text: formatPhoneDigits(phoneDigits(phone)));
    _initialName = _nameText;
    _initialDigits = _digits;
    if (widget.focusPhone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _phoneFocus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _phoneFocus.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String get _digits => phoneDigits(_phone.text);
  bool get _nameOk => _nameText.isEmpty || isNameValid(_nameText);
  bool get _phoneOk => _digits.isEmpty || _digits.length == 9;
  bool get _canSave => _nameOk && _phoneOk && !_saving;

  Future<void> _save() async {
    setState(() {
      _nameTouched = true;
      _phoneTouched = true;
      _nameServerError = null;
      _phoneServerError = null;
    });
    if (!_nameOk || !_phoneOk) return;

    // Only changed fields (D-100 p.3): an unchanged `displayName` would still
    // regenerate a not-yet-customized slug, i.e. the public link.
    final nameChanged = _nameText != _initialName;
    final phoneChanged = _digits != _initialDigits;
    final sectorsChanged = !(_sectors.length == _initialSectors.length &&
        _sectors.containsAll(_initialSectors));
    if (!nameChanged && !phoneChanged && !sectorsChanged) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final l = AppLocalizations.of(context);
    try {
      await ref.read(profileNotifierProvider.notifier).updateProfile(
            displayName: nameChanged ? _nameText : null, // empty string clears
            contactPhone: phoneChanged
                ? (_digits.isEmpty ? '' : '+994$_digits')
                : null,
            // In the display order of the sector list.
            sectors: sectorsChanged
                ? [for (final c in sectorCodes) if (_sectors.contains(c)) c]
                : null,
          );
      if (mounted) Navigator.of(context).pop();
    } on ApiError catch (e) {
      if (!mounted) return;
      final fields = {
        for (final f in (e.details?['fields'] as List?) ?? const [])
          if (f is Map) f['field']: f['code']
      };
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
          }
        }
      });
      if (e.code != 'VALIDATION_ERROR' || fields.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(apiErrorText(l, e.messageKey))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = AppLocalizations.of(context);

    final nameError = _nameServerError ??
        (_nameTouched && !_nameOk ? l.err_name_invalid : null);
    final phoneError = _phoneServerError ??
        (_phoneTouched && !_phoneOk ? l.err_phone_incomplete : null);
    final phoneComplete = _digits.length == 9 && phoneError == null;

    return Scaffold(
      backgroundColor: t.bgScreen,
      appBar: AppBar(
        backgroundColor: t.bgScreen,
        elevation: 0,
        leading: BackButton(color: t.textPrimary),
        title: Text(l.profile_edit_title,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
      ),
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            // Name
            _FieldLabel(l.onb_name_label),
            const SizedBox(height: AppSpace.s2),
            TextField(
              controller: _name,
              enabled: !_saving,
              keyboardType: TextInputType.name,
              textCapitalization: TextCapitalization.words,
              contextMenuBuilder: flutterTextContextMenu,
              onChanged: (_) => setState(() {
                _nameTouched = true;
                _nameServerError = null;
              }),
              style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
              decoration: _decoration(context,
                  hint: l.onb_name_placeholder, error: nameError != null),
            ),
            if (nameError != null) _ErrorText(nameError),
            const SizedBox(height: AppSpace.s5),

            // Phone
            _FieldLabel(l.onb_phone_label),
            const SizedBox(height: AppSpace.s2),
            TextField(
              controller: _phone,
              focusNode: _phoneFocus,
              enabled: !_saving,
              keyboardType: TextInputType.phone,
              contextMenuBuilder: flutterTextContextMenu,
              inputFormatters: [AzPhoneInputFormatter()],
              onChanged: (_) => setState(() {
                _phoneTouched = true;
                _phoneServerError = null;
              }),
              style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
              decoration: _decoration(
                context,
                hint: '50 123-45-67',
                error: phoneError != null,
                success: phoneComplete,
                prefix: Padding(
                  padding:
                      const EdgeInsets.only(left: AppSpace.s4, right: AppSpace.s3),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text('+994',
                        style: AppTextStyles.bodyMd()
                            .copyWith(color: t.textPrimary)),
                    const SizedBox(width: AppSpace.s3),
                    Container(width: 1, height: 24, color: t.borderStrong),
                  ]),
                ),
                suffix: phoneComplete
                    ? Icon(LucideIcons.check,
                        size: AppSize.iconMd, color: t.statusSuccess)
                    : null,
              ),
            ),
            if (phoneError != null)
              _ErrorText(phoneError)
            else ...[
              const SizedBox(height: AppSpace.s2),
              Text(l.onb_phone_hint,
                  style:
                      AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
            ],
            const SizedBox(height: AppSpace.s6),

            // Sectors (UI-30): multi-select, all sectorCodes.
            _FieldLabel(l.profile_sectors),
            const SizedBox(height: AppSpace.s2),
            LayoutBuilder(builder: (context, c) {
              final w = (c.maxWidth - AppSpace.s2) / 2;
              return Wrap(
                spacing: AppSpace.s2,
                runSpacing: AppSpace.s2,
                children: [
                  for (final code in sectorCodes)
                    SizedBox(
                      width: w,
                      child: SectorTile(
                        label: sectorLabel(l, code),
                        selected: _sectors.contains(code),
                        onTap: _saving
                            ? null
                            : () => setState(() => _sectors.contains(code)
                                ? _sectors.remove(code)
                                : _sectors.add(code)),
                      ),
                    ),
                ],
              );
            }),
          ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: PrimaryButton(
              label: l.save,
              busy: _saving,
              onPressed: _canSave ? _save : null,
            ),
          ),
        ]),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(text.toUpperCase(),
        style: AppTextStyles.labelSm().copyWith(color: t.textSecondary));
  }
}

class _ErrorText extends StatelessWidget {
  const _ErrorText(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Text(text,
          style: AppTextStyles.bodySm().copyWith(color: t.statusError)),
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
  final border = error
      ? t.statusError
      : success
          ? t.statusSuccess
          : t.borderStrong;
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textTertiary),
    filled: true,
    fillColor: t.bgSurface,
    constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
    contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 18),
    prefixIcon: prefix,
    suffixIcon: suffix,
    enabledBorder: b(error ? t.statusError : t.borderDefault, error ? 2 : 1),
    focusedBorder: b(border, 2),
    disabledBorder: b(t.borderDefault, 1),
  );
}
