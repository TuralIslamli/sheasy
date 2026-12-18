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

  /// Codes in the fixed display order (not tap order).
  List<String> get _ordered => [for (final c in sectorCodes) if (_selected.contains(c)) c];

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ref.read(onboardingRepositoryProvider).updateProfile({'sectors': _ordered});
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
    final t = context.tokens;
    final n = _selected.length;
    return OnboardingShell(
      step: 1,
      title: l.onb_sector_title,
      subtitle: l.onb_sector_hint,
      primaryLabel: n == 0 ? l.onb_sector_cta_none : l.onb_sector_cta(n),
      busy: _saving,
      onPrimary: n == 0 ? null : _save,
      onSkip: widget.onDone,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          BookingPagePreview(labels: [for (final c in _ordered) (c, sectorLabel(l, c))]),
          const SizedBox(height: AppSpace.s5),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(l.onb_sectors_label,
                  style: AppTextStyles.labelLg().copyWith(color: t.textPrimary)),
              Text(n == 0 ? l.onb_sectors_multi : l.onb_sectors_count(n),
                  style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
            ],
          ),
          const SizedBox(height: AppSpace.s3),
          Wrap(
            spacing: AppSpace.s2,
            runSpacing: AppSpace.s2,
            children: [
              for (final code in sectorCodes)
                SectorChip(
                  code: code,
                  label: sectorLabel(l, code),
                  selected: _selected.contains(code),
                  onTap: _saving
                      ? null
                      : () => setState(() => _selected.contains(code)
                          ? _selected.remove(code)
                          : _selected.add(code)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// A-onboarding §3.5: the one place that maps a sector to its icon.
IconData sectorIcon(String code) => switch (code) {
      'manicure' => LucideIcons.paintbrushVertical,
      'hair_cut' => LucideIcons.scissors,
      'hair_color' => LucideIcons.droplet,
      'eyelash' => LucideIcons.eye,
      'cosmetology' => LucideIcons.pipette,
      'massage' => LucideIcons.stone,
      'makeup' => LucideIcons.brush,
      'barber' => LucideIcons.armchair,
      'tattoo' => LucideIcons.anchor,
      _ => LucideIcons.sparkle,
    };

// shortcut: radius.xl / radius.full, shadow.cardRaised and gradient.brand are
// not in lib/core/theme/tokens.dart yet; local copies of tokens.json values,
// move to core when Ivan adds them.
const _radiusXl = 20.0;
const _radiusFull = 999.0;
const _brandGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF1A56DB), Color(0xFF3B82F6)],
);

bool _reduceMotion(BuildContext c) => MediaQuery.disableAnimationsOf(c);

/// A-onboarding §3.2: mock header of the public booking page.
class BookingPagePreview extends StatelessWidget {
  const BookingPagePreview({super.key, required this.labels});

  /// (code, label) of the selected sectors in display order.
  final List<(String, String)> labels;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      container: true,
      excludeSemantics: true,
      label: l.a11y_preview,
      value: labels.isEmpty ? l.onb_preview_empty : labels.map((e) => e.$2).join(', '),
      child: Container(
        width: double.infinity,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: t.bgSurface,
          borderRadius: BorderRadius.circular(_radiusXl),
          border: Border.all(color: t.borderStrong),
          boxShadow: [
            BoxShadow(
              color: dark ? const Color(0x4D000000) : const Color(0x1A111827),
              offset: Offset(0, dark ? 2 : 4),
              blurRadius: 12,
            ),
          ],
        ),
        child: Stack(
          children: [
            const Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 4,
              child: DecoratedBox(decoration: BoxDecoration(gradient: _brandGradient)),
            ),
            Padding(
              padding: const EdgeInsets.all(AppSpace.s4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpace.s2, vertical: 2),
                    decoration: BoxDecoration(
                      color: t.bgSurfaceRaised,
                      borderRadius: BorderRadius.circular(_radiusFull),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.lock, size: 12, color: t.textPrimary),
                      const SizedBox(width: AppSpace.s1),
                      Flexible(
                        child: Text(l.onb_preview_url,
                            style: AppTextStyles.labelSm()
                                .copyWith(color: t.textPrimary)),
                      ),
                    ]),
                  ),
                  const SizedBox(height: AppSpace.s3),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration:
                            BoxDecoration(shape: BoxShape.circle, color: t.bgAccentSubtle),
                        child: Icon(LucideIcons.user, size: 24, color: t.textAccent),
                      ),
                      const SizedBox(width: AppSpace.s3),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l.onb_preview_title,
                                style: AppTextStyles.emptyTitle()
                                    .copyWith(color: t.textPrimary)),
                            const SizedBox(height: AppSpace.s1_5),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 26),
                              child: labels.isEmpty
                                  ? Text(l.onb_preview_empty,
                                      style: AppTextStyles.bodyMd()
                                          .copyWith(color: t.textSecondary))
                                  : Wrap(
                                      spacing: AppSpace.s1,
                                      runSpacing: AppSpace.s1,
                                      children: [
                                        for (final (code, label) in labels)
                                          _SectorTag(
                                              key: ValueKey(code),
                                              code: code,
                                              label: label),
                                      ],
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// §3.2 tag; only a newly mounted tag animates (§3.6).
class _SectorTag extends StatelessWidget {
  const _SectorTag({super.key, required this.code, required this.label});

  final String code;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration:
          _reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 300),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Transform.translate(
        offset: Offset(0, 6 * (1 - v)),
        child: Transform.scale(scale: 0.8 + 0.2 * v, child: child),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: AppSpace.s2, vertical: 3),
        decoration: BoxDecoration(
          color: t.bgAccentSubtle,
          borderRadius: BorderRadius.circular(_radiusFull),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(sectorIcon(code), size: 14, color: t.textAccent),
          const SizedBox(width: 4),
          Flexible(
            child: Text(label,
                style: AppTextStyles.labelSmStrong().copyWith(color: t.textAccent)),
          ),
        ]),
      ),
    );
  }
}

