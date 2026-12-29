import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';

/// A note under a field that is not an error: info icon + text, wraps.
class InfoLine extends StatelessWidget {
  const InfoLine(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpace.s1),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(LucideIcons.info,
            size: AppSize.iconSm, applyTextScaling: true, color: t.textAccent),
        const SizedBox(width: AppSpace.s1),
        Expanded(
          child: Text(text,
              style: AppTextStyles.labelSm().copyWith(color: t.textPrimary)),
        ),
      ]),
    );
  }
}
