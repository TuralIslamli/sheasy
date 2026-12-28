import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';

/// Initials in a round accent-subtle plate (`.avatar`, 48; `.lg`, 80).
class ClientAvatar extends StatelessWidget {
  const ClientAvatar({super.key, required this.name, this.large = false});

  final String name;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = context.tokens;
    final size = large ? 80.0 : 48.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(shape: BoxShape.circle, color: t.bgAccentSubtle),
      child: Text(initialsOf(name),
          // The circle does not grow (TECH-153 rule 9).
          textScaler:
              MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
          style: (large ? AppTextStyles.titleXl() : AppTextStyles.labelLg())
              .copyWith(color: t.textAccent)),
    );
  }
}
