import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/time_wheel.dart';
import 'package:sheasy/l10n/app_localizations.dart';

enum BreakError { order, outside }

/// Working days + one start/end pair + the common break (A-onboarding §5).
class WorkHours {
  const WorkHours({
    required this.weekdays,
    required this.start,
    required this.end,
    this.breakOn = true,
    this.breakStart = 780,
    this.breakEnd = 840,
  });

  /// Default: Mon–Sat, 10:00–19:00.
  static const initial =
      WorkHours(weekdays: {1, 2, 3, 4, 5, 6}, start: 600, end: 1140);

  /// 1 = Monday … 7 = Sunday.
  final Set<int> weekdays;

  /// Minutes from midnight, 15-minute grid.
  final int start;
  final int end;

  /// FB-12: the times are kept while the break is off.
  final bool breakOn;
  final int breakStart;
  final int breakEnd;

  bool get orderValid => start < end;

  /// One cause, one message: not checked while days or hours are wrong.
  BreakError? get breakError {
    if (!breakOn || weekdays.isEmpty || !orderValid) return null;
    if (breakStart >= breakEnd) return BreakError.order;
    return start < breakStart && breakEnd < end ? null : BreakError.outside;
  }

  bool get isValid => weekdays.isNotEmpty && orderValid && breakError == null;

  WorkHours copyWith({
    Set<int>? weekdays,
    int? start,
    int? end,
    bool? breakOn,
    int? breakStart,
    int? breakEnd,
  }) =>
      WorkHours(
          weekdays: weekdays ?? this.weekdays,
          start: start ?? this.start,
          end: end ?? this.end,
          breakOn: breakOn ?? this.breakOn,
          breakStart: breakStart ?? this.breakStart,
          breakEnd: breakEnd ?? this.breakEnd);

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
            'breaks': [
              if (breakOn) {'start': hhmm(breakStart), 'end': hhmm(breakEnd)}
            ],
          }
      ];
}

enum _Field { start, end, breakStart, breakEnd }

class WorkHoursPicker extends StatefulWidget {
  const WorkHoursPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.serverBreakError,
  });

  final WorkHours value;
  final ValueChanged<WorkHours> onChanged;
  final bool enabled;

  /// `400 WORKING_HOURS_INVALID` about the break, until the next change.
  final BreakError? serverBreakError;

  @override
  State<WorkHoursPicker> createState() => _WorkHoursPickerState();
}

class _WorkHoursPickerState extends State<WorkHoursPicker> {
  _Field? _open;
  final _hoursWheelKey = GlobalKey();
  final _cardKey = GlobalKey();

  Duration get _resize => MediaQuery.of(context).disableAnimations
      ? Duration.zero
      : const Duration(milliseconds: 200);

  BreakError? _breakError(WorkHoursPicker w) =>
      w.value.breakOn ? w.serverBreakError ?? w.value.breakError : null;

  @override
  void didUpdateWidget(WorkHoursPicker old) {
    super.didUpdateWidget(old);
    // Only when it appears, so that the screen does not jump again (§5.5).
    if (_breakError(old) == null && _breakError(widget) != null) {
      _reveal(_cardKey);
    }
  }

