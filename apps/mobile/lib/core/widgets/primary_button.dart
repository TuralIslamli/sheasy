import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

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
            : Text(label,
                textAlign: TextAlign.center,
                style: AppTextStyles.buttonTitle()),
      ),
    );
  }
}
