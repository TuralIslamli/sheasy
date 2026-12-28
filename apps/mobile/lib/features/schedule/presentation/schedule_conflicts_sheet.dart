import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/appointment_form/presentation/client_picker.dart'
    show FieldError;
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_detail_sheet.dart';
import 'package:sheasy/core/providers/launcher_provider.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/conflict_list_item.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Opens the conflicts list; [from] / [to] repeat the range that produced
/// [initial] so a re-fetch asks the same question (null = server default).
Future<void> showScheduleConflictsSheet(
  BuildContext context, {
  required ScheduleConflicts initial,
  DateTime? from,
  DateTime? to,
}) =>
    showModalBottomSheet<void>(
      context: context,
      barrierLabel: AppLocalizations.of(context).close,
      isScrollControlled: true,
      useSafeArea: true,
      constraints: sheetConstraints(context),
      backgroundColor: context.tokens.bgSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) =>
          ScheduleConflictsSheet(initial: initial, from: from, to: to),
    );

/// A separate key for one: gen-l10n treats `=1` and `one` as the same form,
/// and the Russian `one` is also 21, 31…
String conflictsBodyText(AppLocalizations l, int total) =>
    total == 1 ? l.conflicts_body_one : l.conflicts_body(total);

/// Appointments that no longer fit the schedule (D-49: shown, never cancelled
/// automatically). Actions happen in the appointment detail (UI-25); on return
/// the list is fetched again.
class ScheduleConflictsSheet extends ConsumerStatefulWidget {
  const ScheduleConflictsSheet({
    super.key,
    required this.initial,
    this.from,
    this.to,
  });

  final ScheduleConflicts initial;
  final DateTime? from;
  final DateTime? to;

  @override
  ConsumerState<ScheduleConflictsSheet> createState() =>
      _ScheduleConflictsSheetState();
}

