import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/delete_dialog.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// FB-04: sets, changes or removes one break on several working days at once.
/// [onSave] gets the change to make in the freshest week (one `PUT`); returns
/// true when a request was sent and succeeded, null/false when dismissed or
/// unchanged. The open sheet follows [week] until the master edits.
Future<bool?> showCommonBreakSheet(
  BuildContext context, {
  required WeekState Function(WidgetRef) week,
  required Future<void> Function(WeekState Function(WeekState)) onSave,
}) =>
    showModalBottomSheet<bool>(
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
      builder: (_) => Consumer(
        builder: (_, ref, __) =>
            CommonBreakSheet(week: week(ref), onSave: onSave),
      ),
    );

class CommonBreakSheet extends StatefulWidget {
  const CommonBreakSheet({super.key, required this.week, required this.onSave});

  final WeekState week;
  final Future<void> Function(WeekState Function(WeekState)) onSave;

  @override
  State<CommonBreakSheet> createState() => _CommonBreakSheetState();
}

class _CommonBreakSheetState extends State<CommonBreakSheet> {
  // Rule 4: default 13:00–14:00 when no common break exists.
  static final _defaultBreak = WorkBreak(
      start: TimeOfDayMinutes(780), end: TimeOfDayMinutes(840));

  WorkBreak? _old;
  late TimeOfDayMinutes _start;
  late TimeOfDayMinutes _end;
  late Set<int> _days;
  /// What the sheet opened with (D-156).
  late int _openedStart;
  late int _openedEnd;
  late Set<int> _openedDays;
  TimePickerField? _open;
  bool _busy = false;
  String? _serverError;

  @override
  void initState() {
    super.initState();
    _fill();
  }

