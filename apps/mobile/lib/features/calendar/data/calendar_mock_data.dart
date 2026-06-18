import 'package:sheasy/features/calendar/domain/appointment.dart';

/// Mock appointments spread across the previous, current and next week
/// relative to [today]. Covers all four statuses with varied clients,
/// services and AZN prices. No backend — UI-only data (UI-02).
List<Appointment> buildMockAppointments(DateTime today) {
  final base = DateTime(today.year, today.month, today.day);

  Appointment make(
    String id,
    int dayOffset,
    int startHour,
    int startMinute,
    int durationMinutes,
    String client,
    String service,
    int price,
    AppointmentStatus status,
  ) {
    final start = base.add(
      Duration(days: dayOffset, hours: startHour, minutes: startMinute),
    );
    return Appointment(
      id: id,
      clientName: client,
      service: service,
      start: start,
      end: start.add(Duration(minutes: durationMinutes)),
      priceAzn: price,
      status: status,
    );
  }

  return [
    // Today — matches the Figma frame (3 scheduled, 55 + 30 + 90 = 175 ₼).
    make('a1', 0, 14, 0, 90, 'Könül Rəhimova', 'Manikür + Örtük', 55,
        AppointmentStatus.scheduled),
    make('a2', 0, 16, 0, 45, 'Murad Əliyev', 'Kişi saç kəsimi', 30,
        AppointmentStatus.scheduled),
    make('a3', 0, 17, 30, 120, 'Leyla Məmmədova', 'Saç boyama', 90,
        AppointmentStatus.scheduled),

    // Yesterday — completed + cancelled.
    make('a4', -1, 10, 0, 60, 'Aysel Hüseynova', 'Pedikür', 45,
        AppointmentStatus.completed),
    make('a5', -1, 12, 30, 30, 'Rəşad Quliyev', 'Saqqal düzəltmə', 20,
        AppointmentStatus.cancelled),

    // Two days ago — no-show.
    make('a6', -2, 15, 0, 60, 'Nigar Əliyeva', 'Kirpik uzatma', 70,
        AppointmentStatus.noShow),

    // Tomorrow — scheduled + completed.
    make('a7', 1, 11, 0, 90, 'Tural İsmayılov', 'Üz təmizliyi', 60,
        AppointmentStatus.scheduled),
    make('a8', 1, 13, 0, 45, 'Günel Babayeva', 'Manikür', 35,
        AppointmentStatus.completed),

    // Two days ahead.
    make('a9', 2, 9, 30, 60, 'Elvin Məmmədov', 'Bərbər', 25,
        AppointmentStatus.scheduled),

    // Previous week.
    make('a10', -7, 16, 0, 120, 'Səbinə Əhmədova', 'Makiyaj', 80,
        AppointmentStatus.completed),

    // Next week.
    make('a11', 7, 18, 0, 60, 'Orxan Vəliyev', 'Saç kəsimi', 30,
        AppointmentStatus.scheduled),
  ];
}
