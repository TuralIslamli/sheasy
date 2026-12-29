import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Shows the public booking link with Copy and Share actions.
/// [publicUrl] is returned as-is from the API (spec business-rule 5).
class ShareLinkCard extends StatelessWidget {
  const ShareLinkCard({
    super.key,
    required this.publicUrl,
    required this.onCopy,
    required this.onShare,
    required this.onEdit,
  });

  final String publicUrl;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    // Large text: the buttons go one under another, or the labels do not fit.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    final copy = _ActionButton(
      icon: LucideIcons.copy,
      label: l10n.ob_copy,
      onTap: onCopy,
      primary: false,
    );
    final share = _ActionButton(
      icon: LucideIcons.share2,
      label: l10n.ob_share,
      onTap: onShare,
      primary: true,
    );
    return Container(
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
      ),
      padding: const EdgeInsets.all(AppSpace.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  publicUrl,
                  style: AppTextStyles.labelLg()
                      .copyWith(color: t.textAccent),
                ),
              ),
              const SizedBox(width: AppSpace.s2),
              _IconButton(
                key: const Key('slug_edit_btn'),
                icon: LucideIcons.pencil,
                onTap: onEdit,
                semanticLabel: l10n.ob_slug_change,
              ),
            ],
          ),
          const SizedBox(height: AppSpace.s3),
          if (stacked)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [copy, const SizedBox(height: AppSpace.s2), share],
            )
          else
            Row(
              children: [
                Expanded(child: copy),
                const SizedBox(width: AppSpace.s2),
                Expanded(child: share),
              ],
            ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.primary,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final bg = primary ? t.accentFill : t.bgSurfaceRaised;
    final fg = primary ? t.textOnAccent : t.textPrimary;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Container(
          // At least the usual height; grows with large text.
          constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s1, vertical: AppSpace.s2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: AppSize.iconMd, color: fg),
              const SizedBox(width: AppSpace.s2),
              // Narrow screen: shrink rather than break the word.
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(label,
                      style: AppTextStyles.buttonLabel().copyWith(color: fg)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    super.key,
    required this.icon,
    required this.onTap,
    required this.semanticLabel,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      label: semanticLabel,
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          width: AppSize.touchTargetMin,
          height: AppSize.touchTargetMin,
          child: Icon(icon, size: AppSize.iconMd, color: t.textSecondary),
        ),
      ),
    );
  }
}
