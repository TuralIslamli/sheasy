import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/segment_label.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';
import 'package:sheasy/l10n/app_localizations.dart';

export 'package:sheasy/features/calendar/domain/appointments_providers.dart'
    show CalendarFilter;

/// Segmented status filter: Hamısı | Tamamlandı | Gözlənilir.
class StatusTabs extends StatelessWidget {
  final CalendarFilter current;
  final ValueChanged<CalendarFilter> onChanged;

  const StatusTabs({
    super.key,
    required this.current,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final items = <(CalendarFilter, String)>[
      (CalendarFilter.all, l10n.cal_filter_all),
      (CalendarFilter.completed, l10n.cal_status_completed),
      (CalendarFilter.scheduled, l10n.cal_status_scheduled),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: context.buttonBg,
        borderRadius: BorderRadius.circular(12),
        border: context.isDark ? null : Border.all(color: context.surfaceBorder),
      ),
      child: Row(
        children: [
          for (final (filter, label) in items)
            Expanded(
              child: _Segment(
                label: label,
                labels: [for (final (_, label) in items) label],
                selected: filter == current,
                onTap: () => onChanged(filter),
              ),
            ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final List<String> labels;
  final bool selected;
  final VoidCallback onTap;

  const _Segment({
    required this.label,
    required this.labels,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      excludeSemantics: true,
      label: label,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s1, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.calendarSelectedBg : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          alignment: Alignment.center,
          child: SegmentLabel(
            label,
            labels: labels,
            style: AppTextStyles.tabLabel().copyWith(
              color: selected ? AppColors.white : context.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}
