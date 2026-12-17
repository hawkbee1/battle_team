import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_host.dart';

UnitView _unit(String id, {required String section, String team = 'blue'}) =>
    UnitView(
      unitId: id,
      unitType: 'soldier',
      sectionId: section,
      team: team,
      hp: 1,
      maxHp: 1,
    );

void main() {
  group('$BattleState.allySections', () {
    test('HQ-51 are the other sections of the team that it sees, in order, '
        'once each', () {
      final state = BattleState(
        team: 'blue',
        sectionId: 's-blue',
        units: {
          'c-1': blueCommander,
          'r-1': redSoldier,
          'a-1': _unit('a-1', section: 's-b'),
          'a-2': _unit('a-2', section: 's-a'),
          'a-3': _unit('a-3', section: 's-b'),
        },
      );

      expect(state.allySections, equals(['s-a', 's-b']));
    });

    test('HQ-51 are none when it sees no unit of another section of the '
        'team', () {
      final state = BattleState(
        team: 'blue',
        sectionId: 's-blue',
        units: {
          'c-1': blueCommander,
          'r-1': _unit('r-1', section: 's-red', team: 'red'),
        },
      );

      expect(state.allySections, isEmpty);
    });
  });
}
