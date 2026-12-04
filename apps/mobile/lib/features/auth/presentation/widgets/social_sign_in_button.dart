import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// A2 §6. Only the `email` variant ships before AUTH-02 (D-89); the Apple and
/// Google variants come with the social sign-in PR.
enum SocialSignInVariant { email }

class SocialSignInButton extends StatelessWidget {
  const SocialSignInButton({
    super.key,
    required this.variant,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final SocialSignInVariant variant;
  final String label;

  /// null → disabled (38 % opacity).
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final fg = t.textOnAccent;
    final enabled = onPressed != null && !busy;
    final button = Material(
      color: t.accentFill,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: enabled ? onPressed : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
          child: busy
              ? Center(
                  child: SizedBox.square(
                    dimension: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpace.s4),
                  child: Row(
                    children: [
                      Icon(LucideIcons.mail, size: AppSize.iconMd, color: fg),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                              vertical: AppSpace.s4, horizontal: AppSpace.s2),
                          child: Text(
                            label,
                            textAlign: TextAlign.center,
                            style: AppTextStyles.buttonTitle().copyWith(color: fg),
                          ),
                        ),
                      ),
                      // Keeps the title centred against the leading icon.
                      const SizedBox(width: AppSize.iconMd),
                    ],
                  ),
                ),
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: onPressed == null && !busy ? 0.38 : 1,
        child: button,
      ),
    );
  }
}
