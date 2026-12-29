import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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

  /// The empty space under the last row and the legend.
  static const _below = AppSpace.s2;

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
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            child: Column(children: [
              _WeekdayRow(labels: labels.weekdaysShort),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 260),
                sizeCurve: Curves.easeOut,
                firstCurve: Curves.easeOut,
                secondCurve: Curves.easeOut,
                crossFadeState: isMonthView
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                // 8 inside above and below: the fade clips, and the number with
                // its ring stands above the row, the shadow of the selected day
                // below it. The 8 above are part of the days.
                firstChild: Padding(
                  padding: const EdgeInsets.only(bottom: _below),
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
                  padding: const EdgeInsets.only(bottom: _below),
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
              _ReachesUp(
                by: _below,
                child:
                    _ToggleButton(isMonthView: isMonthView, onTap: onToggleView),
              ),
            ]),
          ),
        ],
      ),
    );
  }
}

/// The month with its arrows and the empty space around: 16 to the edges of the
/// card, 12 to the weekdays. In it the zones of the arrows grow (TECH-164).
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
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(
            AppSpace.s4, AppSpace.s4, AppSpace.s4, AppSpace.s3),
        child: text,
      );
    }

    final l10n = AppLocalizations.of(context);
    return Row(
      children: [
        _ArrowButton(
            icon: LucideIcons.chevronLeft,
            padding: const EdgeInsets.fromLTRB(20, 20, 12, 16),
            label: l10n.a11y_prev_month,
            onTap: onPrevMonth),
        Expanded(
          child: Padding(
            padding:
                const EdgeInsets.only(top: AppSpace.s4, bottom: AppSpace.s3),
            child: FittedBox(fit: BoxFit.scaleDown, child: text),
          ),
        ),
        _ArrowButton(
            icon: LucideIcons.chevronRight,
            padding: const EdgeInsets.fromLTRB(12, 20, 20, 16),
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

  /// From the icon to the edges of the zone, 50 × 54 in all.
  final EdgeInsets padding;

  const _ArrowButton(
      {required this.icon,
      required this.label,
      required this.padding,
      required this.onTap});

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
          padding: padding,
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

/// Reaches [by] over what stands above it in the column, and is hit there first:
/// the empty space in the clipped calendar is a part of the toggle (TECH-164).
class _ReachesUp extends SingleChildRenderObjectWidget {
  const _ReachesUp({required this.by, required super.child});

  final double by;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderReachesUp(by);

  @override
  void updateRenderObject(BuildContext context, _RenderReachesUp renderObject) =>
      renderObject.by = by;
}

class _RenderReachesUp extends RenderShiftedBox {
  _RenderReachesUp(this._by) : super(null);

  double _by;
  set by(double value) {
    if (value == _by) return;
    _by = value;
    markNeedsLayout();
  }

  @override
  void performLayout() {
    child!.layout(constraints, parentUsesSize: true);
    (child!.parentData! as BoxParentData).offset = Offset(0, -_by);
    size = constraints
        .constrain(Size(child!.size.width, child!.size.height - _by));
  }

  // Also outside its own box; the child knows its own bounds.
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      hitTestChildren(result, position: position);
}

/// The label and the empty space from the last row (or the legend) to the edge
/// of the card, 8 + 4 above it and 16 below; at least 44 high (TECH-164).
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
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.only(top: AppSpace.s3, bottom: AppSpace.s4),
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
