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
      expect(armyModelOf('red', 'commander'), (
        army: Army.spiders,
        model: 'commander',
      ));
    });

    test('draws a medic as a soldier and a test unit as an engineer', () {
      expect(armyModelOf('team-1', 'medic'), (
        army: Army.worms,
        model: 'soldier',
      ));
      expect(armyModelOf('team-2', 'medic'), (
        army: Army.spiders,
        model: 'soldier',
      ));
      expect(armyModelOf('blue', 'test_unit'), (
        army: Army.worms,
        model: 'engineer',
      ));
      expect(armyModelOf('team-2', 'test_unit'), (
        army: Army.spiders,
        model: 'engineer',
      ));
    });

    test('is null for a type the army has no model of', () {
      expect(armyModelOf('team-1', 'tank'), isNull);
      expect(armyModelOf('team-2', 'radio'), isNull);
    });

    test('is null for a team without an army', () {
      expect(armyModelOf('team-3', 'jeep'), isNull);
      expect(armyModelOf(null, 'commander'), isNull);
    });
  });

  test('each army has a model of the units the designer made for it', () {
    expect(armyUnitTypes[Army.worms], {
      'commander',
      'soldier',
      'engineer',
      'jeep',
      'mortar',
      'scout',
    });
    expect(armyUnitTypes[Army.spiders], {
      'commander',
      'soldier',
      'engineer',
      'jeep',
      'mortar',
      'scout',
    });
  });
}
