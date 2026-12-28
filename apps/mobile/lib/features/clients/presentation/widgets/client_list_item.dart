import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/features/clients/presentation/widgets/client_avatar.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// List row: avatar, name, phone (or «Nömrə yoxdur»), visits line, chevron.
/// Lives inside a card; [last] drops the divider under the final row.
class ClientListItem extends StatelessWidget {
  const ClientListItem({
    super.key,
    required this.client,
    required this.onTap,
    this.last = false,
  });

  final api.Client client;
  final VoidCallback onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final c = client;
    final phone = c.phoneNumber;
    // With large text the chevron leaves its place to the name.
    final large = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: [
        c.name,
        phone == null ? l.client_no_phone : formatClientPhone(phone),
        clientVisitsLine(l, c),
      ].join(', '),
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(
              horizontal: AppSpace.s4, vertical: AppSpace.s3),
          decoration: BoxDecoration(
            border: last ? null : Border(bottom: BorderSide(color: t.borderDefault)),
          ),
          child: Row(children: [
            ClientAvatar(name: c.name),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name,
                      style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                  Text(phone == null ? l.client_no_phone : formatClientPhone(phone),
                      style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
                  Text(clientVisitsLine(l, c),
                      style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
                ]),
              ),
              if (!large) ...[
                const SizedBox(width: AppSpace.s3),
                Icon(LucideIcons.chevronRight,
                    size: AppSize.iconMd, color: t.textSecondary),
              ],
            ]),
        ),
      ),
    );
  }
}
