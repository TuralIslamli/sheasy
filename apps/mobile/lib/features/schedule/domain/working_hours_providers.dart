import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/working_hours_repository.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

const bool _useMocks = bool.fromEnvironment('USE_MOCKS');

final workingHoursRepositoryProvider = Provider<WorkingHoursRepository>(
    (ref) => WorkingHoursRepository(ref.watch(apiClientProvider)));

/// AsyncNotifier that holds the in-memory week state for ScheduleScreen.
/// «İş qrafiki» reads it again on every opening and resume (TECH-133).
class WorkingHoursNotifier extends AutoDisposeAsyncNotifier<WeekState> {
  /// The account whose week was loaded last, see [accountEpochProvider].
  int? _epoch;
  int _saves = 0;

  /// The freshest week of the account signed in now, also while it is read
  /// again and after a failed read; null until it has loaded.
  WeekState? get known =>
      _epoch == ref.read(accountEpochProvider) ? state.valueOrNull : null;

  @override
  Future<WeekState> build() async {
    keepForSession(ref);
    // A new account reloads: «İş qrafiki» shows loading, not the previous
    // account's week (whose day editor would PUT it into this account).
    final epoch = ref.watch(accountEpochProvider);
    final saves = _saves;
    final week = _useMocks
        ? mockWeekState()
        : await ref.read(workingHoursRepositoryProvider).get();
    // Saved while this was read: the answer may be older than the save.
    if (saves != _saves) return known ?? week;
    if (epoch == ref.read(accountEpochProvider)) _epoch = epoch;
    return week;
  }

  /// The API takes the whole week: [edit] changes only its part of the freshest
  /// one, so hours saved elsewhere stay (TECH-133).
  Future<void> change(WeekState Function(WeekState) edit) async {
    final store = ref.read(sessionStoreProvider);
    final session = store.session;
    try {
      await future; // a read on its way brings a fresher week
    } catch (_) {} // the last known week
    // The edit belongs to the session it was made in.
    if (store.session != session) throw const ApiError(ApiError.unknown);
    final week = edit(known!);
    if (!_useMocks) {
      try {
        await ref.read(workingHoursRepositoryProvider).put(week);
      } catch (_) {
        // The answer may be lost after the save: ask what the server holds.
        if (store.session == session) ref.invalidateSelf();
        rethrow;
      }
    }
    _saves++;
    state = AsyncValue.data(week);
  }
}

final workingHoursProvider =
    AsyncNotifierProvider.autoDispose<WorkingHoursNotifier, WeekState>(
        WorkingHoursNotifier.new);

/// Watches the freshest week, see [WorkingHoursNotifier.known].
WeekState? watchKnownWeek(WidgetRef ref) {
  ref.watch(workingHoursProvider);
  return ref.read(workingHoursProvider.notifier).known;
}
