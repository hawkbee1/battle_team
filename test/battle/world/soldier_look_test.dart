import 'package:battle_team/battle/world/glide.dart';
import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vector_math/vector_math.dart';

void main() {
  group('weaponModelOf', () {
    test('M7.26 a rifle is held as the AK', () {
      expect(weaponModelOf('rifle'), 'AK');
    });

    test('M7.26 a machine gun is held as the SMG', () {
      expect(weaponModelOf('machine_gun'), 'SMG');
    });

    test('M7.26 an anti-tank weapon is held as the rocket launcher', () {
      expect(weaponModelOf('anti_tank'), 'RocketLauncher');
    });

    test('M7.26 an anti-air weapon is held as the rocket launcher', () {
      expect(weaponModelOf('anti_air'), 'RocketLauncher');
    });

    test('M7.26 a mortar is held as the grenade launcher', () {
      expect(weaponModelOf('mortar'), 'GrenadeLauncher');
    });

    test('M7.26 an explosive is held as the shovel', () {
      expect(weaponModelOf('explosive'), 'Shovel');
    });

    test('M7.26 an unarmed unit holds nothing', () {
      expect(weaponModelOf(null), isNull);
    });

    test('M7.26 an unknown weapon is held as an empty hand', () {
      expect(weaponModelOf('catapult'), isNull);
    });

    test('M7.26 the table names only the five weapons the model keeps', () {
      expect(soldierWeaponModels.values.toSet(), {
        'AK',
        'SMG',
        'RocketLauncher',
        'GrenadeLauncher',
        'Shovel',
      });
    });
  });

  group('soldierClipOf', () {
    /// A glide of 10 m east, from 0 s to 2 s.
    Glide running() =>
        Glide(Vector3.zero())
          ..retarget([Vector3.zero(), Vector3(10, 0, 0)], now: 0, seconds: 2);

    test('M7.26 a near unit runs with Run_Gun while it moves', () {
      final glide = running();

      final clip = soldierClipOf(
        moving: glide.isMovingAt(1),
        weaponModel: weaponModelOf('rifle'),
      );

      expect(clip, SoldierClip.runGun);
      expect(clip.animation, 'Run_Gun');
    });

    test('M7.26 an unarmed unit runs with Run', () {
      final clip = soldierClipOf(
        moving: running().isMovingAt(1),
        weaponModel: weaponModelOf(null),
      );

      expect(clip, SoldierClip.run);
      expect(clip.animation, 'Run');
    });

    test('M7.26 it plays Idle when it arrives', () {
      final glide = running();

      final clip = soldierClipOf(
        moving: glide.isMovingAt(2),
        weaponModel: weaponModelOf('rifle'),
      );

      expect(clip, SoldierClip.idle);
      expect(clip.animation, 'Idle');
    });

    test('M7.26 a unit that never moved stands', () {
      final glide = Glide(Vector3(5, 0, 5));

      expect(
        soldierClipOf(moving: glide.isMovingAt(0), weaponModel: 'AK'),
        SoldierClip.idle,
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
