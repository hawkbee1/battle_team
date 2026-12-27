import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('formatWait', () {
    test('counts seconds under a minute', () {
      expect(formatWait(Duration.zero), equals('0 s'));
      expect(formatWait(const Duration(seconds: 59)), equals('59 s'));
    });

    test('counts whole minutes from a minute to an hour', () {
      expect(formatWait(const Duration(seconds: 60)), equals('1 min'));
      expect(formatWait(const Duration(minutes: 59, seconds: 59)), '59 min');
    });

    test('counts hours with one decimal from an hour on', () {
      expect(formatWait(const Duration(hours: 1)), equals('1.0 h'));
      expect(formatWait(const Duration(minutes: 90)), equals('1.5 h'));
    });
  });

  group('formatAp', () {
    test('drops the decimal of whole AP', () {
      expect(formatAp(30), equals('30'));
      expect(formatAp(0), equals('0'));
    });

    test('keeps one decimal otherwise', () {
      expect(formatAp(2.5), equals('2.5'));
      expect(formatAp(2.25), equals('2.3'));
    });
  });
}
