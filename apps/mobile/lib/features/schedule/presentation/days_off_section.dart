import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «İstirahət günləri» on «İş qrafiki»: current and future ranges, sorted by
/// start (UI-31).
class DaysOffSection extends ConsumerWidget {
  const DaysOffSection({super.key});

  Future<void> _edit(BuildContext context, WidgetRef ref, [DayOff? d]) async {
    final range = await showDayOffEditorSheet(context, existing: d);
    if (!context.mounted) return;
    // Null also after a delete, which changes the conflicts.
    if (range == null) return ref.invalidate(scheduleConflictsProvider);
    await checkScheduleConflicts(context, ref, from: range.from, to: range.to);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final async = ref.watch(daysOffProvider);
    final today = ref.watch(bakuTodayProvider);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
        child: Text(l.days_off_title,
            style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
      ),
      const SizedBox(height: AppSpace.s3),
      async.when(
        skipLoadingOnRefresh: !async.hasError,
        loading: () => Semantics(
          label: l.a11y_loading,
          child: _Card(children: [
            for (var i = 0; i < 2; i++) _SkeletonRow(last: i == 1),
          ]),
        ),
        error: (e, _) => StateMessage(
          icon: LucideIcons.wifiOff,
          error: true,
          title: e is ApiError ? apiErrorText(l, e.messageKey) : l.error_generic,
          action: SecondaryButton(
            label: l.retry,
            icon: LucideIcons.refreshCw,
            onPressed: () => ref.invalidate(daysOffProvider),
          ),
        ),
        data: (items) => Column(children: [
          if (items.isEmpty)
            StateMessage(
              icon: LucideIcons.calendar,
              title: l.days_off_empty,
              hint: l.days_off_empty_hint,
            )
          else
            _Card(children: [
              for (var i = 0; i < items.length; i++)
                _DayOffRow(
                  dayOff: items[i],
                  today: today,
                  last: i == items.length - 1,
                  onTap: () => _edit(context, ref, items[i]),
                ),
            ]),
          const SizedBox(height: AppSpace.s3),
          SecondaryButton(
            label: l.days_off_add,
            icon: LucideIcons.plus,
            onPressed: () => _edit(context, ref),
          ),
        ]),
      ),
    ]);
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
      ),
      child: Column(children: children),
    );
  }
}

/// One range: plate icon, «20 dekabr – 5 yanvar», label, «Davam edir».
class DayOffListItem extends StatelessWidget {
  const DayOffListItem({
    super.key,
    required this.dayOff,
    required this.ongoing,
    this.last = false,
    this.onTap,
  });

  final DayOff dayOff;
  final bool ongoing;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final range = dayOffRangeText(CalendarLabels(l), dayOff.start, dayOff.end);
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4, vertical: AppSpace.s2),
        decoration: BoxDecoration(
          border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration:
                BoxDecoration(shape: BoxShape.circle, color: t.bgSurfaceRaised),
            child: Icon(LucideIcons.calendar,
                size: AppSize.iconMd, color: t.textSecondary),
          ),
          const SizedBox(width: AppSpace.s3),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(range,
                  style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              if (dayOff.label != null)
                Text(dayOff.label!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
            ]),
          ),
          if (ongoing)
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 2),
              decoration: BoxDecoration(
                color: t.statusWarningSubtle,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(l.days_off_ongoing,
                  style:
                      AppTextStyles.labelSm().copyWith(color: t.statusWarning)),
            ),
        ]),
      ),
    );
  }
}

class _DayOffRow extends StatelessWidget {
  const _DayOffRow({
    required this.dayOff,
    required this.today,
    required this.last,
    required this.onTap,
  });

  final DayOff dayOff;
  final DateTime today;
  final bool last;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DayOffListItem(
        dayOff: dayOff,
        ongoing: dayOff.isOngoing(today),
        last: last,
        onTap: onTap,
      );
}

class _SkeletonRow extends StatelessWidget {
  const _SkeletonRow({required this.last});

  final bool last;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    Widget bone(double w, double h) => Container(
          width: w,
          height: h,
          decoration: BoxDecoration(
            color: t.bgSurfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        );
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
      ),
      child: Row(children: [
        bone(40, 40),
        const SizedBox(width: AppSpace.s3),
        bone(140, 14),
      ]),
    );
  }
}
