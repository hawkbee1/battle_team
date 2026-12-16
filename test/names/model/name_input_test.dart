import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(NameInput, () {
    test('a pure input holds the current name', () {
      const input = NameInput.pure('Joe');

      expect(input.isPure, isTrue);
      expect(input.isValid, isTrue);
      expect(input.displayError, isNull);
    });

    test('Q-UNIT-34 a typed name is given trimmed', () {
      const input = NameInput.dirty('  Big Joe ');

      expect(input.isValid, isTrue);
      expect(input.name, equals('Big Joe'));
    });

    test('Q-UNIT-34 a name of spaces is empty', () {
      expect(const NameInput.dirty('   ').error, equals(NameInputError.empty));
    });

    test('Q-UNIT-34 a name over $maxNameLength characters once trimmed is '
        'too long', () {
      expect(NameInput.dirty(' ${'x' * maxNameLength} ').error, isNull);
      expect(
        NameInput.dirty('x' * (maxNameLength + 1)).error,
        equals(NameInputError.tooLong),
      );
    });

    test('Q-UNIT-34 a control or format character is hidden text', () {
      expect(
        const NameInput.dirty('a\tb').error,
        equals(NameInputError.hidden),
      );
      expect(
        const NameInput.dirty('Joe\u202ex').error,
        equals(NameInputError.hidden),
      );
    });
  });
}
