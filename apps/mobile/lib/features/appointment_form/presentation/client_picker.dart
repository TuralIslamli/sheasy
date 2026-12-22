import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// FB-06: the system contact picker (one person + one number, no contacts
/// permission). Overridden in widget tests.
final contactPickerProvider = Provider<Future<Contact?> Function()>(
    (ref) => FlutterNativeContactPicker().selectPhoneNumber);

/// What the master chose in the «Müştəri» block.
sealed class ClientChoice {
  const ClientChoice();
}

class ExistingClient extends ClientChoice {
  const ExistingClient(this.client);
  final ClientRef client;
}

/// Inline new client: name 2–60 + optional `+994` phone (UI-26 rule 4).
class NewClient extends ClientChoice {
  const NewClient(this.name, this.phoneDigits);
  final String name;
  final String phoneDigits;

  bool get nameOk => isClientNameValid(name);
  bool get phoneOk => phoneDigits.isEmpty || phoneDigits.length == 9;
  bool get isValid => nameOk && phoneOk;
}

/// The search `query` is at most 60 UTF-16 units (API); a cut there must
/// not split an emoji's surrogate pair.
String _cut60(String q) {
  if (q.length <= 60) return q;
  final last = q.codeUnitAt(59);
  return q.substring(0, last >= 0xD800 && last <= 0xDBFF ? 59 : 60);
}

/// M4 §1: search (debounce 300 ms) → result rows + «Yeni müştəri: «q»»;
/// a selected client is a row with ✕; new client = name + phone card.
class ClientPicker extends ConsumerStatefulWidget {
  const ClientPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.error,
    this.nameError,
    this.phoneError,
    this.enabled = true,
    this.allowNew = true,
  });

  final ClientChoice? value;
  final ValueChanged<ClientChoice?> onChanged;
  final String? error;

  /// Errors under the new client's name and phone fields.
  final String? nameError;
  final String? phoneError;
  final bool enabled;

  /// False in the edit form: `PATCH /v1/appointments/{id}` takes only an
  /// existing `clientId`, so a new client there would be silently dropped.
  final bool allowNew;

  @override
  ConsumerState<ClientPicker> createState() => _ClientPickerState();
}

class _ClientPickerState extends ConsumerState<ClientPicker> {
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  Timer? _debounce;
  List<ClientRef> _results = const [];
  int _requestSeq = 0;
  bool _picking = false;
  bool _phoneHint = false;

  /// Shown in the picker: a SnackBar is drawn under the form sheet.
  bool _pickFailed = false;

