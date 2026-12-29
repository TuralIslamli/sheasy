import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// One row in the weekly hours card (Variant B, D-50).
/// Shows: day name, hours or «İstirahət», break summary, chevron.
/// Minimum height 56 px; tap → opens DayEditorSheet.
class WorkingDayRow extends StatelessWidget {
  const WorkingDayRow({
    super.key,
    required this.weekdayIndex,
    required this.day,
    required this.isLast,
    required this.onTap,
  });

  final int weekdayIndex;
  final DayState day;
  final bool isLast;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final fullNames = l.weekday_full_names.split(',');
    final dayName = fullNames[weekdayIndex];

    final String rightLabel;
    final String? subLabel;

    if (day.isWorking) {
      rightLabel = '${day.start.toHHmm()} – ${day.end.toHHmm()}';
      if (day.breaks.length == 1) {
        subLabel =
            '${l.wh_break} ${day.breaks[0].start.toHHmm()} – ${day.breaks[0].end.toHHmm()}';
      } else if (day.breaks.length > 1) {
        subLabel = l.wh_breaks_count(day.breaks.length);
      } else {
        subLabel = null;
      }
    } else {
      rightLabel = l.wh_day_off;
      subLabel = null;
    }

    final semanticLabel =
        '$dayName: $rightLabel${subLabel != null ? ", $subLabel" : ""}. ${l.a11y_edit_day}';

    return Semantics(
      button: true,
      enabled: true,
      label: semanticLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            border: isLast
                ? null
                : Border(bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(dayName,
                      style: AppTextStyles.labelLg()
                          .copyWith(color: t.textPrimary)),
                  if (subLabel != null)
                    Text(subLabel,
                        style: AppTextStyles.labelSm()
                            .copyWith(color: t.textSecondary)),
                ],
              ),
            ),
            const SizedBox(width: AppSpace.s3),
            Text(rightLabel,
                style: AppTextStyles.labelLg().copyWith(
                    color: day.isWorking ? t.textPrimary : t.textSecondary)),
            const SizedBox(width: AppSpace.s1),
            Icon(LucideIcons.chevronRight,
                size: AppSize.iconMd, color: t.textSecondary),
          ]),
        ),
      ),
    );
  }
}
