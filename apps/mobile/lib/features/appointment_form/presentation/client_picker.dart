import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_native_contact_picker/flutter_native_contact_picker.dart';
import 'package:flutter_native_contact_picker/model/contact.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/info_line.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/phone_field.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/clients/domain/phone_check.dart';
import 'package:sheasy/features/onboarding/domain/profile_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// FB-06: the system contact picker (one person + one number, no contacts
/// permission). Overridden in widget tests.
final contactPickerProvider = Provider<Future<Contact?> Function()>(
    (ref) => FlutterNativeContactPicker().selectPhoneNumber);

/// What is in the «Müştəri» block; `null` = the search field is empty and the
/// search has not started.
sealed class ClientChoice {
  const ClientChoice();
}

class ExistingClient extends ClientChoice {
  const ExistingClient(this.client);
  final ClientRef client;
}

/// The search of the text in the field. It is over in [found] and [nobody];
/// [failed] is never «nobody».
enum ClientSearch { running, found, nobody, failed }

/// Text in the search field, nobody chosen yet.
class ClientQuery extends ClientChoice {
  const ClientQuery(this.search);
  final ClientSearch search;
}

/// Inline new client: name 2–60 + optional `+994` phone (UI-26 rule 4).
class NewClient extends ClientChoice {
  const NewClient(this.name, this.phoneDigits);
  final String name;
  final String phoneDigits;

  bool get nameOk => isClientNameValid(name);
  bool get phoneOk => phoneDigits.isEmpty || isPhoneComplete(phoneDigits);
  bool get isValid => nameOk && phoneOk;
}

/// M4 §1: search (debounce 300 ms) → «Yeni müştəri: «q»» + result rows;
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
  });

  final ClientChoice? value;
  final ValueChanged<ClientChoice?> onChanged;
  final String? error;

  /// Errors under the new client's name and phone fields; an unfinished number
  /// is said by the phone field itself.
  final String? nameError;
  final String? phoneError;
  final bool enabled;

  @override
  ConsumerState<ClientPicker> createState() => ClientPickerState();
}

