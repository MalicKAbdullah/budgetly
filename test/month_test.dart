import 'package:budgetly/src/core/logic/month.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('today counts as a day left', () {
    expect(daysLeftInMonth(DateTime(2026, 12, 18)), 14);
    expect(daysLeftInMonth(DateTime(2026, 12, 31)), 1);
    expect(daysLeftInMonth(DateTime(2028, 2, 1)), 29);
  });
}
