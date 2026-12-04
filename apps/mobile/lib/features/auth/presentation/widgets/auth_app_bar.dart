import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// 56 pt bar with only a Back button (A2 §4.1, §5.1).
class AuthAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AuthAppBar({super.key, required this.onBack});

  final VoidCallback onBack;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 56,
        child: Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(left: AppSpace.s2),
            child: IconButton(
              constraints: const BoxConstraints.tightFor(
                  width: AppSize.touchTargetMin, height: AppSize.touchTargetMin),
              tooltip: AppLocalizations.of(context).a11y_back,
              icon: Icon(LucideIcons.chevronLeft, color: context.tokens.textPrimary),
              onPressed: onBack,
            ),
          ),
        ),
      );
}
