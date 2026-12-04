import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// A-onboarding §2: bar (Back + progress), title, subtitle, scrolling
/// content, bottom bar with the primary button and «Keç».
class OnboardingShell extends StatelessWidget {
  const OnboardingShell({
    super.key,
    required this.step,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.primaryLabel,
    required this.onPrimary,
    required this.onSkip,
    this.onBack,
    this.busy = false,
  });

  /// 1…3.
  final int step;
  final String title;
  final String subtitle;
  final Widget body;
  final String primaryLabel;

  /// null → disabled.
  final VoidCallback? onPrimary;
  final VoidCallback onSkip;
  final VoidCallback? onBack;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    return Scaffold(
      backgroundColor: t.bgScreen,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              height: 56,
              child: Row(children: [
                const SizedBox(width: AppSpace.s2),
                SizedBox.square(
                  dimension: AppSize.touchTargetMin,
                  child: onBack == null
                      ? null
                      : IconButton(
                          tooltip: l.a11y_back,
                          icon: Icon(LucideIcons.chevronLeft, color: t.textPrimary),
                          onPressed: busy ? null : onBack,
                        ),
                ),
                Expanded(child: Center(child: StepProgress(step: step))),
                const SizedBox(width: AppSize.touchTargetMin + AppSpace.s2),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: AppSpace.screenX),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: AppSpace.s4),
                    Text(title,
                        style: AppTextStyles.titleXl().copyWith(color: t.textPrimary)),
                    const SizedBox(height: AppSpace.s2),
                    Text(subtitle,
                        maxLines: 3,
                        style: AppTextStyles.bodyMd().copyWith(color: t.textSecondary)),
                    const SizedBox(height: AppSpace.s6),
                    body,
                    const SizedBox(height: AppSpace.s4),
                  ],
                ),
              ),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                color: t.bgScreen,
                border: Border(top: BorderSide(color: t.borderDefault)),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                    AppSpace.screenX, AppSpace.s3, AppSpace.screenX, AppSpace.s2),
                child: Column(children: [
                  PrimaryButton(label: primaryLabel, busy: busy, onPressed: onPrimary),
                  const SizedBox(height: AppSpace.s1),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size.fromHeight(AppSize.touchTargetMin),
                        foregroundColor: t.textSecondary,
                      ),
                      onPressed: busy ? null : onSkip,
                      child: Text(l.skip, style: AppTextStyles.buttonTitle()),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Primary 56 pt button; busy keeps the colour and is not tappable.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {super.key, required this.label, required this.busy, required this.onPressed});

  final String label;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return SizedBox(
      width: double.infinity,
      child: FilledButton(
        style: FilledButton.styleFrom(
          minimumSize: const Size.fromHeight(AppSize.buttonHeight),
          backgroundColor: t.accentFill,
          foregroundColor: t.textOnAccent,
          disabledBackgroundColor: t.accentFill.withValues(alpha: 0.38),
          disabledForegroundColor: t.textOnAccent.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg)),
        ),
        onPressed: busy ? () {} : onPressed,
        child: busy
            ? SizedBox.square(
                dimension: 22,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: t.textOnAccent),
              )
            : Text(label, style: AppTextStyles.buttonTitle()),
      ),
    );
  }
}

/// 3 dots: done = filled, current = 24 × 8 pill, upcoming = border.strong.
/// One semantics node «Addım n / 3».
class StepProgress extends StatelessWidget {
  const StepProgress({super.key, required this.step, this.total = 3});

  final int step;
  final int total;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    return Semantics(
      label: AppLocalizations.of(context).a11y_step(step, total),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 1; i <= total; i++) ...[
            if (i > 1) const SizedBox(width: AppSpace.s1_5),
            AnimatedContainer(
              duration: reduceMotion ? Duration.zero : const Duration(milliseconds: 200),
              width: i == step ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i <= step ? t.accentFill : t.borderStrong,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