  /// Read again while the sheet is open: shown unless the master is editing.
  @override
  void didUpdateWidget(CommonBreakSheet old) {
    super.didUpdateWidget(old);
    if (sameWeek(old.week, widget.week) ||
        _busy ||
        _dirty ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    _fill();
    _open = null; // the wheel shows the old time
  }

  void _fill() {
    final week = widget.week;
    final old = _old = commonBreak(week);
    _start = (old ?? _defaultBreak).start;
    _end = (old ?? _defaultBreak).end;
    _days = old != null
        ? daysWith(week, old)
        : {for (var i = 0; i < 7; i++) if (week[i].isWorking) i};
    _openedStart = _start.value;
    _openedEnd = _end.value;
    _openedDays = {..._days};
  }

  bool get _dirty =>
      _start.value != _openedStart ||
      _end.value != _openedEnd ||
      !setEquals(_days, _openedDays);

  WorkBreak get _next => WorkBreak(start: _start, end: _end);
  bool get _orderOk => _start < _end;

  /// Rule 8, recalculated live.
  Set<int> get _bad => _orderOk
      ? notFitting(widget.week, old: _old, next: _next, days: _days)
      : <int>{};

  bool get _valid => _orderOk && _days.isNotEmpty && _bad.isEmpty;

  Future<void> _submit(WeekState Function(WeekState) change) async {
    if (_busy) return;
    // Rule 10: nothing changed -> no request, no toast.
    if (sameWeek(change(widget.week), widget.week)) {
      Navigator.of(context).pop(false);
      return;
    }
    setState(() {
      _busy = true;
      _open = null; // the wheel would still change what is being saved
      _serverError = null;
    });
    try {
      await widget.onSave(change);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      final l = AppLocalizations.of(context);
      setState(() {
        _busy = false;
        _serverError = e is ApiError && e.isOffline
            ? l.err_network
            : l.error_generic;
      });
    }
  }

  void _save() {
    if (!_valid) return;
    final old = _old, next = _next, days = {..._days};
    _submit((week) => applyCommonBreak(week, old: old, next: next, days: days));
  }

  /// TECH-103: asks first; the request runs from the dialog.
  Future<void> _remove() async {
    // «Saxla» in the same frame, or a second activation after the pop below.
    if (_busy || ModalRoute.isCurrentOf(context) == false) return;
    final old = _old!;
    final from = _days.intersection(daysWith(widget.week, old)).toList()..sort();
    // FB-04 rule 10: no selected day has it -> nothing to ask or send.
    if (from.isEmpty) {
      Navigator.of(context).pop(false);
      return;
    }
    final l = AppLocalizations.of(context);
    final short = l.cal_weekday_short.split(',');
    final done = await showDeleteDialog(
      context,
      title: l.wh_common_break_remove_confirm,
      body: l.wh_common_break_remove_body('${old.start.toHHmm()} – ${old.end.toHHmm()}',
          [for (final i in from) short[i]].join(', ')),
      confirm: l.delete,
      delete: () => widget.onSave((week) => removeBreak(week, old, _days)),
    );
    if (done && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final short = l.cal_weekday_short.split(',');
    final full = l.weekday_full_names.split(',');
    final bad = _bad;

    return PopScope(
      canPop: !_dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmUnsaved(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SheetHeader(title: l.wh_common_break, t: t),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.screenX, AppSpace.s2, AppSpace.screenX, AppSpace.s5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l.wh_common_break_hint,
                      style: AppTextStyles.bodySm()
                          .copyWith(color: t.textSecondary)),
                  const SizedBox(height: AppSpace.s5),
                  TimePairSection(
                    label: l.wh_break,
                    startCaption: l.wh_start,
                    endCaption: l.wh_end,
                    start: _start,
                    end: _end,
                    openPicker: _open,
                    hasError: !_orderOk,
                    errorText: _orderOk ? null : l.err_hours_order,
                    onToggleStart: _busy ? null : () => setState(() => _open =
                        _open == TimePickerField.start
                            ? null
                            : TimePickerField.start),
                    onToggleEnd: _busy ? null : () => setState(() => _open =
                        _open == TimePickerField.end
                            ? null
                            : TimePickerField.end),
                    t: t,
                  ),
                  if (_open != null) ...[
                    const SizedBox(height: AppSpace.s2),
                    TimeWheelPicker(
                      key: ValueKey(_open),
                      minutes: _open == TimePickerField.start
                          ? _start.value
                          : _end.value,
                      onChanged: (m) => setState(() {
                        if (_open == TimePickerField.start) {
                          _start = TimeOfDayMinutes(m);
                        } else {
                          _end = TimeOfDayMinutes(m);
                        }
                      }),
                    ),
                  ],
                  const SizedBox(height: AppSpace.s5),
                  Text(upperFor(context, l.wh_days_label),
                      style: AppTextStyles.labelSm().copyWith(
                          color: t.textSecondary, letterSpacing: 0.6)),
                  const SizedBox(height: AppSpace.s2),
                  Wrap(
                    spacing: AppSpace.s1_5,
                    runSpacing: AppSpace.s1_5,
                    children: [
                      for (var i = 0; i < 7; i++)
                        if (widget.week[i].isWorking)
                          DayChip(
                            label: short[i],
                            semanticLabel: full[i],
                            selected: _days.contains(i),
                            error: bad.contains(i),
                            onTap: _busy
                                ? null
                                : () => setState(() => _days.contains(i)
                                    ? _days.remove(i)
                                    : _days.add(i)),
                          ),
                    ],
                  ),
                  if (bad.isNotEmpty)
                    _ErrorLine(
                      text: l.wh_common_break_not_fit(
                          [for (final i in bad.toList()..sort()) short[i]]
                              .join(', ')),
                      t: t,
                    ),
                  if (_serverError != null) ...[
                    const SizedBox(height: AppSpace.s3),
                    _ErrorLine(text: _serverError!, t: t),
                  ],
                  if (_old != null) ...[
                    const SizedBox(height: AppSpace.s4),
                    TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: t.statusError,
                        minimumSize: const Size(0, AppSize.touchTargetMin),
                        padding: EdgeInsets.zero,
                      ),
                      onPressed: _busy ? null : _remove,
                      icon: const Icon(LucideIcons.trash2,
                          size: AppSize.iconMd),
                      label: Text(l.wh_common_break_remove,
                          style: AppTextStyles.labelLg()
                              .copyWith(color: t.statusError)),
                    ),
                  ],
                ],
              ),
            ),
          ),
          SheetFooter(
            label: l.save,
            enabled: _valid,
            busy: _busy,
            onTap: _save,
            t: t,
          ),
        ],
      ),
      ),
    );
  }
}

class _ErrorLine extends StatelessWidget {
  const _ErrorLine({required this.text, required this.t});

  final String text;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s2),
      child: Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.circleAlert,
              size: AppSize.iconSm,
              applyTextScaling: true,
              color: t.statusError),
          const SizedBox(width: AppSpace.s1_5),
          Expanded(
            child: Text(text,
                style:
                    AppTextStyles.labelSm().copyWith(color: t.statusError)),
          ),
        ]),
      ),
    );
  }
}
