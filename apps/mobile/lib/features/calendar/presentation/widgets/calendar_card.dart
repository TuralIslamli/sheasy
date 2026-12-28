import 'package:flutter/material.dart';
import 'package:sheasy/features/calendar/presentation/widgets/day_cell.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/calendar/presentation/widgets/month_grid.dart';
import 'package:sheasy/features/calendar/presentation/widgets/week_strip.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// The calendar surface: month label, weekday header, an animated
/// week-strip ↔ month-grid body, and the expand/collapse toggle.
class CalendarCard extends StatelessWidget {
  final bool isMonthView;
  final DateTime selectedDay;
  final DateTime today;
  final DateTime visibleMonth;
  final Map<DateTime, int> dotCounts;

  /// New online bookings by day (BOOK-04).
  final Map<DateTime, int> newCounts;

  /// Dates inside a day off (UI-31); null = none.
  final bool Function(DateTime day)? isDayOff;

  /// Dates with special hours (FB-10); null = none.
  final bool Function(DateTime day)? isSpecial;

  /// Dates that could not be loaded; null = none.
  final bool Function(DateTime day)? isFailed;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onToggleView;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;

  const CalendarCard({
    super.key,
    required this.isMonthView,
    required this.selectedDay,
    required this.today,
    required this.visibleMonth,
    required this.dotCounts,
    this.newCounts = const {},
    required this.onSelectDay,
    required this.onToggleView,
    required this.onPrevMonth,
    required this.onNextMonth,
    this.isDayOff,
    this.isSpecial,
    this.isFailed,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CalendarLabels(l10n);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border:
            context.isDark ? null : Border.all(color: context.surfaceBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Header(
            isMonthView: isMonthView,
            label: labels.monthYear(isMonthView ? visibleMonth : selectedDay),
            onPrevMonth: onPrevMonth,
            onNextMonth: onNextMonth,
          ),
          const SizedBox(height: 12),
          _WeekdayRow(labels: labels.weekdaysShort),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 260),
            sizeCurve: Curves.easeOut,
            firstCurve: Curves.easeOut,
            secondCurve: Curves.easeOut,
            crossFadeState: isMonthView
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            // Inside: the fade clips, and the number with its ring stands above
            // the row, the shadow of the selected day below it.
            firstChild: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
              child: WeekStrip(
                selectedDay: selectedDay,
                today: today,
                dotCounts: dotCounts,
                newCounts: newCounts,
                onSelect: onSelectDay,
                isDayOff: isDayOff,
                isSpecial: isSpecial,
                isFailed: isFailed,
              ),
            ),
            secondChild: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppSpace.s2),
              child: Column(children: [
                MonthGrid(
                  visibleMonth: visibleMonth,
                  selectedDay: selectedDay,
                  today: today,
                  dotCounts: dotCounts,
                  newCounts: newCounts,
                  onSelect: onSelectDay,
                  isDayOff: isDayOff,
                  isSpecial: isSpecial,
                  isFailed: isFailed,
                ),
                if (isDayOff != null) const _MonthLegend(),
              ]),
            ),
          ),
          const SizedBox(height: AppSpace.s1),
          _ToggleButton(isMonthView: isMonthView, onTap: onToggleView),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final bool isMonthView;
  final String label;
  final VoidCallback onPrevMonth;
  final VoidCallback onNextMonth;

  const _Header({
    required this.isMonthView,
    required this.label,
    required this.onPrevMonth,
    required this.onNextMonth,
  });

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label,
      style: AppTextStyles.calendarMonth().copyWith(color: context.textPrimary),
    );

    if (!isMonthView) {
      return SizedBox(width: double.infinity, child: text);
    }

    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        _ArrowButton(
            icon: LucideIcons.chevronLeft,
            label: l10n.a11y_prev_month,
            onTap: onPrevMonth),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2),
            child: FittedBox(fit: BoxFit.scaleDown, child: text),
          ),
        ),
        _ArrowButton(
            icon: LucideIcons.chevronRight,
            label: l10n.a11y_next_month,
            onTap: onNextMonth),
      ],
    );
  }
}

class _ArrowButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ArrowButton(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 18, color: context.textSecondary),
        ),
      ),
    );
  }
}

class _WeekdayRow extends StatelessWidget {
  final List<String> labels;
  const _WeekdayRow({required this.labels});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Row(
      children: List.generate(7, (i) {
        return Expanded(
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                labels[i],
                textScaler: MediaQuery.textScalerOf(context)
                    .clamp(maxScaleFactor: 1.5),
                style: AppTextStyles.calendarWeekday().copyWith(
                  color: i >= 5 ? t.statusError : t.textSecondary,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _ToggleButton extends StatelessWidget {
  final bool isMonthView;
  final VoidCallback onTap;

  const _ToggleButton({required this.isMonthView, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isMonthView ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 13,
              color: context.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              isMonthView ? l10n.cal_collapse : l10n.cal_show_month,
              style: AppTextStyles.calendarToggle()
                  .copyWith(color: context.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

/// Month view legend: hatched dot + «İstirahət günləri» (M-schedule), amber
/// dot + «Xüsusi saatlar» (FB-10), the number of new bookings (BOOK-04).
class _MonthLegend extends StatelessWidget {
  const _MonthLegend();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l = AppLocalizations.of(context);
    Widget entry(Widget mark, String text) =>
        Row(mainAxisSize: MainAxisSize.min, children: [
          mark,
          const SizedBox(width: 6),
          Flexible(
            child: Text(text,
                style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
          ),
        ]);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: AppSpace.s4,
        runSpacing: AppSpace.s1,
        children: [
          entry(
              CustomPaint(
                  size: const Size.square(14),
                  painter: DayOffHatchPainter(t.borderStrong)),
              l.days_off_title),
          entry(
              Container(
                width: 5,
                height: 5,
                decoration: BoxDecoration(
                    color: t.statusWarning, shape: BoxShape.circle),
              ),
              l.special_legend),
          entry(const ExcludeSemantics(child: NewBookingsMark(count: 1)),
              l.home_new_online_title('1')),
        ],
      ),
    );
  }
}
