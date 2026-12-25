import 'package:budgetly/src/core/money/money.dart';
import 'package:budgetly/src/features/capture/split_draft.dart';
import 'package:budgetly/src/features/transactions/split_fields.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final code in ['JPY', 'USD', 'KWD']) {
    final currency = Currencies.byCode(code);

    group(code, () {
      test('the editor splits evenly to the last minor unit', () {
        final draft = SplitDraft(currency)
          ..add('a')
          ..add('b')
          ..add('c');
        addTearDown(draft.dispose);
        draft.share.text = '1000';
        draft.splitEvenly();
        final total = Money.parse('1000', currency)!;
        expect(draft.shareMinor, total);
        expect(draft.unassignedMinor, 0);
        expect(
          draft.toSplits().fold<int>(0, (s, p) => s + p.amountMinor),
          total,
        );
        expect(draft.validate(paidMinor: total), isNull);
      });

      test('percentages divide a capture without drifting', () {
        final total = Money.parse('1000', currency)!;
        final draft = CaptureSplitDraft(currency)
          ..start(totalMinor: total, categoryId: 'c')
          ..addPerson('a')
          ..addPerson('b');
        addTearDown(draft.dispose);
        draft.input = PeopleInput.percent;
        for (final row in draft.people) {
          row.amount.text = '33.33';
        }
        final parts = draft.peopleMinor(total);
        final expected = (total * 3333 / 10000);
        for (final part in parts) {
          expect((part - expected).abs(), lessThan(1));
        }
        draft.categories.single.amount.text = Money.toInput(
          total - parts.first - parts.last,
          currency,
        );
        expect(draft.validate(total), isNull);
        draft.setInput(PeopleInput.amount, total);
        expect(draft.peopleMinor(total), parts);
      });
    });
  }

  test('an amount too fine for the currency blocks the split', () {
    final draft = SplitDraft(Currencies.byCode('JPY'))..add('a');
    addTearDown(draft.dispose);
    draft.share.text = '10.5';
    expect(draft.validate(paidMinor: 100), 'JPY has no decimal places.');
  });
}
