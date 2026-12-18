// The DrawnModel tests build models at run time on purpose.
// ignore_for_file: prefer_const_constructors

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
      expect(
        armyModelOf('team-1', 'jeep'),
        equals(ArmyModel(Army.worms, 'jeep')),
      );
      expect(
        armyModelOf('red', 'scout'),
        equals(ArmyModel(Army.spiders, 'scout')),
      );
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

    test("decision 265 the HQ is drawn as its building, every team's", () {
      for (final team in ['blue', 'red', 'team-3', null]) {
        expect(
          modelOf(team, 'hq', onFoot: false),
          const BuildingModel('hq'),
          reason: '$team',
        );
      }
      expect(const BuildingModel('hq').name, 'building_hq');
      expect(const BuildingModel('hq'), isNot(const BuildingModel('camp')));
      expect(buildingKinds['hq'], hqKind);
    });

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
            equals(const SoldierModel()),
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
          equals(ArmyModel(Army.worms, type)),
        );
        expect(
          modelOf('red', type, onFoot: onFoot(type)),
          equals(ArmyModel(Army.spiders, type)),
        );
      }
    });

    test('Q-SOC-20 a team without an army draws its jeep and scout as the '
        'vehicle', () {
      for (final type in ['jeep', 'scout']) {
        expect(
          modelOf('team-3', type, onFoot: onFoot(type)),
          equals(const VehicleModel()),
          reason: type,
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
            equals(const VehicleModel()),
            reason: '$team $type',
          );
        }
      }
    });
  });

  group(DrawnModel, () {
    // Built at run time: two const models are one object, whose equality
    // never reads their values.
    test('M7.26 two army models of one army and type are equal', () {
      expect(
        ArmyModel(Army.worms, 'jeep'),
        equals(ArmyModel(Army.worms, 'jeep')),
      );
    });

    test('M7.26 army models of two armies or two types differ', () {
      expect(
        ArmyModel(Army.worms, 'jeep'),
        isNot(equals(ArmyModel(Army.spiders, 'jeep'))),
      );
      expect(
        ArmyModel(Army.worms, 'jeep'),
        isNot(equals(ArmyModel(Army.worms, 'scout'))),
      );
    });

    test('M7.26 each model names itself for the scene', () {
      expect(ArmyModel(Army.spiders, 'scout').name, equals('spiders_scout'));
      expect(SoldierModel().name, equals('soldier'));
      expect(VehicleModel().name, equals('vehicle'));
    });

    test('M7.26 the soldier is the soldier, and not the vehicle', () {
      expect(SoldierModel(), equals(SoldierModel()));
      expect(VehicleModel(), equals(VehicleModel()));
      expect(SoldierModel(), isNot(equals(VehicleModel())));
    });
  });

  group('armyUnitTypes', () {
    test('Q-SOC-20 each army keeps only its jeep and its scout', () {
      expect(armyUnitTypes[Army.worms], equals({'jeep', 'scout'}));
      expect(armyUnitTypes[Army.spiders], equals({'jeep', 'scout'}));
    });
  });
}
