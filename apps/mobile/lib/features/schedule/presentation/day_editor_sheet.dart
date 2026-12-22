import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/break_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/sheet_helpers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Shows the DayEditorSheet (variant B, D-50).
/// Returns the updated [DayState] on save, null if dismissed without saving.
Future<DayState?> showDayEditorSheet(
  BuildContext context, {
  required int weekdayIndex,
  required DayState initial,
  required Future<void> Function(DayState, Set<int> copyTo) onSave,
}) =>
    showModalBottomSheet<DayState>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: context.tokens.bgSurface,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => DayEditorSheet(
        weekdayIndex: weekdayIndex,
        initial: initial,
        onSave: onSave,
      ),
    );

class DayEditorSheet extends StatefulWidget {
  const DayEditorSheet({
    super.key,
    required this.weekdayIndex,
    required this.initial,
    required this.onSave,
  });

  final int weekdayIndex;
  final DayState initial;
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

  @override
  void initState() {
    super.initState();
    _day = widget.initial.copyWith(breaks: [...widget.initial.breaks]);
  }

  bool get _valid => _day.valid;

  bool get _dirty {
    final a = _day, b = widget.initial;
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

  Future<bool> _confirmDiscard() async {
    final l = AppLocalizations.of(context);
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l.unsaved_confirm,
            style: AppTextStyles.titleSm()
                .copyWith(color: ctx.tokens.textPrimary)),
        backgroundColor: ctx.tokens.bgSurface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg + 4)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: TextButton.styleFrom(
                foregroundColor: ctx.tokens.statusError),
            child: Text(l.discard,
                style: AppTextStyles.labelLg()
                    .copyWith(color: ctx.tokens.statusError)),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l.back,
                style: AppTextStyles.labelLg()
                    .copyWith(color: ctx.tokens.textAccent)),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _save() async {
    if (!_valid) return;
    setState(() {
      _busy = true;
      _serverError = null;
    });
    try {
      await widget.onSave(_day, {..._copyTo});
      if (mounted) Navigator.of(context).pop(_day);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        final l = AppLocalizations.of(context);
        _serverError = e is ApiError
            ? apiErrorText(l, e.messageKey)
            : l.error_generic;
      });
    }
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
    final title = fullNames[widget.weekdayIndex];

    final dirty = _dirty;
    return PopScope(
      canPop: !dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) Navigator.of(context).pop();
      },
      // BottomSheet's drag-to-close calls Navigator.pop and bypasses PopScope:
      // while dirty, claim the vertical drag here and route it to the guard.
      child: GestureDetector(
        onVerticalDragEnd: dirty
            ? (d) {
                if ((d.primaryVelocity ?? 0) > 0) Navigator.of(context).maybePop();
              }
            : null,
        child: Padding(
          padding:
              EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SheetGrabBar(t: t),
              SheetHeader(title: title, t: t),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(AppSpace.screenX,
                      AppSpace.s2, AppSpace.screenX, AppSpace.s5),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _SwitchRow(
                        label: l.wh_working_day,
                        subtitle:
                            _day.isWorking ? null : l.wh_off_sub,
                        value: _day.isWorking,
                        onChanged: (v) => setState(() {
                          _day = _day.copyWith(isWorking: v);
                          if (!v) _copyTo.clear();
                        }),
                        t: t,
                      ),
                      if (!_day.isWorking) ...[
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
                          hasError: !_day.hoursOrderValid,
                          errorText: _day.hoursOrderValid
                              ? null
                              : l.err_hours_order,
                          onToggleStart: () => setState(() => _open =
                              _open == TimePickerField.start ? null : TimePickerField.start),
                          onToggleEnd: () => setState(() =>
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
                          onAdd: _addBreak,
                          onEdit: _editBreak,
                          onDelete: _deleteBreak,
                          t: t,
                          l: l,
                        ),
                        const SizedBox(height: AppSpace.s4),
                        Divider(height: 1, thickness: 1, color: t.borderDefault),
                        const SizedBox(height: AppSpace.s4),
                        _CopyToSection(
                          from: widget.weekdayIndex,
                          selected: _copyTo,
                          onToggle: (i) => setState(() =>
                              _copyTo.contains(i) ? _copyTo.remove(i) : _copyTo.add(i)),
                          t: t,
                          l: l,
                        ),
                        if (_serverError != null) ...[
                          const SizedBox(height: AppSpace.s3),
                          Row(children: [
                            Icon(LucideIcons.circleAlert,
                                size: AppSize.iconSm,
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
  final ValueChanged<bool> onChanged;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: value,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onChanged(!value),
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
              activeThumbColor: t.textOnAccent,
              activeTrackColor: t.accentFill,
              inactiveThumbColor: t.textOnAccent,
              inactiveTrackColor: t.borderStrong,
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
  });

  final String label;
  final String startCaption;
  final String endCaption;
  final TimeOfDayMinutes start;
  final TimeOfDayMinutes end;
  final TimePickerField? openPicker;
  final bool hasError;
  final String? errorText;
  final VoidCallback onToggleStart;
  final VoidCallback onToggleEnd;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label.toUpperCase(),
            style: AppTextStyles.labelSm()
                .copyWith(color: t.textSecondary, letterSpacing: 0.6)),
        const SizedBox(height: AppSpace.s2),
        Row(children: [
          _TimeCell(
            caption: startCaption,
            value: start.toHHmm(),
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
            active: openPicker == TimePickerField.end,
            hasError: hasError,
            onTap: onToggleEnd,
            t: t,
          ),
        ]),
        if (errorText != null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1_5),
            child: Row(children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm, color: t.statusError),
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
  });

  final String caption;
  final String value;
  final bool active;
  final bool hasError;
  final VoidCallback onTap;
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
        label: '$caption $value',
        excludeSemantics: true,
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
                Text(value,
                    style: AppTextStyles.titleSm()
                        .copyWith(color: t.textPrimary)),
              ],
            ),
          ),
        ),
      ),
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
  final void Function(int) onToggle;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final short = l.cal_weekday_short.split(',');
    final full = l.weekday_full_names.split(',');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.wh_copy_to_days.toUpperCase(),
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
                onTap: () => onToggle(i),
              ),
        ]),
      ],
    );
  }
}

