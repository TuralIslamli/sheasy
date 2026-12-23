import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/core/widgets/state_message.dart';
import 'package:sheasy/features/online_booking/domain/online_booking_providers.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/common_break_sheet.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';
import 'package:sheasy/features/schedule/presentation/row_reveal.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/working_day_row.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Settings → «İş qrafiki» (UI-24, variant B, D-50).
/// Conflicts banner, «Həftəlik iş saatları» and «Xüsusi günlər»
/// (UI-31, FB-10).
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final async = ref.watch(workingHoursProvider);
    onBackOnline(ref, () {
      // Failed and not already loading: the Calendar tab shares [daysOffProvider].
      bool failed(ProviderBase<AsyncValue<Object?>> p) {
        if (!ref.exists(p)) return false;
        final v = ref.read(p);
        return v.hasError && !v.isLoading;
      }

      if (failed(workingHoursProvider)) ref.invalidate(workingHoursProvider);
      if (failed(daysOffProvider)) ref.invalidate(daysOffProvider);
      if (failed(specialDaysProvider)) ref.invalidate(specialDaysProvider);
      if (failed(scheduleConflictsProvider)) {
        ref.invalidate(scheduleConflictsProvider);
      }
    });

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _AppBar(title: l.schedule_title, t: t),
            Expanded(
              child: async.when(
                // A retry shows loading, not the error with its button.
                skipLoadingOnRefresh: !async.hasError,
                loading: () => _LoadingSkeleton(t: t, l: l),
                error: (e, _) => _ErrorView(
                  message: e is ApiError
                      ? apiErrorText(l, e.messageKey)
                      : l.error_generic,
                  t: t,
                  l: l,
                  onRetry: () => ref.invalidate(workingHoursProvider),
                ),
                data: (week) => _WeekView(week: week, t: t, l: l),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AppBar extends StatelessWidget {
  const _AppBar({required this.title, required this.t});

  final String title;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 56,
      child: Row(children: [
        const SizedBox(width: AppSpace.s2),
        IconButton(
          tooltip: AppLocalizations.of(context).a11y_back,
          icon: Icon(LucideIcons.chevronLeft, color: t.textPrimary),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Text(title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyles.titleLg().copyWith(color: t.textPrimary)),
        ),
      ]),
    );
  }
}

class _WeekView extends ConsumerWidget {
  const _WeekView({
    required this.week,
    required this.t,
    required this.l,
  });

  final WeekState week;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Hidden while first loading; a failed check says so (TECH-89 rule 15).
    final check = ref.watch(scheduleConflictsProvider);
    final conflicts = check.valueOrNull;
    return RowReveal(
      child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.screenX, AppSpace.s2, AppSpace.screenX, 112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (check.hasError) ...[
            StaleNotice(
              text: l.conflicts_check_failed,
              onRetry: check.isLoading
                  ? null
                  : () => ref.invalidate(scheduleConflictsProvider),
            ),
            const SizedBox(height: AppSpace.s5),
          ] else if (conflicts != null && conflicts.total > 0) ...[
            ConflictsBanner(
              count: conflicts.total,
              onTap: () async {
                await showScheduleConflictsSheet(context, initial: conflicts);
                if (context.mounted) ref.invalidate(scheduleConflictsProvider);
              },
            ),
            const SizedBox(height: AppSpace.s5),
          ],
          _SectionHeader(title: l.wh_title, t: t),
          const SizedBox(height: AppSpace.s3),
          _WeekCard(week: week, t: t, l: l),
          const SizedBox(height: AppSpace.s3),
          _CommonBreakRow(week: week, t: t, l: l),
          const SizedBox(height: AppSpace.s3),
          _InfoLine(text: l.wh_no_effect, t: t),
          const SizedBox(height: AppSpace.s6),
          const DaysOffSection(),
        ],
      ),
    ));
  }
}

class _WeekCard extends ConsumerWidget {
  const _WeekCard({required this.week, required this.t, required this.l});

