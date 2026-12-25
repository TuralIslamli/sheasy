import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Month grid for a day-off range (local dates, Asia/Baku). It only draws
/// the selection and reports taps; the tap rules (first tap = start, second =
/// end) live in the editor sheet. Dates outside [minDate]…[maxDate] are
/// disabled (UI-31: today … today + 365, or the locked start of an ongoing
/// range).
class DateRangePicker extends StatefulWidget {
  const DateRangePicker({
    super.key,
    required this.today,
    required this.start,
    required this.end,
    required this.minDate,
    required this.maxDate,
    required this.onTap,
  });

  final DateTime today;
  final DateTime start;
  final DateTime end;
  final DateTime minDate;
  final DateTime maxDate;
  /// Null while the owner is saving: the days and the arrows are unavailable.
  final ValueChanged<DateTime>? onTap;

  @override
  State<DateRangePicker> createState() => _DateRangePickerState();
}

class _DateRangePickerState extends State<DateRangePicker> {
  /// First day of the visible month.
  late DateTime _month = _clampMonth(DateTime(widget.start.year, widget.start.month));

  DateTime _clampMonth(DateTime m) {
    final lo = DateTime(widget.minDate.year, widget.minDate.month);
    final hi = DateTime(widget.maxDate.year, widget.maxDate.month);
    if (m.isBefore(lo)) return lo;
    if (m.isAfter(hi)) return hi;
    return m;
  }

  bool get _canPrev =>
      _month.isAfter(DateTime(widget.minDate.year, widget.minDate.month));
  bool get _canNext =>
      _month.isBefore(DateTime(widget.maxDate.year, widget.maxDate.month));

  void _go(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final labels = CalendarLabels(l);
    final lead = _month.weekday - 1; // Monday first
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final cells = <DateTime?>[
      for (var i = 0; i < lead; i++) null,
      for (var d = 1; d <= daysInMonth; d++)
        DateTime(_month.year, _month.month, d),
    ];
    while (cells.length % 7 != 0) {
      cells.add(null);
    }

    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        _NavButton(
          icon: LucideIcons.chevronLeft,
          label: l.a11y_prev_month,
          onTap: widget.onTap != null && _canPrev ? () => _go(-1) : null,
        ),
        Expanded(
          child: Center(
            child: Text(labels.monthYear(_month),
                style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
          ),
        ),
        _NavButton(
          icon: LucideIcons.chevronRight,
          label: l.a11y_next_month,
          onTap: widget.onTap != null && _canNext ? () => _go(1) : null,
        ),
      ]),
      Row(children: [
        for (final w in labels.weekdaysShort)
          Expanded(
            child: SizedBox(
              height: 28,
              // Large text shrinks to the cell instead of being cut.
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(w,
                    style: AppTextStyles.labelSm()
                        .copyWith(color: t.textSecondary)),
              ),
            ),
          ),
      ]),
      for (var r = 0; r < cells.length ~/ 7; r++)
        Row(children: [
          for (var c = 0; c < 7; c++)
            Expanded(child: _cell(cells[r * 7 + c], labels, t, l.cal_today)),
        ]),
    ]);
  }

  Widget _cell(DateTime? d, CalendarLabels labels, AppTokens t, String today) {
    if (d == null) return const SizedBox(height: AppSize.touchTargetMin);
    final enabled = !d.isBefore(widget.minDate) && !d.isAfter(widget.maxDate);
    final isStart = d == widget.start;
    final isEnd = d == widget.end;
    final edge = isStart || isEnd;
    final inRange = !d.isBefore(widget.start) && !d.isAfter(widget.end);
    final isToday = d == widget.today;
    final onTap = widget.onTap;
    final tap = enabled && onTap != null
        ? () {
            // A date pick closes the keyboard of the form's text field.
            FocusManager.instance.primaryFocus?.unfocus();
            onTap(d);
          }
        : null;
    return Semantics(
      button: true,
      enabled: tap != null,
      selected: inRange,
      label: isToday ? '${labels.dayMonth(d)}, $today' : labels.dayMonth(d),
      excludeSemantics: true,
      onTap: tap,
      child: InkWell(
        onTap: tap,
        child: Container(
          height: AppSize.touchTargetMin,
          color: inRange && !edge ? t.bgAccentSubtle : null,
          alignment: Alignment.center,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: edge ? t.accentFill : null,
              border: isToday && !edge
                  ? Border.all(color: t.textAccent, width: 1.5)
                  : null,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('${d.day}',
                  style: AppTextStyles.labelLg().copyWith(
                      color: edge
                          ? t.textOnAccent
                          : enabled
                              ? t.textPrimary
                              : t.textTertiary)),
            ),
          ),
        ),
      ),
    );
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return IconButton(
      tooltip: label,
      onPressed: onTap,
      icon: Icon(icon, size: AppSize.iconMd),
      color: t.textPrimary,
      disabledColor: t.textTertiary,
    );
  }
}
