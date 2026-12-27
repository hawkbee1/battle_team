import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ShopState, () {
    group('weaponsFor', () {
      const rifle = RosterWeapon(weapon: 'rifle', price: 10);
      const smg = RosterWeapon(weapon: 'smg', price: 20);
      const mortar = RosterWeapon(weapon: 'mortar', price: 40);
      const state = ShopState(
        roster: Roster(
          units: [
            RosterUnit(
              unitType: 'soldier',
              category: 'infantry',
              price: 100,
              weapons: ['smg', 'rifle'],
            ),
            RosterUnit(
              unitType: 'mortar',
              category: 'infantry',
              price: 200,
              weapons: ['mortar'],
            ),
          ],
          weapons: [rifle, smg, mortar],
        ),
      );

      test("COMBAT-26 lists the weapons a type may use, in the roster's "
          'order', () {
        expect(state.weaponsFor('soldier'), equals([rifle, smg]));
        expect(state.weaponsFor('mortar'), equals([mortar]));
      });

      test('lists none for a type the roster does not sell', () {
        expect(state.weaponsFor('tank'), isEmpty);
      });

      test('lists none before the roster', () {
        expect(const ShopState().weaponsFor('soldier'), isEmpty);
      });
    });
  });
}