class _ScheduleConflictsSheetState
    extends ConsumerState<ScheduleConflictsSheet> {
  late ScheduleConflicts _data = widget.initial;
  ApiError? _failure;
  bool _loading = false;

  /// Opening an appointment or calling failed; a SnackBar would be drawn under
  /// the sheet.
  String? _openError;

  /// While a row loads or its card is open, taps on all rows do nothing
  /// (TECH-135 item 2).
  bool _opening = false;

  /// The appointment whose day is loading: its row shows the indicator.
  String? _openingId;

  /// The tapped appointment is not there any more.
  bool _missing = false;

  Future<void> _reload() async {
    setState(() {
      _loading = true;
      _failure = null;
    });
    try {
      final next = await ref
          .read(daysOffRepositoryProvider)
          .conflicts(from: widget.from, to: widget.to);
      if (!mounted) return;
      if (next.total == 0) {
        // Nothing left to show: close instead of an empty sheet.
        final messenger = ScaffoldMessenger.of(context);
        final closed = AppLocalizations.of(context).conflicts_none_left;
        Navigator.of(context).pop();
        // D-180: say why the sheet closed after a row could not be opened.
        if (_missing) showMessage(messenger, closed);
        return;
      }
      setState(() {
        _data = next;
        _loading = false;
      });
    } catch (e) {
      // Not only [ApiError]: an answer that does not parse must not spin forever.
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failure = e is ApiError ? e : const ApiError(ApiError.unknown);
      });
    }
  }

  /// The detail sheet reads its appointment from a calendar range provider,
  /// so the appointment's own day is loaded first (same as UI-27 history).
  Future<void> _open(ScheduleConflict c) async {
    if (_opening || _loading) return;
    _opening = true;
    final l = AppLocalizations.of(context);
    setState(() {
      _openError = null;
      _missing = false;
      _openingId = c.appointmentId;
    });
    final range = DateRange(c.localDate, c.localDate);
    // The range is autoDispose: hold it from the load until the sheet closes.
    final hold = ref.listenManual(appointmentsProvider(range), (_, __) {});
    try {
      final day = await ref.read(appointmentsProvider(range).future);
      final a = day.where((x) => x.id == c.appointmentId).firstOrNull;
      if (a == null) {
        if (!mounted) return;
        setState(() {
          _openError = l.error_generic;
          _openingId = null;
        });
        _missing = true;
        await _reload();
        return;
      }
      // Not over another window, and not after this sheet was closed.
      if (!mounted || ModalRoute.isCurrentOf(context) == false) return;
      setState(() => _openingId = null);
      await showAppointmentDetail(context,
          appointment: a, range: range, onLateError: _onLateError);
    } catch (e) {
      if (mounted) {
        setState(() => _openError =
            e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic);
      }
      return;
    } finally {
      hold.close();
      _opening = false;
      if (mounted) setState(() => _openingId = null);
    }
    // `_loading` of the reload locks the rows from here on.
    if (mounted) await _reload();
  }

  /// This sheet would cover a message at the bottom (D-352).
  bool _onLateError(String text) {
    if (!mounted || ModalRoute.of(context)?.isActive == false) return false;
    setState(() => _openError = text);
    return true;
  }

  Future<void> _call(String phone) async {
    final l = AppLocalizations.of(context);
    setState(() => _openError = null);
    var opened = false;
    try {
      opened =
          await ref.read(telLauncherProvider)(Uri(scheme: 'tel', path: phone));
    } catch (_) {}
    if (!opened && mounted) setState(() => _openError = l.error_generic);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      SheetGrabBar(t: t),
      SheetHeader(title: l.conflicts_title, t: t),
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.screenX, AppSpace.s2, AppSpace.screenX, AppSpace.s4),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (_failure != null)
              StateMessage(
                icon: LucideIcons.wifiOff,
                error: true,
                title: apiErrorCause(l, _failure!, l.cal_error_title),
                action: SecondaryButton(
                    label: l.retry,
                    icon: LucideIcons.refreshCw,
                    // Two taps in one frame: one request.
                    onPressed: () {
                      if (_loading) return;
                      _openError = null; // of an earlier tap
                      _reload();
                    }),
              )
            else ...[
              if (_data.total > 0)
                Text(conflictsBodyText(l, _data.total),
                    style: AppTextStyles.bodyMd()
                        .copyWith(color: t.textPrimary)),
              const SizedBox(height: AppSpace.s2),
              for (var i = 0; i < _data.items.length; i++)
                ConflictListItem(
                  conflict: _data.items[i],
                  last: i == _data.items.length - 1 && _data.hidden == 0,
                  loading: _openingId == _data.items[i].appointmentId,
                  onOpen: () => _open(_data.items[i]),
                  onCall: _data.items[i].clientPhone == null
                      ? null
                      : () => _call(_data.items[i].clientPhone!),
                ),
              if (_data.hidden > 0)
                Padding(
                  padding: const EdgeInsets.only(top: AppSpace.s3),
                  child: Center(
                    child: Text(l.conflicts_more(_data.hidden),
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                  ),
                ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpace.s3),
                  child: Center(
                      child: SizedBox.square(
                          dimension: 20,
                          child: CircularProgressIndicator(strokeWidth: 2))),
                ),
            ],
          ]),
        ),
      ),
      // Not next to the error of the list: its button already says «retry».
      if (_openError != null && _failure == null)
        Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpace.screenX, 0, AppSpace.screenX, AppSpace.s3),
          child: FieldError(_openError!),
        ),
      Container(
        decoration:
            BoxDecoration(border: Border(top: BorderSide(color: t.borderDefault))),
        padding: EdgeInsets.fromLTRB(AppSpace.screenX, AppSpace.s3,
            AppSpace.screenX, AppSpace.s3 + MediaQuery.of(context).padding.bottom),
        child: SecondaryButton(
            label: l.close,
            icon: LucideIcons.x,
            onPressed: () => Navigator.of(context).pop()),
      ),
    ]);
  }
}

/// Asks the server which appointments fall outside the schedule in
/// [from]…[to] (default range when null) and opens the sheet if there are
/// any. A failed check opens nothing; the banner's provider asks again and
/// says so if it fails too (TECH-89 rule 16). Returns true once an opened
/// sheet is closed again.
Future<bool> checkScheduleConflicts(
  BuildContext context,
  WidgetRef ref, {
  DateTime? from,
  DateTime? to,
}) async {
  ScheduleConflicts found;
  try {
    found = await ref.read(daysOffRepositoryProvider).conflicts(from: from, to: to);
  } catch (_) {
    if (context.mounted) ref.invalidate(scheduleConflictsProvider);
    return false;
  }
  if (!context.mounted) return false;
  ref.invalidate(scheduleConflictsProvider);
  if (found.total == 0) return false;
  await showScheduleConflictsSheet(context, initial: found, from: from, to: to);
  if (context.mounted) ref.invalidate(scheduleConflictsProvider);
  return true;
}
