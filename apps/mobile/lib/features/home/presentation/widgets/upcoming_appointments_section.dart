import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class UpcomingAppointmentsSection extends StatelessWidget {
  final VoidCallback? onAddClient;
  const UpcomingAppointmentsSection({super.key, this.onAddClient});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              l10n.upcoming_appointments_title,
              style: AppTextStyles.sectionLabel()
                  .copyWith(color: context.textSecondary),
            ),
          ),
          const SizedBox(height: 12),
          _EmptyState(onAddClient: onAddClient),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback? onAddClient;
  const _EmptyState({this.onAddClient});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: context.isDark
            ? null
            : Border.all(color: context.surfaceBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x33000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: AppColors.blueIconBg,
              shape: BoxShape.circle,
            ),
            child: Icon(
              LucideIcons.calendar,
              size: 28,
              color: context.accentBlue,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            l10n.upcoming_empty_title,
            textAlign: TextAlign.center,
            style: AppTextStyles.emptyTitle().copyWith(color: context.textPrimary),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.upcoming_empty_hint,
            textAlign: TextAlign.center,
            style: AppTextStyles.emptyHint().copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 16),
          _AddClientButton(onTap: onAddClient),
        ],
      ),
    );
  }
}

class _AddClientButton extends StatelessWidget {
  final VoidCallback? onTap;
  const _AddClientButton({this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          gradient: AppColors.fabGradient,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.plus, size: 16, color: AppColors.white),
            const SizedBox(width: 6),
            Text(
              l10n.add_client_btn,
              style: AppTextStyles.buttonLabel().copyWith(color: AppColors.white),
            ),
          ],
        ),
      ),
    );
  }
}
