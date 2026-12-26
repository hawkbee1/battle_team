import 'package:battle_team/battle/world/relic_statues.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('relicStatueOf', () {
    test('gives a relic the same statue on every load', () {
      expect(
        relicStatueOf(battleId: 'b-1', relicId: 'relic-1'),
        equals(relicStatueOf(battleId: 'b-1', relicId: 'relic-1')),
      );
    });

    test('draws by FNV-1a over the battle and the relic', () {
      // FNV-1a: "b-2/relic-1" 0xfd2846a8, "b-2/relic-2" 0x00284b61,
      // "b-2/relic-3" 0xff2849ce, which are 0, 2 and 1 modulo 3.
      expect([
        for (var relic = 1; relic <= 3; relic++)
          relicStatueOf(battleId: 'b-2', relicId: 'relic-$relic'),
      ], equals(['zeus_artemision', 'doryphoros', 'graf_salm']));
    });

    test('draws again in another battle', () {
      // FNV-1a: "b-1/relic-1" 0x1501750d, 2 modulo 3.
      expect(
        relicStatueOf(battleId: 'b-1', relicId: 'relic-1'),
        equals('doryphoros'),
      );
    });

    test('draws every statue over the relics of many battles', () {
      expect({
        for (var battle = 1; battle <= 20; battle++)
          for (var relic = 1; relic <= 8; relic++)
            relicStatueOf(battleId: 'b-$battle', relicId: 'relic-$relic'),
      }, equals(relicStatueNames.toSet()));
    });
  });
}
