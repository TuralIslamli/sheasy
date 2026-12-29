import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Six-cell code input: sign-in (UI-21), email change, account deletion.
class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.busy = false,
    this.error = false,
  });

  final TextEditingController controller;

  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool enabled;

  /// A request is running: greyed and takes no input, but keeps the focus.
  /// `enabled: false` or `readOnly` would close the keyboard (TECH-81).
  final bool busy;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    PinTheme cell(Color border, {double ring = 0, Color? bg}) => PinTheme(
          width: 48,
          height: 56,
          textStyle: AppTextStyles.titleLg().copyWith(color: t.textPrimary),
          decoration: BoxDecoration(
            color: bg ?? t.bgSurface,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: border, width: AppSize.borderWidth),
            boxShadow:
                ring == 0 ? null : [BoxShadow(color: border, spreadRadius: ring)],
          ),
        );
    final disabled = cell(t.borderDefault, bg: t.bgSurfaceRaised);
    return Semantics(
      label: AppLocalizations.of(context).a11y_code_field,
      // A 28 pt line in a cell of 54 pt inside: at ×2 it would be cut.
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.9,
        child: Pinput(
          length: 6,
          controller: controller,
          focusNode: focusNode,
          enabled: enabled,
          autofocus: true,
          onChanged: onChanged,
          onCompleted: onCompleted,
          contextMenuBuilder: flutterTextContextMenu,
          closeKeyboardWhenCompleted: false,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [
            if (busy) TextInputFormatter.withFunction((old, _) => old),
            FilteringTextInputFormatter.digitsOnly,
          ],
          showCursor: !busy,
          separatorBuilder: (_) => const SizedBox(width: AppSpace.s2),
          forceErrorState: error && !busy,
          errorBuilder: (_, __) => const SizedBox.shrink(),
          defaultPinTheme: busy ? disabled : cell(t.borderStrong),
          focusedPinTheme: busy ? disabled : cell(t.borderFocus, ring: 1),
          errorPinTheme: cell(t.statusError, ring: 1),
          disabledPinTheme: disabled,
        ),
      ),
    );
  }
}
