import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/presentation/widgets/appointment_status.dart';
import 'package:sheasy/features/calendar/presentation/widgets/contact_actions.dart';
import 'package:sheasy/features/calendar/presentation/widgets/online_badge.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A calendar/home appointment card. Tapping the body opens the detail sheet;
/// the quick actions (UI-32) sit in the badges row and do not open it.
class AppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final VoidCallback onTap;

  /// A new online booking (BOOK-04): «Yeni» instead of «Online».
  final bool isNew;

  const AppointmentCard({
    super.key,
    required this.appointment,
    required this.onTap,
    this.isNew = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visual =
        AppointmentStatusVisual.of(context, appointment.status, l10n);
    final name = appointment.clientName;
    final hasPhone =
        appointment.clientPhone != null && appointment.clientPhone!.isNotEmpty;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border:
            context.isDark ? null : Border.all(color: context.surfaceBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 12,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: visual.color),
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // First in the card, so it is read before the rest.
                      Semantics(
                        label: isNew ? l10n.home_new_online_title('1') : null,
                        child: ExcludeSemantics(
                          excluding: name == null, // «?» says nothing
                          child: _Avatar(initials: appointment.initials),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _TitleRow(
                              name: name ?? l10n.client_deleted,
                              deleted: name == null,
                              price: formatMoney(appointment.priceAmount),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Text(
                                appointment.serviceName,
                                style: AppTextStyles.appointmentService()
                                    .copyWith(color: context.textSecondary),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: _Badges(
                                    time: appointment.timeLabel,
                                    duration: formatDuration(
                                        l10n, appointment.durationMinutes),
                                    visual: visual,
                                    isOnline: appointment.isOnline,
                                    isNew: isNew,
                                  ),
                                ),
                                if (hasPhone) ...[
                                  const SizedBox(width: AppSpace.s1_5),
                                  ContactActions(appointment: appointment),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  final String initials;
  const _Avatar({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 44,
      height: 44,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.tokens.bgSurfaceRaised,
        border: Border.all(color: context.surfaceBorder),
      ),
      child: Text(
        initials,
        style: AppTextStyles.statValue()
            .copyWith(color: context.tokens.textPrimary),
      ),
    );
  }
}

class _TitleRow extends StatelessWidget {
  final String name;
  final bool deleted;
  final String price;

  const _TitleRow(
      {required this.name, required this.deleted, required this.price});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTextStyles.appointmentName().copyWith(
                color: deleted ? context.textSecondary : context.textPrimary),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          price,
          style:
              AppTextStyles.priceLabel().copyWith(color: context.textPrimary),
        ),
      ],
    );
  }
}

class _Badges extends StatelessWidget {
  final String time;
  final String duration;
  final AppointmentStatusVisual visual;
  final bool isOnline;
  final bool isNew;

  const _Badges({
    required this.time,
    required this.duration,
    required this.visual,
    required this.isOnline,
    required this.isNew,
  });

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Pill(
          bg: t.statusInfoSubtle,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.clock, size: 10, color: t.textAccent),
              const SizedBox(width: 4),
              Text(
                time,
                style: AppTextStyles.pillBadge()
                    .copyWith(color: t.textAccent),
              ),
            ],
          ),
        ),
        _Pill(
          bg: t.bgSurfaceRaised,
          child: Text(
            duration,
            style: AppTextStyles.pillBadgeRegular()
                .copyWith(color: t.textPrimary),
          ),
        ),
        _Pill(
          bg: visual.bg,
          child: Text(
            visual.label,
            style: AppTextStyles.pillBadge().copyWith(color: visual.color),
          ),
        ),
        if (isOnline)
          ExcludeSemantics(
              excluding: isNew, // already read at the start
              child: OnlineBadge(isNew: isNew)),
      ],
    );
  }
}

class _Pill extends StatelessWidget {
  final Color bg;
  final Widget child;

  const _Pill({required this.bg, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      // Only a pill wider than the badges area shrinks (narrow screen with
      // large text, next to the quick actions); its text stays about the
      // default size. shortcut: no relayout of the actions under the badges;
      // needs IntrinsicHeight replaced, do it if users report small text.
      child: FittedBox(fit: BoxFit.scaleDown, child: child),
    );
  }
}
