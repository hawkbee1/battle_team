import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/battle_driver.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/pre_check.dart';

/// A unit of the green section, a teammate of blue (decision 270).
const _teammate = UnitView(
  unitId: 't-1',
  unitType: 'soldier',
  sectionId: 's-green',
  team: 'blue',
  hp: 100,
  maxHp: 100,
  position: Position(50700, 5500, 3000),
);

/// The red team's HQ, which the section sees.
const _redHq = UnitView(
  sectionId: null,
  unitId: 'hq-red',
  unitType: 'hq',
  team: 'red',
  hp: 1000,
  maxHp: 1000,
  position: Position(46500, 5500, 3000),
);

const _snapshot = BattleSnapshot(
  units: {
    'c-1': blueCommander,
    'u-1': blueRifleman,
    'r-1': redSoldier,
    'hq-blue': blueHq,
    'hq-red': _redHq,
    't-1': _teammate,
  },
  relics: [],
  team: 'blue',
  sectionId: 's-blue',
);

/// A place of the ground near the blue commander.
const _ground = Position(50600, 5600, 3000);

void main() {
  group('$BattleBloc picks (the view sends what is under a tap)', () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;
    late StreamController<BattleSnapshot> snapshots;

    setUp(() {
      repository = MockBattleRepository();
      connection = StreamController<ConnectionStatus>.broadcast(sync: true);
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      when(() => repository.connection).thenAnswer((_) => connection.stream);
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
      when(() => repository.ended).thenAnswer((_) => const Stream.empty());
      when(() => repository.sentOrders).thenAnswer((_) => const Stream.empty());
      when(() => repository.refusedOrders)
          .thenAnswer((_) => const Stream.empty());
      when(() => repository.battleId).thenReturn('b-1');
      when(() => repository.battleTime).thenReturn(blueView.at);
      when(() => repository.apNow(any())).thenReturn(30);
      when(() => repository.stopReason).thenReturn(null);
      when(repository.start).thenReturn(null);
      when(() => repository.send(any())).thenAnswer((_) async => null);
      addTearDown(() async {
        await connection.close();
        await snapshots.close();
      });
    });

    BattleBloc build() =>
        BattleBloc(repository: repository, preCheck: testPreCheck());

    /// Plays, with [unitId] selected and [action] chosen when given.
    Future<void> play(
      BattleBloc battle, {
      String? unitId,
      UnitAction? action,
    }) async {
      await battle.run(const BattleSubscriptionRequested());
      connection.add(ConnectionStatus.connected);
      snapshots.add(_snapshot);
      await battle.run(BattleUnitSelected(unitId));
      if (action != null) await battle.run(BattleActionChosen(action));
    }

    group(BattleTapped, () {
      blocTest<BattleBloc, BattleState>(
        'M7.1 with no action, a tap on a unit of the section selects it',
        build: build,
        act: (battle) async {
          await play(battle);
          await battle.run(const BattleTapped(BattlePick(unitId: 'u-1')));
        },
        verify: (battle) => expect(battle.state.selectedId, equals('u-1')),
      );

      blocTest<BattleBloc, BattleState>(
        'M7.1 a tap on the selected unit lets it go',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1');
          await battle.run(const BattleTapped(BattlePick(unitId: 'u-1')));
        },
        verify: (battle) => expect(battle.state.selectedId, isNull),
      );

      blocTest<BattleBloc, BattleState>(
        'HQ-09 decision 263 a tap on its team HQ selects it; decision 237 an '
        'enemy HQ is not selected',
        build: build,
        act: (battle) async {
          await play(battle);
          await battle.run(const BattleTapped(BattlePick(unitId: 'hq-red')));
          expect(battle.state.selectedId, isNull);
          await battle.run(const BattleTapped(BattlePick(unitId: 'hq-blue')));
        },
        verify: (battle) => expect(battle.state.selectedId, equals('hq-blue')),
      );

      blocTest<BattleBloc, BattleState>(
        'M7.17 with no action a tap on the ground gives no order',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1');
          await battle.run(const BattleTapped(BattlePick(place: _ground)));
        },
        verify: (battle) {
          verifyNever(() => repository.send(any()));
          expect(battle.state.selectedId, equals('u-1'));
          expect(battle.state.pendingAction, isNull);
        },
      );

      blocTest<BattleBloc, BattleState>(
        'decision 247 with Fire chosen a tap aims at the enemy under it',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1', action: UnitAction.fire);
          await battle.run(
            const BattleTapped(BattlePick(unitId: 'u-1', enemyId: 'r-1')),
          );
        },
        verify: (battle) {
          expect(battle.state.targetId, equals('r-1'));
          expect(battle.state.pendingAction?.targetId, equals('r-1'));
        },
      );

      blocTest<BattleBloc, BattleState>(
        'decision 247 with Fire chosen a tap on no enemy goes on to the '
        'selection: on the selected unit, it lets it go',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1', action: UnitAction.fire);
          await battle.run(const BattleTapped(BattlePick(unitId: 'u-1')));
        },
        verify: (battle) {
          expect(battle.state.pendingAction, isNull);
          expect(battle.state.selectedId, isNull);
        },
      );

      blocTest<BattleBloc, BattleState>(
        'decision 5 with Move chosen from the eyes, a tap on the ground moves '
        'at once',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1', action: UnitAction.move);
          await battle.run(
            const BattleTapped(BattlePick(place: _ground), firstPerson: true),
          );
        },
        verify: (_) => verify(
          () => repository.send(
            any(that: isA<Move>().having((move) => move.to, 'to', _ground)),
          ),
        ).called(1),
      );
    });

    group(BattlePressed, () {
      blocTest<BattleBloc, BattleState>(
        "decision 270 a press on a teammate's unit selects it, to see it",
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1');
          await battle.run(const BattlePressed(BattlePick(unitId: 't-1')));
        },
        verify: (battle) => expect(battle.state.selectedId, equals('t-1')),
      );

      blocTest<BattleBloc, BattleState>(
        'M7.17 a press on the ground puts what the selected unit can do there '
        'in the place menu',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1');
          await battle.run(const BattlePressed(BattlePick(place: _ground)));
        },
        verify: (battle) {
          expect(battle.state.placeAt, equals(_ground));
          expect(battle.state.placeOptions, isNotEmpty);
        },
      );

      blocTest<BattleBloc, BattleState>(
        'a press with no unit selected opens no menu',
        build: build,
        act: (battle) async {
          await play(battle);
          await battle.run(const BattlePressed(BattlePick(place: _ground)));
        },
        verify: (battle) => expect(battle.state.placeAt, isNull),
      );
    });

    group(BattlePointed, () {
      blocTest<BattleBloc, BattleState>(
        'M7.17 while Fire is aimed, the pointer over an enemy shows what the '
        'shot would cost',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1', action: UnitAction.fire);
          await battle.run(
            const BattlePointed(BattlePick(unitId: 'u-1', enemyId: 'r-1')),
          );
        },
        verify: (battle) => expect(battle.state.hint?.targetId, equals('r-1')),
      );

      blocTest<BattleBloc, BattleState>(
        'with nothing aimed, the pointer shows nothing',
        build: build,
        act: (battle) async {
          await play(battle, unitId: 'u-1');
          await battle.run(
            const BattlePointed(BattlePick(unitId: 'u-1', enemyId: 'r-1')),
          );
        },
        verify: (battle) => expect(battle.state.hint, isNull),
      );
    });
  });
}
