import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';

final appointmentsRepositoryProvider = Provider<AppointmentsRepository>(
  (ref) => AppointmentsRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureCacheProvider),
  ),
);

/// Day the Calendar tab should show after a save elsewhere (UI-26 rule 5).
final calendarFocusDayProvider = StateProvider<DateTime?>((ref) => null);

/// Inclusive local (Asia/Baku) calendar-day range requested from the API.
class DateRange {
  final DateTime from;
  final DateTime to;
  const DateRange(this.from, this.to);

  @override
  bool operator ==(Object other) =>
      other is DateRange && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);

  @override
  String toString() => 'DateRange($from, $to)';
}

/// Loads and caches the appointments for one visible range, and performs
/// status changes (business rules 1, 3, 6). The cache (read-through) gives an
/// instant first paint; a live request always revalidates right after.
final appointmentsProvider =
    AsyncNotifierProvider.family<AppointmentsNotifier, List<Appointment>, DateRange>(
  AppointmentsNotifier.new,
);

class AppointmentsNotifier
    extends FamilyAsyncNotifier<List<Appointment>, DateRange> {
  AppointmentsRepository get _repo => ref.read(appointmentsRepositoryProvider);

  @override
  Future<List<Appointment>> build(DateRange arg) async {
    // Instant display from the encrypted cache, then revalidate from the API.
    final cached = await _repo.cached(arg.from, arg.to);
    if (cached != null) {
      // Seed the state so the UI paints immediately while the network runs.
      state = AsyncData(cached);
    }
    return _repo.list(arg.from, arg.to);
  }

  /// Pull-to-refresh, app resume and push (business rule: always revalidate).
  Future<void> refresh() async {
    state = await AsyncValue.guard(() => _repo.list(arg.from, arg.to));
  }

  /// `POST /status`. On success replaces the item in place; on
  /// `409 INVALID_STATUS_TRANSITION` the caller shows `error_generic` and we
  /// reload the range (business rule 3). Returns true on success.
  Future<bool> changeStatus(String id, AppointmentStatus status) async {
    try {
      final updated = await _repo.changeStatus(id, status);
      final current = state.valueOrNull ?? const <Appointment>[];
      state = AsyncData([
        for (final a in current)
          if (a.id == id) updated else a,
      ]);
      return true;
    } catch (_) {
      await refresh();
      return false;
    }
  }
}
