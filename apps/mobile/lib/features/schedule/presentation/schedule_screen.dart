import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/conflicts_banner.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/days_off_section.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/features/schedule/presentation/working_day_row.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Settings → «İş qrafiki» (UI-24, variant B, D-50).
/// Conflicts banner, «Həftəlik iş saatları» and «İstirahət günləri» (UI-31).
class ScheduleScreen extends ConsumerWidget {
  const ScheduleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final async = ref.watch(workingHoursProvider);

    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          children: [
            _AppBar(title: l.schedule_title, t: t),
            Expanded(
              child: async.when(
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
    // The banner is informational: while loading or after an error it is hidden.
    final conflicts = ref.watch(scheduleConflictsProvider).valueOrNull;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
          AppSpace.screenX, AppSpace.s2, AppSpace.screenX, 112),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (conflicts != null && conflicts.total > 0) ...[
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
          _InfoLine(text: l.wh_no_effect, t: t),
          const SizedBox(height: AppSpace.s6),
          const DaysOffSection(),
        ],
      ),
    );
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
            WorkingDayRow(
              weekdayIndex: i,
              day: week[i],
              isLast: i == 6,
              onTap: () => _openEditor(context, ref, i),
            ),
        ],
      ),
    );
  }

  Future<void> _openEditor(
      BuildContext context, WidgetRef ref, int dayIndex) async {
    final notifier = ref.read(workingHoursProvider.notifier);
    final currentWeek = ref.read(workingHoursProvider).valueOrNull ?? week;

    final saved = await showDayEditorSheet(
      context,
      weekdayIndex: dayIndex,
      initial: currentWeek[dayIndex],
      onSave: (updated) async {
        final newWeek = [...currentWeek]..[dayIndex] = updated;
        await notifier.save(newWeek);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(AppLocalizations.of(context).saved),
              behavior: SnackBarBehavior.floating,
              margin: const EdgeInsets.fromLTRB(
                  AppSpace.s4, 0, AppSpace.s4, 112),
            ),
          );
        }
      },
    );
    // UI-24 rule 7 / D-49: after a saved change, list the appointments that
    // no longer fit (default range). Nothing is cancelled.
    if (saved != null && context.mounted) {
      await checkScheduleConflicts(context, ref);
    }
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
