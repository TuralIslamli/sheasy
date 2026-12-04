import 'package:flutter/material.dart';
import 'package:sheasy/core/theme/colors.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Status colour + label, resolved per-theme (tokens.md §1):
/// scheduled = accent, completed = success, cancelled = error, no_show = warning.
class AppointmentStatusVisual {
  final Color color;
  final String label;

  const AppointmentStatusVisual(this.color, this.label);

  factory AppointmentStatusVisual.of(
    BuildContext context,
    AppointmentStatus status,
    AppLocalizations l10n,
  ) {
    switch (status) {
      case AppointmentStatus.scheduled:
        return AppointmentStatusVisual(
            context.accentBlue, l10n.cal_status_scheduled);
      case AppointmentStatus.completed:
        return AppointmentStatusVisual(
            context.statusSuccess, l10n.cal_status_completed);
      case AppointmentStatus.cancelled:
        return AppointmentStatusVisual(
            context.statusError, l10n.cal_status_cancelled);
      case AppointmentStatus.noShow:
        return AppointmentStatusVisual(
            context.statusWarning, l10n.cal_status_no_show);
    }
  }
}
