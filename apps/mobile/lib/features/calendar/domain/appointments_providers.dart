import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/calendar/data/appointments_repository.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/clients/domain/clients_providers.dart';

final appointmentsRepositoryProvider = Provider<AppointmentsRepository>(
  (ref) => AppointmentsRepository(
    ref.watch(apiClientProvider),
    ref.watch(secureCacheProvider),
  ),
);

/// The day selected in the Calendar tab; null until one is picked (= today).
/// Set from elsewhere to show that day after a save (UI-26 rule 5).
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

/// Money counts only what was actually earned: `completed` (Tural, audit
/// №7). Used by the Home «Məbləğ» tile and the Calendar day total alike.
Iterable<String> earnedAmounts(Iterable<Appointment> items) => items
    .where((a) => a.status == AppointmentStatus.completed)
    .map((a) => a.priceAmount);

/// Any appointment write (create, edit, status) changes Home, every Calendar
/// range and the client card/list, so all of them reload (audit 22.12 №2).
/// Pass `ref.invalidate` from a [Ref] or a [WidgetRef].
void invalidateAppointmentData(void Function(ProviderOrFamily) invalidate) {
  invalidate(appointmentsProvider);
  invalidate(clientsListProvider);
  invalidate(clientProvider);
  invalidate(clientHistoryProvider);
}

/// Loads and caches the appointments for one visible range, and performs
/// status changes (business rules 1, 3, 6). The cache (read-through) gives an
/// instant first paint; a live request always revalidates right after.
///
/// autoDispose: a range lives only while a screen or sheet listens to it.
/// `invalidate` keeps the last value until the reload succeeds, so a kept
/// range would show a signed-out account's clients to the next one (Leyla,
/// PR #201). Code that reads a range and then opens a sheet on it holds it
/// with `listenManual` in between.
final appointmentsProvider = AsyncNotifierProvider.autoDispose
    .family<AppointmentsNotifier, List<Appointment>, DateRange>(
  AppointmentsNotifier.new,
);

/// The days of a range the phone has, for a range that is not loaded yet or
/// failed: the week inside a month that cannot load. Apart from
/// [appointmentsProvider], so nobody takes a missing day for an empty one.
final cachedDaysProvider = FutureProvider.autoDispose
    .family<Map<DateTime, List<Appointment>>, DateRange>((ref, range) => ref
        .watch(appointmentsRepositoryProvider)
        .cachedDays(range.from, range.to));

class AppointmentsNotifier
    extends AutoDisposeFamilyAsyncNotifier<List<Appointment>, DateRange> {
  AppointmentsRepository get _repo => ref.read(appointmentsRepositoryProvider);

  @override
  Future<List<Appointment>> build(DateRange arg) async {
    // Instant display from the encrypted cache, then revalidate from the API.
    // On a rebuild (invalidate) the previous value is fresher than the cache.
    if (!state.hasValue) {
      final cached = await _repo.cached(arg.from, arg.to);
      // Seed the state so the UI paints immediately while the network runs.
      if (cached != null) state = AsyncData(cached);
    }
    return _repo.list(arg.from, arg.to);
  }

  /// Pull-to-refresh, app resume and push (business rule: always revalidate).
  Future<void> refresh() async {
    state = await AsyncValue.guard(() => _repo.list(arg.from, arg.to));
  }

  /// `POST /status`. On success replaces the item in place and returns null;
  /// otherwise reloads the range (business rule 3) and returns the error for
  /// the caller to show. `INVALID_STATUS_TRANSITION` means another device
  /// changed the appointment, so every screen reloads.
  Future<ApiError?> changeStatus(String id, AppointmentStatus status) async {
    try {
      _apply(await _repo.changeStatus(id, status));
      return null;
    } catch (error) {
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      await refresh();
      if (e.code == 'INVALID_STATUS_TRANSITION') {
        invalidateAppointmentData(ref.invalidate);
      }
      return e;
    }
  }

  /// The price sheet (FB-13a): `POST /status` to completed, or `PATCH` with
  /// only the price. Throws `ApiError`: the sheet shows it itself. The range
  /// reloads after any failure: the server may have saved and the answer got
  /// lost. Not awaited, so the error shows at once.
  Future<void> savePrice(String id,
      {required bool complete, String? priceAmount}) async {
    try {
      _apply(complete
          ? await _repo.changeStatus(id, AppointmentStatus.completed,
              priceAmount: priceAmount)
          : await _repo.update(id, {'priceAmount': priceAmount}));
    } catch (_) {
      unawaited(refresh());
      rethrow;
    }
  }

  void _apply(Appointment updated) {
    final current = state.valueOrNull;
    // A range that is not loaded must not become an empty one.
    if (current != null) {
      state = AsyncData([
        for (final a in current)
          if (a.id == updated.id) updated else a,
      ]);
    }
    invalidateAppointmentData(ref.invalidate);
  }
}
