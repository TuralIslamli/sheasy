import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/sheet_constraints.dart';
import 'package:sheasy/core/widgets/unsaved_dialog.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/day_timeline.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Shows the DayEditorSheet (variant B, D-50).
/// Returns the updated [DayState] on save, null if dismissed without saving.
/// [initial] may watch: the open sheet follows it until the master edits.
Future<DayState?> showDayEditorSheet(
  BuildContext context, {
  required int weekdayIndex,
  required DayState Function(WidgetRef) initial,
  required Future<void> Function(DayState, Set<int> copyTo) onSave,
  DateSchedule? date,
  Future<bool> Function(BuildContext)? onBackToUsual,
}) =>
    showModalBottomSheet<DayState>(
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
        builder: (_, ref, __) => DayEditorSheet(
          weekdayIndex: weekdayIndex,
          initial: initial(ref),
          onSave: onSave,
          date: date,
          onBackToUsual: onBackToUsual,
        ),
      ),
    );

/// Thrown by `onSave` of a date: a longer day off has come to cover it
/// (`409 DAY_OFF_OVERLAP`), so the sheet turns read-only (FB-10 rule 30).
class InsideDayOff implements Exception {
  const InsideDayOff(this.dayOff);

  final DayOff dayOff;
}

class DayEditorSheet extends StatefulWidget {
  const DayEditorSheet({
    super.key,
    required this.weekdayIndex,
    required this.initial,
    required this.onSave,
    this.date,
    this.onBackToUsual,
  });

  final int weekdayIndex;
  final DayState initial;

  /// The date mode (FB-10): this one date is edited, not the weekday.
  final DateSchedule? date;

  /// With [date]: asks and deletes its exception; true closes the sheet.
  final Future<bool> Function(BuildContext)? onBackToUsual;

  /// [copyTo]: 0-based weekday indices that get this day's hours and breaks.
  final Future<void> Function(DayState, Set<int> copyTo) onSave;

  @override
  State<DayEditorSheet> createState() => _DayEditorSheetState();
}

class _DayEditorSheetState extends State<DayEditorSheet> {
  late DayState _day;
  TimePickerField? _open;
  bool _busy = false;
  String? _serverError;
  final Set<int> _copyTo = {};

  /// The date is inside this longer day off: read-only.
  DayOff? _longDayOff;

  /// What the server refused and where; shown until the hours change.
  ({DayState day, WorkBreak? pause, String text})? _refused;

  @override
  void initState() {
    super.initState();
    _day = widget.initial.copyWith(breaks: [...widget.initial.breaks]);
    final dayOff = widget.date?.dayOff;
    if (dayOff != null && !dayOff.isSingle) _longDayOff = dayOff;
  }

  /// Read again while the sheet is open: shown unless the master is editing.
  @override
  void didUpdateWidget(DayEditorSheet old) {
    super.didUpdateWidget(old);
    if (sameDay(old.initial, widget.initial) ||
        _busy ||
        _differs(old.initial) ||
        ModalRoute.isCurrentOf(context) == false) {
      return;
    }
    _day = widget.initial.copyWith(breaks: [...widget.initial.breaks]);
    _open = null; // the wheel shows the old time
  }

  bool get _valid => _day.valid;

  bool get _dirty => _differs(widget.initial);

  bool _differs(DayState b) {
    if (_longDayOff != null) return false;
    final a = _day;
    if (widget.date != null) return !sameDay(a, b);
    // FB-04: days picked in «copy to» are unsaved input too.
    if (_copyTo.isNotEmpty ||
        a.isWorking != b.isWorking ||
        a.start != b.start ||
        a.end != b.end ||
        a.breaks.length != b.breaks.length) {
      return true;
    }
    for (var i = 0; i < a.breaks.length; i++) {
      if (a.breaks[i].start != b.breaks[i].start ||
          a.breaks[i].end != b.breaks[i].end) {
        return true;
      }
    }
    return false;
  }

