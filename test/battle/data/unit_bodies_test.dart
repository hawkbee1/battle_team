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

    test('decision 248 reaches half the diagonal of the footprint: the '
        "HQ's 10 m square reaches 7.07 m", () {
      final bodies = UnitBodies.fromUnits(units);

      expect(bodies.reachOf('hq'), closeTo(7.071, 1e-3));
      expect(bodies.reachOf('soldier'), closeTo(0.424, 1e-3));
      expect(bodies.reachOf('unknown'), isNull);
    });

    test('decision 235 gives the hit box height of each unit type', () {
      final bodies = UnitBodies.fromUnits(units);

      for (final MapEntry(key: id, value: type) in units.unitTypes.entries) {
        expect(bodies.eyeHeightOf(id), type.hitBox.height, reason: id);
      }
    });

    group('drawScaleOf', () {
      test('decision 259 the commander is drawn 1.5 times as big', () {
        final bodies = UnitBodies.fromUnits(units);

        expect(bodies.drawScaleOf('commander'), closeTo(1.5, 1e-9));
      });

      test('decision 259 every other unit on foot is drawn at 1', () {
        final bodies = UnitBodies.fromUnits(units);
        final foot = [
          for (final id in units.unitTypes.keys)
            if (bodies.isOnFoot(id) && id != 'commander') id,
        ];

        expect(foot, containsAll(['soldier', 'medic', 'mortar', 'test_unit']));
        for (final type in foot) {
          expect(bodies.drawScaleOf(type), equals(1), reason: type);
        }
      });

      test('decision 259 a unit not on foot is drawn at 1, its model fitted '
          'to its own size', () {
        final bodies = UnitBodies.fromUnits(units);
        final others = [
          for (final id in units.unitTypes.keys)
            if (!bodies.isOnFoot(id)) id,
        ];

        expect(others, containsAll(['tank', 'jeep', 'scout', 'radio']));
        for (final type in others) {
          expect(bodies.drawScaleOf(type), equals(1), reason: type);
        }
      });

      test('M7.26 draws at 1 a type the data does not know', () {
        expect(
          UnitBodies.fromUnits(units).drawScaleOf('no_such_unit'),
          equals(1),
        );
      });

      test("M7.26 draws at 1 when the soldier's height is unknown", () {
        const bodies = UnitBodies({'commander': 2.7}, onFoot: {'commander'});

        expect(bodies.drawScaleOf('commander'), equals(1));
      });
    });

    test("decision 259 the commander's hit volume is 0.9 × 0.9 × 2.7 m", () {
      final box = units.unitTypes['commander']!.hitBox;

      expect((box.width, box.length, box.height), equals((0.9, 0.9, 2.7)));
    });

    test("decision 259 the commander's eyes are at 2.7 m, the top of his hit "
        'volume', () {
      expect(UnitBodies.fromUnits(units).eyeHeightOf('commander'), equals(2.7));
    });

    test('Q-SOC-20 a unit is on foot when its movement class is foot', () {
      final bodies = UnitBodies.fromUnits(units);

      for (final MapEntry(key: id, value: type) in units.unitTypes.entries) {
        expect(
          bodies.isOnFoot(id),
          equals(type.movement.movementClass == 'foot'),
          reason: id,
        );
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
