import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «N qeyd qrafikdən kənardadır» on top of «İş qrafiki»; tap opens the
/// conflicts sheet (UI-31 rule 5).
class ConflictsBanner extends StatelessWidget {
  const ConflictsBanner({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Material(
      color: t.statusWarningSubtle,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: t.statusWarning),
      ),
      child: InkWell(
        customBorder: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md)),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.touchTargetMin),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s3, vertical: AppSpace.s2),
            child: Row(children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconMd, color: t.statusWarning),
              const SizedBox(width: AppSpace.s2),
              Expanded(
                child: Text(l.conflicts_banner(count),
                    style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              ),
              Icon(LucideIcons.chevronRight,
                  size: AppSize.iconMd, color: t.textSecondary),
            ]),
          ),
        ),
      ),
    );
  }
}
