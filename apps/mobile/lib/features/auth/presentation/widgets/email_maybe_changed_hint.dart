import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// After an email change without a clear answer (D-187): under the error on
/// the email change screen and under the email field of the sign-in.
class EmailMaybeChangedHint extends StatelessWidget {
  const EmailMaybeChangedHint({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s4),
      child: Semantics(
        liveRegion: true,
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(LucideIcons.info, size: AppSize.iconSm, applyTextScaling: true, color: t.textSecondary),
          const SizedBox(width: AppSpace.s1),
          Expanded(
            child: Text(AppLocalizations.of(context).email_change_maybe_done,
                style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
          ),
        ]),
      ),
    );
  }
}