/// Public for the form: «Saxla» opens the new client card and waits for the
/// phone check.
class ClientPickerState extends ConsumerState<ClientPicker>
    with SingleTickerProviderStateMixin {
  final _query = TextEditingController();
  final _name = TextEditingController();
  final _phone = PhoneController();
  Timer? _debounce;
  List<ClientRef> _results = const [];
  int _total = 0;
  int _requestSeq = 0;
  bool _picking = false;

  /// Why the last search failed, and whether «retry» is running.
  Object? _searchError;
  bool _retrying = false;

  /// Counts the master's edits: a contact found after one is dropped.
  int _edits = 0;

  /// «Saxla» opened the card: the master is asked to look at it.
  bool _checkLine = false;

  /// That line fades in, with reduced motion too: until it is all there, the
  /// master has not seen it and «Saxla» is not an answer to it (TECH-114).
  late final AnimationController _appear;

  bool get cardAppearing => _appear.isAnimating;

  late final _phoneCheck = PhoneCheck(
      (digits) => ref.read(clientsRepositoryProvider).findByPhone(digits),
      onTaken: () => setState(() {}));

  final _nameKey = GlobalKey();
  final _phoneKey = GlobalKey();
  final _rowKey = GlobalKey();

  BuildContext? get nameContext => _nameKey.currentContext;
  BuildContext? get phoneContext => _phoneKey.currentContext;

  /// The number in the card is another client's.
  bool get phoneTaken => _phoneCheck.takenBy != null;

  Future<void> phoneChecked() => _phoneCheck.done();

  /// «Saxla» found an error at the phone: it replaces `err_phone_not_az`.
  void showPhoneError() => setState(() => _phone
    ..ask()
    ..refused = false);

  /// Shown in the picker: a SnackBar is drawn under the form sheet.
  bool _pickFailed = false;

  @override
  void initState() {
    super.initState();
    _appear = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 400),
        animationBehavior: AnimationBehavior.preserve);
    final v = widget.value;
    if (v is NewClient) {
      _name.text = v.name;
      _phone.fill(v.phoneDigits);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _appear.dispose();
    _phoneCheck.dispose();
    _query.dispose();
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  void _change(ClientChoice? v) {
    _edits++;
    if (v is! NewClient) _phoneCheck.update('');
    widget.onChanged(v);
  }

  /// A choice removes the text field it was made at, and Flutter would give the
  /// focus back to the field focused before it (the price).
  void _choose(ClientChoice? v) {
    FocusManager.instance.primaryFocus?.unfocus();
    _stopSearch();
    _query.clear();
    _change(v);
  }

  void _stopSearch() {
    _debounce?.cancel();
    _requestSeq++; // an answer on its way is dropped
    _results = const [];
    _retrying = false;
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    final seq = ++_requestSeq;
    _pickFailed = false;
    _retrying = false;
    final query = q.trim();
    if (query.isEmpty) {
      _results = const [];
      return _change(null);
    }
    _change(const ClientQuery(ClientSearch.running));
    _debounce = Timer(
        const Duration(milliseconds: 300), () => _search(query, seq));
  }

  Future<void> _search(String query, int seq) async {
    List<ClientRef>? found;
    var total = 0;
    Object? error;
    try {
      final answer = await ref
          .read(appointmentsRepositoryProvider)
          .searchClients(cutSearchQuery(query));
      found = answer.items;
      total = answer.total;
    } catch (e) {
      // [found] stays null: failed.
      error = e;
    }
    if (!mounted || seq != _requestSeq) return;
    _retrying = false;
    _searchError = error;
    _results = found ?? const [];
    _total = total;
    widget.onChanged(ClientQuery(found == null
        ? ClientSearch.failed
        : found.isEmpty
            ? ClientSearch.nobody
            : ClientSearch.found));
  }

  /// The failed search of the text in the field, again; the message stays.
  void _retrySearch() {
    if (_retrying || !widget.enabled) return;
    setState(() => _retrying = true);
    _search(_query.text.trim(), ++_requestSeq);
  }

  /// Text of the search field → the new client card. [bySave]: opened by
  /// «Saxla», not by the row.
  void openNewClient({bool bySave = false}) {
    final q = _query.text.trim();
    // A typed number goes to the phone field, a typed name to the name field.
    final isPhone = looksLikePhone(q);
    final digits = isPhone ? parseAzPhone(q) : '';
    _fillNew(isPhone ? '' : q, digits);
    _checkLine = bySave;
    _choose(NewClient(_name.text, digits ?? ''));
    if (bySave) {
      _appear.forward(from: 0);
      _focusReader(_nameKey);
    }
  }

  /// [digits] null: the number is not Azerbaijani (rules 34 and 39).
  void _fillNew(String name, String? digits, {bool phoneKnown = false}) {
    _name.text = name;
    _phone.fill(digits);
    _checkLine = false;
    _phoneCheck.update(digits ?? '', now: true, known: phoneKnown);
  }

  /// «Mövcuddan seç»: what was typed goes back to the search (rule 4).
  void _backToSearch() {
    final name = _name.text.trim();
    final text = name.isEmpty ? _phone.text : name;
    _choose(null);
    _query.text = text;
    if (text.isNotEmpty) _onQuery(text);
  }

  void _useTaken(ClientRef client) {
    _choose(ExistingClient(client));
    _focusReader(_rowKey);
  }

  /// Moves the screen reader, not the keyboard focus (rule 32).
  void _focusReader(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      var target = key.currentContext;
      // A text field is its own node inside the labelled block.
      void visit(Element e) =>
          e.widget is EditableText ? target = e : e.visitChildren(visit);
      target?.visitChildElements(visit);
      target?.findRenderObject()?.sendSemanticsEvent(const FocusSemanticEvent());
    });
  }

  /// FB-06: contact → existing client with the same phone, else a prefilled
  /// [NewClient]. Only the picked name and number are read; nothing is logged
  /// or stored (rule 13).
  Future<void> _pickContact() async {
    final edits = _edits;
    FocusManager.instance.primaryFocus?.unfocus();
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
    if (contact == null || _edits != edits) return setState(() => _picking = false);

    var name = (contact.fullName ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');
    if (name.characters.length > 60) name = name.characters.take(60).toString();
    final digits = azPhoneFromContact(contact.selectedPhoneNumber ?? '');

    var searched = false;
    if (digits != null) {
      try {
        final match = await ref.read(clientsRepositoryProvider).findByPhone(digits);
        searched = true;
        if (match != null) {
          if (!mounted) return;
          setState(() => _picking = false);
          // The form is being saved (D-189) or the master went on.
          if (!widget.enabled || _edits != edits) return;
          return _choose(ExistingClient(match));
        }
      } catch (_) {
        // Rule 8: offline → new client; backend find-or-create links by phone.
      }
      if (!mounted) return;
      if (!widget.enabled || _edits != edits) return setState(() => _picking = false);
    }
    _picking = false;
    _fillNew(name, digits, phoneKnown: searched);
    _choose(NewClient(name, digits ?? ''));
  }

  /// The master edited the card.
  void _onCard() {
    _checkLine = false;
    final digits = _phone.digits;
    _phoneCheck.update(digits);
    _change(NewClient(_name.text, digits));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final v = widget.value;
    final failed = v is ClientQuery && v.search == ClientSearch.failed;
    onBackOnline(ref, () {
      final now = widget.value;
      if (now is ClientQuery && now.search == ClientSearch.failed) _retrySearch();
    });

    final Widget body;
    if (v is ExistingClient) {
      body = _Card(children: [
        Semantics(
          key: _rowKey,
          container: true,
          child: _ClientRow(
            client: v.client,
            trailing: IconButton(
              tooltip: l.close,
              icon: Icon(LucideIcons.x, size: AppSize.iconMd, color: t.textSecondary),
              onPressed: widget.enabled ? () => _change(null) : null,
            ),
          ),
        ),
      ]);
    } else if (v is NewClient) {
      final takenBy = _phoneCheck.takenBy;
      final showTaken =
          takenBy != null && !_phone.refused && widget.phoneError == null;
      final phoneError = widget.phoneError ??
          (takenBy == null ? null : l.err_client_phone_exists_name(takenBy.name));
      body = _Card(padding: const EdgeInsets.all(AppSpace.s4), children: [
        LabeledTextField(
          key: _nameKey,
          label: l.appt_new_client,
          controller: _name,
          readOnly: !widget.enabled,
          textCapitalization: TextCapitalization.words,
          error: widget.nameError,
          onChanged: (_) => _onCard(),
        ),
        const SizedBox(height: AppSpace.s2),
        PhoneField(
          key: _phoneKey,
          label: l.appt_phone_optional,
          controller: _phone,
          readOnly: !widget.enabled,
          error: phoneError,
          onRefused: () => setState(() {}),
          onChanged: _onCard,
        ),
        if (showTaken)
          Semantics(
            label: '${l.appt_use_client}: ${takenBy.name}',
            button: true,
            excludeSemantics: true,
            onTap: widget.enabled ? () => _useTaken(takenBy) : null,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, AppSize.touchTargetMin),
                foregroundColor: t.textAccent,
              ),
              onPressed: widget.enabled ? () => _useTaken(takenBy) : null,
              icon: const Icon(LucideIcons.userCheck, size: AppSize.iconMd),
              label: Text(l.appt_use_client, style: AppTextStyles.labelLg()),
            ),
          ),
        if (_checkLine &&
            v.isValid &&
            !_phone.refused &&
            phoneError == null &&
            widget.nameError == null)
          FadeTransition(
            opacity: _appear,
            alwaysIncludeSemantics: true,
            child: Semantics(
                liveRegion: true, child: InfoLine(l.appt_new_client_check)),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(
              padding: EdgeInsets.zero,
              minimumSize: const Size(0, AppSize.touchTargetMin),
              foregroundColor: t.textAccent,
            ),
            onPressed: widget.enabled ? _backToSearch : null,
            child: Text(l.appt_pick_existing, style: AppTextStyles.labelLg()),
          ),
        ),
      ]);
    } else {
      final q = _query.text.trim();
      body = Column(children: [
        Semantics(
          label: '${l.appt_client}, ${l.appt_client_search}',
          child: TextField(
            controller: _query,
            enabled: widget.enabled,
            onChanged: _onQuery,
            style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
            decoration: InputDecoration(
              // Read from the label above, which stays when the hint is gone.
              maintainHintSize: false,
              hint: ExcludeSemantics(
                child: Text(l.appt_client_search,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyles.bodyMd().copyWith(color: t.textSecondary)),
              ),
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
        ),
        if (widget.error != null && v == null) FieldError(widget.error!),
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
            Semantics(
              container: true,
              button: true,
              child: InkWell(
                onTap: openNewClient,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s4, vertical: AppSpace.s2),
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
              ),
            ),
            if (failed && _searchError != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
                child: loadError(context, _searchError!, l.client_search_failed,
                    _retrying || !widget.enabled ? null : _retrySearch),
              ),
            for (final c in _results) ...[
              Divider(height: 1, thickness: 1, color: t.borderDefault),
              Semantics(
                container: true,
                button: true,
                child: InkWell(
                  onTap: () => _choose(ExistingClient(c)),
                  child: _ClientRow(client: c),
                ),
              ),
            ],
            // Not while the next search runs: the rows are of the one before.
            if (v is ClientQuery &&
                v.search == ClientSearch.found &&
                _total > _results.length)
              Semantics(
                container: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpace.s4, vertical: AppSpace.s2),
                  child: InfoLine(l.appt_client_more_hint(_results.length)),
                ),
              ),
          ]),
        ],
      ]);
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      body,
      // An empty search shows it right under the field, above the contacts.
      if (widget.error != null && v != null) FieldError(widget.error!),
    ]);
  }
}

/// A load that failed: why, and «retry» (null while it runs). TECH-89.
Widget loadError(BuildContext context, Object error, String place,
    VoidCallback? onRetry) {
  final l = AppLocalizations.of(context);
  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    FieldError(apiErrorCause(l, error, place)),
    TextButton(
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, AppSize.touchTargetMin),
        foregroundColor: context.tokens.textAccent,
      ),
      onPressed: onRetry,
      child: Text(l.retry, style: AppTextStyles.labelLg()),
    ),
  ]);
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
          Icon(LucideIcons.circleAlert,
              size: AppSize.iconSm,
              applyTextScaling: true,
              color: t.statusError),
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