  /// Scrolls until the lower edge of [key] is above the bottom bar.
  void _reveal(GlobalKey key) {
    final duration = _resize;
    Future<void>.delayed(duration, () {
      if (!mounted) return;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          final target = key.currentContext;
          if (target == null || !target.mounted) return;
          Scrollable.ensureVisible(target,
              duration: duration,
              alignmentPolicy:
                  ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
        })
        ..ensureVisualUpdate();
    });
  }

  void _toggleField(_Field f) {
    setState(() => _open = _open == f ? null : f);
    if (_open != null) {
      _reveal(f.index < _Field.breakStart.index ? _hoursWheelKey : _cardKey);
    }
  }

  void _toggleBreak() {
    if (_open == _Field.breakStart || _open == _Field.breakEnd) _open = null;
    widget.onChanged(widget.value.copyWith(breakOn: !widget.value.breakOn));
  }

  void _toggleDay(int d) {
    final days = {...widget.value.weekdays};
    days.contains(d) ? days.remove(d) : days.add(d);
    widget.onChanged(widget.value.copyWith(weekdays: days));
  }

  int _minutes(_Field f) => switch (f) {
        _Field.start => widget.value.start,
        _Field.end => widget.value.end,
        _Field.breakStart => widget.value.breakStart,
        _Field.breakEnd => widget.value.breakEnd,
      };

  void _set(_Field f, int minutes) => widget.onChanged(switch (f) {
        _Field.start => widget.value.copyWith(start: minutes),
        _Field.end => widget.value.copyWith(end: minutes),
        _Field.breakStart => widget.value.copyWith(breakStart: minutes),
        _Field.breakEnd => widget.value.copyWith(breakEnd: minutes),
      });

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

    final breakError = _breakError(widget);

    Widget timeField(_Field f, String block, String caption, bool bad) {
      final minutes = _minutes(f);
      final active = _open == f;
      final border = active ? t.borderFocus : bad ? t.statusError : t.borderStrong;
      return Expanded(
        child: Semantics(
          button: true,
          enabled: widget.enabled,
          // The block name tells the two «Başlama» apart.
          label: '$block, ${caption.toLowerCase()} ${WorkHours.hhmm(minutes)}',
          excludeSemantics: true,
          onTap: widget.enabled ? () => _toggleField(f) : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: widget.enabled ? () => _toggleField(f) : null,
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

    Widget pair(_Field from, _Field to, String block, bool badFrom, bool badTo) =>
        Row(children: [
          timeField(from, block, l.onb_hours_start, badFrom),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
            child: Text('–',
                style:
                    AppTextStyles.bodyMd().copyWith(color: t.textSecondary)),
          ),
          timeField(to, block, l.onb_hours_end, badTo),
        ]);

    Widget wheel(_Field f) => TimeWheel(
          key: ValueKey(f),
          minutes: _minutes(f),
          step: 15,
          onChanged: (m) => _set(f, m),
        );

    final open = widget.enabled ? _open : null;
    final hoursWheel =
        open == _Field.start || open == _Field.end ? open : null;
    final breakWheel =
        open == _Field.breakStart || open == _Field.breakEnd ? open : null;
    final outside = breakError == BreakError.outside;

    Widget breakBlock = Column(children: [
      MergeSemantics(
        child: InkWell(
          onTap: widget.enabled ? _toggleBreak : null,
          child: ConstrainedBox(
            constraints:
                const BoxConstraints(minHeight: AppSize.touchTargetMin),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: t.bgAccentSubtle,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(LucideIcons.coffee,
                    size: AppSize.iconMd, color: t.textAccent),
              ),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                  child: Text(l.wh_common_break,
                      style: AppTextStyles.labelLg()
                          .copyWith(color: t.textPrimary))),
              Switch(
                value: v.breakOn,
                onChanged: widget.enabled ? (_) => _toggleBreak() : null,
                activeThumbColor: t.textOnAccent,
                activeTrackColor: t.accentFill,
                inactiveThumbColor: t.textOnAccent,
                inactiveTrackColor: t.borderStrong,
              ),
            ]),
          ),
        ),
      ),
      if (v.breakOn) ...[
        const SizedBox(height: AppSpace.s2),
        pair(
          _Field.breakStart,
          _Field.breakEnd,
          l.wh_common_break,
          outside && v.start >= v.breakStart,
          breakError == BreakError.order || (outside && v.breakEnd >= v.end),
        ),
        if (breakError == null)
          Padding(
            padding: const EdgeInsets.only(top: AppSpace.s1_5),
            child: SizedBox(
              width: double.infinity,
              child: Text(l.onb_break_hint,
                  style: AppTextStyles.caption()
                      .copyWith(color: t.textSecondary)),
            ),
          )
        else
          error(outside ? l.wh_break_outside : l.err_break_order),
        if (breakWheel != null) wheel(breakWheel),
      ],
    ]);
    if (_resize != Duration.zero) {
      breakBlock = AnimatedSize(
          duration: _resize,
          alignment: Alignment.topCenter,
          child: breakBlock);
    }

    Widget dayChip(int d) => _DayChip(
          label: short[d - 1],
          semanticLabel: full[d - 1],
          selected: v.weekdays.contains(d),
          onTap: widget.enabled ? () => _toggleDay(d) : null,
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, l.onb_days_label), style: label),
        const SizedBox(height: AppSpace.s2),
        // Narrower than seven chips (320 pt): a second line, never smaller.
        LayoutBuilder(builder: (_, box) {
          final chips = [for (var d = 1; d <= 7; d++) dayChip(d)];
          return box.maxWidth < 7 * AppSize.touchTargetMin
              ? Wrap(
                  spacing: AppSpace.s1_5,
                  runSpacing: AppSpace.s1_5,
                  children: chips)
              : Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: chips);
        }),
        if (v.weekdays.isEmpty) error(l.err_no_days),
        const SizedBox(height: AppSpace.s5),
        Text(upperFor(context, l.onb_hours_label), style: label),
        const SizedBox(height: AppSpace.s2),
        pair(_Field.start, _Field.end, l.onb_hours_label, false,
            !v.orderValid),
        if (!v.orderValid) error(l.err_hours_order),
        if (hoursWheel != null)
          Padding(
            key: _hoursWheelKey,
            padding: const EdgeInsets.only(bottom: AppSpace.s3),
            child: wheel(hoursWheel),
          ),
        SizedBox(height: hoursWheel == null ? AppSpace.s5 : AppSpace.s2),
        // The bottom padding (here and at the wheel) is the 12 pt kept above
        // the bar when scrolled to.
        Padding(
          key: _cardKey,
          padding: const EdgeInsets.only(bottom: AppSpace.s3),
          child: Material(
            color: t.bgSurface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: BorderSide(color: t.borderDefault),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(AppSpace.s4, AppSpace.s2,
                  AppSpace.s4, v.breakOn ? AppSpace.s3 : AppSpace.s2),
              child: breakBlock,
            ),
          ),
        ),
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
      // Not `toggled`: that is a switch, and the state must be «selected».
      enabled: onTap != null,
      selected: selected,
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
