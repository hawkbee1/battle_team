import 'dart:io';

import 'package:battle_rules/battle_rules.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('armyOf', () {
    test('gives the worms to the first team and the spiders to the second', () {
      expect(armyOf('team-1'), Army.worms);
      expect(armyOf('team-2'), Army.spiders);
    });

    test("reads the playtest's teams, blue and red", () {
      expect(armyOf('blue'), Army.worms);
      expect(armyOf('red'), Army.spiders);
    });

    test('has none for the other teams, or for no team', () {
      expect(armyOf('team-3'), isNull);
      expect(armyOf('team-5'), isNull);
      expect(armyOf('green'), isNull);
      expect(armyOf(null), isNull);
    });
  });

  group('armyModelOf', () {
    test("is the army's model of the unit's type", () {
      expect(armyModelOf('team-1', 'jeep'), (army: Army.worms, model: 'jeep'));
      expect(armyModelOf('red', 'scout'), (army: Army.spiders, model: 'scout'));
    });

    test('is null for a type the army has no model of', () {
      expect(armyModelOf('team-1', 'commander'), isNull);
      expect(armyModelOf('team-2', 'radio'), isNull);
    });

    test('is null for a team without an army', () {
      expect(armyModelOf('team-3', 'jeep'), isNull);
      expect(armyModelOf(null, 'scout'), isNull);
    });
  });

  group('modelOf', () {
    late UnitsData units;

    setUpAll(() {
      units = UnitsData.parse(File('plan/data/units.yaml').readAsStringSync());
    });

    bool onFoot(String type) => units.unitTypes[type]!.movementClass == 'foot';

    test('Q-SOC-20 every foot unit of every team is drawn as the toon '
        'soldier', () {
      final foot = [
        for (final MapEntry(:key, :value) in units.unitTypes.entries)
          if (value.movementClass == 'foot') key,
      ];

      expect(foot, containsAll(['commander', 'soldier', 'mortar', 'medic']));
      for (final team in ['blue', 'red', 'team-1', 'team-2', 'team-3', null]) {
        for (final type in foot) {
          expect(
            modelOf(team, type, onFoot: true),
            const SoldierModel(),
            reason: '$team $type',
          );
        }
      }
    });

    test("Q-SOC-20 the jeep and the scout of blue and red keep their army's "
        'model', () {
      for (final type in ['jeep', 'scout']) {
        expect(
          modelOf('blue', type, onFoot: onFoot(type)),
          ArmyModel(Army.worms, type),
        );
        expect(
          modelOf('red', type, onFoot: onFoot(type)),
          ArmyModel(Army.spiders, type),
        );
        expect(
          modelOf('team-3', type, onFoot: onFoot(type)),
          const VehicleModel(),
        );
      }
    });

    test('Q-SOC-20 a radio, an encampment, a helicopter and a boat are drawn '
        'as the vehicle', () {
      final types = units.unitTypes.keys.toSet();
      for (final type in ['radio', 'encampment', 'helicopter', 'boat']) {
        expect(types, contains(type));
        for (final team in ['blue', 'red', 'team-3']) {
          expect(
            modelOf(team, type, onFoot: onFoot(type)),
            const VehicleModel(),
            reason: '$team $type',
          );
        }
      }
    });
  });

  test('M7.26 a shared model holds nothing, an army model its army and '
      'type', () {
    expect(const SoldierModel().props, isEmpty);
    expect(const VehicleModel().props, isEmpty);
    expect(const ArmyModel(Army.worms, 'jeep').props, [Army.worms, 'jeep']);
  });

  test('Q-SOC-20 each army keeps only its jeep and its scout', () {
    expect(armyUnitTypes[Army.worms], {'jeep', 'scout'});
    expect(armyUnitTypes[Army.spiders], {'jeep', 'scout'});
  });
}
