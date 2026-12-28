import 'package:sheasy/core/api/api_models.dart' as api;
import 'package:sheasy/core/time/baku_time.dart';
import 'package:sheasy/features/clients/domain/client_format.dart';

enum AppointmentStatus {
  scheduled,
  completed,
  cancelled,
  noShow;

  /// Maps the API string enum (`scheduled`, `completed`, `cancelled`,
  /// `no_show`). Unknown values fall back to [scheduled] so a new server
  /// value never crashes the calendar.
  static AppointmentStatus fromApi(String value) => switch (value) {
        'completed' => AppointmentStatus.completed,
        'cancelled' => AppointmentStatus.cancelled,
        'no_show' => AppointmentStatus.noShow,
        _ => AppointmentStatus.scheduled,
      };

  String get api => switch (this) {
        AppointmentStatus.scheduled => 'scheduled',
        AppointmentStatus.completed => 'completed',
        AppointmentStatus.cancelled => 'cancelled',
        AppointmentStatus.noShow => 'no_show',
      };
}

enum AppointmentSource {
  manual,
  online;

  static AppointmentSource fromApi(String value) =>
      value == 'online' ? AppointmentSource.online : AppointmentSource.manual;
}

/// A single appointment shown in the calendar, home and detail sheet.
/// Times are kept as the raw UTC instants from the API; widgets convert to
/// Asia/Baku via [startBaku] / [endBaku] (business rule 4).
class Appointment {
  final String id;
  /// [clientId] and [clientName] are null together: the client was deleted
  /// (CLIENT-02). Shown as `client_deleted`.
  final String? clientId;
  final String? clientName;
  final String? clientPhone;
  final String? serviceId;
  final String serviceName;
  final int durationMinutes;

  /// API `Money` string, e.g. "30.50". Never a double (UI-20).
  final String priceAmount;
  final String currency;
  final DateTime startsAt;
  final DateTime endsAt;
  final AppointmentStatus status;
  final AppointmentSource source;
  final String? bookedName;
  final String? notes;

  /// Online and not seen by the master yet, any status and time (BOOK-04).
  final bool unseen;

  const Appointment({
    required this.id,
    required this.clientId,
    required this.clientName,
    required this.clientPhone,
    required this.serviceId,
    required this.serviceName,
    required this.durationMinutes,
    required this.priceAmount,
    required this.currency,
    required this.startsAt,
    required this.endsAt,
    required this.status,
    required this.source,
    required this.bookedName,
    required this.notes,
    this.unseen = false,
  });

  factory Appointment.fromApi(api.Appointment a) => Appointment(
        id: a.id,
        clientId: a.client?.id,
        clientName: a.client?.name,
        clientPhone: a.client?.phoneNumber,
        serviceId: a.serviceId,
        serviceName: a.serviceName,
        durationMinutes: a.durationMinutes,
        priceAmount: a.priceAmount,
        currency: a.currency,
        startsAt: a.startsAt,
        endsAt: a.endsAt,
        status: AppointmentStatus.fromApi(a.status),
        source: AppointmentSource.fromApi(a.source),
        bookedName: a.bookedName,
        notes: a.notes,
        unseen: a.unseen,
      );

  bool get isOnline => source == AppointmentSource.online;

  /// Date-only key (Asia/Baku) for grouping and calendar dots.
  DateTime get day {
    final b = startBaku;
    return DateTime(b.year, b.month, b.day);
  }

  DateTime get startBaku => toBaku(startsAt);
  DateTime get endBaku => toBaku(endsAt);

  /// `14:00 – 15:30` in Asia/Baku.
  String get timeLabel => '${formatBakuTime(startsAt)} – ${formatBakuTime(endsAt)}';

  /// Whether the appointment has already started relative to [now]
  /// (used to gate «Tamamlandı» / «Gəlmədi», business rule for scheduled).
  bool hasStarted(DateTime now) => !startsAt.isAfter(now);

  /// Up to two uppercase initials for the avatar; «?» without a client.
  String get initials {
    final s = initialsOf(clientName ?? '');
    return s.isEmpty ? '?' : s;
  }
}
