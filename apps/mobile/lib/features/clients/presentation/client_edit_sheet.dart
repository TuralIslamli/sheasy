import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

Future<void> showClientEditSheet(BuildContext context, api.Client client) =>
    showModalBottomSheet<void>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.tokens.bgSurface,
      // A drag closes a sheet past PopScope; ✕, the barrier and Back ask first.
      enableDrag: false,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => ClientEditSheet(client: client),
    );

/// «Müştərini redaktə et»: name (2–60), phone (`+994` + 9 digits or empty),
/// notes (≤ 1000). Sends only the changed fields.
class ClientEditSheet extends ConsumerStatefulWidget {
  const ClientEditSheet({super.key, required this.client});

  final api.Client client;

  @override
  ConsumerState<ClientEditSheet> createState() => _ClientEditSheetState();
}

class _ClientEditSheetState extends ConsumerState<ClientEditSheet> {
  late final _name = TextEditingController(text: widget.client.name);
  late final _phone = TextEditingController(
      text: formatPhoneDigits(phoneDigits(widget.client.phoneNumber ?? '')));
  late final _notes = TextEditingController(text: widget.client.notes ?? '');
  bool _busy = false;
  bool _phoneTaken = false;
  ApiError? _failure;
  Map<String, String> _fieldErrors = const {};

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _notes.dispose();
    super.dispose();
  }

  String get _nameText => _name.text.trim();
  String get _digits => phoneDigits(_phone.text);
  bool get _nameValid => isClientNameValid(_nameText);
  bool get _canSave =>
      _nameValid &&
      (_digits.isEmpty || _digits.length == 9) &&
      !_phoneTaken;

  Map<String, Object?> get _changes {
    final c = widget.client;
    final phone = _digits.isEmpty ? null : '+994$_digits';
    final notes = _notes.text.trim().isEmpty ? null : _notes.text.trim();
    return {
      if (_nameText != c.name) 'name': _nameText,
      if (phone != c.phoneNumber) 'phoneNumber': phone,
      if (notes != (c.notes?.isEmpty ?? true ? null : c.notes)) 'notes': notes,
    };
  }

  Future<void> _save() async {
    final c = widget.client;
    final changes = _changes;
    if (changes.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _busy = true;
      _failure = null;
    });
    try {
      await ref.read(clientsRepositoryProvider).update(c.id, changes);
      // Appointments carry the client's name and phone too.
      invalidateAppointmentData(ref.invalidate);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      // The form cannot be left while saving: any failure must unlock it.
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      setState(() {
        _busy = false;
        _fieldErrors = e.fieldErrors;
        if (e.code == 'CLIENT_PHONE_EXISTS') {
          _phoneTaken = true;
        } else {
          // Errors the fields show need no line under the form.
          final atFields = _fieldErrors.isNotEmpty &&
              _fieldErrors.keys.every({'name', 'phoneNumber'}.contains);
          _failure = atFields ? null : e;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return PopScope(
      canPop: _changes.isEmpty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) Navigator.of(context).pop();
      },
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: AppSpace.s5, right: AppSpace.s3, top: AppSpace.s2),
            child: ConstrainedBox(
              // Grows with large text.
              constraints: const BoxConstraints(minHeight: 52),
              child: Row(children: [
                Expanded(
                  child: Text(l.client_edit_title,
                      style: AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
                ),
                IconButton(
                  tooltip: l.close,
                  icon: Icon(LucideIcons.x, color: t.textPrimary),
                  onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
                ),
              ]),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s5),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                LabeledTextField(
                  label: l.client_name,
                  controller: _name,
                  readOnly: _busy,
                  error: !_nameValid
                      ? l.err_client_name
                      : _fieldErrors['name'] == null
                          ? null
                          : clientNameError(l, _fieldErrors['name']!),
                  textCapitalization: TextCapitalization.words,
                  inputFormatters: [LengthLimitingTextInputFormatter(60)],
                  onChanged: (_) => setState(() => _fieldErrors = const {}),
                ),
                const SizedBox(height: AppSpace.s4),
                LabeledTextField(
                  label: l.client_phone,
                  controller: _phone,
                  readOnly: _busy,
                  hint: '50 123-45-67',
                  help: l.client_phone_help,
                  error: _phoneTaken
                      ? l.err_client_phone_exists
                      : _fieldErrors.containsKey('phoneNumber')
                          ? l.err_phone_invalid
                          : null,
                  keyboardType: TextInputType.phone,
                  inputFormatters: [AzPhoneInputFormatter()],
                  prefix: Padding(
                    padding: const EdgeInsets.only(left: AppSpace.s4, right: AppSpace.s3),
                    child: Text('+994',
                        style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary)),
                  ),
                  onChanged: (_) => setState(() {
                    _phoneTaken = false;
                    _fieldErrors = const {};
                  }),
                ),
                const SizedBox(height: AppSpace.s4),
                LabeledTextField(
                  label: l.client_notes,
                  controller: _notes,
                  readOnly: _busy,
                  maxLength: 1000,
                  maxLengthInCodePoints: true,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => setState(() {}),
                ),
              ]),
            ),
          ),
          Container(
            decoration: BoxDecoration(border: Border(top: BorderSide(color: t.borderDefault))),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s5, AppSpace.s3, AppSpace.s5, AppSpace.s5),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (_failure != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpace.s3),
                  child: Semantics(
                    liveRegion: true,
                    child: Row(children: [
                      Icon(LucideIcons.circleAlert,
                          size: AppSize.iconSm, color: t.statusError),
                      const SizedBox(width: AppSpace.s1),
                      Expanded(
                        child: Text(
                            _failure!.isOffline
                                ? l.err_network
                                : apiErrorText(l, _failure!.messageKey),
                            style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
                      ),
                    ]),
                  ),
                ),
              PrimaryButton(
                  label: l.save, busy: _busy, onPressed: _canSave ? _save : null),
            ]),
          ),
        ],
      ),
    ));
  }
}
