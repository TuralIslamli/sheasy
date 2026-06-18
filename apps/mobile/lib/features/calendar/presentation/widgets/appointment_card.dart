import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class _StatusVisual {
  final Color bar;
  final Color badgeBg;
  final Color badgeText;
  final String label;

  const _StatusVisual(this.bar, this.badgeBg, this.badgeText, this.label);

  factory _StatusVisual.of(AppointmentStatus status, AppLocalizations l10n) {
    switch (status) {
      case AppointmentStatus.scheduled:
        return _StatusVisual(AppColors.dayDot, AppColors.badgeBlueBg,
            AppColors.badgeBlueText, l10n.cal_status_scheduled);
      case AppointmentStatus.completed:
        return _StatusVisual(AppColors.emerald500, AppColors.callGreenBg,
            AppColors.callGreen, l10n.cal_status_completed);
      case AppointmentStatus.cancelled:
        return _StatusVisual(AppColors.red500, AppColors.statusRedBg,
            AppColors.red500, l10n.cal_status_cancelled);
      case AppointmentStatus.noShow:
        return _StatusVisual(AppColors.statusGrayBar, AppColors.statusGrayBg,
            AppColors.darkTextSecondary, l10n.cal_status_no_show);
    }
  }
}

class AppointmentCard extends StatelessWidget {
  final Appointment appointment;
  final bool isPro;
  final VoidCallback onCall;
  final VoidCallback onSms;
  final VoidCallback onMore;

  const AppointmentCard({
    super.key,
    required this.appointment,
    required this.isPro,
    required this.onCall,
    required this.onSms,
    required this.onMore,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final visual = _StatusVisual.of(appointment.status, l10n);
    final isCompleted = appointment.status == AppointmentStatus.completed;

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
            Container(width: 4, color: visual.bar),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _Avatar(initials: appointment.initials),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _TitleRow(
                            name: appointment.clientName,
                            price: '${appointment.priceAzn} ₼',
                            onMore: onMore,
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              appointment.service,
                              style: AppTextStyles.appointmentService()
                                  .copyWith(color: context.textSecondary),
                            ),
                          ),
                          const SizedBox(height: 8),
                          _Badges(
                            time: appointment.timeLabel,
                            duration: appointment.durationLabel,
                            visual: visual,
                            isCompleted: isCompleted,
                          ),
                          if (isPro) ...[
                            const SizedBox(height: 12),
                            _ActionButtons(
                              callLabel: l10n.cal_call,
                              smsLabel: l10n.cal_sms,
                              onCall: onCall,
                              onSms: onSms,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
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
        color: context.buttonBg,
        border: Border.all(color: context.surfaceBorder),
      ),
      child: Text(
        initials,
        style: AppTextStyles.statValue().copyWith(color: context.textSecondary),
      ),
    );
  }
}

class _TitleRow extends StatelessWidget {
  final String name;
  final String price;
  final VoidCallback onMore;

  const _TitleRow({
    required this.name,
    required this.price,
    required this.onMore,
  });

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
            style: AppTextStyles.appointmentName()
                .copyWith(color: context.textPrimary),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          price,
          style:
              AppTextStyles.priceLabel().copyWith(color: context.textPrimary),
        ),
        const SizedBox(width: 4),
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onMore,
          child: Icon(
            LucideIcons.ellipsisVertical,
            size: 17,
            color: context.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _Badges extends StatelessWidget {
  final String time;
  final String duration;
  final _StatusVisual visual;
  final bool isCompleted;

  const _Badges({
    required this.time,
    required this.duration,
    required this.visual,
    required this.isCompleted,
  });

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _Pill(
          bg: AppColors.badgeBlueBg,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.clock, size: 10,
                  color: AppColors.badgeBlueText),
              const SizedBox(width: 4),
              Text(
                time,
                style: AppTextStyles.pillBadge()
                    .copyWith(color: AppColors.badgeBlueText),
              ),
            ],
          ),
        ),
        _Pill(
          bg: AppColors.durationBadgeBg,
          child: Text(
            duration,
            style: AppTextStyles.pillBadgeRegular()
                .copyWith(color: context.textSecondary),
          ),
        ),
        _Pill(
          bg: visual.badgeBg,
          child: Text(
            visual.label,
            style: AppTextStyles.pillBadge().copyWith(color: visual.badgeText),
          ),
        ),
        if (isCompleted)
          const Icon(LucideIcons.circleCheck, size: 16,
              color: AppColors.emerald500),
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
      child: child,
    );
  }
}

class _ActionButtons extends StatelessWidget {
  final String callLabel;
  final String smsLabel;
  final VoidCallback onCall;
  final VoidCallback onSms;

  const _ActionButtons({
    required this.callLabel,
    required this.smsLabel,
    required this.onCall,
    required this.onSms,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _ActionButton(
            icon: LucideIcons.phone,
            label: callLabel,
            color: AppColors.callGreen,
            bg: AppColors.callGreenBg,
            onTap: onCall,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _ActionButton(
            icon: LucideIcons.messageSquare,
            label: smsLabel,
            color: AppColors.badgeBlueText,
            bg: AppColors.badgeBlueBg,
            onTap: onSms,
          ),
        ),
      ],
    );
  }
}

class _ActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final Color bg;
  final VoidCallback onTap;

  const _ActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.bg,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.smallButton().copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
