import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/providers/theme_provider.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class HomeHeader extends ConsumerWidget {
  final DateTime now;
  const HomeHeader({super.key, required this.now});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = ref.watch(currentMeProvider)?.profile.displayName ?? '';
    final isDark = ref.watch(isDarkModeProvider);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _Avatar(initials: initialOf(name)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  // The comma leads to the name; without one it just dangles.
                  name.isEmpty
                      ? _greetingFor(now.hour, l10n).replaceFirst(RegExp(r',$'), '')
                      : _greetingFor(now.hour, l10n),
                  style: AppTextStyles.greeting()
                      .copyWith(color: context.textSecondary),
                ),
                if (name.isNotEmpty)
                  Text(
                    name,
                    style: AppTextStyles.nameTitle()
                        .copyWith(color: context.textPrimary),
                  ),
              ],
            ),
          ),
          // Weekly income card and the notifications bell are hidden in R1
          // (D-41); the theme toggle stays.
          _RoundIconButton(
            icon: isDark ? LucideIcons.sun : LucideIcons.moon,
            semanticLabel: l10n.toggle_theme,
            onTap: () => ref.read(isDarkModeProvider.notifier).toggle(),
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
      child: initials.isEmpty
          ? const Icon(LucideIcons.user,
              size: 20, color: AppColors.lightTextPrimary)
          : Text(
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
  final VoidCallback onTap;

  const _RoundIconButton({
    required this.icon,
    required this.semanticLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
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
      ),
    );
  }
}
