import 'package:battle_team/battle/world/relic_statues.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('relicStatueOf', () {
    test('gives the numbered relics the statues in turn', () {
      expect(
        [for (var i = 1; i <= 8; i++) relicStatueOf('relic-$i')],
        equals([
          'zeus_artemision',
          'graf_salm',
          'doryphoros',
          'zeus_artemision',
          'graf_salm',
          'doryphoros',
          'zeus_artemision',
          'graf_salm',
        ]),
      );
    });

    test('picks a statue for an id without a number', () {
      expect(relicStatueNames, contains(relicStatueOf('north')));
    });

    test('picks a statue for an id ending in 0', () {
      expect(relicStatueNames, contains(relicStatueOf('relic-0')));
    });

    test('gives the same id the same statue every time', () {
      expect(relicStatueOf('north'), equals(relicStatueOf('north')));
      expect(relicStatueOf('relic-5'), equals(relicStatueOf('relic-5')));
    });

    test('picks by FNV-1a for an id without a number', () {
      // FNV-1a: west 0xeae949ae, a 0xe40c292c, north 0xdaef9304, which are
      // 0, 1 and 2 modulo 3.
      expect([
        for (final id in ['west', 'a', 'north']) relicStatueOf(id),
      ], equals(relicStatueNames));
    });
  });
}
