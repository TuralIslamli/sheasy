import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class HomeHeader extends ConsumerWidget {
  final DateTime now;
  const HomeHeader({super.key, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = ref.watch(meProvider).valueOrNull?.profile.displayName ?? '';
    final isDark = ref.watch(isDarkModeProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _Avatar(initials: name.isEmpty ? '' : name[0].toUpperCase()),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _greetingFor(now.hour, l10n),
                  style: AppTextStyles.greeting()
                      .copyWith(color: context.textSecondary),
                ),
                Text(
                  name,
                  style: AppTextStyles.nameTitle()
                      .copyWith(color: context.textPrimary),
                ),
              ],
            ),
          ),
          _RoundIconButton(
            icon: isDark ? LucideIcons.sun : LucideIcons.moon,
            semanticLabel: l10n.toggle_theme,
            onTap: () => ref.read(isDarkModeProvider.notifier).toggle(),
          ),
          const SizedBox(width: 8),
          _RoundIconButton(
            icon: LucideIcons.bell,
            semanticLabel: l10n.notifications,
            showDot: true,
            onTap: () {},
          ),
        ],
      ),
    );
  }
}

String _greetingFor(int hour, AppLocalizations l10n) {
  if (hour < 12) return l10n.greeting_morning;
  if (hour < 18) return l10n.greeting_afternoon;
  return l10n.greeting_evening;
}

class _Avatar extends StatelessWidget {
  final String initials;
  const _Avatar({required this.initials});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 48,
      height: 48,
      alignment: Alignment.center,
      decoration: const BoxDecoration(
        color: AppColors.avatarPlaceholder,
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: AppTextStyles.appointmentName()
            .copyWith(color: AppColors.lightTextPrimary),
      ),
    );
  }
}

class _RoundIconButton extends StatelessWidget {
  final IconData icon;
  final String semanticLabel;
  final bool showDot;
  final VoidCallback onTap;

  const _RoundIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
    this.showDot = false,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: context.buttonBg,
                shape: BoxShape.circle,
                border: Border.all(color: context.buttonBorder),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    blurRadius: 1.5,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Icon(icon, size: 20, color: context.textPrimary),
            ),
            if (showDot)
              Positioned(
                top: 4,
                right: 4,
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: AppColors.red500,
                    shape: BoxShape.circle,
                    border: Border.all(color: context.buttonBg, width: 1),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
