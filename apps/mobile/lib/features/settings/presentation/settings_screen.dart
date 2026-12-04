import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/auth/presentation/sign_in_screen.dart';
import 'package:sheasy/features/online_booking/presentation/online_booking_screen.dart';
import 'package:sheasy/features/schedule/presentation/schedule_screen.dart';
import 'package:sheasy/features/services/presentation/services_screen.dart';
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
          // D-92: entry to services until UI-30 brings the full Settings list.
          _SettingsRow(
            icon: LucideIcons.scissors,
            label: l10n.services_title,
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ServicesScreen())),
          ),
          const SizedBox(height: AppSpace.s3),
          // UI-24: entry to work schedule.
          _SettingsRow(
            icon: LucideIcons.clock,
            label: l10n.schedule_title,
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ScheduleScreen())),
          ),
          const SizedBox(height: AppSpace.s3),
          // UI-28: Online booking settings.
          _SettingsRow(
            icon: LucideIcons.link,
            label: l10n.ob_title,
            onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                    builder: (_) => const OnlineBookingScreen())),
          ),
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

class _SettingsRow extends StatelessWidget {
  const _SettingsRow(
      {required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Material(
      color: t.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: t.borderDefault),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
            child: Row(children: [
              Icon(icon, size: AppSize.iconMd, color: t.textSecondary),
              const SizedBox(width: AppSpace.s3),
              Expanded(
                child: Text(label,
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
