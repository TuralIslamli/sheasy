import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/text_styles.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Dəyişikliklər saxlanılmasın?» with «Saxlama» (destructive) and «Geri».
/// True when the master chose to drop the changes.
Future<bool> confirmUnsaved(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(l.unsaved_confirm,
          style: AppTextStyles.titleSm()
              .copyWith(color: ctx.tokens.textPrimary)),
      backgroundColor: ctx.tokens.bgSurface,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg + 4)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(true),
          style: TextButton.styleFrom(
              foregroundColor: ctx.tokens.statusError),
          child: Text(l.discard,
              style: AppTextStyles.labelLg()
                  .copyWith(color: ctx.tokens.statusError)),
        ),
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(l.back,
              style: AppTextStyles.labelLg()
                  .copyWith(color: ctx.tokens.textAccent)),
        ),
      ],
    ),
  );
  return result ?? false;
}
