import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Segmented-style picker for booking buffer (break between appointments).
/// Values: 0, 5, 10, 15, 20, 30 minutes (from spec).
class BufferPicker extends StatelessWidget {
  const BufferPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  static const values = [0, 5, 10, 15, 20, 30];

  final int value;
  final ValueChanged<int> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.ob_buffer_title,
          style: AppTextStyles.labelLg().copyWith(color: t.textPrimary),
        ),
        const SizedBox(height: AppSpace.s2),
        Wrap(
          spacing: AppSpace.s2,
          runSpacing: AppSpace.s2,
          children: values.map((v) {
            final selected = v == value;
            return _Chip(
              label: v == 0 ? l10n.buffer_none : l10n.duration_min(v),
              selected: selected,
              onTap: enabled ? () => onChanged(v) : null,
            );
          }).toList(),
        ),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.selected, this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          constraints: const BoxConstraints(
              minWidth: 88, minHeight: AppSize.touchTargetMin),
          padding: const EdgeInsets.symmetric(horizontal: AppSpace.s3),
          decoration: BoxDecoration(
            color: selected ? t.accentFill : t.bgSurfaceRaised,
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(
              color: selected ? t.accentFill : t.borderDefault,
            ),
          ),
          child: Center(
            widthFactor: 1, // or it takes the whole row
            child: Text(
              label,
              style: AppTextStyles.labelSm().copyWith(
                color: selected ? t.textOnAccent : t.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
