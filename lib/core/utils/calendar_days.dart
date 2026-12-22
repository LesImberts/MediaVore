/// Number of calendar days from [from] to [to] in the device's local time
/// zone (negative if [to] is before [from]). Independent of the time of
/// day and of DST: 23:00 -> 01:00 next day is 1.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  // UTC days are exactly 24 h, so the difference between the two midnights is
  // exact even when the local day in between is 23 h or 25 h.
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
