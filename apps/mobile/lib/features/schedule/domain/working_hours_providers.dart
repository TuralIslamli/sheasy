import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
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

/// Server-side conflict check after a successful save.
/// Returns total conflict count. 0 means no conflicts sheet.
/// Swallows errors (conflict check is best-effort).
final scheduleConflictsTotalProvider = FutureProvider.autoDispose<int>((ref) async {
  if (_useMocks) return 0;
  try {
    final dio = ref.read(apiClientProvider);
    final r = await dio.get<Map<String, dynamic>>('/v1/me/schedule-conflicts');
    return r.data!['total'] as int? ?? 0;
  } on ApiError {
    return 0;
  }
});
