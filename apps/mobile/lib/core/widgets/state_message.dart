import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// Empty / no-results / error card: round icon, title, optional hint and
/// action (services, clients and later lists).
class StateMessage extends StatelessWidget {
  const StateMessage({
    super.key,
    required this.icon,
    required this.title,
    this.hint,
    this.action,
    this.error = false,
  });

  final IconData icon;
  final String title;
  final String? hint;
  final Widget? action;

  /// Red icon on an error-subtle circle.
  final bool error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: AppSpace.s6, vertical: 32),
      decoration: BoxDecoration(
        color: t.bgSurface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: t.borderDefault),
      ),
      child: Column(children: [
        Container(
          width: 64,
          height: 64,
          decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: error ? t.statusErrorSubtle : t.bgSurfaceRaised),
          child: Icon(icon, size: 28, color: error ? t.statusError : t.textSecondary),
        ),
        const SizedBox(height: AppSpace.s4),
        Text(title,
            textAlign: TextAlign.center,
            style: AppTextStyles.titleSm().copyWith(color: t.textPrimary)),
        if (hint != null) ...[
          const SizedBox(height: AppSpace.s2),
          Text(hint!,
              textAlign: TextAlign.center,
              style: AppTextStyles.bodySm().copyWith(color: t.textSecondary)),
        ],
        if (action != null) ...[const SizedBox(height: AppSpace.s5), action!],
      ]),
    );
  }
}

/// Full-width secondary button (raised surface) with a leading icon.
class SecondaryButton extends StatelessWidget {
  const SecondaryButton(
      {super.key, required this.label, required this.icon, required this.onPressed});

  final String label;
  final IconData icon;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return FilledButton.icon(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(AppSize.buttonHeight),
        backgroundColor: t.bgSurfaceRaised,
        foregroundColor: t.textPrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
      ),
      onPressed: onPressed,
      icon: Icon(icon, size: AppSize.iconMd),
      label: Text(label, style: AppTextStyles.buttonTitle()),
    );
  }
}
