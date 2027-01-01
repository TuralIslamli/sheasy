import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/schedule/data/working_hours_repository.dart';
import 'package:sheasy/features/schedule/domain/working_hours_models.dart';

const bool _useMocks = bool.fromEnvironment('USE_MOCKS');

final workingHoursRepositoryProvider = Provider<WorkingHoursRepository>(
    (ref) => WorkingHoursRepository(ref.watch(apiClientProvider)));

/// AsyncNotifier that holds the in-memory week state for ScheduleScreen.
/// GET is called once on first watch; subsequent saves call PUT.
class WorkingHoursNotifier extends AsyncNotifier<WeekState> {
  @override
  Future<WeekState> build() async {
    // A new account reloads: «İş qrafiki» shows loading, not the previous
    // account's week (whose day editor would PUT it into this account).
    ref.watch(accountEpochProvider);
    if (_useMocks) return mockWeekState();
    final repo = ref.read(workingHoursRepositoryProvider);
    return repo.get();
  }

  Future<void> save(WeekState week) async {
    if (_useMocks) {
      state = AsyncValue.data(week);
      return;
    }
    final repo = ref.read(workingHoursRepositoryProvider);
    await repo.put(week);
    state = AsyncValue.data(week);
  }
}

final workingHoursProvider =
    AsyncNotifierProvider<WorkingHoursNotifier, WeekState>(
        WorkingHoursNotifier.new);
