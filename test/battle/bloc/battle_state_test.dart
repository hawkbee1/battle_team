import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/units.dart';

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

  group('decision 265 the units the player selects and orders', () {
    final own = ownUnit('own-1');
    final ally = ownUnit('ally-1', sectionId: 's-ally');
    final hq = hqUnit('blue');
    final enemyHq = hqUnit('red');
    final enemy = redUnit('red-1');

    BattleState stateOf({bool managesHq = false}) => BattleState(
      team: 'blue',
      sectionId: 's-blue',
      managesHq: managesHq,
      units: {
        for (final unit in [own, ally, hq, enemyHq, enemy]) unit.unitId: unit,
      },
    );

    test('teamUnits are the units its team owns: its own HQ only', () {
      expect(stateOf().teamUnits, equals([hq]));
    });

    test("selects the section's units and its team's HQ", () {
      final state = stateOf();

      expect(state.selects(own), isTrue);
      expect(state.selects(hq), isTrue);
    });

    test("selects no ally's unit, no enemy and no enemy HQ", () {
      final state = stateOf();

      expect(state.selects(ally), isFalse);
      expect(state.selects(enemy), isFalse);
      expect(state.selects(enemyHq), isFalse);
    });

    test('HQ-09 orders the HQ only while the player manages it', () {
      expect(stateOf().orders(hq), isFalse);
      expect(stateOf(managesHq: true).orders(hq), isTrue);
      expect(stateOf().orders(own), isTrue);
    });

    group('canAct', () {
      test('is true for a unit the player orders, alive and deployed', () {
        expect(stateOf().canAct(own), isTrue);
      });

      test('is false for no unit', () {
        expect(stateOf().canAct(null), isFalse);
      });

      test('is false for a unit the player does not order', () {
        expect(stateOf().canAct(hq), isFalse);
        expect(stateOf().canAct(enemy), isFalse);
      });

      test('is false for a dead unit', () {
        final dead = UnitView(
          unitId: own.unitId,
          unitType: own.unitType,
          sectionId: own.sectionId,
          team: own.team,
          hp: 0,
          maxHp: own.maxHp,
          position: own.position,
          private: own.private,
        );

        expect(stateOf().canAct(dead), isFalse);
      });

      test('is false for a unit not deployed', () {
        expect(
          stateOf().canAct(ownUnit('stored-1', place: UnitPlace.stored)),
          isFalse,
        );
      });
    });
  });
}
