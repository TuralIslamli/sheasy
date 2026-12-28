import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/api/api_models.dart' show ClientRef, Service;
import 'package:sheasy/core/navigation/main_tab.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/code_point_length_formatter.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/core/widgets/labeled_text_field.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/primary_button.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/time_wheel.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart' show addDays;
import 'package:sheasy/features/schedule/presentation/date_range_picker.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart' show SheetHeader;
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/features/services/domain/services_providers.dart';
import 'package:sheasy/features/services/presentation/widgets/duration_picker.dart';
import 'package:sheasy/features/services/presentation/widgets/money_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// New appointment (SHEASY tap) or edit of a scheduled one (UI-26, M4).
/// [now] is injectable for tests. [day] preselects the date of a new one.
Future<void> showAppointmentForm(BuildContext context,
        {Appointment? appointment, DateTime? now, DateTime? day}) =>
    showModalBottomSheet<void>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: sheetConstraints(context),
      backgroundColor: context.tokens.bgSurface,
      // A drag closes a sheet past PopScope; ✕, the barrier and Back ask first.
      enableDrag: false,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) =>
          AppointmentFormSheet(appointment: appointment, now: now, day: day),
    );

enum _Open { none, time, duration }

/// Days either side of today (Baku) an appointment can start on. The API takes
/// now ± 365 days, so every time of these days passes.
const _dayLimit = 364;

class AppointmentFormSheet extends ConsumerStatefulWidget {
  const AppointmentFormSheet({super.key, this.appointment, this.now, this.day});

  final Appointment? appointment;
  final DateTime? now;

  /// Day selected in the Calendar; a new appointment starts on it.
  final DateTime? day;

  @override
  ConsumerState<AppointmentFormSheet> createState() => _AppointmentFormSheetState();
}

class _AppointmentFormSheetState extends ConsumerState<AppointmentFormSheet> {
  Appointment? get _orig => widget.appointment;

  ClientChoice? _client;
  String? _serviceId;
  bool _custom = false;
  late final _serviceName = TextEditingController();
  late DateTime _day;
  late int _time; // minutes from midnight, 5-minute grid
  int _duration = 60;
  final _price = TextEditingController();
  final _notes = TextEditingController();
  _Open _open = _Open.none;
  bool _showErrors = false;

  /// A new key starts the client block anew.
  var _picker = GlobalKey<ClientPickerState>();
  final _clientKey = GlobalKey();
  final _serviceKey = GlobalKey();
  final _dateKey = GlobalKey();
  final _priceKey = GlobalKey();

  /// «Saxla» found nobody chosen; any edit of the text hides it.
  bool _clientMissing = false;

  /// The price field was left: an empty one is shown as an error from now on.
  bool _priceLeft = false;
  bool _busy = false;
  ApiError? _failure;

  /// Server `details.fields` shown at their fields; editing a field clears it.
  Map<String, String> _fieldErrors = const {};
  static const _atField = {
    'client.name',
    'client.phoneNumber',
    'serviceName',
    'priceAmount',
    'startsAt',
  };

  @override
  void initState() {
    super.initState();
    final a = _orig;
    if (a == null) {
      final now = toBaku(widget.now ?? clock.now());
      final d = widget.day ?? now;
      _day = DateTime(d.year, d.month, d.day);
      // Next 5-minute slot.
      _time = ((now.hour * 60 + now.minute + 4) ~/ 5 * 5).clamp(0, 23 * 60 + 55);
      return;
    }
    if ((a.clientId, a.clientName) case (final id?, final name?)) {
      _client =
          ExistingClient(ClientRef(id: id, name: name, phoneNumber: a.clientPhone));
    }
    _serviceId = a.serviceId;
    _custom = a.serviceId == null;
    _serviceName.text = a.serviceName;
    final b = a.startBaku;
    _day = DateTime(b.year, b.month, b.day);
    _time = b.hour * 60 + b.minute;
    _duration = a.durationMinutes;
    _price.text = moneyToInput(a.priceAmount);
    _notes.text = a.notes ?? '';
  }

  @override
  void dispose() {
    _serviceName.dispose();
    _price.dispose();
    _notes.dispose();
    super.dispose();
  }

  bool get _clientOk => switch (_client) {
        ExistingClient() => true,
        final NewClient c => c.isValid,
        ClientQuery() => false,
        null => _clientOptional,
      };

