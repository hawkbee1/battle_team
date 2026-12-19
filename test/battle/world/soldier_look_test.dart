import 'dart:io';

import 'package:battle_rules/battle_rules.dart';
import 'package:battle_team/battle/world/glide.dart';
import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('weaponModelOf', () {
    test('M7.26 a rifle is held as the AK', () {
      expect(weaponModelOf('rifle'), equals('AK'));
    });

    test('M7.26 a machine gun is held as the SMG', () {
      expect(weaponModelOf('machine_gun'), equals('SMG'));
    });

    test('M7.26 an anti-tank weapon is held as the rocket launcher', () {
      expect(weaponModelOf('anti_tank'), equals('RocketLauncher'));
    });

    test('M7.26 an anti-air weapon is held as the rocket launcher', () {
      expect(weaponModelOf('anti_air'), equals('RocketLauncher'));
    });

    test('M7.26 a mortar is held as the grenade launcher', () {
      expect(weaponModelOf('mortar'), equals('GrenadeLauncher'));
    });

    test('M7.26 an explosive is held as the shovel', () {
      expect(weaponModelOf('explosive'), equals('Shovel'));
    });

    test('M7.26 an unarmed unit holds nothing', () {
      expect(weaponModelOf(null), isNull);
    });

    test('M7.26 an unknown weapon is held as an empty hand', () {
      expect(weaponModelOf('catapult'), isNull);
    });

    test('M7.26 the table names only the five weapons the model keeps', () {
      expect(
        soldierWeaponModels.values.toSet(),
        equals({'AK', 'SMG', 'RocketLauncher', 'GrenadeLauncher', 'Shovel'}),
      );
    });

    test('M7.26 every weapon a unit on foot may hold has a model', () {
      final units = UnitsData.parse(
        File('plan/data/units.yaml').readAsStringSync(),
      );
      final weapons = {
        for (final type in units.unitTypes.values)
          if (type.movement.movementClass == 'foot') ...[
            ?type.weapons.defaultWeapon,
            ...type.weapons.allowed,
          ],
      };

      expect(weapons, isNotEmpty);
      for (final weapon in weapons) {
        expect(weaponModelOf(weapon), isNotNull, reason: weapon);
      }
    });
  });

  group('soldierClipOf', () {
    test('M7.26 a near unit runs with Run_Gun while it moves', () {
      final clip = soldierClipOf(moving: true, weaponModel: 'AK');

      expect(clip, equals(SoldierClip.runGun));
      expect(clip.animation, equals('Run_Gun'));
    });

    test('M7.26 an unarmed unit runs with Run', () {
      final clip = soldierClipOf(moving: true, weaponModel: null);

      expect(clip, equals(SoldierClip.run));
      expect(clip.animation, equals('Run'));
    });

    test('M7.26 it plays Idle when it arrives', () {
      final glide = Glide(Vector3.zero())
        ..retarget([Vector3.zero(), Vector3(10, 0, 0)], now: 0, seconds: 2);

      final clip = soldierClipOf(
        moving: glide.isMovingAt(2),
        weaponModel: 'AK',
      );

      expect(clip, equals(SoldierClip.idle));
      expect(clip.animation, equals('Idle'));
    });

    test('M7.26 an unarmed unit standing plays Idle', () {
      expect(
        soldierClipOf(moving: false, weaponModel: null),
        equals(SoldierClip.idle),
      );
    });
  });

  group('animatesAt', () {
    test('M7.26 a near unit on foot animates', () {
      expect(
        animatesAt(onFoot: true, level: UnitLevel.near, insideEye: false),
        isTrue,
      );
    });

    test('M7.26 a far unit never animates', () {
      expect(
        animatesAt(onFoot: true, level: UnitLevel.far, insideEye: false),
        isFalse,
      );
    });

    test('M7.26 the unit the eye is inside never animates', () {
      expect(
        animatesAt(onFoot: true, level: UnitLevel.near, insideEye: true),
        isFalse,
      );
    });

    test('M7.26 a vehicle never animates', () {
      expect(
        animatesAt(onFoot: false, level: UnitLevel.near, insideEye: false),
        isFalse,
      );
    });
  });
}
