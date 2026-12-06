import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/days_off_repository.dart';
import 'package:sheasy/features/schedule/domain/days_off_models.dart';

final daysOffRepositoryProvider = Provider<DaysOffRepository>(
    (ref) => DaysOffRepository(ref.watch(apiClientProvider)));

/// Today in Asia/Baku; tests override it with a fixed date.
final bakuTodayProvider = Provider<DateTime>((ref) => bakuDateNow());

/// Current and future days off, sorted by start (server order).
final daysOffProvider = FutureProvider.autoDispose<List<DayOff>>(
    (ref) => ref.watch(daysOffRepositoryProvider).list());

/// Conflicts in the default range, for the banner on «İş qrafiki».
/// The banner is informational: a failed request just hides it.
final scheduleConflictsProvider =
    FutureProvider.autoDispose<ScheduleConflicts>(
        (ref) => ref.watch(daysOffRepositoryProvider).conflicts());