  /// The client of this appointment was deleted: it can stay without one.
  bool get _clientOptional => _orig != null && _orig?.clientId == null;
  bool get _serviceOk =>
      _custom ? _serviceName.text.trim().isNotEmpty : _serviceId != null;
  String? get _priceApi => parseMoneyInput(_price.text);
  bool get _priceEmpty => _price.text.trim().isEmpty;
  bool get _priceOk => _priceEmpty || _priceApi != null;
  // D-175: no price is an error (0 ₼ is typed), not shown while typing.
  bool get _priceMissing => _priceEmpty && (_priceLeft || _showErrors);
  bool get _isEmpty =>
      _client == null && _serviceId == null && !_custom && _price.text.isEmpty;
  /// CAL-03: checked only when `startsAt` is going to be sent.
  bool get _dateOutOfRange {
    final a = _orig;
    if (a != null && !_patchBody(a).containsKey('startsAt')) return false;
    final today = bakuToday(widget.now);
    return _day.isBefore(addDays(today, -_dayLimit)) ||
        _day.isAfter(addDays(today, _dayLimit));
  }

  bool get _canSave =>
      !_dateOutOfRange &&
      !_isEmpty &&
      _priceOk &&
      !_priceMissing &&
      !_clientMissing &&
      (!_showErrors ||
          (_serviceOk && (_client is! NewClient || _clientOk)));
  bool get _dirty => switch (_orig) {
        null => !_isEmpty || _notes.text.trim().isNotEmpty,
        // A cleared price or client is not in the body, but it is unsaved input.
        final a =>
          !_clientOk || _priceEmpty || _patchBody(a).isNotEmpty,
      };

  void _clearField(String field) {
    if (_fieldErrors.containsKey(field)) _fieldErrors = {..._fieldErrors}..remove(field);
  }

