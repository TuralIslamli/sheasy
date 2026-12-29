import 'package:flutter/material.dart';
import 'package:sheasy/core/widgets/confirm_dialog.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// «Dəyişikliklər saxlanılmasın?» with «Saxlama» (destructive) and «Geri».
/// True when the master chose to drop the changes.
Future<bool> confirmUnsaved(BuildContext context) async {
  final l = AppLocalizations.of(context);
  final result = await showDialog<bool>(
    context: context,
    barrierLabel: AppLocalizations.of(context).close,
    builder: (_) => ConfirmDialog(title: l.unsaved_confirm, confirm: l.discard),
  );
  return result ?? false;
}
