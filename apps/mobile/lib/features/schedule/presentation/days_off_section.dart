import 'dart:async';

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
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/presentation/day_off_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/schedule/presentation/row_reveal.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/special_day_editor.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Xüsusi günlər» on «İş qrafiki»: current and future days off (UI-31) and
/// special days (FB-10) in one list, sorted by the first date.
class DaysOffSection extends ConsumerStatefulWidget {
  const DaysOffSection({super.key});

  @override
  ConsumerState<DaysOffSection> createState() => _DaysOffSectionState();
}

class _DaysOffSectionState extends ConsumerState<DaysOffSection> {
  /// First date of the row saved last; [_savedKey] is on that row.
  DateTime? _saved;
  final _savedKey = GlobalKey();

  Future<void> _edit([DayOff? d]) async {
    final scrolls = RowReveal.of(context).scrolls;
    // Past midnight on an open screen: the editor starts from the new date.
    ref.invalidate(bakuTodayProvider);
    final saved = await showDayOffEditorSheet(context, existing: d);
    if (!mounted) return;
    if (saved != null) unawaited(_reveal(saved.start, scrolls));
    final range = saved?.check;
    // Null also after a delete, which changes the conflicts.
    if (range == null) return ref.invalidate(scheduleConflictsProvider);
    await checkScheduleConflicts(context, ref, from: range.from, to: range.to);
  }

  Future<void> _editSpecial(DateTime date) async {
    final scrolls = RowReveal.of(context).scrolls;
    if (await showSpecialDayEditor(context, ref, date)) {
      await _reveal(date, scrolls);
    }
  }

  /// Waits for the lists, which are being read again after the save.
  Future<void> _reveal(DateTime start, int scrolls) async {
    if (!mounted) return;
    try {
      await ref.read(daysOffProvider.future);
      if (!mounted) return;
      await ref.read(specialDaysProvider.future);
    } catch (_) {
      return; // the section shows the error
    }
    if (!mounted) return;
    setState(() => _saved = start);
    await RowReveal.of(context)
        .reveal(() => _savedKey.currentContext, since: scrolls);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final daysOff = ref.watch(daysOffProvider);
    final special = ref.watch(specialDaysProvider);
    // Both or nothing: half of the list would look complete.
    final AsyncValue<Object> async =
        daysOff.hasError || !daysOff.hasValue ? daysOff : special;
    final today = ref.watch(bakuTodayProvider);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
        child: Text(l.special_days_title,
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
            onPressed: () => reloadDateExceptions(ref),
          ),
        ),
        data: (_) {
          final items = <(DateTime, Object)>[
            for (final d in daysOff.requireValue) (d.start, d),
            for (final d in special.requireValue) (d.date, d),
          ]..sort((a, b) => a.$1.compareTo(b.$1));
          final saved = items.indexWhere((x) => x.$1 == _saved);
          return Column(children: [
            if (items.isEmpty)
              StateMessage(
                icon: LucideIcons.calendar,
                title: l.special_days_empty,
                hint: l.days_off_empty_hint,
              )
            else
              _Card(children: [
                for (var i = 0; i < items.length; i++)
                  switch (items[i].$2) {
                    final SpecialDay d => SpecialDayListItem(
                        key: i == saved ? _savedKey : null,
                        day: d,
                        last: i == items.length - 1,
                        onTap: () => _editSpecial(d.date),
                      ),
                    final d => DayOffListItem(
                        key: i == saved ? _savedKey : null,
                        dayOff: d as DayOff,
                        ongoing: d.isOngoing(today),
                        last: i == items.length - 1,
                        onTap: () => _edit(d),
                      ),
                  },
              ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                  AppSpace.s1, AppSpace.s2, AppSpace.s1, 0),
              child: Text(l.special_hint_calendar,
                  style:
                      AppTextStyles.caption().copyWith(color: t.textSecondary)),
            ),
            const SizedBox(height: AppSpace.s3),
            SecondaryButton(
              label: l.days_off_add,
              icon: LucideIcons.plus,
              onPressed: _edit,
            ),
          ]);
        },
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

/// One day off: «31 dekabr» · «Bütün gün bağlı» or «20 dekabr – 5 yanvar» ·
/// «Məzuniyyət · bütün gün bağlı», «Davam edir».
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
    return _ExceptionRow(
      icon: LucideIcons.calendarX,
      iconColor: t.textAccent,
      plateColor: t.bgAccentSubtle,
      title: dayOffRangeText(CalendarLabels(l), dayOff.start, dayOff.end),
      subtitle: dayOff.label == null
          ? l.special_list_closed
          : '${dayOff.label} · ${l.special_list_closed.toLowerCase()}',
      pill: ongoing ? l.days_off_ongoing : null,
      last: last,
      onTap: onTap,
    );
  }
}

/// One special day (FB-10): «24 dekabr, cümə axşamı» · «Xüsusi saatlar · …».
class SpecialDayListItem extends StatelessWidget {
  const SpecialDayListItem({
    super.key,
    required this.day,
    this.last = false,
    this.onTap,
  });

  final SpecialDay day;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return _ExceptionRow(
      icon: LucideIcons.clock,
      iconColor: t.statusWarning,
      plateColor: t.statusWarningSubtle,
      title: CalendarLabels(l).fullDate(day.date),
      subtitle: l.special_list_hours(
          day.hours.start.toHHmm(), day.hours.end.toHHmm()),
      last: last,
      onTap: onTap,
    );
  }
}

class _ExceptionRow extends StatelessWidget {
  const _ExceptionRow({
    required this.icon,
    required this.iconColor,
    required this.plateColor,
    required this.title,
    required this.subtitle,
    this.pill,
    required this.last,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color plateColor;
  final String title;
  final String subtitle;
  final String? pill;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Semantics(
      button: true,
      label: '${[title, subtitle, if (pill != null) pill].join(', ')}. ${l.a11y_edit_day}',
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            border:
                last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: plateColor,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, size: AppSize.iconMd, color: iconColor),
            ),
            const SizedBox(width: AppSpace.s3),
            Expanded(
              child:
                  Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Wrap: the pill does not fit next to the dates in large text.
                Wrap(
                  spacing: AppSpace.s2,
                  runSpacing: AppSpace.s1,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(title,
                        style: AppTextStyles.labelLg()
                            .copyWith(color: t.textPrimary)),
                    if (pill != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: AppSpace.s2, vertical: 2),
                        decoration: BoxDecoration(
                          color: t.statusWarningSubtle,
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(pill!,
                            style: AppTextStyles.labelSm()
                                .copyWith(color: t.statusWarning)),
                      ),
                  ],
                ),
                Text(subtitle,
                    style:
                        AppTextStyles.caption().copyWith(color: t.textSecondary)),
              ]),
            ),
            const SizedBox(width: AppSpace.s1),
            Icon(LucideIcons.chevronRight,
                size: AppSize.iconMd, color: t.textSecondary),
          ]),
        ),
      ),
    );
  }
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
