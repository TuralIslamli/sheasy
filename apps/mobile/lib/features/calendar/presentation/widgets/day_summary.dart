import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// "Bu gün ●" / selected-date heading with the count + total, and the
/// "+ Qeyd" add button.
class DaySummary extends StatelessWidget {
  final DateTime selectedDay;
  final DateTime today;
  final int count;

  /// Money of the day; null hides it (tab «Gözlənilir»: nothing earned yet,
  /// «N qeyd · 0 ₼» would read as free appointments).
  final String? sumLabel;
  final VoidCallback onAddTap;

  /// The selected day is inside a day off (UI-31, D-98): pill «İstirahət»
  /// next to the date and, if appointments remain, the info banner.
  final bool isDayOff;

  const DaySummary({
    super.key,
    required this.selectedDay,
    required this.today,
    required this.count,
    this.sumLabel,
    required this.onAddTap,
    this.isDayOff = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final labels = CalendarLabels(l10n);
    final isToday = selectedDay == today;

    final summary = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Wrap: date + «İstirahət» + today pill do not fit one line on
                // narrow screens next to «+ Qeyd».
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      isToday ? l10n.cal_today : labels.dayMonth(selectedDay),
                      style: AppTextStyles.summaryTitle()
                          .copyWith(color: context.textPrimary),
                    ),
                    if (isDayOff) const _DayOffPill(),
                    if (isToday)
                      Container(
                        padding:
                            const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: AppColors.todayPillBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          '●',
                          style: AppTextStyles.pillBadge()
                              .copyWith(color: AppColors.badgeBlueText),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                _MetaLine(
                  date: labels.dayMonth(selectedDay),
                  count: count,
                  countUnit: l10n.cal_count_unit,
                  sumLabel: sumLabel,
                ),
              ],
            ),
          ),
          _AddButton(label: l10n.cal_add, onTap: onAddTap),
        ],
      ),
    );
    if (!isDayOff || count == 0) return summary;
    final t = context.tokens;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      summary,
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
        decoration: BoxDecoration(
          color: t.statusInfoSubtle,
          borderRadius: BorderRadius.circular(AppRadius.lg),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.info, size: AppSize.iconMd, color: t.textAccent),
          const SizedBox(width: 12),
          Expanded(
            child: Text(l10n.calendar_day_off_info(count),
                style: AppTextStyles.bodySm().copyWith(color: t.textPrimary)),
          ),
        ]),
      ),
    ]);
  }
}

class _DayOffPill extends StatelessWidget {
  const _DayOffPill();

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: t.statusWarningSubtle,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(LucideIcons.calendar, size: 12, color: t.statusWarning),
        const SizedBox(width: 4),
        Text(AppLocalizations.of(context).calendar_day_off,
            style: AppTextStyles.pillBadge().copyWith(color: t.statusWarning)),
      ]),
    );
  }
}

class _MetaLine extends StatelessWidget {
  final String date;
  final int count;
  final String countUnit;
  final String? sumLabel;

  const _MetaLine({
    required this.date,
    required this.count,
    required this.countUnit,
    this.sumLabel,
  });

  @override
  Widget build(BuildContext context) {
    final muted = AppTextStyles.summaryMeta().copyWith(color: context.textSecondary);
    final medium = AppTextStyles.summaryMeta().copyWith(
      color: context.textSecondary,
      fontWeight: FontWeight.w500,
    );
    final emphasis = AppTextStyles.summaryMeta().copyWith(
      color: context.textPrimary,
      fontWeight: FontWeight.w500,
    );

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$date · ', style: muted),
          TextSpan(text: '$count $countUnit', style: medium),
          if (sumLabel != null) ...[
            TextSpan(text: ' · ', style: muted),
            TextSpan(text: sumLabel, style: emphasis),
          ],
        ],
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _AddButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.calendarSelectedBg,
          borderRadius: BorderRadius.circular(999),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D1C398E),
              blurRadius: 1.5,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.plus, size: 13, color: AppColors.white),
            const SizedBox(width: 4),
            Text(
              label,
              style: AppTextStyles.smallButton().copyWith(color: AppColors.white),
            ),
          ],
        ),
      ),
    );
  }
}