  void _pickService(Service s) {
    // Already chosen: the typed price and duration stay (TECH-135 item 7).
    if (!_custom && _serviceId == s.id) return;
    // The typed-name field goes away: its focus must not jump to the price.
    if (_custom) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _custom = false;
      _serviceId = s.id;
      _clearField('serviceId');
      _clearField('serviceName');
      // Prefill from the service; both stay editable (UI-26 AC3).
      _duration = s.durationMinutes;
      _price.text = moneyToInput(s.priceAmount);
    });
  }

  Map<String, Object?> _clientBody(ClientChoice choice) => switch (choice) {
        ExistingClient(:final client) => {'clientId': client.id},
        NewClient(:final name, :final phoneDigits) => {
            'client': {
              'name': name.trim(),
              if (phoneDigits.isNotEmpty) 'phoneNumber': '+994$phoneDigits',
            }
          },
        ClientQuery() => const {}, // nobody chosen: never saved
      };

  Map<String, Object?> _createBody() => {
        ..._clientBody(_client!),
        if (_custom) 'serviceName': _serviceName.text.trim() else 'serviceId': _serviceId,
        'durationMinutes': _duration,
        if (_priceApi != null) 'priceAmount': _priceApi,
        'startsAt': bakuToUtcIso(_day, _time),
        if (_notes.text.trim().isNotEmpty) 'notes': _notes.text.trim(),
      };

  /// Changed fields only (UI-26 rule 3).
  Map<String, Object?> _patchBody(Appointment a) {
    final client = _client;
    final startsAt = bakuToUtcIso(_day, _time);
    final serviceChanged = _custom ? a.serviceId != null : _serviceId != a.serviceId;
    final notes = _notes.text.trim();
    return {
      if (client != null &&
          !(client is ExistingClient && client.client.id == a.clientId))
        ..._clientBody(client),
      if (serviceChanged) 'serviceId': _custom ? null : _serviceId,
      if (_custom && (serviceChanged || _serviceName.text.trim() != a.serviceName))
        'serviceName': _serviceName.text.trim(),
      // After a service change the server re-applies its defaults; send the
      // values shown in the form so what the master sees is what is saved.
      if (serviceChanged || _duration != a.durationMinutes) 'durationMinutes': _duration,
      if (_priceApi != null && (serviceChanged || _priceApi != a.priceAmount))
        'priceAmount': _priceApi,
      if (startsAt != bakuToUtcIso(a.day, a.startBaku.hour * 60 + a.startBaku.minute))
        'startsAt': startsAt,
      if (notes != (a.notes ?? '')) 'notes': notes.isEmpty ? null : notes,
    };
  }

  bool get _phoneTaken =>
      _client is NewClient && (_picker.currentState?.phoneTaken ?? false);

  void _onClient(ClientChoice? c) => setState(() {
        _client = c;
        // An edit, or the search «Saxla» did not wait for found nobody.
        if (c is! ClientQuery ||
            c.search == ClientSearch.running ||
            c.search == ClientSearch.nobody) {
          _clientMissing = false;
        }
        _clearField('clientId');
        _clearField('client.name');
        _clearField('client.phoneNumber');
      });

  /// Rule 10: all errors are shown, the first one from the top is scrolled to.
  void _toFirstError() {
    final client = _client;
    final picker = _picker.currentState;
    bool refused(String field) => _fieldErrors.containsKey(field);
    final badName =
        client is NewClient && (!client.nameOk || refused('client.name'));
    final badPhone = client is NewClient &&
        (!client.phoneOk || _phoneTaken || refused('client.phoneNumber'));
    if (badPhone) picker?.showPhoneError();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = badName
          ? picker?.nameContext
          : badPhone
              ? picker?.phoneContext
              : !_clientOk || refused('clientId')
                  ? _clientKey.currentContext
                  : !_serviceOk || refused('serviceId') || refused('serviceName')
                      ? _serviceKey.currentContext
                      : _dateOutOfRange || refused('startsAt')
                          ? _dateKey.currentContext
                          : _priceEmpty || !_priceOk || refused('priceAmount')
                              ? _priceKey.currentContext
                              : null;
      if (target != null && target.mounted) Scrollable.ensureVisible(target);
    });
  }

  /// Shows every error and scrolls to the first one; false if there are any.
  /// «Saxla» runs it both active and disabled (TECH-107 rule 19): the keyboard
  /// stays closed.
  bool _check() {
    if (_picker.currentState?.cardAppearing ?? false) return false;
    // Nobody has the typed name: the card opens to be checked (rule 5).
    final opened = switch (_client) {
      ClientQuery(search: ClientSearch.nobody) => true,
      _ => false,
    };
    if (opened) _picker.currentState!.openNewClient(bySave: true);
    if (opened ||
        !_clientOk ||
        !_serviceOk ||
        _priceEmpty ||
        !_priceOk ||
        _dateOutOfRange ||
        _phoneTaken) {
      setState(() {
        _clientMissing = !_clientOk && _client is! NewClient;
        // Not for a client only: a card opened next starts without errors.
        _showErrors =
            !_clientOk && !_clientMissing || !_serviceOk || _priceEmpty;
      });
      _toFirstError();
      return false;
    }
    return true;
  }

  /// The first error from the top, for a screen reader on the disabled «Saxla».
  String? _reason(AppLocalizations l) {
    final client = _client;
    if (!_clientOk) {
      return switch (client) {
        null => l.err_appt_client,
        NewClient(nameOk: false) => l.err_client_name,
        NewClient() => l.err_phone_incomplete,
        _ => l.err_appt_client_pick,
      };
    }
    if (_phoneTaken) return l.err_client_phone_exists;
    if (!_serviceOk) return l.err_appt_service;
    if (_dateOutOfRange) return l.err_appt_date_range;
    if (_priceEmpty) return l.err_price_required;
    return _priceOk ? null : l.price_range_help;
  }

  Future<void> _save({bool allowOverlap = false}) async {
    if (!_check()) return;
    final a = _orig;
    final repo = ref.read(appointmentsRepositoryProvider);
    final body = a == null ? _createBody() : _patchBody(a);
    if (a != null && body.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    if (allowOverlap) body['allowOverlap'] = true;
    setState(() {
      _busy = true;
      _open = _Open.none; // an open wheel would still change what is saved
      _failure = null;
    });
    final client = _client;
    if (client is NewClient) {
      await _picker.currentState!.phoneChecked();
      if (!mounted) return;
      if (_phoneTaken) {
        setState(() => _busy = false);
        _toFirstError();
        return;
      }
    }
    try {
      final saved = a == null ? await repo.create(body) : await repo.update(a.id, body);
      // UI-26 rule 5: show and refresh the appointment's day in the Calendar.
      invalidateAppointmentData(ref.invalidate);
      // FB-05: the server saves a custom service to the services list.
      if (a == null && _custom) ref.invalidate(servicesProvider);
      ref.read(calendarFocusDayProvider.notifier).state = saved.day;
      ref.read(calendarFilterProvider.notifier).state = CalendarFilter.all;
      ref.read(mainTabIndexProvider.notifier).state = 1;
      if (!mounted) return;
      // The number was somebody else's after all: the server kept that client.
      final other = client is NewClient &&
              client.phoneDigits.isNotEmpty &&
              saved.clientName != null &&
              !isSameClientName(saved.clientName!, client.name)
          ? AppLocalizations.of(context).appt_saved_to_client(saved.clientName!)
          : null;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).popUntil((r) => r.isFirst);
      if (other != null) showMessage(messenger, other);
    } catch (error) {
      if (!mounted) return;
      // The form cannot be left while saving: any failure must unlock it.
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      if (e.code == 'APPOINTMENT_OVERLAP' && !allowOverlap) {
        // D-189: locked until the question is answered.
        final anyway = await _confirmOverlap(e);
        if (!mounted) return;
        if (anyway) return _save(allowOverlap: true);
        setState(() => _busy = false);
        return;
      }
      // Deleted elsewhere: drop the choice, say so at it, reload the list.
      final gone = switch (e.code) {
        'SERVICE_NOT_FOUND' => 'serviceId',
        'CLIENT_NOT_FOUND' => 'clientId',
        _ => null,
      };
      if (gone != null) {
        ref.invalidate(
            gone == 'serviceId' ? servicesProvider : clientsListProvider);
        setState(() {
          _busy = false;
          if (gone == 'serviceId') {
            _serviceId = null;
          } else {
            _client = null;
            _picker = GlobalKey(); // its results still have the deleted client
          }
          _fieldErrors = {gone: 'not_found'};
          _failure = null;
        });
        _toFirstError();
        return;
      }
      // Changed on another device: the lists under the form are stale.
      if (e.code == 'APPOINTMENT_NOT_EDITABLE') {
        invalidateAppointmentData(ref.invalidate);
      }
      final fields = e.fieldErrors;
      // Errors the fields show need no line under the form.
      final atFields = fields.isNotEmpty && fields.keys.every(_atField.contains);
      setState(() {
        _busy = false;
        _fieldErrors = fields;
        _failure = atFields ? null : e;
      });
      if (fields.isNotEmpty) _toFirstError();
    }
  }

  /// `appt_overlap_confirm` with the conflicting appointment as the body.
  Future<bool> _confirmOverlap(ApiError e) async {
    final l = AppLocalizations.of(context);
    final raw = e.details?['conflicts'];
    final conflicts = raw is List ? raw : const []; // malformed → no body
    String body = '';
    if (conflicts.isNotEmpty && conflicts.first is Map) {
      final c = conflicts.first as Map;
      final starts = DateTime.tryParse('${c['startsAt']}');
      final ends = DateTime.tryParse('${c['endsAt']}');
      if (starts != null && ends != null) {
        body = '${formatBakuTime(starts)} – ${formatBakuTime(ends)}';
      }
      // The error carries only id and times; name and service come from
      // GET /v1/appointments/{id} (best-effort).
      try {
        final other =
            await ref.read(appointmentsRepositoryProvider).get('${c['id']}');
        body = '${other.timeLabel} · ${other.clientName ?? l.client_deleted} · ${other.serviceName}';
      } catch (_) {}
    }
    if (!mounted) return false;
    final ok = await showDialog<bool>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      builder: (_) => ConfirmDialog(
        title: l.appt_overlap_confirm,
        body: body.isEmpty ? null : body,
        confirm: l.appt_save_anyway,
        destructive: false,
      ),
    );
    return ok == true;
  }

  Future<void> _pickDate() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final today = bakuToday(widget.now);
    final t = context.tokens;
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: sheetConstraints(context),
      backgroundColor: t.bgSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        top: false,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          SheetHeader(title: AppLocalizations.of(ctx).appt_date, t: t),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s5),
              child: DateRangePicker(
                today: today,
                start: _day,
                end: _day,
                minDate: addDays(today, -_dayLimit),
                maxDate: addDays(today, _dayLimit),
                onTap: (d) => Navigator.of(ctx).pop(d),
              ),
            ),
          ),
        ]),
      ),
    );
    if (picked != null) {
      setState(() {
        _day = picked;
        _clearField('startsAt');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final loaded = ref.watch(servicesProvider);
    final services = loaded.valueOrNull ?? const <Service>[];
    onBackOnline(ref, () {
      final s = ref.read(servicesProvider);
      if (s.hasError && !s.isLoading) ref.invalidate(servicesProvider);
    });
    final active = [
      for (final s in services)
        if (s.isActive || s.id == _orig?.serviceId) s
    ];
    final labels = CalendarLabels(l);
    final label = AppTextStyles.labelSm().copyWith(color: t.textSecondary);
    Text head(String s) => Text(upperFor(context, s), style: label);
    final client = _client;
    final serverName = _fieldErrors['client.name'];

    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) Navigator.of(context).pop();
      },
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Padding(
          padding: const EdgeInsets.only(left: AppSpace.s5, right: AppSpace.s3, top: AppSpace.s2),
          child: ConstrainedBox(
            // Grows with large text.
            constraints: const BoxConstraints(minHeight: 52),
            child: Row(children: [
              Expanded(
                child: Text(_orig == null ? l.appt_new : l.appt_edit_title,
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
            padding: const EdgeInsets.fromLTRB(AppSpace.s5, AppSpace.s2, AppSpace.s5, AppSpace.s5),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              KeyedSubtree(key: _clientKey, child: head(l.appt_client)),
              const SizedBox(height: AppSpace.s2),
              ClientPicker(
                key: _picker,
                value: _client,
                enabled: !_busy,
                error: _fieldErrors.containsKey('clientId')
                    ? l.err_client_gone
                    : !_clientMissing
                        ? null
                        : client == null
                            ? l.err_appt_client
                            : l.err_appt_client_pick,
                nameError: serverName != null
                    ? clientNameError(l, serverName)
                    : _showErrors && client is NewClient && !client.nameOk
                        ? l.err_client_name
                        : null,
                phoneError: _fieldErrors.containsKey('client.phoneNumber')
                    ? l.err_phone_invalid
                    : null,
                onChanged: _onClient,
              ),
              const SizedBox(height: AppSpace.s5),
              KeyedSubtree(key: _serviceKey, child: head(l.appt_service)),
              const SizedBox(height: AppSpace.s2),
              // With an earlier list, a failed reload stays silent.
              if (!loaded.hasValue) ...[
                if (loaded.hasError)
                  loadError(
                      context,
                      loaded.error!,
                      l.services_load_failed,
                      loaded.isLoading
                          ? null
                          : () => ref.invalidate(servicesProvider))
                else
                  Semantics(
                    label: l.a11y_loading,
                    child: const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                const SizedBox(height: AppSpace.s2),
              ],
              Wrap(spacing: AppSpace.s2, runSpacing: AppSpace.s2, children: [
                for (final s in active)
                  _Chip(
                    label: s.name,
                    selected: !_custom && _serviceId == s.id,
                    onTap: _busy ? null : () => _pickService(s),
                  ),
                _Chip(
                  label: l.appt_other_service,
                  icon: LucideIcons.plus,
                  selected: _custom,
                  onTap: _busy
                      ? null
                      : () => setState(() {
                            _custom = true;
                            _serviceId = null;
                            _clearField('serviceId');
                            _clearField('serviceName');
                          }),
                ),
              ]),
              if (_custom) ...[
                const SizedBox(height: AppSpace.s3),
                LabeledTextField(
                  label: l.service_name,
                  controller: _serviceName,
                  readOnly: _busy,
                  hint: l.service_name_hint,
                  textCapitalization: TextCapitalization.sentences,
                  inputFormatters: const [CodePointLengthFormatter(60)],
                  onChanged: (_) => setState(() => _clearField('serviceName')),
                ),
              ],
              if (_fieldErrors.containsKey('serviceId'))
                FieldError(l.err_service_gone)
              else if (_fieldErrors.containsKey('serviceName'))
                FieldError(l.err_service_name)
              else if (_showErrors && !_serviceOk)
                FieldError(l.err_appt_service),
              const SizedBox(height: AppSpace.s5),
              Row(key: _dateKey, children: [
                Expanded(
                  child: _Select(
                    caption: l.appt_date,
                    value: labels.dayMonth(_day),
                    onTap: _busy ? null : _pickDate,
                  ),
                ),
                const SizedBox(width: AppSpace.s3),
                Expanded(
                  child: _Select(
                    caption: l.appt_time,
                    value: _hhmm(_time),
                    active: _open == _Open.time,
                    onTap: _busy ? null : () => _toggle(_Open.time),
                  ),
                ),
              ]),
              if (_dateOutOfRange || _fieldErrors.containsKey('startsAt'))
                FieldError(l.err_appt_date_range),
              if (_open == _Open.time)
                TimeWheel(
                  minutes: _time,
                  step: 5,
                  onChanged: (m) => setState(() {
                    _time = m;
                    _clearField('startsAt');
                  }),
                ),
              const SizedBox(height: AppSpace.s5),
              Row(key: _priceKey, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: _Select(
                      caption: l.appt_duration,
                      value: formatDuration(l, _duration),
                      active: _open == _Open.duration,
                      onTap: _busy ? null : () => _toggle(_Open.duration),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpace.s3),
                Expanded(
                  child: Focus(
                    canRequestFocus: false,
                    skipTraversal: true,
                    onFocusChange: (focused) =>
                        setState(() => _priceLeft = !focused),
                    child: MoneyField(
                      controller: _price,
                      readOnly: _busy,
                      invalid: !_priceOk || _fieldErrors.containsKey('priceAmount'),
                      error: _priceMissing ? l.err_price_required : null,
                      onChanged: (_) => setState(() => _clearField('priceAmount')),
                    ),
                  ),
                ),
              ]),
              if (_open == _Open.duration)
                DurationPicker(
                  value: _duration,
                  onChanged: (m) => setState(() => _duration = m),
                ),
              const SizedBox(height: AppSpace.s4),
              LabeledTextField(
                label: l.appt_notes,
                controller: _notes,
                readOnly: _busy,
                hint: l.appt_notes_placeholder,
                maxLength: 500,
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
          padding: const EdgeInsets.fromLTRB(AppSpace.s5, AppSpace.s3, AppSpace.s5, AppSpace.s5),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (_failure != null)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpace.s3),
                child: FieldError(_failure!.isOffline
                    ? l.err_network
                    : apiErrorText(l, _failure!.messageKey)),
              ),
            PrimaryButton(
              label: l.save,
              busy: _busy,
              onPressed: _canSave ? () => _save() : null,
              onBlocked: _check,
              blockedReason: _reason(l),
            ),
          ]),
        ),
      ]),
      ),
    );
  }

  void _toggle(_Open o) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _open = _open == o ? _Open.none : o);
  }

  static String _hhmm(int m) =>
      '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Select field: caption + value, tap opens a picker (M4 §3–4).
