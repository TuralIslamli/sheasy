import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class WeeklyStatsCard extends StatelessWidget {
  final String amount;
  final String growthBadge;
  final String clients;
  final String hours;
  final VoidCallback? onTap;

  const WeeklyStatsCard({
    super.key,
    required this.amount,
    required this.growthBadge,
    required this.clients,
    required this.hours,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 176,
        decoration: BoxDecoration(
          gradient: AppColors.weeklyGradient,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Stack(
          children: [
            const Positioned(
              right: 16,
              top: 16,
              child: Opacity(
                opacity: 0.2,
                child: Icon(
                  LucideIcons.trendingUp,
                  size: 80,
                  color: AppColors.white,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.weekly_label,
                    style: AppTextStyles.weeklyLabel()
                        .copyWith(color: AppColors.blueLight),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        amount,
                        style: AppTextStyles.weeklyAmount()
                            .copyWith(color: AppColors.white),
                      ),
                      const SizedBox(width: 8),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            growthBadge,
                            style: AppTextStyles.badgeText()
                                .copyWith(color: AppColors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: _MiniStat(
                            label: l10n.weekly_clients,
                            value: clients,
                          ),
                        ),
                        Container(
                          width: 1,
                          height: 32,
                          color: AppColors.white.withValues(alpha: 0.2),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _MiniStat(
                            label: l10n.weekly_hours,
                            value: hours,
                          ),
                        ),
                        const Icon(
                          LucideIcons.chevronRight,
                          color: AppColors.white,
                          size: 18,
                        ),
                      ],
                    ),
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

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  const _MiniStat({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: AppTextStyles.statCaption().copyWith(color: AppColors.blueLight),
        ),
        Text(
          value,
          style: AppTextStyles.statValue().copyWith(color: AppColors.white),
        ),
      ],
    );
  }
}
