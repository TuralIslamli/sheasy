import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// List row (56): name, «45 dəq · 30 ₼», «Gizli» pill when inactive, chevron.
class ServiceTile extends StatelessWidget {
  const ServiceTile(
      {super.key, required this.service, required this.onTap, this.last = false});

  final Service service;
  final VoidCallback onTap;

  /// No divider under the last row.
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final s = service;
    final hidden = !s.publicVisible || !s.isActive;
    final details = '${formatDuration(l, s.durationMinutes)} · ${formatMoney(s.priceAmount)}';
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: '${s.name}, $details${hidden ? ', ${l.service_hidden_badge}' : ''}',
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyles.labelLg().copyWith(
                          color: hidden ? t.textSecondary : t.textPrimary)),
                  Text(details,
                      style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
                ],
              ),
            ),
            if (hidden) ...[
              const SizedBox(width: AppSpace.s3),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 2),
                decoration: BoxDecoration(
                  color: t.bgSurfaceRaised,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(l.service_hidden_badge,
                    style: AppTextStyles.labelSm().copyWith(color: t.textPrimary)),
              ),
            ],
            const SizedBox(width: AppSpace.s3),
            Icon(LucideIcons.chevronRight, size: AppSize.iconMd, color: t.textSecondary),
          ]),
        ),
      ),
    );
  }
}
