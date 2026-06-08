import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/auth/registration/registration_flow.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _logout(BuildContext context) {
    Navigator.of(context).pushAndRemoveUntil(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const RegistrationFlow(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      color: context.screenBg,
      padding: EdgeInsets.fromLTRB(16, 24, 16, 88 + bottomInset),
      child: Column(
        children: [
          const Spacer(),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _logout(context),
              icon: const Icon(LucideIcons.logOut, size: 18),
              label: Text(l10n.settings_logout),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.red500,
                side: const BorderSide(color: AppColors.red500),
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: AppTextStyles.buttonLabel(),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
