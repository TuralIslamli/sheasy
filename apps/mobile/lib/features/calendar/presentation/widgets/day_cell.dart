import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A single day in the week strip / month grid: a 40×40 circle with the
/// day number and up to three "has appointments" dots underneath. Its zone is
/// the cell and the empty [above] (TECH-172).
class DayCell extends StatelessWidget {
  final DateTime day;
  final bool isSelected;
  final bool isToday;
  final bool isWeekend;
  final int dotCount;

  /// The empty space above the circle, up to the row above.
  final double above;

  /// New online bookings of the day (BOOK-04); 0 = no number.
  final int newCount;
  final VoidCallback onTap;

  /// Inside a day off (UI-31, M-schedule): stripes, the usual number. The
  /// «İstirahət» label lives in the day header, not in the cell (D-98).
  final bool isDayOff;

  /// Has special hours (FB-10): a dot at the bottom, «xüsusi saatlar» for the
  /// screen reader.
  final bool isSpecial;

  /// Could not be loaded: «Yüklənmədi» for the screen reader and, unless it is
  /// a day off, a muted number, so a cell without dots is not taken for a free
  /// day.
  final bool isFailed;

  const DayCell({
    super.key,
    required this.day,
    required this.isSelected,
    required this.isToday,
    required this.isWeekend,
    required this.dotCount,
    required this.above,
    required this.onTap,
    this.newCount = 0,
    this.isDayOff = false,
    this.isSpecial = false,
    this.isFailed = false,
  });

  int get dayNumber => day.day;

  @override
  Widget build(BuildContext context) {
    final Color numberColor;
    if (isSelected) {
      numberColor = AppColors.white;
    } else if (isDayOff) {
      // Before «not loaded»: readable over the stripes whatever the day is.
      numberColor = context.tokens.textPrimary;
    } else if (isFailed) {
      // 0.85: paler than a loaded weekend, still 4.5:1 in both themes.
      numberColor = isWeekend
          ? context.tokens.statusError.withValues(alpha: 0.85)
          : context.tokens.textSecondary;
    } else if (isWeekend) {
      numberColor = context.tokens.statusError;
    } else {
      numberColor = context.textPrimary;
    }

    final dots = dotCount.clamp(0, 3);

    final l10n = AppLocalizations.of(context);
    final label = [
      CalendarLabels(l10n).fullDate(day),
      if (isToday) l10n.cal_today,
      if (isSpecial) l10n.special_marker_a11y,
      if (isDayOff) l10n.calendar_day_off,
      if (isFailed) l10n.cal_error_title,
      if (dotCount > 0) l10n.cal_count_unit(dotCount),
      if (newCount > 0) l10n.home_new_online_day_a11y(newCount),
    ];
    final hatched = isDayOff && !isSelected;
    // Under the number a large date is lower, or they would meet.
    final scaler = MediaQuery.textScalerOf(context);
    final lowered = newCount > 0 && scaler.scale(14) > 14;
    return Semantics(
      button: true,
      selected: isSelected,
      label: label.join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
      padding: EdgeInsets.only(top: above),
      child: Stack(clipBehavior: Clip.none, children: [
      Center(
        child: CustomPaint(
          painter: hatched ? DayOffHatchPainter(context.tokens.borderStrong) : null,
          foregroundPainter: isSpecial
              ? _SpecialDotPainter(context.tokens.statusWarning,
                  ring: isSelected ? AppColors.white : null)
              : null,
          child: Container(
            width: 40,
            height: 40,
            padding: EdgeInsets.only(top: lowered ? 5 : 0),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isSelected ? AppColors.calendarSelectedBg : null,
              border: isToday && !isSelected
                  ? Border.all(color: context.accentBlue, width: 1.5)
                  : null,
              boxShadow: isSelected
                  ? const [
                      BoxShadow(
                        color: Color(0x661C398E),
                        blurRadius: 3,
                        offset: Offset(0, 4),
                      ),
                    ]
                  : null,
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$dayNumber',
                      // One size for all the days of a row, at most 22.
                      textScaler: scaler.clamp(maxScaleFactor: 22 / 14),
                      style: AppTextStyles.calendarDay()
                          .copyWith(color: numberColor),
                    ),
                  ),
                ),
                if (dots > 0) ...[
                  SizedBox(height: lowered ? 0 : 2),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(
                      dots,
                      (i) => Container(
                        width: 4,
                        height: 4,
                        margin: EdgeInsets.only(left: i == 0 ? 0 : 2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: isSelected
                              ? AppColors.white.withValues(alpha: 0.8)
                              : isDayOff
                                  ? context.tokens.textAccent
                                  : AppColors.dayDot,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      if (newCount > 0)
        Positioned(
          top: -NewBookingsMark.above,
          right: 0,
          child: NewBookingsMark(
            count: newCount,
            onSelected: isSelected,
            ring: isSelected
                ? AppColors.calendarSelectedBg
                : context.tokens.bgSurface,
          ),
        ),
      ]),
      ),
      ),
    );
  }
}

/// How many new online bookings a day has (BOOK-04): «1»…«9», «9+». Does not
/// grow with the text: larger, it would cover the date.
class NewBookingsMark extends StatelessWidget {
  const NewBookingsMark(
      {super.key, required this.count, this.onSelected = false, this.ring});

  /// How far it stands above the cell.
  static const above = 6.0;

  final int count;

  /// On the filled circle of the selected day: the colours are reversed.
  final bool onSelected;

  /// 2 pt around the mark, outside its size.
  final Color? ring;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      height: 16,
      constraints: const BoxConstraints(minWidth: 16),
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
      decoration: BoxDecoration(
        color: onSelected ? AppColors.white : t.accentFill,
        borderRadius: BorderRadius.circular(AppRadius.full),
        boxShadow: [if (ring != null) BoxShadow(color: ring!, spreadRadius: 2)],
      ),
      child: Text(
        count > 9 ? '9+' : '$count',
        textAlign: TextAlign.center,
        textScaler: TextScaler.noScaling,
        style: AppTextStyles.microStrong()
            // `brand.blue600`, the same in both themes, as `accentFill` is.
            .copyWith(color: onSelected ? t.accentFill : t.textOnAccent),
      ),
    );
  }
}

/// 5 pt dot under the appointment dots. [ring]: amber alone is not visible on
/// the fill of the selected day.
class _SpecialDotPainter extends CustomPainter {
  const _SpecialDotPainter(this.color, {this.ring});

  final Color color;
  final Color? ring;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height - 4.5);
    if (ring != null) canvas.drawCircle(center, 3.5, Paint()..color = ring!);
    canvas.drawCircle(center, 2.5, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SpecialDotPainter old) =>
      old.color != color || old.ring != ring;
}

/// 2 pt diagonal stripes (135°) clipped to a circle: the day-off marker in
/// the week strip, the month grid and the month legend (M-schedule).
class DayOffHatchPainter extends CustomPainter {
  const DayOffHatchPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(size.shortestSide / 2)));
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    for (var x = -size.height; x < size.width; x += 6) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), paint);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(DayOffHatchPainter old) => old.color != color;
}
