import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';

/// A single day in the week strip / month grid: a 40×40 circle with the
/// day number and up to three "has appointments" dots underneath.
class DayCell extends StatelessWidget {
  final int dayNumber;
  final bool isSelected;
  final bool isToday;
  final bool isWeekend;
  final int dotCount;
  final VoidCallback onTap;

  const DayCell({
    super.key,
    required this.dayNumber,
    required this.isSelected,
    required this.isToday,
    required this.isWeekend,
    required this.dotCount,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final Color numberColor;
    if (isSelected) {
      numberColor = AppColors.white;
    } else if (isWeekend) {
      numberColor = AppColors.weekendText;
    } else {
      numberColor = context.textPrimary;
    }

    final dots = dotCount.clamp(0, 3);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: Container(
            width: 40,
            height: 40,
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
                Text(
                  '$dayNumber',
                  style: AppTextStyles.calendarDay().copyWith(color: numberColor),
                ),
                if (dots > 0) ...[
                  const SizedBox(height: 2),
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
    );
  }
}
