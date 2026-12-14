import 'dart:io';

import 'package:battle_rules/battle_rules.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(UnitBodies, () {
    late UnitsData units;

    setUpAll(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      units = UnitsData.parse(File('plan/data/units.yaml').readAsStringSync());
    });

    test('decision 235 gives the hit box height of each unit type', () {
      final bodies = UnitBodies.fromUnits(units);

      for (final MapEntry(key: id, value: type) in units.unitTypes.entries) {
        expect(bodies.eyeHeightOf(id), type.hitBox.height, reason: id);
      }
    });

    test('decision 259 the commander is drawn 1.5 times as big', () {
      final bodies = UnitBodies.fromUnits(units);

      expect(bodies.drawScaleOf('commander'), closeTo(1.5, 1e-9));
    });

    test('decision 259 a soldier, and every other unit on foot, is drawn at '
        '1', () {
      final bodies = UnitBodies.fromUnits(units);

      for (final type in ['soldier', 'engineer', 'medic', 'mortar']) {
        expect(bodies.drawScaleOf(type), 1, reason: type);
      }
    });

    test("decision 259 the commander's hit volume is 0.9 × 0.9 × 2.7 m", () {
      final box = units.unitTypes['commander']!.hitBox;

      expect((box.width, box.length, box.height), (0.9, 0.9, 2.7));
      expect(UnitBodies.fromUnits(units).eyeHeightOf('commander'), 2.7);
    });

    test(
      'M7.26 draws at 1 a type whose height or the soldier\'s is unknown',
      () {
        expect(UnitBodies.fromUnits(units).drawScaleOf('no_such_unit'), 1);
        expect(
          const UnitBodies({'commander': 2.7}).drawScaleOf('commander'),
          1,
        );
      },
    );

    test('Q-SOC-20 a unit is on foot when its movement class is foot', () {
      final bodies = UnitBodies.fromUnits(units);

      for (final MapEntry(key: id, value: type) in units.unitTypes.entries) {
        expect(bodies.isOnFoot(id), type.movementClass == 'foot', reason: id);
      }
      expect(bodies.isOnFoot('commander'), isTrue);
      expect(bodies.isOnFoot('jeep'), isFalse);
      expect(bodies.isOnFoot('no_such_unit'), isFalse);
    });

    test('M7.4 knows no body for a type the data does not name', () {
      expect(UnitBodies.fromUnits(units).eyeHeightOf('no_such_unit'), isNull);
    });

    test('M7.4 loads the plan file the app bundles', () async {
      final bodies = await loadUnitBodies(rootBundle);

      expect(unitsAsset, 'plan/data/units.yaml');
      for (final MapEntry(key: id, value: type) in units.unitTypes.entries) {
        expect(bodies.eyeHeightOf(id), type.hitBox.height, reason: id);
      }
    });
  });
}