  @override
  void initState() {
    super.initState();
    final v = widget.value;
    if (v is NewClient) {
      _name.text = v.name;
      _phone.text = formatPhoneDigits(v.phoneDigits);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    setState(() => _pickFailed = false);
    final query = q.trim();
    if (query.isEmpty) {
      setState(() => _results = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final seq = ++_requestSeq;
      try {
        final found = await ref
            .read(appointmentsRepositoryProvider)
            .searchClients(_cut60(query));
        if (mounted && seq == _requestSeq) setState(() => _results = found);
      } catch (_) {
        if (mounted && seq == _requestSeq) setState(() => _results = const []);
      }
    });
  }

  void _newClient() {
    final q = _query.text.trim();
    final digits = phoneDigits(q);
    // A typed number goes to the phone field, a typed name to the name field.
    final isPhone = RegExp(r'^[\d\s+()-]+$').hasMatch(q) && digits.length >= 3;
    _name.text = isPhone ? '' : q;
    _phone.text = isPhone ? formatPhoneDigits(digits) : '';
    _phoneHint = false;
    _emitNew();
  }

  /// FB-06: contact → existing client with the same phone, else a prefilled
  /// [NewClient] (create only). Only the picked name and number are read; nothing is logged
  /// or stored (rule 13).
  Future<void> _pickContact() async {
    setState(() {
      _picking = true;
      _pickFailed = false;
    });
    final Contact? contact;
    try {
      contact = await ref.read(contactPickerProvider)();
    } on PlatformException {
      if (mounted) {
        setState(() {
          _picking = false;
          _pickFailed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    if (contact == null) return setState(() => _picking = false);

    var name = (contact.fullName ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.characters.length > 60) name = name.characters.take(60).toString();
    final digits = azPhoneFromContact(contact.selectedPhoneNumber ?? '');

    if (digits != null) {
      try {
        final found = await ref.read(appointmentsRepositoryProvider).searchClients(digits);
        final match = found.where((c) => c.phoneNumber == '+994$digits').firstOrNull;
        if (match != null) {
          if (!mounted) return;
          setState(() => _picking = false);
          if (!widget.enabled) return; // the form is being saved (D-189)
          return widget.onChanged(ExistingClient(match));
        }
      } catch (_) {
        // Rule 8: offline → new client; backend find-or-create links by phone.
      }
      if (!mounted) return;
      if (!widget.enabled) return setState(() => _picking = false);
    }
    if (!widget.allowNew) {
      // Edit takes only an existing client: search by the contact, with the note.
      setState(() => _picking = false);
      _query.text = name.isNotEmpty ? name : digits ?? '';
      return _onQuery(_query.text);
    }
    setState(() {
      _picking = false;
      _phoneHint = digits == null;
    });
    _name.text = name;
    _phone.text = formatPhoneDigits(digits ?? '');
    _emitNew();
  }

  void _emitNew() =>
      widget.onChanged(NewClient(_name.text, phoneDigits(_phone.text)));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final v = widget.value;

    final Widget body;
    if (v is ExistingClient) {
      body = _Card(children: [
        _ClientRow(
          client: v.client,
          trailing: IconButton(
            tooltip: l.close,
            icon: Icon(LucideIcons.x, size: AppSize.iconMd, color: t.textSecondary),
            onPressed: widget.enabled ? () => widget.onChanged(null) : null,
          ),
        ),
      ]);
    } else if (v is NewClient) {
      body = _Card(padding: const EdgeInsets.all(AppSpace.s4), children: [
        LabeledTextField(
          label: l.appt_new_client,
          controller: _name,
          readOnly: !widget.enabled,
          textCapitalization: TextCapitalization.words,
          error: widget.nameError,
          onChanged: (_) => _emitNew(),
        ),
        const SizedBox(height: AppSpace.s2),
        LabeledTextField(
          label: l.appt_phone_optional,
          controller: _phone,
          readOnly: !widget.enabled,
          hint: '50 123-45-67',
          error: widget.phoneError,
          keyboardType: TextInputType.phone,
          inputFormatters: [AzPhoneInputFormatter()],
          onChanged: (_) {
            if (_phoneHint) setState(() => _phoneHint = false);
            _emitNew();
          },
          prefix: Padding(
            padding: const EdgeInsets.only(left: AppSpace.s4, right: AppSpace.s3),
            child: Text('+994',
                style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary)),
          ),
        ),
        if (_phoneHint)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1),
            child: Semantics(
              liveRegion: true,
              child: Text(l.contacts_phone_not_az,
                  style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, AppSize.touchTargetMin),
              foregroundColor: t.textAccent,
            ),
            onPressed: widget.enabled ? () => widget.onChanged(null) : null,
            child: Text(l.appt_pick_existing, style: AppTextStyles.labelLg()),
          ),
        ),
      ]);
    } else {
      final q = _query.text.trim();
      body = Column(children: [
        TextField(
          controller: _query,
          enabled: widget.enabled,
          onChanged: _onQuery,
          style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
          decoration: InputDecoration(
            hintText: l.appt_client_search,
            hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
            prefixIcon: Icon(LucideIcons.search, size: AppSize.iconMd, color: t.textSecondary),
            filled: true,
            fillColor: t.bgSurface,
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: BorderSide(
                  color: widget.error != null ? t.statusError : t.borderStrong,
                  width: widget.error != null ? 2 : 1),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              borderSide: BorderSide(color: t.borderFocus, width: 2),
            ),
          ),
        ),
        if (!kIsWeb)
          Align(
            alignment: Alignment.centerLeft,
            child: Semantics(
              label: l.a11y_pick_contact,
              excludeSemantics: true,
              button: true,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size(0, AppSize.touchTargetMin),
                  foregroundColor: t.textAccent,
                ),
                onPressed: widget.enabled && !_picking ? _pickContact : null,
                icon: const Icon(LucideIcons.contactRound, size: AppSize.iconMd),
                label: Text(l.appt_pick_contact, style: AppTextStyles.labelLg()),
              ),
            ),
          ),
        if (_pickFailed) FieldError(l.contacts_pick_error),
        if (q.isNotEmpty) ...[
          const SizedBox(height: AppSpace.s2),
          _Card(children: [
            for (final c in _results)
              InkWell(
                onTap: () => widget.onChanged(ExistingClient(c)),
                child: _ClientRow(client: c),
              ),
            if (widget.allowNew)
              InkWell(
                onTap: _newClient,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
                    child: Row(children: [
                      Icon(LucideIcons.plus, size: AppSize.iconMd, color: t.textAccent),
                      const SizedBox(width: AppSpace.s3),
                      Expanded(
                        child: Text(l.appt_new_client_q(q),
                            style: AppTextStyles.labelLg().copyWith(color: t.textAccent)),
                      ),
                    ]),
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(AppSpace.s4),
                child: Text(l.appt_edit_existing_only,
                    style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
              ),
          ]),
        ],
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      body,
      if (widget.error != null) FieldError(widget.error!),
    ]);
  }
}

/// Error line under a block: icon + text, live region.
class FieldError extends StatelessWidget {
  const FieldError(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.circleAlert, size: AppSize.iconSm, color: t.statusError),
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

class _Card extends StatelessWidget {
  const _Card({required this.children, this.padding = EdgeInsets.zero});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: padding,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: children),
    );
  }
}

class _ClientRow extends StatelessWidget {
  const _ClientRow({required this.client, this.trailing});

  final ClientRef client;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final initials = initialsOf(client.name);
    final phone = client.phoneNumber;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 56),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: AppSpace.s2),
        child: Row(children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: t.bgAccentSubtle,
            child: Text(initials,
                style: AppTextStyles.labelSm().copyWith(color: t.textAccent)),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(client.name,
                  style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              if (phone != null)
                Text('+994 ${formatPhoneDigits(phoneDigits(phone))}',
                    style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
            ]),
          ),
          if (trailing != null) trailing!,
        ]),
      ),
    );
  }
}