  Future<void> _save() async {
    if (_valid) await _send(_day);
  }

  Future<void> _backToUsual() async {
    if (_busy) return; // «Saxla» tapped in the same frame
    final done = await widget.onBackToUsual!(context);
    if (done && mounted) Navigator.of(context).pop();
  }

  Future<void> _send(DayState day) async {
    if (_busy) return; // two taps in one frame: one request
    setState(() {
      _busy = true;
      _open = null; // the wheel would still change what is being saved
      _serverError = null;
      _refused = null;
    });
    try {
      await widget.onSave(day, {..._copyTo});
      if (mounted) Navigator.of(context).pop(day);
    } on InsideDayOff catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _longDayOff = e.dayOff;
        _day = _day.copyWith(isWorking: false);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        final l = AppLocalizations.of(context);
        if (widget.date != null && e is ApiError) {
          _refused = _refusal(l, e, day);
          if (_refused != null) return;
          if (e.isOffline) {
            _serverError = l.err_network;
            return;
          }
        }
        _serverError = e is ApiError
            ? apiErrorText(l, e.messageKey)
            : l.error_generic;
      });
    }
  }

  /// `WORKING_HOURS_INVALID` of a date that belongs to the hours or to one
  /// break (`breakIndex` counts the breaks sorted by start).
  ({DayState day, WorkBreak? pause, String text})? _refusal(
      AppLocalizations l, ApiError e, DayState day) {
    if (e.code != 'WORKING_HOURS_INVALID') return null;
    final i = e.details?['breakIndex'];
    final text = switch (e.details?['reason']) {
      'start_not_before_end' => l.err_hours_order,
      'break_start_not_before_end' => l.err_break_order,
      'break_outside_hours' => l.wh_break_outside,
      'break_overlap' => l.wh_break_overlap,
      _ => null,
    };
    if (text == null) return null;
    return (
      day: day.copyWith(),
      pause: i is int ? sortedBreaks(day).elementAtOrNull(i) : null,
      text: text
    );
  }

  /// Usual breaks that are gone, each next to the new one that overlaps it;
  /// the rest in order of time.
  Map<WorkBreak, WorkBreak> _replacedBreaks(DayState usual) {
    final gone = sortedBreaks(usual).where((b) => !_day.breaks.contains(b)).toList();
    final added = sortedBreaks(_day).where((b) => !usual.breaks.contains(b)).toList();
    final replaced = <WorkBreak, WorkBreak>{};
    for (final a in added) {
      for (final g in gone) {
        if (g.start < a.end && a.start < g.end) {
          replaced[a] = g;
          gone.remove(g);
          break;
        }
      }
    }
    added.removeWhere(replaced.containsKey);
    for (var i = 0; i < gone.length && i < added.length; i++) {
      replaced[added[i]] = gone[i];
    }
    return replaced;
  }

  Future<void> _addBreak() async {
    if (_day.breaks.length >= 3) return;
    final result = await showBreakEditorSheet(
      context,
      dayStart: _day.start,
      dayEnd: _day.end,
    );
    if (result != null && mounted) {
      setState(
          () => _day = _day.copyWith(breaks: [..._day.breaks, result]));
    }
  }

  Future<void> _editBreak(int i) async {
    final result = await showBreakEditorSheet(
      context,
      initial: _day.breaks[i],
      dayStart: _day.start,
      dayEnd: _day.end,
    );
    if (result != null && mounted) {
      final updated = [..._day.breaks]..[i] = result;
      setState(() => _day = _day.copyWith(breaks: updated));
    }
  }

  void _deleteBreak(int i) {
    final updated = [..._day.breaks]..removeAt(i);
    setState(() => _day = _day.copyWith(breaks: updated));
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final fullNames = l.weekday_full_names.split(',');
    final date = widget.date;
    final labels = CalendarLabels(l);
    final title = date == null
        ? fullNames[widget.weekdayIndex]
        : labels.fullDate(date.date);
    final longDayOff = _longDayOff;
    // Only a working weekday has old values to show.
    final usual = date != null && date.usual.isWorking ? date.usual : null;
    final refused = _refused;
    final refusal =
        refused != null && sameDay(refused.day, _day) ? refused : null;
    final hoursError = !_day.hoursOrderValid
        ? l.err_hours_order
        : refusal?.pause == null
            ? refusal?.text
            : null;

    final dirty = _dirty;
    return PopScope(
      canPop: !dirty && !_busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        final discard = await confirmUnsaved(context);
        if (discard && context.mounted) Navigator.of(context).pop();
      },
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SheetHeader(title: title, t: t),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(AppSpace.screenX,
                    AppSpace.s2, AppSpace.screenX, AppSpace.s5),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (date != null && longDayOff == null) ...[
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(LucideIcons.info,
                            size: AppSize.iconSm,
                            applyTextScaling: true,
                            color: t.textSecondary),
                        const SizedBox(width: AppSpace.s1_5),
                        Expanded(
                          child: Text(l.special_only_this_date,
                              style: AppTextStyles.bodySm()
                                  .copyWith(color: t.textSecondary)),
                        ),
                      ]),
                      const SizedBox(height: AppSpace.s4),
                    ],
                    _SwitchRow(
                      label: l.wh_working_day,
                      subtitle: _day.isWorking
                          ? null
                          : date == null
                              ? l.wh_off_sub
                              : l.special_closed_caption,
                      value: _day.isWorking,
                      onChanged: _busy || longDayOff != null
                          ? null
                          : (v) => setState(() {
                                _day = _day.copyWith(isWorking: v);
                                if (!v) _copyTo.clear();
                              }),
                      t: t,
                    ),
                    if (longDayOff != null) ...[
                      const SizedBox(height: AppSpace.s3),
                      Text(
                          l.special_in_vacation(unbrokenDates(dayOffRangeText(
                              labels, longDayOff.start, longDayOff.end))),
                          style: AppTextStyles.bodySm()
                              .copyWith(color: t.textSecondary)),
                    ],
                    if (!_day.isWorking && date == null) ...[
                      const SizedBox(height: AppSpace.s3),
                      Text(l.wh_off_kept,
                          style: AppTextStyles.bodySm()
                              .copyWith(color: t.textSecondary)),
                    ],
                    if (_day.isWorking) ...[
                      const SizedBox(height: AppSpace.s5),
                      TimePairSection(
                        label: l.wh_hours_label,
                        startCaption: l.wh_start,
                        endCaption: l.wh_end,
                        start: _day.start,
                        end: _day.end,
                        openPicker: _open,
                        oldStart: usual?.start,
                        oldEnd: usual?.end,
                        hasError: hoursError != null,
                        errorText: hoursError,
                        onToggleStart: _busy ? null : () => setState(() => _open =
                            _open == TimePickerField.start ? null : TimePickerField.start),
                        onToggleEnd: _busy ? null : () => setState(() =>
                            _open =
                                _open == TimePickerField.end ? null : TimePickerField.end),
                        t: t,
                      ),
                      if (_open != null) ...[
                        const SizedBox(height: AppSpace.s2),
                        TimeWheelPicker(
                          key: ValueKey(_open),
                          minutes: _open == TimePickerField.start
                              ? _day.start.value
                              : _day.end.value,
                          onChanged: (m) => setState(() {
                            if (_open == TimePickerField.start) {
                              _day.start = TimeOfDayMinutes(m);
                            } else {
                              _day.end = TimeOfDayMinutes(m);
                            }
                          }),
                        ),
                      ],
                      const SizedBox(height: AppSpace.s5),
                      _BreaksSection(
                        day: _day,
                        replaced: usual == null ? const {} : _replacedBreaks(usual),
                        refusedBreak: refusal?.pause,
                        refusedText: refusal?.text,
                        onAdd: _busy ? null : _addBreak,
                        onEdit: _busy ? null : _editBreak,
                        onDelete: _busy ? null : _deleteBreak,
                        t: t,
                        l: l,
                      ),
                      if (date != null) ...[
                        const SizedBox(height: AppSpace.s3),
                        DayTimeline(day: _day),
                        const SizedBox(height: AppSpace.s2),
                        Text(
                            l.special_usual(labels.weekday(date.date),
                                dayHoursText(l, date.usual)),
                            style: AppTextStyles.caption()
                                .copyWith(color: t.textSecondary)),
                      ] else ...[
                        const SizedBox(height: AppSpace.s4),
                        Divider(height: 1, thickness: 1, color: t.borderDefault),
                        const SizedBox(height: AppSpace.s4),
                        _CopyToSection(
                          from: widget.weekdayIndex,
                          selected: _copyTo,
                          onToggle: _busy
                              ? null
                              : (i) => setState(() => _copyTo.contains(i)
                                  ? _copyTo.remove(i)
                                  : _copyTo.add(i)),
                          t: t,
                          l: l,
                        ),
                      ],
                    ],
                    if (date != null &&
                        date.hasException &&
                        longDayOff == null) ...[
                      const SizedBox(height: AppSpace.s2),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: t.textAccent,
                          minimumSize: const Size(0, AppSize.touchTargetMin),
                          padding: EdgeInsets.zero,
                        ),
                        onPressed: _busy ? null : _backToUsual,
                        icon: const Icon(LucideIcons.refreshCw,
                            size: AppSize.iconMd),
                        label: Text(l.special_back_to_usual,
                            style: AppTextStyles.labelLg()
                                .copyWith(color: t.textAccent)),
                      ),
                    ],
                    if (_serverError != null) ...[
                      const SizedBox(height: AppSpace.s3),
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(LucideIcons.circleAlert,
                            size: AppSize.iconSm, applyTextScaling: true,
                            color: t.statusError),
                        const SizedBox(width: AppSpace.s1_5),
                        Expanded(
                          child: Text(_serverError!,
                              style: AppTextStyles.labelSm()
                                  .copyWith(color: t.statusError)),
                        ),
                      ]),
                    ],
                  ],
                ),
              ),
            ),
            if (longDayOff == null)
              SheetFooter(
                label: l.save,
                enabled: _valid && (date == null || dirty),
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

enum TimePickerField { start, end }

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    this.subtitle,
    required this.value,
    required this.onChanged,
    required this.t,
  });

  final String label;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final tap = change == null ? null : () => change(!value);
    return Semantics(
      enabled: tap != null,
      toggled: value,
      label: label,
      excludeSemantics: true,
      onTap: tap,
      child: InkWell(
        onTap: tap,
        child: ConstrainedBox(
          constraints:
              const BoxConstraints(minHeight: AppSize.touchTargetMin),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(label,
                      style: AppTextStyles.labelLg()
                          .copyWith(color: t.textPrimary)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                ],
              ),
            ),
            Switch(
              value: value,
              onChanged: onChanged,
            ),
          ]),
        ),
      ),
    );
  }
}

