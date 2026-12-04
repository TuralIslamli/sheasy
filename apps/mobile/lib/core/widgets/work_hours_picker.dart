import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Working days + one start/end pair (A-onboarding §5; reused in UI-24).
class WorkHours {
  const WorkHours({required this.weekdays, required this.start, required this.end});

  /// Default: Mon–Sat, 10:00–19:00.
  static const initial =
      WorkHours(weekdays: {1, 2, 3, 4, 5, 6}, start: 600, end: 1140);

  /// 1 = Monday … 7 = Sunday.
  final Set<int> weekdays;

  /// Minutes from midnight, 15-minute grid.
  final int start;
  final int end;

  bool get orderValid => start < end;
  bool get isValid => weekdays.isNotEmpty && orderValid;

  WorkHours copyWith({Set<int>? weekdays, int? start, int? end}) => WorkHours(
      weekdays: weekdays ?? this.weekdays,
      start: start ?? this.start,
      end: end ?? this.end);

  static String hhmm(int minutes) =>
      '${(minutes ~/ 60).toString().padLeft(2, '0')}:${(minutes % 60).toString().padLeft(2, '0')}';

  /// `PUT /v1/me/working-hours` days (UI-22 rule 3).
  List<Map<String, Object>> toWorkingDays() => [
        for (final d in weekdays.toList()..sort())
          {
            'weekday': d,
            'isWorking': true,
            'start': hhmm(start),
            'end': hhmm(end),
            'breaks': <Object>[],
          }
      ];
}

enum _Field { start, end }

class WorkHoursPicker extends StatefulWidget {
  const WorkHoursPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final WorkHours value;
  final ValueChanged<WorkHours> onChanged;
  final bool enabled;

  @override
  State<WorkHoursPicker> createState() => _WorkHoursPickerState();
}

class _WorkHoursPickerState extends State<WorkHoursPicker> {
  _Field? _open;

  void _toggleDay(int d) {
    final days = {...widget.value.weekdays};
    days.contains(d) ? days.remove(d) : days.add(d);
    widget.onChanged(widget.value.copyWith(weekdays: days));
  }

  void _set(_Field f, int minutes) => widget.onChanged(f == _Field.start
      ? widget.value.copyWith(start: minutes)
      : widget.value.copyWith(end: minutes));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final v = widget.value;
    final short = l.cal_weekday_short.split(',');
    final full = l.weekday_full_names.split(',');
    final label = AppTextStyles.labelSm().copyWith(color: t.textSecondary);

    Widget error(String text) => Padding(
          padding: const EdgeInsets.only(top: AppSpace.s2),
          child: Semantics(
            liveRegion: true,
            child: Row(children: [
              Icon(LucideIcons.circleAlert, size: AppSize.iconSm, color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                  child: Text(text,
                      style: AppTextStyles.labelSm().copyWith(color: t.statusError))),
            ]),
          ),
        );

    Widget timeField(_Field f, String caption, int minutes) {
      final active = _open == f;
      final bad = f == _Field.end && !v.orderValid;
      final border = active ? t.borderFocus : bad ? t.statusError : t.borderStrong;
      return Expanded(
        child: Semantics(
          button: true,
          label: '$caption ${WorkHours.hhmm(minutes)}',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: widget.enabled
                ? () => setState(() => _open = active ? null : f)
                : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s4, vertical: AppSpace.s2),
              decoration: BoxDecoration(
                color: t.bgSurface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: border),
                boxShadow: active || bad ? [BoxShadow(color: border, spreadRadius: 1)] : null,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(caption,
                      style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
                  Text(WorkHours.hhmm(minutes),
                      style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget wheel(_Field f) => _TimeWheel(
          key: ValueKey(f),
          minutes: f == _Field.start ? v.start : v.end,
          onChanged: (m) => _set(f, m),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l.onb_days_label.toUpperCase(), style: label),
        const SizedBox(height: AppSpace.s2),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var d = 1; d <= 7; d++)
              _DayChip(
                label: short[d - 1],
                semanticLabel: full[d - 1],
                selected: v.weekdays.contains(d),
                onTap: widget.enabled ? () => _toggleDay(d) : null,
              ),
          ],
        ),
        if (v.weekdays.isEmpty) error(l.err_no_days),
        const SizedBox(height: AppSpace.s5),
        Text(l.onb_hours_label.toUpperCase(), style: label),
        const SizedBox(height: AppSpace.s2),
        Row(children: [
          timeField(_Field.start, l.onb_hours_start, v.start),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
            child: Text('–', style: AppTextStyles.bodyMd().copyWith(color: t.textSecondary)),
          ),
          timeField(_Field.end, l.onb_hours_end, v.end),
        ]),
        if (!v.orderValid) error(l.err_hours_order),
        if (_open != null && widget.enabled) wheel(_open!),
      ],
    );
  }
}

class _DayChip extends StatelessWidget {
  const _DayChip({
    required this.label,
    required this.semanticLabel,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String semanticLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      toggled: selected,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? t.accentFill : t.bgSurface,
        shape: CircleBorder(
            side: selected ? BorderSide.none : BorderSide(color: t.borderStrong)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox.square(
            dimension: AppSize.touchTargetMin,
            child: Center(
              child: Text(label,
                  style: AppTextStyles.labelLg()
                      .copyWith(color: selected ? t.textOnAccent : t.textPrimary)),
            ),
          ),
        ),
      ),
    );
  }
}

/// 15-minute wheel, 00:00–23:45.
class _TimeWheel extends StatefulWidget {
  const _TimeWheel({super.key, required this.minutes, required this.onChanged});

  final int minutes;
  final ValueChanged<int> onChanged;

  @override
  State<_TimeWheel> createState() => _TimeWheelState();
}

class _TimeWheelState extends State<_TimeWheel> {
  static const _steps = [0, 15, 30, 45];
  late final _hours = FixedExtentScrollController(initialItem: widget.minutes ~/ 60);
  late final _mins = FixedExtentScrollController(
      initialItem: _steps.indexOf(widget.minutes % 60).clamp(0, 3));

  @override
  void dispose() {
    _hours.dispose();
    _mins.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(
      _hours.selectedItem * 60 + _steps[_mins.selectedItem.clamp(0, 3)]);

  @override
  Widget build(BuildContext context) {
    final style = AppTextStyles.titleSm().copyWith(color: context.tokens.textPrimary);
    Widget picker(FixedExtentScrollController c, List<String> items) => Expanded(
          child: CupertinoPicker(
            scrollController: c,
            itemExtent: 36,
            onSelectedItemChanged: (_) => _emit(),
            children: [for (final i in items) Center(child: Text(i, style: style))],
          ),
        );
    return SizedBox(
      height: 160,
      child: Row(children: [
        picker(_hours, [for (var h = 0; h < 24; h++) h.toString().padLeft(2, '0')]),
        picker(_mins, [for (final m in _steps) m.toString().padLeft(2, '0')]),
      ]),
    );
  }
}