/// A-onboarding §3.3: toggle chip with icon.
class SectorChip extends StatefulWidget {
  const SectorChip({
    super.key,
    required this.code,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String code;
  final String label;
  final bool selected;

  /// null → taps ignored (saving), look unchanged.
  final VoidCallback? onTap;

  @override
  State<SectorChip> createState() => _SectorChipState();
}

class _SectorChipState extends State<SectorChip> {
  bool _pressed = false;

  void _press(bool v) {
    if (widget.onTap != null) setState(() => _pressed = v);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final sel = widget.selected;
    final fg = sel ? t.textOnAccent : t.textPrimary;
    final iconColor = sel ? t.textOnAccent : t.textAccent;
    final reduce = _reduceMotion(context);
    final dur = reduce ? Duration.zero : const Duration(milliseconds: 150);
    return Semantics(
      button: true,
      selected: sel,
      label: widget.label,
      excludeSemantics: true,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: (_) => _press(true),
        onTapUp: (_) => _press(false),
        onTapCancel: () => _press(false),
        child: AnimatedScale(
          scale: _pressed && !reduce ? 0.96 : 1,
          duration: dur,
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: dur,
            curve: Curves.easeOut,
            constraints: const BoxConstraints(
                minHeight: AppSize.touchTargetMin, minWidth: AppSize.touchTargetMin),
            padding: const EdgeInsets.fromLTRB(
                AppSpace.s3, AppSpace.s2, AppSpace.s4, AppSpace.s2),
            decoration: BoxDecoration(
              color: sel ? t.accentFill : t.bgSurface,
              borderRadius: BorderRadius.circular(_radiusFull),
              border: Border.all(color: sel ? t.accentFill : t.borderStrong),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              TweenAnimationBuilder<Color?>(
                tween: ColorTween(end: iconColor),
                duration: dur,
                curve: Curves.easeOut,
                builder: (context, c, _) => _PopIcon(
                  // new key on select → pop plays; on deselect nothing animates
                  key: ValueKey(sel),
                  icon: sectorIcon(widget.code),
                  color: c ?? iconColor,
                  pop: sel && !reduce,
                ),
              ),
              const SizedBox(width: AppSpace.s2),
              Flexible(
                child: AnimatedDefaultTextStyle(
                  duration: dur,
                  curve: Curves.easeOut,
                  style: AppTextStyles.labelLg().copyWith(color: fg),
                  maxLines: 2,
                  child: Text(widget.label),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// 22 pt chip icon; scale 0.6 → 1.18 → 1 over 300 ms when [pop].
class _PopIcon extends StatelessWidget {
  const _PopIcon(
      {super.key, required this.icon, required this.color, required this.pop});

  final IconData icon;
  final Color color;
  final bool pop;

  @override
  Widget build(BuildContext context) {
    final i = Icon(icon, size: 22, color: color);
    if (!pop) return i;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 300),
      builder: (context, v, child) {
        final s = v < 0.6
            ? 0.6 + 0.58 * Curves.easeOut.transform(v / 0.6)
            : 1.18 - 0.18 * Curves.easeOut.transform((v - 0.6) / 0.4);
        return Transform.scale(scale: s, child: child);
      },
      child: i,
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
