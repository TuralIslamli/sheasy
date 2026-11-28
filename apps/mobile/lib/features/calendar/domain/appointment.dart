enum AppointmentStatus { scheduled, completed, cancelled, noShow }

class Appointment {
  final String id;
  final String clientName;
  final String service;
  final DateTime start;
  final DateTime end;
  final int priceAzn;
  final AppointmentStatus status;

  const Appointment({
    required this.id,
    required this.clientName,
    required this.service,
    required this.start,
    required this.end,
    required this.priceAzn,
    required this.status,
  });

  /// Date-only key for grouping by day.
  DateTime get day => DateTime(start.year, start.month, start.day);

  Duration get duration => end.difference(start);

  /// e.g. `14:00 – 15:30`
  String get timeLabel => '${_hhmm(start)} – ${_hhmm(end)}';

  /// e.g. `1s 30d`, `45d`, `2s` (s = saat, d = dəqiqə).
  String get durationLabel {
    final total = duration.inMinutes;
    final h = total ~/ 60;
    final m = total % 60;
    final parts = <String>[];
    if (h > 0) parts.add('${h}s');
    if (m > 0) parts.add('${m}d');
    return parts.isEmpty ? '0d' : parts.join(' ');
  }

  /// Up to two uppercase initials for the avatar fallback.
  String get initials {
    final words = clientName.trim().split(RegExp(r'\s+'));
    final buffer = StringBuffer();
    for (final word in words.take(2)) {
      if (word.isNotEmpty) buffer.write(word[0].toUpperCase());
    }
    return buffer.isEmpty ? '?' : buffer.toString();
  }

  static String _hhmm(DateTime t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}
