import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/theme/tokens.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// Hours of one [date] (FB-10): [DayEditorSheet] in the date mode, then the
/// conflicts check or the toast. Every save is one request (rule 27).
Future<void> showSpecialDayEditor(
    BuildContext context, WidgetRef ref, DateTime date) async {
  final schedule = ref.read(dateScheduleProvider(date));
  if (schedule == null) return;
  final l = AppLocalizations.of(context);
  final repo = ref.read(daysOffRepositoryProvider);
  final dayOff = schedule.dayOff;

  /// Set by a save that closes the sheet.
  ({String toast, bool check})? after;

  Future<void> save(DayState day) async {
    final toUsual = sameDay(day, schedule.usual);
    try {
      if (!toUsual) {
        await (day.isWorking ? repo.putSpecialDay(date, day) : repo.closeDay(date));
      } else {
        await (dayOff != null ? repo.delete(dayOff.id) : repo.deleteSpecialDay(date));
      }
      after = (
        toast: !toUsual && day.isWorking ? l.special_saved : l.saved,
        // Removing a day off only adds time.
        check: !toUsual || dayOff == null,
      );
    } catch (e) {
      if (!context.mounted) rethrow;
      final error = e is ApiError ? e : null;
      // The next day has come in Baku; `POST` days-off has its own code for it.
      final past = error?.fieldErrors['date'] == 'min' ||
          error?.details?['reason'] == 'start_in_past';
      if (past || error?.code == 'NOT_FOUND') {
        after = (toast: past ? l.err_day_off_past : l.error_generic, check: false);
      } else {
        final overlap = error?.code == 'DAY_OFF_OVERLAP';
        // Not an ApiError: it may be saved with an unreadable answer.
        if (error == null || overlap) reloadDateExceptions(ref);
        if (overlap && day.isWorking) {
          final daysOff = await ref
              .read(daysOffProvider.future)
              .catchError((_) => const <DayOff>[]);
          final longer =
              daysOff.where((d) => d.covers(date) && !d.isSingle).firstOrNull;
          if (longer != null) throw InsideDayOff(longer);
        }
        rethrow;
      }
    }
    if (context.mounted) reloadDateExceptions(ref);
  }

  await showDayEditorSheet(
    context,
    weekdayIndex: date.weekday - 1,
    initial: schedule.state,
    date: schedule,
    onSave: (day, _) => save(day),
  );
  final done = after;
  if (done == null || !context.mounted) return;
  if (done.check &&
      await checkScheduleConflicts(context, ref, from: date, to: date)) {
    return;
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(done.toast),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(AppSpace.s4, 0, AppSpace.s4, 112),
    ),
  );
}
