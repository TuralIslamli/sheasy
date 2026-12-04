import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  // shortcut: local sign-out only; UI-30 adds the server revoke (POST /v1/auth/logout).
  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final nav = Navigator.of(context);
    await ref.read(sessionProvider.notifier).signOutLocally();
    nav.pushAndRemoveUntil(
      PageRouteBuilder(
        transitionDuration: const Duration(milliseconds: 400),
        pageBuilder: (_, __, ___) => const SignInScreen(),
        transitionsBuilder: (_, anim, __, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
              onPressed: () => _logout(context, ref),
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
