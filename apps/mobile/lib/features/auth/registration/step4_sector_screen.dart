import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/features/auth/registration/registration_controller.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_gradients.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_primary_button.dart';
import 'package:sheasy/features/auth/registration/widgets/auth_shell.dart';
import 'package:sheasy/l10n/app_localizations.dart';

class Step4SectorScreen extends ConsumerWidget {
  final VoidCallback onNext;
  final VoidCallback onBack;

  const Step4SectorScreen(
      {super.key, required this.onNext, required this.onBack});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(registrationProvider).sectors;

    final sectors = [
      ('\u{1F485}', l10n.sector_manicure),   // 💅
      ('\u{2702}', l10n.sector_hair_cut),     // ✂
      ('\u{1F3A8}', l10n.sector_hair_color),  // 🎨
      ('\u{1F441}', l10n.sector_eyelash),     // 👁
      ('\u{2728}', l10n.sector_cosmetology),  // ✨
      ('\u{1F338}', l10n.sector_massage),     // 🌸
      ('\u{1F484}', l10n.sector_makeup),      // 💄
      ('\u{1F488}', l10n.sector_barber),      // 💈
      ('\u{270D}', l10n.sector_tattoo),       // ✍
      ('\u{2B50}', l10n.sector_other),        // ⭐
    ];

    return AuthShell(
      gradient: AuthGradients.green,
      stepIcon: Icons.work_outline,
      leading: AuthBackButton(onPressed: onBack),
      stepIndex: 3,
      title: l10n.reg_title_step4,
      subtitle: l10n.reg_subtitle_step4,
      topBadge: _SkipPill(label: l10n.reg_subtitle_step4_badge),
      body: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 1.55,
          ),
          itemCount: sectors.length,
          itemBuilder: (_, i) {
            final (emoji, name) = sectors[i];
            final isSelected = selected.contains(name);
            return _SectorCard(
              emoji: emoji,
              name: name,
              isSelected: isSelected,
              onTap: () =>
                  ref.read(registrationProvider.notifier).toggleSector(name),
            );
          },
        ),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: Color(0xFF030712),
          border: Border(top: BorderSide(color: Color(0xFF1E2939), width: 1)),
        ),
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AuthPrimaryButton(
              label: l10n.complete_registration_btn,
              onPressed: onNext,
              enabledGradient: AuthGradients.green,
              shadowColor: const Color(0xFF00BC7D),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: onNext,
              child: Text(
                l10n.skip_btn,
                style: const TextStyle(fontSize: 14, color: Color(0xFF99A1AF)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SkipPill extends StatelessWidget {
  final String label;
  const _SkipPill({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0x33FFFFFF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          color: Colors.white,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _SectorCard extends StatelessWidget {
  final String emoji;
  final String name;
  final bool isSelected;
  final VoidCallback onTap;

  const _SectorCard({
    required this.emoji,
    required this.name,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0D2B22)
              : const Color(0xFF131C28),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF00BC7D)
                : const Color(0xFF1E2939),
            width: isSelected ? 2 : 1.5,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                emoji,
                style: const TextStyle(
                  fontSize: 26,
                  fontFamilyFallback: ['Apple Color Emoji', 'Noto Color Emoji'],
                ),
              ),
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? Colors.white : const Color(0xFFCDD5E0),
                  height: 1.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
