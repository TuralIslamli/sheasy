import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/services/domain/service_format.dart';
import 'package:sheasy/features/services/presentation/widgets/labeled_field.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// AZN amount: decimal keyboard, «₼» suffix, input stops at 2 decimals.
/// [invalid] shows the range help in the error style.
class MoneyField extends StatelessWidget {
  const MoneyField({
    super.key,
    required this.controller,
    required this.onChanged,
    this.invalid = false,
    this.readOnly = false,
  });

  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final bool invalid;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return LabeledTextField(
      label: l.service_price,
      controller: controller,
      onChanged: onChanged,
      readOnly: readOnly,
      hint: '0',
      help: l.price_range_help,
      error: invalid ? l.price_range_help : null,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [MoneyInputFormatter()],
      suffix: Text('₼',
          style: AppTextStyles.labelLg().copyWith(color: context.tokens.textPrimary)),
    );
  }
}
