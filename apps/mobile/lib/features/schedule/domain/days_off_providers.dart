import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';

final daysOffRepositoryProvider = Provider<DaysOffRepository>(
    (ref) => DaysOffRepository(ref.watch(apiClientProvider)));

/// Today in Asia/Baku; tests override it with a fixed date.
final bakuTodayProvider = Provider<DateTime>((ref) => bakuDateNow());

/// Current and future days off, sorted by start (server order). The Calendar
/// marks them (UI-31 rule 7, D-98); every write invalidates it. autoDispose:
/// it leaves with the signed-in screens, so the next account starts empty
/// (a reload keeps the old list, and the Calendar reads it via `valueOrNull`).
final daysOffProvider = FutureProvider.autoDispose<List<DayOff>>((ref) async {
  ref.watch(accountEpochProvider); // a sign-in reloads it, as working hours
  await ref.watch(meProvider.selectAsync((me) => me.id));
  return ref.watch(daysOffRepositoryProvider).list();
});

/// Conflicts in the default range, for the banner on «İş qrafiki».
/// A failed request shows a notice with retry in its place (TECH-89).
final scheduleConflictsProvider =
    FutureProvider.autoDispose<ScheduleConflicts>(
        (ref) => ref.watch(daysOffRepositoryProvider).conflicts());
