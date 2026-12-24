import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';

/// What a row of «Bağlanmamış qeydlər» asked for; «Təkrar» sends it again.
typedef CloseRequest = ({AppointmentStatus status, String? price});

/// What Home tells the master in the message at the bottom: [closed], or why
/// not. A new object each time, so the same text can be shown twice.
class UnclosedOutcome {
  const UnclosedOutcome(this.appointment, {this.closed, this.error});

  /// As the row showed it, with the price before closing.
  final Appointment appointment;
  final CloseRequest? closed;
  final ApiError? error;
}

class UnclosedState {
  const UnclosedState(
      {this.busyId, this.locked = false, this.failed = const {}, this.outcome});

  /// The row whose request is on its way.
  final String? busyId;

  /// Nothing in the block takes a press: a request runs, or it has just ended
  /// and the rows are moving.
  final bool locked;

  /// By appointment id: shown in the row itself.
  final Map<String, ({CloseRequest request, ApiError error})> failed;
  final UnclosedOutcome? outcome;
}

/// The actions of «Bağlanmamış qeydlər», shared by Home and «Hamısı» (FB-13b).
/// Home keeps it alive, so an answer or «Geri al» works after the master has
/// left the screen, and nothing works after a sign-out.
final unclosedActionsProvider =
    NotifierProvider.autoDispose<UnclosedActions, UnclosedState>(
        UnclosedActions.new);

class UnclosedActions extends AutoDisposeNotifier<UnclosedState> {
  bool _live = true;
  Timer? _unlock;
  Future<void> _running = Future.value();

  @override
  UnclosedState build() {
    ref.onDispose(() {
      _live = false;
      _unlock?.cancel();
    });
    // Another action sent for the row: «Təkrar» would repeat the older one.
    ref.listen(statusSentProvider,
        (_, sent) => _dropFailures((id) => sent.contains(id)));
    return const UnclosedState();
  }

  Future<void> close(DateRange range, Appointment a, CloseRequest request) =>
      state.locked ? Future.value() : _running = _close(range, a, request);

  /// Waits for a close that is on its way: the message is gone after a press.
  Future<void> undo(DateRange range, UnclosedOutcome o) =>
      _running = _running.then((_) => _undo(range, o));

  /// The price sheet has closed [a] by itself.
  void closedInSheet(Appointment a, String price) => _settle(
      failed: {...state.failed}..remove(a.id),
      outcome: UnclosedOutcome(a,
          closed: (status: AppointmentStatus.completed, price: price)));

  /// The price sheet got 409: somebody changed [a] on another phone.
  void changedElsewhere(Appointment a, ApiError e) {
    invalidateAppointmentData(ref.invalidate);
    _settle(
        failed: {...state.failed}..remove(a.id),
        outcome: UnclosedOutcome(a, error: e));
  }

  void clearFailures() => _dropFailures((_) => true);

  /// The block was read again and has only [ids]: the errors of the rows that
  /// left go with them. True if there were any.
  bool keepFailures(Set<String> ids) =>
      _dropFailures((id) => !ids.contains(id));

  bool _dropFailures(bool Function(String id) drop) {
    if (!state.failed.keys.any(drop)) return false;
    state = UnclosedState(
        busyId: state.busyId,
        locked: state.locked,
        failed: {...state.failed}..removeWhere((id, _) => drop(id)),
        outcome: state.outcome);
    return true;
  }

  Future<void> _close(DateRange range, Appointment a, CloseRequest r) async {
    _lock({...state.failed}..remove(a.id), busyId: a.id);
    final e = await _send(range, a.id, r);
    if (!_live) return;
    // Taken after the wait: a reload may have dropped errors meanwhile.
    final failed = {...state.failed};
    if (e == null) {
      return _settle(failed: failed, outcome: UnclosedOutcome(a, closed: r));
    }
    if (e.code == 'INVALID_STATUS_TRANSITION') {
      return _settle(failed: failed, outcome: UnclosedOutcome(a, error: e));
    }
    // The list was read again: without the row, the server did save it.
    if (_unclosed(range, a.id)) {
      failed[a.id] = (request: r, error: e);
    } else {
      invalidateAppointmentData(ref.invalidate);
    }
    _settle(failed: failed, outcome: state.outcome);
  }

  Future<void> _undo(DateRange range, UnclosedOutcome o) async {
    if (!_live) return;
    final a = o.appointment;
    _lock(state.failed);
    final e = await _send(range, a.id, (
      status: AppointmentStatus.scheduled,
      price: o.closed!.price == null ? null : a.priceAmount,
    ));
    if (!_live) return;
    // The row is back after the reload: the server did save the undo.
    final saved = e == null ||
        e.code != 'INVALID_STATUS_TRANSITION' && _unclosed(range, a.id);
    if (e != null) invalidateAppointmentData(ref.invalidate);
    _settle(
        failed: state.failed,
        outcome: saved ? state.outcome : UnclosedOutcome(a, error: e));
  }

  bool _unclosed(DateRange range, String id) =>
      (ref.read(appointmentsProvider(range)).valueOrNull ?? const []).any(
          (x) => x.id == id && x.status == AppointmentStatus.scheduled);

  Future<ApiError?> _send(DateRange range, String id, CloseRequest r) async {
    // Home may move to the range of the next day meanwhile.
    final hold = ref.listen(appointmentsProvider(range), (_, __) {});
    final e = await ref
        .read(appointmentsProvider(range).notifier)
        .changeStatus(id, r.status, priceAmount: r.price);
    hold.close();
    return e;
  }

  void _lock(Map<String, ({CloseRequest request, ApiError error})> failed,
      {String? busyId}) {
    _unlock?.cancel();
    state = UnclosedState(
        busyId: busyId, locked: true, failed: failed, outcome: state.outcome);
  }

  /// The rows move up under the finger: > 300 ms (a double tap) and < 1 s (a
  /// deliberate next tap). A timer on purpose (FB-13, discrepancy 5).
  void _settle(
      {required Map<String, ({CloseRequest request, ApiError error})> failed,
      required UnclosedOutcome? outcome}) {
    _unlock?.cancel();
    state = UnclosedState(locked: true, failed: failed, outcome: outcome);
    _unlock = Timer(
        const Duration(milliseconds: 500),
        () => state = UnclosedState(
            failed: state.failed, outcome: state.outcome));
  }
}
