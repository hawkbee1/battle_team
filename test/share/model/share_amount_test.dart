import 'package:battle_team/share/model/share_amount.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ShareAmount, () {
    test('is a whole amount above zero', () {
      const amount = ShareAmount.dirty('120');

      expect(amount.isValid, isTrue);
      expect(amount.amount, equals(120));
    });

    test('is nothing to send when empty or zero', () {
      expect(
        const ShareAmount.dirty().error,
        equals(ShareAmountError.notPositive),
      );
      expect(
        const ShareAmount.dirty('0').error,
        equals(ShareAmountError.notPositive),
      );
    });

    test('is no number with anything but digits', () {
      expect(
        const ShareAmount.dirty('-5').error,
        equals(ShareAmountError.notANumber),
      );
      expect(
        const ShareAmount.dirty('1.5').error,
        equals(ShareAmountError.notANumber),
      );
    });

    test('is too long past the most digits', () {
      expect(const ShareAmount.dirty('123456789').isValid, isTrue);
      expect(
        const ShareAmount.dirty('1234567890').error,
        equals(ShareAmountError.tooLong),
      );
    });

    test('shows no error before the player types', () {
      expect(const ShareAmount.pure().displayError, isNull);
    });
  });
}
