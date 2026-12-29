import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/core/widgets/delete_dialog.dart';
import 'package:sheasy/core/widgets/message.dart';
import 'package:sheasy/features/calendar/presentation/widgets/calendar_labels.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/days_off_providers.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';
import 'package:sheasy/features/schedule/presentation/day_editor_sheet.dart';
import 'package:sheasy/features/schedule/presentation/days_off_text.dart';
import 'package:sheasy/features/schedule/presentation/schedule_conflicts_sheet.dart';
import 'package:sheasy/l10n/app_localizations.dart';

/// How far ahead online booking is open. Repeats the server's
/// `SlotEngine.HORIZON_DAYS`: no response carries it.
const _bookingHorizonDays = 30;

/// Asks, then deletes [dayOff], or the special day of [date] when it is null.
/// True when it is gone; the lists are read again.
Future<bool> deleteDateException(
    BuildContext context, WidgetRef ref, DateTime date, DayOff? dayOff) async {
  final l = AppLocalizations.of(context);
  final labels = CalendarLabels(l);
  final repo = ref.read(daysOffRepositoryProvider);
  final done = await showDeleteDialog(
    context,
    title: dayOff == null ? l.special_back_confirm : l.days_off_delete_confirm,
    body: dayOff == null
        ? l.special_back_body(unbrokenDates(labels.dayMonth(date)))
        : l.days_off_delete_body(
            dayOffRangeText(labels, dayOff.start, dayOff.end)),
    confirm: dayOff == null ? l.special_back_action : l.days_off_delete,
    delete: () async {
      try {
        await (dayOff == null
            ? repo.deleteSpecialDay(date)
            : repo.delete(dayOff.id));
      } catch (e) {
        // M-19: an unreadable or lost answer may mean it is deleted.
        if (e is ApiError &&
            (e.isUnreadable || e.isOffline) &&
            context.mounted) {
          reloadDateExceptions(ref);
        }
        rethrow;
      }
    },
    goneIsDone: true,
  );
  if (done && context.mounted) reloadDateExceptions(ref);
  return done;
}

/// Hours of one [date] (FB-10): [DayEditorSheet] in the date mode, then the
/// conflicts check or the toast. Every save is one request (rule 27).
/// True when the hours were saved.
Future<bool> showSpecialDayEditor(
    BuildContext context, WidgetRef ref, DateTime date) async {
  final schedule = ref.read(dateScheduleProvider(date));
  if (schedule == null) return false;
  // [save] compares with the usual hours: they may have changed on another
  // phone (TECH-133).
  if (!ref.read(workingHoursProvider).isLoading) {
    ref.invalidate(workingHoursProvider);
  }
  final l = AppLocalizations.of(context);
  final repo = ref.read(daysOffRepositoryProvider);
  final dayOff = schedule.dayOff;

  /// Set by a save that closes the sheet.
  ({String toast, bool check})? after;
  var saved = false;

  Future<void> save(DayState day) async {
    try {
      await ref.read(workingHoursProvider.future);
    } catch (_) {} // the last known week
    if (!context.mounted) return;
    final week = ref.read(workingHoursProvider.notifier).known;
    final toUsual =
        sameDay(day, week == null ? schedule.usual : week[date.weekday - 1]);
    try {
      if (!toUsual) {
        await (day.isWorking ? repo.putSpecialDay(date, day) : repo.closeDay(date));
      } else {
        try {
          await (dayOff != null
              ? repo.delete(dayOff.id)
              : repo.deleteSpecialDay(date));
        } on ApiError catch (e) {
          // No exception on the server: the date already has the usual hours.
          if (!e.isNotFound) rethrow;
        }
      }
      after = (
        toast: !toUsual && day.isWorking ? l.special_saved : l.saved,
        // Removing a day off only adds time.
        check: !toUsual || dayOff == null,
      );
      saved = true;
    } catch (e) {
      if (!context.mounted) rethrow;
      final error = e is ApiError ? e : const ApiError(ApiError.unknown);
      // The next day has come in Baku; `POST` days-off has its own code for it.
      final past = error.fieldErrors['date'] == 'min' ||
          error.details?['reason'] == 'start_in_past';
      if (past || error.code == 'NOT_FOUND') {
        after = (toast: past ? l.err_day_off_past : l.error_generic, check: false);
      } else {
        final overlap = error.code == 'DAY_OFF_OVERLAP';
        // It may be saved with an unreadable or lost answer.
        if (error.isUnreadable || error.isOffline || overlap) {
          reloadDateExceptions(ref);
        }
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
    initial: (_) => schedule.state,
    date: schedule,
    onSave: (day, _) => save(day),
    onBackToUsual: (context) async {
      final done = await deleteDateException(context, ref, date, dayOff);
      // Removing a day off only adds time.
      if (done) after = (toast: l.saved, check: dayOff == null);
      return done;
    },
  );
  final done = after;
  if (done == null || !context.mounted) return false;
  if (done.check &&
      await checkScheduleConflicts(context, ref, from: date, to: date)) {
    return saved;
  }
  if (!context.mounted) return false;
  // One date does not open a closed booking page (TECH-138).
  final closed = done.toast == l.special_saved &&
      ref.read(currentMeProvider)?.bookingReadiness.ready != true;
  var toast = closed ? l.saved : done.toast;
  // A later date opens with the horizon, not now (TECH-175 item 1).
  final today = bakuToday();
  if (toast == l.special_saved &&
      date.isAfter(DateTime(
          today.year, today.month, today.day + _bookingHorizonDays))) {
    toast = l.special_saved_later;
  }
  showMessage(ScaffoldMessenger.of(context), toast);
  return saved;
}
