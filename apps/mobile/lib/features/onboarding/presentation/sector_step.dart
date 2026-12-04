import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/onboarding/domain/onboarding_providers.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/onboarding_shell.dart';
import 'package:sheasy/features/onboarding/presentation/widgets/retry_snack.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Sector codes (OpenAPI `Sector`, release-1 §6.1) in display order.
const sectorCodes = [
  'manicure', 'hair_cut', 'hair_color', 'eyelash', 'cosmetology', //
  'massage', 'makeup', 'barber', 'tattoo', 'other',
];

String sectorLabel(AppLocalizations l, String code) => switch (code) {
      'manicure' => l.sector_manicure,
      'hair_cut' => l.sector_hair_cut,
      'hair_color' => l.sector_hair_color,
      'eyelash' => l.sector_eyelash,
      'cosmetology' => l.sector_cosmetology,
      'massage' => l.sector_massage,
      'makeup' => l.sector_makeup,
      'barber' => l.sector_barber,
      'tattoo' => l.sector_tattoo,
      _ => l.sector_other,
    };

/// A-onboarding §3, step 1/3.
class SectorStep extends ConsumerStatefulWidget {
  const SectorStep({super.key, required this.onDone});

  final VoidCallback onDone;

  @override
  ConsumerState<SectorStep> createState() => _SectorStepState();
}

class _SectorStepState extends ConsumerState<SectorStep> {
  final _selected = <String>{};
  bool _saving = false;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(onboardingRepositoryProvider).updateProfile({
        'sectors': [for (final c in sectorCodes) if (_selected.contains(c)) c],
      });
      if (!mounted) return;
      setState(() => _saving = false);
      widget.onDone();
    } on ApiError catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showRetrySnack(context, e, _save);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return OnboardingShell(
      step: 1,
      title: l.onb_sector_title,
      subtitle: l.onb_sector_hint,
      primaryLabel: l.onb_sector_save,
      busy: _saving,
      onPrimary: _selected.isEmpty ? null : _save,
      onSkip: widget.onDone,
      body: LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - AppSpace.s2) / 2;
        return Wrap(
          spacing: AppSpace.s2,
          runSpacing: AppSpace.s2,
          children: [
            for (final code in sectorCodes)
              SizedBox(
                width: w,
                child: SectorTile(
                  label: sectorLabel(l, code),
                  selected: _selected.contains(code),
                  onTap: _saving
                      ? null
                      : () => setState(() => _selected.contains(code)
                          ? _selected.remove(code)
                          : _selected.add(code)),
                ),
              ),
          ],
        );
      }),
    );
  }
}

class SectorTile extends StatelessWidget {
  const SectorTile(
      {super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final border = selected ? t.borderFocus : t.borderStrong;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        color: selected ? t.bgAccentSubtle : t.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                  horizontal: AppSpace.s3, vertical: AppSpace.s2),
              child: Row(children: [
                Expanded(
                  child: Text(label,
                      maxLines: 2,
                      style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
                ),
                const SizedBox(width: AppSpace.s2),
                Container(
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? t.accentFill : null,
                    border: selected ? null : Border.all(color: t.borderStrong, width: 2),
                  ),
                  child: selected
                      ? Icon(LucideIcons.check, size: 14, color: t.textOnAccent)
                      : null,
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
