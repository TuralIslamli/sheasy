import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/one_tap.dart';

/// Primary 56 pt button; busy keeps the colour and is not tappable. A tap on
/// the disabled one calls [onBlocked]: it leads to what is missing (TECH-107).
/// Return the future of the request from [onPressed]: no press until it ends.
class PrimaryButton extends StatelessWidget {
  const PrimaryButton(
      {super.key,
      required this.label,
      required this.busy,
      required this.onPressed,
      this.onBlocked,
      this.blockedReason});

  final String label;
  final bool busy;
  final FutureOr<void> Function()? onPressed;
  final VoidCallback? onBlocked;

  /// Read to a screen reader with the disabled button.
  final String? blockedReason;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final onBlocked = this.onBlocked;
    final blocked = busy || onPressed != null || onBlocked == null
        ? null
        : () {
            HapticFeedback.selectionClick();
            onBlocked();
          };
    final button = SizedBox(
      width: double.infinity,
      child: OneTap(
        onTap: onPressed,
        builder: (onTap) => FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(AppSize.buttonHeight),
            backgroundColor: t.accentFill,
            foregroundColor: t.textOnAccent,
            disabledBackgroundColor: t.accentFill.withValues(alpha: 0.38),
            disabledForegroundColor: t.textOnAccent.withValues(alpha: 0.6),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg)),
          ),
          onPressed: busy ? () {} : onTap,
          child: busy
              ? SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5, color: t.textOnAccent),
                )
              : Text(label,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.buttonTitle()),
        ),
      ),
    );
    // A disabled button gets no taps: catch them here to say why.
    return MergeSemantics(
      child: Semantics(
        hint: blocked == null ? null : blockedReason,
        onTap: blocked,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: blocked,
          child: button,
        ),
      ),
    );
  }
}

/// Moves the cursor to [focus] and scrolls its whole [field] into view, with
/// the line under it.
void goToField(FocusNode focus, GlobalKey field) {
  focus.requestFocus();
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final context = field.currentContext;
    if (context != null) Scrollable.ensureVisible(context);
  });
}
