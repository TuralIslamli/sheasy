import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';
import 'package:sheasy/features/schedule/domain/special_days.dart';
import 'package:sheasy/features/schedule/domain/working_hours_providers.dart';

final daysOffRepositoryProvider = Provider<DaysOffRepository>(
    (ref) => DaysOffRepository(ref.watch(apiClientProvider)));

/// Today in Asia/Baku; tests override it with a fixed date.
/// autoDispose: a screen opened again gets the current date (TECH-135 item 8).
final bakuTodayProvider =
    Provider.autoDispose<DateTime>((ref) => bakuDateNow());

/// Current and future days off, sorted by start (server order). The Calendar
/// marks them (UI-31 rule 7, D-98); every write invalidates it. autoDispose:
/// it leaves with the signed-in screens, so the next account starts empty
/// (a reload keeps the old list, and the Calendar reads it via `valueOrNull`).
final daysOffProvider = FutureProvider.autoDispose<List<DayOff>>((ref) async {
  ref.watch(accountEpochProvider); // a sign-in reloads it, as working hours
  await ref.watch(meProvider.selectAsync((me) => me.id));
  return ref.watch(daysOffRepositoryProvider).list();
});

/// Current and future special days, sorted by date (FB-10). Lives as long as
/// [daysOffProvider], for the same reasons.
final specialDaysProvider =
    FutureProvider.autoDispose<List<SpecialDay>>((ref) async {
  ref.watch(accountEpochProvider);
  await ref.watch(meProvider.selectAsync((me) => me.id));
  return ref.watch(daysOffRepositoryProvider).specialDays();
});

/// After any write of either: the server keeps them apart, so saving one may
/// delete the other (FB-10 rules 9 and 11), and the banner depends on both.
void reloadDateExceptions(WidgetRef ref) => ref
  ..invalidate(daysOffProvider)
  ..invalidate(specialDaysProvider)
  ..invalidate(scheduleConflictsProvider);

/// What applies on a date; null while the week, the days off or the special
/// days are not loaded.
final dateScheduleProvider =
    Provider.autoDispose.family<DateSchedule?, DateTime>((ref, date) {
  final week = ref.watch(workingHoursProvider);
  final daysOff = ref.watch(daysOffProvider).valueOrNull;
  final special = ref.watch(specialDaysProvider).valueOrNull;
  // The week outlives a sign-out: until it loads again it may be the previous
  // account's.
  if (!week.hasValue || week.hasError || week.isReloading) return null;
  if (daysOff == null || special == null) return null;
  return DateSchedule(date, week.requireValue, daysOff, special);
});

/// Conflicts in the default range, for the banner on «İş qrafiki».
/// A failed request shows a notice with retry in its place (TECH-89).
final scheduleConflictsProvider =
    FutureProvider.autoDispose<ScheduleConflicts>(
        (ref) => ref.watch(daysOffRepositoryProvider).conflicts());
