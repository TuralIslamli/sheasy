import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Status colour, pill background + label, resolved per-theme (tokens.md §1):
/// scheduled = accent, completed = success, cancelled = error, no_show = warning.
class AppointmentStatusVisual {
  final Color color;
  final Color bg;
  final String label;

  const AppointmentStatusVisual(this.color, this.bg, this.label);

  factory AppointmentStatusVisual.of(
    BuildContext context,
    AppointmentStatus status,
    AppLocalizations l10n,
  ) {
    final t = context.tokens;
    switch (status) {
      case AppointmentStatus.scheduled:
        return AppointmentStatusVisual(
            t.textAccent, t.statusInfoSubtle, l10n.cal_status_scheduled);
      case AppointmentStatus.completed:
        return AppointmentStatusVisual(
            t.statusSuccess, t.statusSuccessSubtle, l10n.cal_status_completed);
      case AppointmentStatus.cancelled:
        return AppointmentStatusVisual(
            t.statusError, t.statusErrorSubtle, l10n.cal_status_cancelled);
      case AppointmentStatus.noShow:
        return AppointmentStatusVisual(
            t.statusWarning, t.statusWarningSubtle, l10n.cal_status_no_show);
    }
  }
}