class TimePairSection extends StatelessWidget {
  const TimePairSection({
    super.key,
    required this.label,
    required this.startCaption,
    required this.endCaption,
    required this.start,
    required this.end,
    required this.openPicker,
    required this.hasError,
    required this.errorText,
    required this.onToggleStart,
    required this.onToggleEnd,
    required this.t,
    this.oldStart,
    this.oldEnd,
  });

  final String label;
  final String startCaption;
  final String endCaption;
  final TimeOfDayMinutes start;
  final TimeOfDayMinutes end;
  final TimePickerField? openPicker;
  final bool hasError;
  final String? errorText;
  /// Null while saving.
  final VoidCallback? onToggleStart;
  final VoidCallback? onToggleEnd;
  final AppTokens t;

  /// Shown struck through next to a different new value.
  final TimeOfDayMinutes? oldStart;
  final TimeOfDayMinutes? oldEnd;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, label),
            style: AppTextStyles.labelSm()
                .copyWith(color: t.textSecondary, letterSpacing: 0.6)),
        const SizedBox(height: AppSpace.s2),
        Row(children: [
          _TimeCell(
            caption: startCaption,
            value: start.toHHmm(),
            old: oldStart == start ? null : oldStart?.toHHmm(),
            active: openPicker == TimePickerField.start,
            hasError: false,
            onTap: onToggleStart,
            t: t,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
            child: Text('–',
                style: AppTextStyles.bodyMd()
                    .copyWith(color: t.textSecondary)),
          ),
          _TimeCell(
            caption: endCaption,
            value: end.toHHmm(),
            old: oldEnd == end ? null : oldEnd?.toHHmm(),
            active: openPicker == TimePickerField.end,
            hasError: hasError,
            onTap: onToggleEnd,
            t: t,
          ),
        ]),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1_5),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1_5),
              Expanded(
                child: Text(errorText!,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.statusError)),
              ),
            ]),
          ),
      ],
    );
  }
}

