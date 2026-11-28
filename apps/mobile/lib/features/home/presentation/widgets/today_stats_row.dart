import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class TodayStatsRow extends StatelessWidget {
  final String financeAmount;
  final String clientsValue;
  final String clientsSuffix;

  const TodayStatsRow({
    super.key,
    required this.financeAmount,
    required this.clientsValue,
    required this.clientsSuffix,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _StatCard(
                icon: LucideIcons.wallet,
                iconBg: AppColors.emeraldIconBg,
                iconColor: AppColors.emerald500,
                label: l10n.today_finance,
                value: financeAmount,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _StatCard(
                icon: LucideIcons.users,
                iconBg: AppColors.blueIconBg,
                iconColor: AppColors.blue500,
                label: l10n.today_clients,
                value: clientsValue,
                valueSuffix: clientsSuffix,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final String? valueSuffix;

  const _StatCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    this.valueSuffix,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: context.isDark
            ? null
            : Border.all(color: context.surfaceBorder),
        boxShadow: const [
          BoxShadow(
            color: Color(0x4D000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            label,
            style: AppTextStyles.cardLabel().copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                value,
                style: AppTextStyles.cardValue().copyWith(color: context.textPrimary),
              ),
              if (valueSuffix != null) ...[
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    valueSuffix!,
                    style: AppTextStyles.cardValueSuffix()
                        .copyWith(color: context.textSecondary),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
