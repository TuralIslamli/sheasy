import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/phone_field.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/features/onboarding/presentation/sector_step.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/profile/domain/address.dart';
import 'package:sheasy/features/profile/presentation/address_section.dart';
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
  final _name = TextEditingController();
  final _nameFocus = FocusNode();
  final _nameKey = GlobalKey();
  final _phone = PhoneController();
  final _phoneKey = GlobalKey();
  final _address = TextEditingController();
  final _addressFocus = FocusNode();
  final _addressKey = GlobalKey();
  String _initialAddress = '';

  /// What the server has, and what the switch showed on open: they differ
  /// for `public` with no address.
  bool _serverPublic = false;
  bool _initialPublic = false;
  bool _public = false;
  bool _addressLeft = false;
  AddressError? _addressServerError;
  final _sectors = <String>{};
  Set<String> _initialSectors = const {};
  String _initialName = '';

  /// The form starts from the saved profile: saving from an empty one would
  /// replace the sectors with only the new choice (audit: «Bərbər» lost).
  bool _filled = false;

  bool _saving = false;
  bool _nameTouched = false;
  String? _nameServerError;
  String? _phoneServerError;

  @override
  void initState() {
    super.initState();
    _addressFocus.addListener(() {
      if (!_addressFocus.hasFocus) setState(() => _addressLeft = true);
    });
    final me = ref.read(currentMeProvider);
    _fill(me?.profile);
    ref.listenManual(currentMeProvider, (was, next) {
      if (!_filled || !_dirty && !_saving && next?.profile != was?.profile) {
        setState(() => _fill(next?.profile));
      }
    });
    // The profile may have changed on another phone, and the sectors are saved
    // whole (TECH-133).
    if (me != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ref.invalidate(meProvider);
      });
    }
  }

  void _fill(MasterProfile? profile) {
    if (profile == null) return;
    final first = !_filled;
    _filled = true;
    // Setting the same text would move the cursor.
    void put(TextEditingController field, String text) {
      if (field.text != text) field.text = text;
    }

    put(_name, profile.displayName ?? '');
    _initialSectors = {...profile.sectors};
    _sectors
      ..clear()
      ..addAll(_initialSectors);
    // Strip the fixed +994 so the editable field holds the 9 national digits.
    final digits = phoneDigits(profile.contactPhone ?? '');
    if (first || digits != _digits) _phone.fill(digits);
    put(_address, profile.address ?? '');
    _initialAddress = _addressText;
    _lastLength = _initialAddress.runes.length;
    _serverPublic = profile.addressVisibility == 'public';
    _initialPublic = _serverPublic && _initialAddress.isNotEmpty;
    _public = _initialPublic;
    _initialName = _nameText;
    _phone.saved = _digits;
    if (first && widget.focusPhone) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _phone.focus.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _nameFocus.dispose();
    _address.dispose();
    _addressFocus.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String get _digits => _phone.digits;
  bool get _nameOk => _nameText.isEmpty || isNameValid(_nameText);
  String get _addressText => normalizeAddress(_address.text);
  bool get _canSave =>
      _filled &&
      _nameOk &&
      !_phone.incomplete &&
      _addressServerError == null &&
      addressError(_address.text) == null &&
      !_saving;
  bool get _addressChanged => _addressText != _initialAddress;
  bool get _publicChanged => _public != _initialPublic;
  bool get _nameChanged => _nameText != _initialName;
  bool get _phoneChanged => _digits != _phone.saved;
  bool get _sectorsChanged => !(_sectors.length == _initialSectors.length &&
      _sectors.containsAll(_initialSectors));

  bool get _dirty =>
      _nameChanged ||
      _phoneChanged ||
      _addressChanged ||
      _publicChanged ||
      _sectorsChanged;

  void _showReason() {
    setState(() {
      _nameTouched = true;
      _addressLeft = true;
      _phone.ask(first: _nameOk && _phone.incomplete);
    });
    !_nameOk
        ? goToField(_nameFocus, _nameKey)
        : _phone.incomplete
            ? goToField(_phone.focus, _phoneKey)
            : goToField(_addressFocus, _addressKey);
  }

  Future<void> _save() async {
    setState(() {
      _nameTouched = true;
      _nameServerError = null;
      _phoneServerError = null;
      _addressServerError = null;
    });
    if (!_nameOk || _phone.incomplete || addressError(_address.text) != null) return;

    // Only changed fields (D-100 p.3): an unchanged `displayName` would still
    // regenerate a not-yet-customized slug, i.e. the public link.
    final nameChanged = _nameChanged;
    final phoneChanged = _phoneChanged;
    final sectorsChanged = _sectorsChanged;
    final addressChanged = _addressChanged;
    // A removed address always goes with `after_booking`; a first address
    // over a stored `public` does too, unless the switch was turned on.
    final sendVisibility = _publicChanged ||
        (addressChanged && (_addressText.isEmpty || _public != _serverPublic));
    if (!_dirty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() => _saving = true);
    final l = AppLocalizations.of(context);
    final store = ref.read(sessionStoreProvider);
    final session = store.session;
    try {
      await ref.read(profileNotifierProvider.notifier).updateProfile(
            displayName: nameChanged ? _nameText : null, // empty string clears
            contactPhone: phoneChanged
                ? (_digits.isEmpty ? '' : '+994$_digits')
                : null,
            address: addressChanged ? _addressText : null,
            addressVisibility: sendVisibility
                ? (_public ? 'public' : 'after_booking')
                : null,
            // In the display order of the sector list.
            sectors: sectorsChanged
                ? [for (final c in sectorCodes) if (_sectors.contains(c)) c]
                : null,
          );
      if (!mounted || session != store.session) return;
      ref.invalidate(meProvider); // the Settings card and the Home header
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted || session != store.session) return;
      // The form cannot be left while saving: any failure must unlock it.
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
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
          if (fields.containsKey('address')) {
            _addressServerError = addressErrorFromCode(fields['address']!);
          }
        }
      });
      if (_addressServerError != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final field = _addressKey.currentContext;
          if (field != null) Scrollable.ensureVisible(field);
        });
      }
      // A field this form does not show must not fail silently.
      if (_nameServerError == null &&
          _phoneServerError == null &&
          _addressServerError == null) {
        showMessage(
            ScaffoldMessenger.of(context), apiErrorText(l, e.messageKey));
      }
    }
  }

  int _lastLength = 0;

  /// The counter is read when 180 and 200 are reached, not on every key.
  void _announceCounter() {
    final length = _addressText.runes.length;
    for (final mark in [180, addressMaxLength]) {
      if (_lastLength < mark && length >= mark) {
        // `sendAnnouncement` needs Flutter 3.35.
        // ignore: deprecated_member_use
        SemanticsService.announce(
            '$length/$addressMaxLength', Directionality.of(context));
        break;
      }
    }
    _lastLength = length;
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = AppLocalizations.of(context);

    final nameError = _nameServerError ??
        (_nameTouched && !_nameOk ? l.err_name_invalid : null);

    return PopScope(
      canPop: !(_saving || _dirty),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _saving) return;
        if (await confirmUnsaved(context) && context.mounted) Navigator.of(context).pop();
      },
      child: MessageAboveBlock(
        child: Scaffold(
      backgroundColor: t.bgScreen,
      appBar: AppBar(
        backgroundColor: t.bgScreen,
        elevation: 0,
        leading: BackButton(color: t.textPrimary),
        title: Text(l.profile_edit_title,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
      ),
      body: SafeArea(
        child: !_filled
            ? _NotLoaded(me: ref.watch(meProvider))
            : Column(children: [
          Expanded(
            // Not a lazy list: a server error scrolls back to its field.
            child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
            // Name
            _FieldLabel(l.onb_name_label, key: _nameKey),
            const SizedBox(height: AppSpace.s2),
            TextField(
              controller: _name,
              focusNode: _nameFocus,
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
            PhoneField(
              key: _phoneKey,
              label: l.onb_phone_label,
              controller: _phone,
              readOnly: _saving,
              error: _phoneServerError,
              help: l.onb_phone_hint,
              showComplete: true,
              onChanged: () => setState(() => _phoneServerError = null),
            ),
            const SizedBox(height: AppSpace.s5),

            AddressSection(
              key: _addressKey,
              controller: _address,
              focusNode: _addressFocus,
              enabled: !_saving,
              error: _addressServerError ??
                  addressError(_address.text, left: _addressLeft),
              isPublic: _public,
              onChanged: (_) {
                _announceCounter();
                setState(() {
                  _addressServerError = null;
                  if (_addressText.isEmpty) _public = false;
                });
              },
              onPublicChanged: (v) => setState(() => _public = v),
            ),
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
          )),
          ),
          PinnedBlock(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: PrimaryButton(
                label: l.save,
                busy: _saving,
                onPressed: _canSave ? _save : null,
                onBlocked: _showReason,
                blockedReason: !_nameOk
                    ? l.err_name_invalid
                    : _phone.incomplete
                        ? l.err_phone_incomplete
                        : addressErrorText(
                            l, _addressServerError ?? addressError(_address.text)),
              ),
            ),
          ),
        ]),
      ),
    )));
  }
}

