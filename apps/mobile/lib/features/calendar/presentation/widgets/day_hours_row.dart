import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «İş saatları» of the selected day (FB-10 rule 35): the hours that apply on
/// the date, or «Bütün gün bağlı».
class DayHoursRow extends StatelessWidget {
  const DayHoursRow({super.key, required this.schedule});

  final DateSchedule schedule;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final day = schedule.state;
    final custom = day.isWorking && schedule.special != null;
    return MergeSemantics(
      child: Container(
        constraints: const BoxConstraints(minHeight: 52),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4, vertical: AppSpace.s2),
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: custom ? t.statusWarning : t.borderDefault),
        ),
        child: Row(children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: custom ? t.statusWarningSubtle : t.bgAccentSubtle,
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            child: Icon(LucideIcons.clock,
                size: AppSize.iconMd,
                color: custom ? t.statusWarning : t.textAccent),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(day.isWorking ? dayHoursText(l, day) : l.special_list_closed,
                  style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              Text(custom ? l.special_custom_hours : l.wh_hours_label,
                  style:
                      AppTextStyles.caption().copyWith(color: t.textSecondary)),
            ]),
          ),
        ]),
      ),
    );
  }
}
