// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_team/shop/bloc/shop_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(ShopEvent, () {
    test('ShopSubscriptionRequested equals another with what it holds', () {
      expect(ShopSubscriptionRequested(), equals(ShopSubscriptionRequested()));
    });
    test('ShopTicked equals another with what it holds', () {
      expect(ShopTicked(), equals(ShopTicked()));
    });
    test('ShopUnitPurchaseRequested equals another with what it holds', () {
      expect(
        ShopUnitPurchaseRequested('soldier'),
        equals(ShopUnitPurchaseRequested('soldier')),
      );
      expect(
        ShopUnitPurchaseRequested('soldier'),
        isNot(equals(ShopUnitPurchaseRequested('radio'))),
      );
    });
    test('ShopWeaponPurchaseRequested equals another with what it holds', () {
      expect(
        ShopWeaponPurchaseRequested('rifle'),
        equals(ShopWeaponPurchaseRequested('rifle')),
      );
      expect(
        ShopWeaponPurchaseRequested('rifle'),
        isNot(equals(ShopWeaponPurchaseRequested('smg'))),
      );
    });
  });
}
