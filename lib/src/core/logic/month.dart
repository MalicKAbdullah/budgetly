/// Days left in [today]'s month. Today counts: money left today is still
/// spendable today.
int daysLeftInMonth(DateTime today) =>
    DateTime(today.year, today.month + 1, 0).day - today.day + 1;