  final WeekState week;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
        boxShadow: [
          BoxShadow(
            color: t.bgScreen.withValues(alpha: 0.08),
            blurRadius: 6,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        children: [
          for (var i = 0; i < 7; i++)
            // The row's own context: [RowReveal] scrolls to it.
            Builder(
              builder: (context) => WorkingDayRow(
                weekdayIndex: i,
                day: week[i],
                isLast: i == 6,
                onTap: () => _openEditor(context, ref, i),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _openEditor(
      BuildContext context, WidgetRef ref, int dayIndex) async {
    final currentWeek = ref.read(workingHoursProvider).valueOrNull ?? week;
    final list = RowReveal.of(context);
    final scrolls = list.scrolls;

    final saved = await showDayEditorSheet(
      context,
      weekdayIndex: dayIndex,
      initial: currentWeek[dayIndex],
      onSave: (updated, copyTo) {
        final newWeek = [...currentWeek]..[dayIndex] = updated;
        return _saveWeek(
            context, ref, copyDay(newWeek, dayIndex, copyTo));
      },
    );
    if (saved == null || !context.mounted) return;
    unawaited(list.reveal(() => context, since: scrolls));
    await checkScheduleConflicts(context, ref);
  }
}

/// One `PUT` with all 7 days, then the toast. Throws on failure (the sheet
/// shows `error_generic`).
Future<void> _saveWeek(
    BuildContext context, WidgetRef ref, WeekState week) async {
  await ref.read(workingHoursProvider.notifier).save(week);
  if (context.mounted) {
    reloadReadiness(ref);
    showMessage(
        ScaffoldMessenger.of(context), AppLocalizations.of(context).saved);
  }
}

/// FB-04 row «Ümumi fasilə»: the value is derived from the week (rule 2).
class _CommonBreakRow extends ConsumerWidget {
  const _CommonBreakRow({required this.week, required this.t, required this.l});

  final WeekState week;
  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final hasDays = week.any((d) => d.isWorking);
    final c = commonBreak(week);
    final sub = !hasDays
        ? l.wh_common_break_no_days
        : c == null
            ? l.wh_common_break_none
            : l.wh_common_break_days(
                c.start.toHHmm(), c.end.toHHmm(), daysWith(week, c).length);

    return Opacity(
      opacity: hasDays ? 1 : 0.5,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: t.borderDefault),
        ),
        child: Semantics(
          button: true,
          enabled: hasDays,
          label: '${l.wh_common_break}: $sub${hasDays ? '. ${l.a11y_edit_day}' : ''}',
          excludeSemantics: true,
          onTap: hasDays ? () => _open(context, ref) : null,
          child: InkWell(
            onTap: hasDays ? () => _open(context, ref) : null,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s4, vertical: AppSpace.s3),
              child: Row(children: [
                Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: t.bgAccentSubtle,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(LucideIcons.coffee,
                      size: AppSize.iconMd, color: t.textAccent),
                ),
                const SizedBox(width: AppSpace.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(l.wh_common_break,
                          style: AppTextStyles.labelLg()
                              .copyWith(color: t.textPrimary)),
                      Text(sub,
                          style: AppTextStyles.labelSm()
                              .copyWith(color: t.textSecondary)),
                    ],
                  ),
                ),
                Icon(LucideIcons.chevronRight,
                    size: AppSize.iconMd, color: t.textSecondary),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final current = ref.read(workingHoursProvider).valueOrNull ?? week;
    final list = RowReveal.of(context);
    final scrolls = list.scrolls;
    final saved = await showCommonBreakSheet(
      context,
      week: current,
      onSave: (w) => _saveWeek(context, ref, w),
    );
    if (saved != true || !context.mounted) return;
    unawaited(list.reveal(() => context, since: scrolls));
    await checkScheduleConflicts(context, ref);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.t});

  final String title;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s1),
      child: Text(title,
          style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
    );
  }
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.text, required this.t});

  final String text;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Row(children: [
      const SizedBox(width: AppSpace.s1),
      Icon(LucideIcons.info, size: 16, color: t.textSecondary),
      const SizedBox(width: AppSpace.s1_5),
      Expanded(
        child: Text(text,
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
      ),
    ]);
  }
}

class _LoadingSkeleton extends StatelessWidget {
  const _LoadingSkeleton({required this.t, required this.l});

  final AppTokens t;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: l.a11y_loading,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
            AppSpace.screenX, AppSpace.s2, AppSpace.screenX, 112),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SectionHeader(title: l.wh_title, t: t),
            const SizedBox(height: AppSpace.s3),
            Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: t.bgSurface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: t.borderDefault),
              ),
              child: Column(
                children: [
                  for (var i = 0; i < 7; i++)
                    Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(
                          horizontal: AppSpace.s4, vertical: AppSpace.s3),
                      decoration: BoxDecoration(
                        border: i < 6
                            ? Border(
                                bottom: BorderSide(color: t.borderDefault))
                            : null,
                      ),
                      child: Row(children: [
                        _Bone(w: 100, h: 14, t: t),
                        const Spacer(),
                        _Bone(w: 70, h: 14, t: t),
                      ]),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Bone extends StatelessWidget {
  const _Bone({required this.w, required this.h, required this.t});

  final double w;
  final double h;
  final AppTokens t;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: t.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.t,
    required this.l,
    required this.onRetry,
    required this.message,
  });

  final String message;
  final AppTokens t;
  final AppLocalizations l;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: t.statusErrorSubtle,
              ),
              child: Icon(LucideIcons.wifiOff, size: 28, color: t.statusError),
            ),
            const SizedBox(height: AppSpace.s4),
            Text(message,
                textAlign: TextAlign.center,
                style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
            const SizedBox(height: AppSpace.s5),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: t.bgSurfaceRaised,
                foregroundColor: t.textPrimary,
                minimumSize: const Size(0, AppSize.touchTargetMin),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.md)),
              ),
              onPressed: onRetry,
              icon: const Icon(LucideIcons.refreshCw, size: AppSize.iconMd),
              label: Text(l.retry, style: AppTextStyles.labelLg()),
            ),
          ],
        ),
      ),
    );
  }
}
