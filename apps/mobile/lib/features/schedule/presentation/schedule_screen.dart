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
class ScheduleScreen extends ConsumerStatefulWidget {
  const ScheduleScreen({super.key});

  @override
  ConsumerState<ScheduleScreen> createState() => _ScheduleScreenState();
}

/// Loads again what failed and is not loading already: the Calendar tab shares
/// [daysOffProvider].
void _reloadFailed(WidgetRef ref) {
  for (final p in <ProviderBase<AsyncValue<Object?>>>[
    workingHoursProvider,
    daysOffProvider,
    specialDaysProvider,
    scheduleConflictsProvider,
  ]) {
    if (!ref.exists(p)) continue;
    final v = ref.read(p);
    if (v.hasError && !v.isLoading) ref.invalidate(p);
  }
}

/// The hours are saved whole and may have changed on another phone: every
/// opening and every return to the app reads the week again (TECH-133).
class _ScheduleScreenState extends ConsumerState<ScheduleScreen>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Not loaded yet: the first build does it.
    if (ref.exists(workingHoursProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _readAgain());
    }
  }

  void _readAgain() {
    if (mounted && !ref.read(workingHoursProvider).isLoading) {
      ref.invalidate(workingHoursProvider);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _readAgain();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final async = ref.watch(workingHoursProvider);
    final week = watchKnownWeek(ref);
    onBackOnline(ref, () => _reloadFailed(ref));

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _AppBar(title: l.schedule_title, t: t),
            Expanded(
              child: week != null
                  ? _WeekView(week: week, t: t, l: l)
                  : switch (async) {
                      // A retry shows loading, not the error with its button.
                      AsyncError(isLoading: false, error: final e) =>
                        _ErrorView(
                          message: e is ApiError
                              ? apiErrorText(l, e.messageKey)
                              : l.error_generic,
                          t: t,
                          l: l,
                          onRetry: () => ref.invalidate(workingHoursProvider),
                        ),
                      _ => _LoadingSkeleton(t: t, l: l),
                    },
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
    final hours = ref.watch(workingHoursProvider);
    return RowReveal(
      child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.screenX, AppSpace.s2, AppSpace.screenX, 112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (hours.hasError) ...[
            StaleNotice(
                onRetry: hours.isLoading ? null : () => _reloadFailed(ref)),
            const SizedBox(height: AppSpace.s5),
          ],
          // One notice at a time; its retry repeats the check too.
          if (check.hasError && !hours.hasError) ...[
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
    final list = RowReveal.of(context);
    final scrolls = list.scrolls;

    final saved = await showDayEditorSheet(
      context,
      weekdayIndex: dayIndex,
      initial: (ref) => (watchKnownWeek(ref) ?? week)[dayIndex],
      onSave: (updated, copyTo) {
        final shown =
            (ref.read(workingHoursProvider.notifier).known ?? week)[dayIndex];
        return _saveWeek(context, ref, (week) {
          final next =
              copyDay([...week]..[dayIndex] = updated, dayIndex, copyTo);
          // Not edited: a fresher day is not put back.
          if (sameDay(updated, shown)) next[dayIndex] = week[dayIndex];
          return next;
        });
      },
    );
    if (saved == null || !context.mounted) return;
    unawaited(list.reveal(() => context, since: scrolls));
    await checkScheduleConflicts(context, ref);
  }
}

/// One `PUT` with all 7 days, then the toast. Throws on failure (the sheet
/// shows `error_generic`).
Future<void> _saveWeek(BuildContext context, WidgetRef ref,
    WeekState Function(WeekState) edit) async {
  await ref.read(workingHoursProvider.notifier).change(edit);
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
    final list = RowReveal.of(context);
    final scrolls = list.scrolls;
    final saved = await showCommonBreakSheet(
      context,
      week: (ref) => watchKnownWeek(ref) ?? week,
      onSave: (edit) => _saveWeek(context, ref, edit),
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