class _TimeCell extends StatelessWidget {
  const _TimeCell({
    required this.caption,
    required this.value,
    required this.active,
    required this.hasError,
    required this.onTap,
    required this.t,
    this.old,
  });

  final String caption;
  final String value;
  final String? old;
  final bool active;
  final bool hasError;
  final VoidCallback? onTap;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    final border = active
        ? t.borderFocus
        : hasError
            ? t.statusError
            : t.borderStrong;
    return Expanded(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        label: '$caption $value',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            constraints:
                const BoxConstraints(minHeight: AppSize.buttonHeight),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s4, vertical: AppSpace.s2),
            decoration: BoxDecoration(
              color: t.bgSurface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: border),
              boxShadow: (active || hasError)
                  ? [BoxShadow(color: border, spreadRadius: 1)]
                  : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(caption,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.textSecondary)),
                _WithOld(
                  value,
                  old: old,
                  style: AppTextStyles.titleSm()
                      .copyWith(color: t.textPrimary),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// [value] and, struck through, the usual one it replaces (FB-10 rule 23).
class _WithOld extends StatelessWidget {
  const _WithOld(this.value, {required this.old, required this.style});

  final String value;
  final String? old;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final text = Text(value, style: style);
    if (old == null) return text;
    return Wrap(
      spacing: AppSpace.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        text,
        // The screen reader gets the usual hours from `special_usual`.
        ExcludeSemantics(
          child: Text(old!,
              style: AppTextStyles.labelSm().copyWith(
                  color: context.tokens.textSecondary,
                  decoration: TextDecoration.lineThrough)),
        ),
      ],
    );
  }
}

