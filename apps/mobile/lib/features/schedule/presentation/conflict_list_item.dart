import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// One appointment outside the schedule (UI-31): date, time · client,
/// service, reason chip. The left part opens the appointment; «Zəng et» only
/// when [onCall] is set (the client has a phone).
class ConflictListItem extends StatelessWidget {
  const ConflictListItem({
    super.key,
    required this.conflict,
    required this.onOpen,
    this.onCall,
    this.last = false,
    this.loading = false,
  });

  final ScheduleConflict conflict;
  final VoidCallback onOpen;
  final VoidCallback? onCall;
  final bool last;

  /// The appointment is being loaded to open its card.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final c = conflict;
    final date = '${CalendarLabels(l).dayMonth(c.localDate)}, '
        '${DateFormat('EEEE', l.localeName).format(c.localDate)}';
    final time = '${formatBakuTime(c.startsAt)} – ${formatBakuTime(c.endsAt)}';
    final client = c.clientName ?? l.client_deleted;
    final dayOff = c.reason == ConflictReason.dayOff;
    final reason =
        dayOff ? l.conflict_reason_day_off : l.conflict_reason_outside;

    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpace.s3),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          // Over the free corner beside the date: the row does not grow.
          child: Stack(fit: StackFit.passthrough, children: [
            Semantics(
              button: true,
              enabled: true,
              label: '$date, $time, $client, ${c.serviceName}, $reason',
              excludeSemantics: true,
              onTap: onOpen,
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: onOpen,
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minHeight: AppSize.touchTargetMin),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(date,
                          style: AppTextStyles.labelSm()
                              .copyWith(color: t.textSecondary)),
                      const SizedBox(height: 2),
                      Text('$time · $client',
                          style: AppTextStyles.titleSm()
                              .copyWith(color: t.textPrimary)),
                      const SizedBox(height: 2),
                      Text(c.serviceName,
                          style: AppTextStyles.bodySm()
                              .copyWith(color: t.textSecondary)),
                      const SizedBox(height: AppSpace.s1),
                      _ReasonChip(label: reason, warning: dayOff),
                    ],
                  ),
                ),
              ),
            ),
          if (loading)
            Positioned(
              top: 0,
              right: 0,
              child: SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, semanticsLabel: l.a11y_loading)),
            ),
          ]),
        ),
        if (onCall != null) ...[
          const SizedBox(width: AppSpace.s2),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, AppSize.touchTargetMin),
              backgroundColor: t.bgSurfaceRaised,
              foregroundColor: t.textPrimary,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md)),
            ),
            onPressed: onCall,
            icon: const Icon(LucideIcons.phone, size: AppSize.iconSm),
            label: Text(l.client_call, style: AppTextStyles.labelLg()),
          ),
        ],
      ]),
    );
  }
}

class _ReasonChip extends StatelessWidget {
  const _ReasonChip({required this.label, required this.warning});

  final String label;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 2),
      decoration: BoxDecoration(
        color: warning ? t.statusWarningSubtle : t.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label,
          style: AppTextStyles.labelSm()
              .copyWith(color: warning ? t.statusWarning : t.textPrimary)),
    );
  }
}
