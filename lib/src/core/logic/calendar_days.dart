/// Day arithmetic on calendar fields. A local day is 23 or 25 hours long where
/// clocks change, so adding or counting fixed 24-hour spans lands on the wrong
/// date there.
library;

/// [date] moved by [days] calendar days, at the same time of day.
DateTime addDays(DateTime date, int days) => DateTime(
  date.year,
  date.month,
  date.day + days,
  date.hour,
  date.minute,
  date.second,
  date.millisecond,
  date.microsecond,
);

/// How many calendar days [to] is after [from], whatever their times of day.
int calendarDaysBetween(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;
