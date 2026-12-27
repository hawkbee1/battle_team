// Events made at run time, not as constants: their equality is what
// mocked blocs are verified with.
// ignore_for_file: prefer_const_constructors

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_host.dart';

void main() {
  group(BattleBlocEvent, () {
    test('BattleSubscriptionRequested equals another with what it holds', () {
      expect(
        BattleSubscriptionRequested(),
        equals(BattleSubscriptionRequested()),
      );
    });
    test('BattleTicked equals another with what it holds', () {
      expect(BattleTicked(), equals(BattleTicked()));
    });
    test('BattleUnitSelected equals another with what it holds', () {
      expect(BattleUnitSelected('u-1'), equals(BattleUnitSelected('u-1')));
      expect(
        BattleUnitSelected('u-1'),
        isNot(equals(BattleUnitSelected('u-2'))),
      );
    });
    test('BattleFirstPersonEntered equals another with what it holds', () {
      expect(BattleFirstPersonEntered(), equals(BattleFirstPersonEntered()));
    });
    test('BattleFirstPersonLeft equals another with what it holds', () {
      expect(BattleFirstPersonLeft(), equals(BattleFirstPersonLeft()));
    });
    test('BattleMovePreviewRequested equals another with what it holds', () {
      expect(
        BattleMovePreviewRequested(Position(1, 2, 3)),
        equals(BattleMovePreviewRequested(Position(1, 2, 3))),
      );
      expect(
        BattleMovePreviewRequested(Position(1, 2, 3)),
        isNot(equals(BattleMovePreviewRequested(Position(1, 2, 4)))),
      );
    });
    test('BattleMoveConfirmed equals another with what it holds', () {
      expect(BattleMoveConfirmed(), equals(BattleMoveConfirmed()));
    });
    test('BattleMoveCancelled equals another with what it holds', () {
      expect(BattleMoveCancelled(), equals(BattleMoveCancelled()));
    });
    test('BattleActionChosen equals another with what it holds', () {
      expect(
        BattleActionChosen(UnitAction.fire),
        equals(BattleActionChosen(UnitAction.fire)),
      );
      expect(
        BattleActionChosen(UnitAction.fire),
        isNot(equals(BattleActionChosen(UnitAction.move))),
      );
    });
    test('BattleAimed equals another with what it holds', () {
      expect(
        BattleAimed(AimPoint(unitId: 'r-1')),
        equals(BattleAimed(AimPoint(unitId: 'r-1'))),
      );
      expect(
        BattleAimed(AimPoint(unitId: 'r-1')),
        isNot(equals(BattleAimed(AimPoint(unitId: 'r-2')))),
      );
    });
    test('BattleHovered equals another with what it holds', () {
      expect(BattleHovered(null), equals(BattleHovered(null)));
      expect(
        BattleHovered(null),
        isNot(equals(BattleHovered(AimPoint(relicId: 'relic-1')))),
      );
    });
    test('BattleTapped equals another with what it holds', () {
      expect(
        BattleTapped(BattlePick(unitId: 'u-1')),
        equals(BattleTapped(BattlePick(unitId: 'u-1'))),
      );
      expect(
        BattleTapped(BattlePick(unitId: 'u-1')),
        isNot(
          equals(BattleTapped(BattlePick(unitId: 'u-1'), firstPerson: true)),
        ),
      );
    });
    test('BattlePressed equals another with what it holds', () {
      expect(
        BattlePressed(BattlePick(enemyId: 'r-1')),
        equals(BattlePressed(BattlePick(enemyId: 'r-1'))),
      );
      expect(
        BattlePressed(BattlePick(enemyId: 'r-1')),
        isNot(equals(BattlePressed(BattlePick(relicId: 'relic-1')))),
      );
    });
    test('BattlePointed equals another with what it holds', () {
      expect(
        BattlePointed(BattlePick(place: Position(1, 2, 3))),
        equals(BattlePointed(BattlePick(place: Position(1, 2, 3)))),
      );
      expect(
        BattlePointed(BattlePick(place: Position(1, 2, 3))),
        isNot(equals(BattlePointed(BattlePick(place: Position(3, 2, 1))))),
      );
    });
    test('BattleConfirmed equals another with what it holds', () {
      expect(BattleConfirmed(), equals(BattleConfirmed()));
    });
    test('BattleEscaped equals another with what it holds', () {
      expect(BattleEscaped(), equals(BattleEscaped()));
    });
    test('BattlePlaceMenuOpened equals another with what it holds', () {
      expect(
        BattlePlaceMenuOpened(Position(1, 2, 3)),
        equals(BattlePlaceMenuOpened(Position(1, 2, 3))),
      );
      expect(
        BattlePlaceMenuOpened(Position(1, 2, 3)),
        isNot(
          equals(
            BattlePlaceMenuOpened(Position(1, 2, 3), unitAt: blueCommander),
          ),
        ),
      );
    });
    test('BattlePlaceMenuClosed equals another with what it holds', () {
      expect(BattlePlaceMenuClosed(), equals(BattlePlaceMenuClosed()));
    });
    test('BattlePlaceOptionChosen equals another with what it holds', () {
      expect(
        BattlePlaceOptionChosen(
          PlaceOption(
            action: UnitAction.move,
            point: AimPoint(unitId: 'u-1'),
          ),
        ),
        equals(
          BattlePlaceOptionChosen(
            PlaceOption(
              action: UnitAction.move,
              point: AimPoint(unitId: 'u-1'),
            ),
          ),
        ),
      );
      expect(
        BattlePlaceOptionChosen(
          PlaceOption(
            action: UnitAction.move,
            point: AimPoint(unitId: 'u-1'),
          ),
        ),
        isNot(
          equals(
            BattlePlaceOptionChosen(
              PlaceOption(
                action: UnitAction.fire,
                point: AimPoint(unitId: 'u-1'),
              ),
            ),
          ),
        ),
      );
    });
    test('BattleMoveOrdered equals another with what it holds', () {
      expect(
        BattleMoveOrdered(Position(1, 2, 3)),
        equals(BattleMoveOrdered(Position(1, 2, 3))),
      );
      expect(
        BattleMoveOrdered(Position(1, 2, 3)),
        isNot(equals(BattleMoveOrdered(Position(1, 2, 4)))),
      );
    });
    test('BattleHqTransferred equals another with what it holds', () {
      expect(BattleHqTransferred('s-1'), equals(BattleHqTransferred('s-1')));
      expect(
        BattleHqTransferred('s-1'),
        isNot(equals(BattleHqTransferred('s-2'))),
      );
    });
    test('BattleFiredAimed equals another with what it holds', () {
      expect(
        BattleFiredAimed(Direction(1, 0, 0)),
        equals(BattleFiredAimed(Direction(1, 0, 0))),
      );
      expect(
        BattleFiredAimed(Direction(1, 0, 0)),
        isNot(equals(BattleFiredAimed(Direction(0, 1, 0)))),
      );
    });
    test('BattleReloaded equals another with what it holds', () {
      expect(BattleReloaded(), equals(BattleReloaded()));
    });
    test('BattleWeaponSwapped equals another with what it holds', () {
      expect(
        BattleWeaponSwapped('rifle'),
        equals(BattleWeaponSwapped('rifle')),
      );
      expect(
        BattleWeaponSwapped('rifle'),
        isNot(equals(BattleWeaponSwapped('smg'))),
      );
    });
  });
}
