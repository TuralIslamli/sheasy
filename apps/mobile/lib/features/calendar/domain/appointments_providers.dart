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

/// «Təqvim» status filter; a saved form puts it back to [all] (TECH-135).
enum CalendarFilter { all, completed, scheduled }

final calendarFilterProvider =
    StateProvider<CalendarFilter>((ref) => CalendarFilter.all);

/// Bumped once a minute by `MainShell`; Home and the Calendar then reload what
/// they show with [AppointmentsNotifier.refreshQuietly] (TECH-88).
final appointmentsTickProvider = StateProvider<int>((ref) => 0);

/// The id of an appointment whose status or price has just been sent, from any
/// screen (TECH-138 rule 5). A new list each time, so the same id notifies too.
final statusSentProvider = StateProvider<List<String>>((ref) => const []);

/// Inclusive local (Asia/Baku) calendar-day range requested from the API; with
/// a [status], only its appointments; with [unseen], only those not seen yet.
class DateRange {
  final DateTime from;
  final DateTime to;
  final AppointmentStatus? status;
  final bool unseen;
  const DateRange(this.from, this.to, {this.status, this.unseen = false});

  @override
  bool operator ==(Object other) =>
      other is DateRange &&
      other.from == from &&
      other.to == to &&
      other.status == status &&
      other.unseen == unseen;

  @override
  int get hashCode => Object.hash(from, to, status, unseen);

  @override
  String toString() => 'DateRange($from, $to, $status, $unseen)';
}

/// How far back «Bağlanmamış qeydlər» looks (D-145).
const unclosedDays = 30;

/// Only `scheduled`: a month of everything once a minute would be too much.
DateRange unclosedRange(DateTime today) => DateRange(
    DateTime(today.year, today.month, today.day - unclosedDays), today,
    status: AppointmentStatus.scheduled);

/// Ended by [now] but still scheduled, the newest first.
List<Appointment> unclosedOf(Iterable<Appointment> items, DateTime now) => items
    .where((a) =>
        a.status == AppointmentStatus.scheduled && !a.endsAt.isAfter(now))
    .toList()
  ..sort((a, b) => b.startsAt.compareTo(a.startsAt));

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
  invalidate(cachedDaysProvider);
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

  /// The loads of this range are numbered as they start.
  int _started = 0;

  /// The newest load whose answer was taken.
  int _taken = 0;
  int _running = 0;

  /// The live list, or null if the answer (or error) is out of date: a newer
  /// load was taken, or something was written or a client deleted meanwhile.
  Future<List<Appointment>?> _load() async {
    final repo = _repo;
    final number = ++_started;
    final run = repo.cacheRun;
    bool isOld() => number < _taken || run != repo.cacheRun;
    _running++;
    try {
      final items = await repo.list(arg.from, arg.to,
          status: arg.status, unseen: arg.unseen);
      if (isOld()) return null;
      _taken = number;
      return items;
    } catch (_) {
      if (isOld()) return null;
      rethrow;
    } finally {
      _running--;
    }
  }

  @override
  Future<List<Appointment>> build(DateRange arg) async {
    var live = true;
    ref.onDispose(() => live = false); // also on a rebuild
    // Instant display from the encrypted cache, then revalidate from the API.
    // On a rebuild (invalidate) the previous value is fresher than the cache.
    // The cache holds whole days, not those of one status.
    if (!state.hasValue && arg.status == null) {
      final started = _started;
      final run = _repo.cacheRun;
      final cached = await _repo.cached(arg.from, arg.to);
      // Seed the state so the UI paints immediately while the network runs.
      if (!live) return cached ?? const []; // nobody gets it
      if (cached != null && started == _started && run == _repo.cacheRun) {
        state = AsyncData(cached);
      }
    }
    while (true) {
      final items = await _load();
      if (items != null || !live) return items ?? const [];
      // Out of date: what is on the screen stays; with nothing there, ask again.
      if (state.valueOrNull case final shown?) return shown;
    }
  }

  /// The period has moved at midnight: until its own answer comes it shows what
  /// [last] did, also its error (BOOK-04 rule 35). In memory only.
  void continueFrom(AsyncValue<List<Appointment>> last) {
    if (last.valueOrNull case final shown?) state = AsyncData(shown);
    // Second: an error set on its own drops the value it came with.
    if (last.error case final error?) {
      state = AsyncError(error, last.stackTrace ?? StackTrace.empty);
    }
  }

  /// Pull-to-refresh, app resume and push (business rule: always revalidate).
  /// False if the answer was out of date and changed nothing.
  Future<bool> refresh() async {
    final next = await AsyncValue.guard(_load);
    if (next case AsyncData(value: null)) return false;
    // After `invalidate` and until the rebuild in the next frame Riverpod drops
    // what is set here; reading the state rebuilds at once (TECH-183).
    state;
    state = next.whenData((items) => items!);
    return true;
  }

  /// Once a minute (TECH-88): only a success changes the screen. Skipped while
  /// the range is loading; dropped if another load has started since.
  Future<void> refreshQuietly() async {
    if (_running > 0 || state.isLoading) return;
    final number = _started + 1;
    try {
      final items = await _load();
      if (items != null && number == _started) state = AsyncData(items);
    } catch (_) {
      // The screen stays as it is; the next minute asks again.
    }
  }

  /// `POST /status`. On success replaces the item in place and returns null;
  /// otherwise reloads the range (business rule 3) and returns the error for
  /// the caller to show. `INVALID_STATUS_TRANSITION` means another device
  /// changed the appointment, so every screen reloads.
  Future<ApiError?> changeStatus(String id, AppointmentStatus status,
      {String? priceAmount}) async {
    ref.read(statusSentProvider.notifier).state = [id];
    final store = ref.read(sessionStoreProvider);
    final session = store.session;
    final run = _repo.cacheRun;
    try {
      _apply(
          await _repo.changeStatus(id, status, priceAmount: priceAmount), run);
      return null;
    } catch (error) {
      final e = error is ApiError ? error : const ApiError(ApiError.unknown);
      // The caller decides by the list, and a «seen» mark answered meanwhile
      // makes it out of date: read again (TECH-182). Three reads at most.
      var reads = 1;
      while (!await refresh() && reads < 3 && session == store.session) {
        reads++;
      }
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
    ref.read(statusSentProvider.notifier).state = [id];
    final run = _repo.cacheRun;
    try {
      _apply(
          complete
              ? await _repo.changeStatus(id, AppointmentStatus.completed,
                  priceAmount: priceAmount)
              : await _repo.update(id, {'priceAmount': priceAmount}),
          run);
    } catch (_) {
      unawaited(refresh());
      rethrow;
    }
  }

  /// [run]: before the write, which bumps it by one. More means that a client
  /// may be deleted since, so only the reload shows the change.
  void _apply(Appointment updated, int run) {
    final current = state.valueOrNull;
    // A range that is not loaded must not become an empty one.
    if (current != null && _repo.cacheRun <= run + 1) {
      state = AsyncData([
        for (final a in current)
          if (a.id == updated.id) updated else a,
      ]);
    }
    invalidateAppointmentData(ref.invalidate);
  }
}
