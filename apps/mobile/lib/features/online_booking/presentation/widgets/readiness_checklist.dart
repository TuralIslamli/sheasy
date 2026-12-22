import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Checklist widget shown when the master's booking is not ready.
/// [missing] is the list from [BookingReadiness.missing].
/// [onItem] is called with the item key — the caller handles navigation.
class ReadinessChecklist extends StatelessWidget {
  const ReadinessChecklist({
    super.key,
    required this.missing,
    required this.onItem,
    this.servicesHidden = false,
  });

  final List<String> missing;
  final void Function(String key) onItem;

  /// There are active services, all hidden from clients.
  final bool servicesHidden;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.ob_readiness_title,
          style: AppTextStyles.titleSm().copyWith(color: t.textPrimary),
        ),
        const SizedBox(height: AppSpace.s3),
        Container(
          decoration: BoxDecoration(
            color: t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: t.borderDefault),
          ),
          child: Column(
            children: missing.map((key) {
              final isLast = key == missing.last;
              return _ChecklistRow(
                key: ValueKey(key),
                label: _labelForKey(l10n, key),
                isLast: isLast,
                onTap: () => onItem(key),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  String _labelForKey(AppLocalizations l10n, String key) {
    return switch (key) {
      'display_name' => l10n.ob_missing_display_name,
      'contact_phone' => l10n.ob_missing_contact_phone,
      'services' => servicesHidden
          ? l10n.ob_missing_services_hidden
          : l10n.ob_missing_services,
      'working_hours' => l10n.ob_missing_working_hours,
      'booking_disabled' => l10n.ob_missing_booking_disabled,
      _ => key,
    };
  }
}

class _ChecklistRow extends StatelessWidget {
  const _ChecklistRow({
    super.key,
    required this.label,
    required this.onTap,
    required this.isLast,
  });

  final String label;
  final VoidCallback onTap;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Column(
      children: [
        InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Padding(
            padding: const EdgeInsets.symmetric(
                horizontal: AppSpace.s4, vertical: AppSpace.s3),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: t.borderStrong, width: 1.5),
                  ),
                ),
                const SizedBox(width: AppSpace.s3),
                Expanded(
                  child: Text(
                    label,
                    style: AppTextStyles.bodyMd()
                        .copyWith(color: t.textPrimary),
                  ),
                ),
                Icon(LucideIcons.chevronRight,
                    size: AppSize.iconMd, color: t.textSecondary),
              ],
            ),
          ),
        ),
        if (!isLast)
          Divider(
              height: 1,
              indent: AppSpace.s4 + 20 + AppSpace.s3,
              color: t.borderDefault),
      ],
    );
  }
}
