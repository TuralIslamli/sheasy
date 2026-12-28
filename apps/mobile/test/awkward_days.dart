/// 11:00 in Baku on the days when «yesterday» or «tomorrow» is in another
/// week, month or year. For `withClock` in a test that depends on the date.
final awkwardDays = [
  DateTime.utc(2026, 12, 27, 7), // Sunday
  DateTime.utc(2026, 12, 28, 7), // Monday, its week ends in the next year
  DateTime.utc(2026, 12, 31, 7),
  DateTime.utc(2027, 1, 1, 7),
  DateTime.utc(2027, 2, 28, 7), // Sunday and the end of the month
  DateTime.utc(2027, 3, 1, 7), // Monday and the start of the month
];
