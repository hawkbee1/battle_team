import 'package:battle_rules/battle_rules.dart';
import 'package:battle_team/battle/data/order_checks.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/unit_stats/model/unit_type_stats.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late UnitStatsBook book;

  setUpAll(() async {
    // The plan's own files, bundled as the app's assets (decision 3).
    book = UnitStatsBook.fromData(
      units: UnitsData.parse(await rootBundle.loadString(unitsAsset)),
      combat: CombatData.parse(await rootBundle.loadString(combatAsset)),
    );
  });

  group(UnitStatsBook, () {
    test('M7.33 reads the soldier of the plan', () {
      expect(
        book.of('soldier'),
        isA<UnitTypeStats>()
            .having((stats) => stats.hp, 'hp', 100)
            .having((stats) => stats.apMax, 'apMax', 30)
            .having((stats) => stats.apPerM, 'apPerM', 1)
            .having((stats) => stats.moveSpeedMps, 'moveSpeedMps', 5)
            .having((stats) => stats.sightM, 'sightM', 30)
            .having((stats) => stats.camouflageM, 'camouflageM', 10)
            .having((stats) => stats.attack, 'attack', 12)
            .having((stats) => stats.defense, 'defense', 5)
            .having((stats) => stats.buyLevel, 'buyLevel', 1)
            .having((stats) => stats.defaultWeapon, 'defaultWeapon', 'rifle'),
      );
    });

    test('M7.33 lists every weapon a type may hold with its own values', () {
      final weapons = book.of('soldier')!.weapons;

      expect(weapons.map((weapon) => weapon.id), [
        'rifle',
        'machine_gun',
        'anti_tank',
        'anti_air',
      ]);
      expect(
        weapons.first,
        const WeaponStats(
          id: 'rifle',
          rangeM: 30,
          damage: 12,
          apPerShot: 5,
          magazine: 10,
        ),
      );
    });

    test('M7.33 reads the commander and the mortar', () {
      expect(book.of('commander')?.hp, 200);
      expect(book.of('commander')?.weapons.map((weapon) => weapon.id), [
        'rifle',
        'machine_gun',
      ]);
      expect(
        book.of('mortar')?.weapons.single,
        const WeaponStats(
          id: 'mortar',
          rangeM: 800,
          damage: 30,
          apPerShot: 10,
          magazine: 1,
        ),
      );
    });

    test('M7.33 the HQ is never bought and holds no weapon', () {
      final hq = book.of('hq')!;

      expect(hq.buyLevel, isNull);
      expect(hq.defaultWeapon, isNull);
      expect(hq.weapons, isEmpty);
      expect(hq.sightM, 30);
    });

    test('M7.33 the same type read twice has equal values', () {
      expect(book.of('mortar'), testUnitStats().of('mortar'));
      expect(book.of('mortar'), isNot(book.of('soldier')));
    });

    test('M7.33 an unknown type has no values', () {
      expect(book.of('no_such_unit'), isNull);
    });
  });
}
