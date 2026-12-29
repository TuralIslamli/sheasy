import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/core/widgets/code_point_length_formatter.dart';
import 'package:sheasy/core/widgets/text_context_menu.dart';

/// Upper-case label, text field, then help or error (icon + text) — the same
/// look as the onboarding name step.
class LabeledTextField extends StatelessWidget {
  const LabeledTextField({
    super.key,
    required this.label,
    required this.controller,
    required this.onChanged,
    this.hint,
    this.help,
    this.helpLive = false,
    this.error,
    this.suffix,
    this.keyboardType,
    this.inputFormatters,
    this.textCapitalization = TextCapitalization.none,
    this.readOnly = false,
    this.autofocus = false,
    this.focusNode,
    this.maxLength,
    this.maxLengthInCodePoints = false,
    this.maxLines = 1,
  });

  final String label;
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String? hint;
  final String? help;

  /// [help] changes while typing: a screen reader says it, as [error].
  final bool helpLive;
  final String? error;
  final Widget? suffix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextCapitalization textCapitalization;
  final bool readOnly;
  final bool autofocus;

  final FocusNode? focusNode;

  /// Shows the «n/500» counter when set.
  final int? maxLength;

  /// Counts and limits [maxLength] in Unicode code points, as the API does,
  /// instead of Flutter's grapheme clusters (TECH-16).
  final bool maxLengthInCodePoints;
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final hasError = error != null;
    final codePoints = maxLengthInCodePoints && maxLength != null;
    OutlineInputBorder border(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: c, width: w),
        );
    Widget field(TextEditingValue? value) => TextField(
      controller: controller,
      focusNode: focusNode,
      readOnly: readOnly,
      autofocus: autofocus,
      maxLength: maxLength,
      maxLines: maxLines,
      minLines: 1,
      keyboardType: keyboardType,
      contextMenuBuilder: flutterTextContextMenu,
      inputFormatters: codePoints
          ? [...?inputFormatters, CodePointLengthFormatter(maxLength!)]
          : inputFormatters,
      textCapitalization: textCapitalization,
      onChanged: onChanged,
      style: AppTextStyles.bodyMd().copyWith(color: t.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        counterText:
            value != null ? '${value.text.runes.length}/$maxLength' : null,
        semanticCounterText: value != null
            ? MaterialLocalizations.of(context)
                .remainingTextFieldCharacterCount(
                    maxLength! - value.text.runes.length)
            : null,
        hintStyle: AppTextStyles.bodyMd().copyWith(color: t.textSecondary),
        filled: true,
        fillColor: t.bgSurface,
        constraints: const BoxConstraints(minHeight: AppSize.buttonHeight),
        contentPadding: const EdgeInsets.symmetric(
            horizontal: AppSpace.s4, vertical: 18),
        suffixIcon: suffix == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: AppSpace.s4),
                child: suffix,
              ),
        suffixIconConstraints: const BoxConstraints(minHeight: 24),
        enabledBorder: border(hasError ? t.statusError : t.borderStrong, hasError ? 2 : 1),
        focusedBorder: border(hasError ? t.statusError : t.borderFocus, 2),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(upperFor(context, label),
            style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
        const SizedBox(height: AppSpace.s2),
        // Only the code-point counter needs a rebuild on every edit.
        if (codePoints)
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) => field(value),
          )
        else
          field(null),
        const SizedBox(height: AppSpace.s2),
        if (hasError)
          Semantics(
            liveRegion: true,
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(LucideIcons.circleAlert,
                  size: AppSize.iconSm,
                  applyTextScaling: true,
                  color: t.statusError),
              const SizedBox(width: AppSpace.s1),
              Expanded(
                child: Text(error!,
                    style: AppTextStyles.labelSm().copyWith(color: t.statusError)),
              ),
            ]),
          )
        else if (help != null)
          Semantics(
            liveRegion: helpLive ? true : null,
            child: Text(help!,
                style: AppTextStyles.labelSm().copyWith(color: t.textSecondary)),
          ),
      ],
    );
  }
}
