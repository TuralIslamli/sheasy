import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pinput/pinput.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Six-cell code input, same look as the sign-in code screen (UI-21), for the
/// account flows (email change, account deletion).
class CodeField extends StatelessWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.error = false,
  });

  final TextEditingController controller;

  /// The field loses the focus while [enabled] is false: request it again.
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool enabled;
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
    return Semantics(
      label: AppLocalizations.of(context).a11y_code_field,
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
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        separatorBuilder: (_) => const SizedBox(width: AppSpace.s2),
        forceErrorState: error,
        errorBuilder: (_, __) => const SizedBox.shrink(),
        defaultPinTheme: cell(t.borderStrong),
        focusedPinTheme: cell(t.borderFocus, ring: 1),
        errorPinTheme: cell(t.statusError, ring: 1),
        disabledPinTheme: cell(t.borderDefault, bg: t.bgSurfaceRaised),
      ),
    );
  }
}
