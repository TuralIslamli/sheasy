import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Online» pill with a globe icon, shown when `source == online` (D-29).
class OnlineBadge extends StatelessWidget {
  const OnlineBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.badgeBlueBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.globe, size: 10, color: AppColors.badgeBlueText),
          const SizedBox(width: 4),
          Text(
            l10n.badge_online,
            style: AppTextStyles.pillBadge()
                .copyWith(color: AppColors.badgeBlueText),
          ),
        ],
      ),
    );
  }
}
