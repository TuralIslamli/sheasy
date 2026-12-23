import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Bu gün» — two tiles: count of today's non-cancelled appointments and the
/// money of today's completed ones (M1-home-r1 §2, audit №7).
class TodaySummaryCard extends StatelessWidget {
  final int count;
  final String sumLabel;

  const TodaySummaryCard({
    super.key,
    required this.count,
    required this.sumLabel,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final t = context.tokens;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _Tile(
              icon: LucideIcons.calendarCheck,
              iconBg: t.bgAccentSubtle,
              iconColor: t.textAccent,
              label: l10n.home_tile_count,
              value: '$count',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _Tile(
              icon: LucideIcons.wallet,
              iconBg: t.statusSuccessSubtle,
              iconColor: t.statusSuccess,
              label: l10n.home_tile_sum,
              value: sumLabel,
            ),
          ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;

  const _Tile({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.surface,
        borderRadius: BorderRadius.circular(16),
        border: context.isDark ? null : Border.all(color: context.surfaceBorder),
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
            style:
                AppTextStyles.cardLabel().copyWith(color: context.textSecondary),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style:
                AppTextStyles.cardValue().copyWith(color: context.textPrimary),
          ),
        ],
      ),
    );
  }
}