class _BreaksSection extends StatelessWidget {
  const _BreaksSection({
    required this.day,
    required this.onAdd,
    required this.onEdit,
    required this.onDelete,
    required this.t,
    required this.l,
  });

  final DayState day;
  final VoidCallback onAdd;
  final void Function(int) onEdit;
  final void Function(int) onDelete;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.wh_breaks_count(day.breaks.length).toUpperCase(),
            style: AppTextStyles.labelSm()
                .copyWith(color: t.textSecondary, letterSpacing: 0.6)),
        const SizedBox(height: AppSpace.s2),
        for (var i = 0; i < day.breaks.length; i++)
          _BreakRow(
            breakItem: day.breaks[i],
            index: i,
            day: day,
            onEdit: () => onEdit(i),
            onDelete: () => onDelete(i),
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
    required this.onEdit,
    required this.onDelete,
    required this.t,
    required this.l,
  });

  final WorkBreak breakItem;
  final int index;
  final DayState day;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final hasError = breakItem.orderValid &&
        (day.breakOutside(index) || day.breaksOverlap(index));
    final errorMsg = !breakItem.orderValid
        ? null
        : day.breakOutside(index)
            ? l.wh_break_outside
            : day.breaksOverlap(index)
                ? l.wh_break_overlap
                : null;
    final label =
        '${breakItem.start.toHHmm()} – ${breakItem.end.toHHmm()}';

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
                child: Text(label,
                    style: AppTextStyles.bodyMd()
                        .copyWith(color: t.textPrimary)),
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
            child: Row(children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm, color: t.statusError),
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
