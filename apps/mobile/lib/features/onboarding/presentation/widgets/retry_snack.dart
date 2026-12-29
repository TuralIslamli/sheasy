import 'package:flutter/material.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Network / 5xx on an onboarding save: snackbar with «Yenidən cəhd et».
void showRetrySnack(BuildContext context, ApiError e, VoidCallback retry) {
  final l = AppLocalizations.of(context);
  showMessage(
    ScaffoldMessenger.of(context),
    apiErrorCause(l, e, l.save_failed),
    action: SnackBarAction(label: l.retry, onPressed: retry),
  );
}