/// FB-04 rule 11: chips of the other 6 weekdays (days off included).
class _CopyToSection extends StatelessWidget {
  const _CopyToSection({
    required this.from,
    required this.selected,
    required this.onToggle,
    required this.t,
    required this.l,
  });

  final int from;
  final Set<int> selected;
  /// Null while saving.
  final void Function(int)? onToggle;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final short = l.cal_weekday_short.split(',');
    final full = l.weekday_full_names.split(',');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, l.wh_copy_to_days),
            style: AppTextStyles.labelSm()
                .copyWith(color: t.textSecondary, letterSpacing: 0.6)),
        const SizedBox(height: AppSpace.s1),
        Text(l.wh_copy_hint,
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s3),
        Wrap(spacing: AppSpace.s1_5, runSpacing: AppSpace.s1_5, children: [
          for (var i = 0; i < 7; i++)
            if (i != from)
              DayChip(
                label: short[i],
                semanticLabel: full[i],
                selected: selected.contains(i),
                onTap: onToggle == null ? null : () => onToggle!(i),
              ),
        ]),
      ],
    );
  }
}

class _BreaksSection extends StatelessWidget {
  const _BreaksSection({
    required this.day,
    required this.replaced,
    required this.refusedBreak,
    required this.refusedText,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.t,
    required this.l,
  });

