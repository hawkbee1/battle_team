import 'package:battle_team/clock/battle_time.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('remainingOf', () {
    const until = Duration(minutes: 5);

    test('is the time left until then', () {
      expect(
        remainingOf(until, const Duration(minutes: 3)),
        equals(const Duration(minutes: 2)),
      );
    });

    test('is none at the time itself', () {
      expect(remainingOf(until, until), equals(Duration.zero));
    });

    test('is none once the time is past', () {
      expect(
        remainingOf(until, const Duration(minutes: 6)),
        equals(Duration.zero),
      );
    });

    test("is none before the host's first message", () {
      expect(remainingOf(until, null), equals(Duration.zero));
    });
  });
}