class _Select extends StatelessWidget {
  const _Select({required this.caption, required this.value, this.onTap, this.active = false});

  final String caption;
  final String value;
  final VoidCallback? onTap;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      label: '$caption $value',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: AppSpace.s2),
          decoration: BoxDecoration(
            color: t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: active ? t.borderFocus : t.borderStrong),
            boxShadow: active ? [BoxShadow(color: t.borderFocus, spreadRadius: 1)] : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(caption, style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
              Text(value, style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip(
      {required this.label,
      required this.selected,
      required this.onTap,
      this.icon});

  final String label;

  /// An action, not a service («Başqa xidmət»): no fill, accent text.
  final IconData? icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final color = selected
        ? t.textOnAccent
        : icon != null
            ? t.textAccent
            : t.textPrimary;
    final text =
        Text(label, style: AppTextStyles.labelLg().copyWith(color: color));
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
              minWidth: AppSize.touchTargetMin,
              minHeight: AppSize.touchTargetMin),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s2),
          decoration: BoxDecoration(
            color: selected
                ? t.accentFill
                : icon != null
                    ? null
                    : t.bgSurfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: selected ? t.accentFill : t.borderStrong),
          ),
          // The factors keep the chip as wide as its text inside the Wrap.
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: icon == null
                ? text
                : Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: AppSize.iconSm, color: color),
                    const SizedBox(width: AppSpace.s1_5),
                    Flexible(child: text),
                  ]),
          ),
        ),
      ),
    );
  }
}