  final DayState day;

  /// New break → the usual one it replaces.
  final Map<WorkBreak, WorkBreak> replaced;

  /// The break the server refused and why.
  final WorkBreak? refusedBreak;
  final String? refusedText;
  /// Null while saving.
  final VoidCallback? onAdd;
  final void Function(int)? onEdit;
  final void Function(int)? onDelete;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, l.wh_breaks_count(day.breaks.length)),
            style: AppTextStyles.labelSm()
                .copyWith(color: t.textSecondary, letterSpacing: 0.6)),
        const SizedBox(height: AppSpace.s2),
        for (var i = 0; i < day.breaks.length; i++)
          _BreakRow(
            breakItem: day.breaks[i],
            index: i,
            day: day,
            old: replaced[day.breaks[i]],
            serverError: day.breaks[i] == refusedBreak ? refusedText : null,
            onEdit: onEdit == null ? null : () => onEdit!(i),
            onDelete: onDelete == null ? null : () => onDelete!(i),
            t: t,
            l: l,
          ),
        if (day.breaks.length < 3)
          TextButton.icon(
            style: TextButton.styleFrom(
              foregroundColor: t.textAccent,
              minimumSize:
                  const Size(0, AppSize.touchTargetMin),
              padding: EdgeInsets.zero,
            ),
            onPressed: onAdd,
            icon: const Icon(LucideIcons.plus, size: AppSize.iconMd),
            label: Text(l.wh_add_break,
                style: AppTextStyles.labelLg()
                    .copyWith(color: t.textAccent)),
          ),
        if (day.breaks.length >= 3)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s2),
            child: Text(l.wh_breaks_max,
                style: AppTextStyles.labelSm()
                    .copyWith(color: t.textSecondary)),
          ),
      ],
    );
  }
}

class _BreakRow extends StatelessWidget {
  const _BreakRow({
    required this.breakItem,
    required this.index,
    required this.day,
    required this.old,
    required this.serverError,
    required this.onEdit,
    required this.onDelete,
    required this.t,
    required this.l,
  });

  final WorkBreak breakItem;
  final int index;
  final DayState day;
  final WorkBreak? old;
  final String? serverError;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final errorMsg = !breakItem.orderValid
        ? serverError
        : day.breakOutside(index)
            ? l.wh_break_outside
            : day.breaksOverlap(index)
                ? l.wh_break_overlap
                : serverError;
    final hasError = errorMsg != null;
    final label = breakText(breakItem);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          constraints: const BoxConstraints(minHeight: 52),
          decoration: BoxDecoration(
            border: Border(
                bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: hasError
                    ? t.statusErrorSubtle
                    : t.bgAccentSubtle,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(LucideIcons.coffee,
                  size: AppSize.iconMd,
                  color:
                      hasError ? t.statusError : t.textAccent),
            ),
            const SizedBox(width: AppSpace.s3),
            Expanded(
              child: InkWell(
                onTap: onEdit,
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSize.touchTargetMin),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    heightFactor: 1,
                    child: _WithOld(
                      label,
                      old: old == null ? null : breakText(old!),
                      style: AppTextStyles.bodyMd()
                          .copyWith(color: t.textPrimary),
                    ),
                  ),
                ),
              ),
            ),
            SizedBox.square(
              dimension: AppSize.touchTargetMin,
              child: IconButton(
                tooltip: l.a11y_delete_break(label),
                onPressed: onDelete,
                icon: Icon(LucideIcons.trash2,
                    size: AppSize.iconMd,
                    color: t.textSecondary),
              ),
            ),
          ]),
        ),
        if (errorMsg != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1_5),
              Expanded(
                child: Text(errorMsg,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.statusError)),
              ),
            ]),
          ),
        const SizedBox(height: AppSpace.s1),
      ],
    );
  }
}