/// `/v1/me` is loading or failed: no form, so an empty one is never saved.
class _NotLoaded extends ConsumerWidget {
  const _NotLoaded({required this.me});
  final AsyncValue<MeResponse> me;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final e = me.error;
    // A retry keeps the old error: `isLoading` tells it apart.
    if (e == null || me.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpace.screenX),
      child: StateMessage(
        icon: LucideIcons.wifiOff,
        error: true,
        title: apiErrorCause(l, e, l.cal_error_title),
        action: SecondaryButton(
            label: l.retry,
            icon: LucideIcons.refreshCw,
            onPressed: () => ref.invalidate(meProvider)),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Text(upperFor(context, text),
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
      child: Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.circleAlert, size: AppSize.iconSm, applyTextScaling: true, color: t.statusError),
          const SizedBox(width: AppSpace.s1),
          Expanded(
            child: Text(text,
                style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
          ),
        ]),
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
  final border = error ? t.statusError : t.borderStrong;
  return InputDecoration(
    hintText: hint,
    hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
    filled: true,
    fillColor: t.bgSurface,
    constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
    contentPadding:
        const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: 18),
    enabledBorder: b(error ? t.statusError : t.borderDefault, error ? 2 : 1),
    focusedBorder: b(border, 2),
    disabledBorder: b(t.borderDefault, 1),
  );
}
