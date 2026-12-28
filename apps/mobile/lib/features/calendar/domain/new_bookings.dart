import 'dart:async';

import 'package:flutter/foundation.dart' show mergeSort;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sheasy/core/api/api_error.dart';
import 'package:sheasy/core/providers/api_providers.dart';
import 'package:sheasy/features/calendar/domain/appointment.dart';
import 'package:sheasy/features/calendar/domain/appointments_providers.dart';

/// How far ahead the block on Home looks (BOOK-04 rule 31): a client cannot
/// book later than that.
const newBookingsDays = 30;

DateRange newBookingsRange(DateTime today) => DateRange(
    today, DateTime(today.year, today.month, today.day + newBookingsDays),
    status: AppointmentStatus.scheduled, unseen: true);

/// The one definition of «new» (BOOK-04 rule 1). [seen]: [seenBookingsProvider].
bool isNewBooking(Appointment a, DateTime now, Set<String> seen) =>
    a.isOnline &&
    a.status == AppointmentStatus.scheduled &&
    a.unseen &&
    !seen.contains(a.id) &&
    a.endsAt.isAfter(now);

/// The nearest first; with the same start, in the order of the server.
List<Appointment> newBookingsOf(
    Iterable<Appointment> items, DateTime now, Set<String> seen) {
  final list = items.where((a) => isNewBooking(a, now, seen)).toList();
  mergeSort(list, compare: (a, b) => a.startsAt.compareTo(b.startsAt)); // stable
  return list;
}

/// How many appointment details are on the screen, also while one closes. The
/// block on Home and the rows of its screen wait for 0 (BOOK-04 rule 14).
final openDetailsProvider = StateProvider.autoDispose<int>((ref) {
  ref.watch(accountEpochProvider); // every sign-in starts with none
  return 0;
});

/// A new online booking was shown on Home or marked on this phone: until the
/// end of the session Home does not say «no bookings yet» (BOOK-04 rule 15).
final hadNewBookingProvider = StateProvider.autoDispose<bool>((ref) {
  ref.watch(accountEpochProvider); // every sign-in starts over
  return false;
});

/// The bookings opened, called or written to on this phone since the sign-in.
/// Stronger than a list that still says `unseen` (BOOK-04 rule 25).
///
/// In memory only, and autoDispose: it leaves with the signed-in screens.
final seenBookingsProvider =
    NotifierProvider.autoDispose<SeenBookings, Set<String>>(SeenBookings.new);

class SeenBookings extends AutoDisposeNotifier<Set<String>>
    with WidgetsBindingObserver {
  bool _live = false;

  /// Marks that could not be sent, with the session they were made in: in
  /// another one they are dropped (BOOK-04 rule 29).
  final _waiting = <String, int>{};

  @override
  Set<String> build() {
    ref.watch(accountEpochProvider); // every sign-in starts empty
    _waiting.clear();
    _live = true;
    WidgetsBinding.instance.addObserver(this);
    ref.onDispose(() {
      _live = false;
      WidgetsBinding.instance.removeObserver(this);
    });
    ref.listen(appointmentsTickProvider, (_, __) => _sendWaiting());
    ref.listen(backOnlineProvider, (_, __) => _sendWaiting());
    return const {};
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _sendWaiting();
  }

  /// The master has opened the card of [a] or pressed «Zəng et» / «Mesaj».
  /// Sends `POST /seen` once; its failure is never shown.
  void mark(Appointment a) {
    if (!a.unseen || state.contains(a.id)) return;
    state = {...state, a.id};
    unawaited(_send(a.id, ref.read(sessionStoreProvider).session));
  }

  void _sendWaiting() {
    final marks = {..._waiting};
    _waiting.clear();
    marks.forEach((id, session) => unawaited(_send(id, session)));
  }

  Future<void> _send(String id, int session) async {
    final store = ref.read(sessionStoreProvider);
    if (session != store.session) return;
    try {
      await ref
          .read(appointmentsRepositoryProvider)
          .markSeen(id, session: session);
    } on ApiError catch (e) {
      if (!_live || session != store.session) return;
      if (_mayPass(e)) {
        _waiting[id] = session;
        return;
      }
    }
    if (!_live || session != store.session) return;
    invalidateAppointmentData(ref.invalidate);
  }

  /// No answer, an unreadable one, 429 and 5xx. Also 401: with the session
  /// still alive only the refresh of the token has failed.
  static bool _mayPass(ApiError e) {
    final status = e.status ?? 0;
    return status < 400 || status == 401 || status == 429 || status >= 500;
  }
}
