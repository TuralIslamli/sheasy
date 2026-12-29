import 'dart:math' as math;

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

    // TECH-151: the touch zone is the track and 2 above and below it, never
    // under 44. The track is drawn behind the segments, so that they can reach
    // out of it.
    final border = context.isDark ? 0.0 : 1.0;
    final style = AppTextStyles.tabLabel();
    final line = MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        style.height!;
    // Segment (8 above and below the line), 4 of padding, the border.
    final track = line + 16 + 8 + 2 * border;
    final field = math.max(2.0, (AppSize.touchTargetMin - track) / 2);

    return Stack(
      children: [
        Positioned.fill(
          child: Padding(
            padding: EdgeInsets.symmetric(vertical: field),
            child: Container(
              decoration: BoxDecoration(
                color: context.buttonBg,
                borderRadius: BorderRadius.circular(12),
                border: context.isDark
                    ? null
                    : Border.all(color: context.surfaceBorder),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 4 + border),
          child: Row(
            children: [
              for (final (filter, label) in items)
                Expanded(
                  child: _Segment(
                    label: label,
                    labels: [for (final (_, label) in items) label],
                    selected: filter == current,
                    // The field, the track's padding and its border.
                    field: field + 4 + border,
                    onTap: () => onChanged(filter),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Segment extends StatelessWidget {
  final String label;
  final List<String> labels;
  final bool selected;
  final double field;
  final VoidCallback onTap;

  const _Segment({
    required this.label,
    required this.labels,
    required this.selected,
    required this.field,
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
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: field),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s1, vertical: 8),
            decoration: BoxDecoration(
              color:
                  selected ? AppColors.calendarSelectedBg : Colors.transparent,
              borderRadius: BorderRadius.circular(8),
            ),
            alignment: Alignment.center,
            child: SegmentLabel(
              label,
              labels: labels,
              style: AppTextStyles.tabLabel().copyWith(
                color: selected
                    ? AppColors.white
                    : context.isDark
                        ? context.textSecondary
                        : context.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
