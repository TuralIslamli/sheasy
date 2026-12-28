import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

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
      label: Text(label,
          textAlign: TextAlign.center, style: AppTextStyles.buttonTitle()),
    );
  }
}

/// Shown above the last loaded data when a reload failed (e.g. offline):
/// Home and Calendar; with [text], in place of the conflicts banner.
class StaleNotice extends StatelessWidget {
  const StaleNotice({super.key, required this.onRetry, this.text});

  /// Null while the retry is running.
  final VoidCallback? onRetry;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = context.tokens;
    // Large text: the button goes under the message, or they do not fit.
    final stacked = MediaQuery.textScalerOf(context).scale(14) > 14 * 1.3;
    // Only the text is inset: with one line the button sets the height, 48.
    final message = Padding(
      padding: EdgeInsets.only(
          top: AppSpace.s2, bottom: stacked ? 0 : AppSpace.s2),
      child: Semantics(
        liveRegion: true,
        child: Text(text ?? l.home_data_stale,
            style: AppTextStyles.bodySm().copyWith(color: t.textPrimary)),
      ),
    );
    final button = TextButton(
        style: TextButton.styleFrom(
          foregroundColor: t.textAccent,
          // Under the text it starts where the text does.
          padding: stacked ? const EdgeInsets.only(right: AppSpace.s4) : null,
        ),
        onPressed: onRetry,
        child: Text(l.cal_retry, style: AppTextStyles.labelLg()));
    return Container(
      padding: const EdgeInsets.only(left: AppSpace.s4),
      decoration: BoxDecoration(
        color: t.bgSurfaceRaised,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(children: [
        Icon(LucideIcons.cloudOff, size: AppSize.iconSm, color: t.textSecondary),
        const SizedBox(width: AppSpace.s2),
        Expanded(
          child: stacked
              ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  message,
                  button,
                ])
              : message,
        ),
        if (!stacked) button,
      ]),
    );
  }
}
