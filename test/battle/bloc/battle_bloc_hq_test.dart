import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/battle_driver.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/pre_check.dart';

const _hqId = 'hq-blue';

/// The blue HQ, a unit its team owns (decision 265), with [ap] AP at hour 1
/// at [at], moving until [movingUntil].
UnitView _hq({
  double ap = 30,
  Position at = const Position(50500, 5500, 3000),
  Duration? movingUntil,
}) => UnitView(
  sectionId: null,
  unitId: _hqId,
  unitType: 'hq',
  team: 'blue',
  position: at,
  movingUntil: movingUntil,
  hp: 200,
  maxHp: 200,
  private: UnitPrivate(
    sightRangeM: 30,
    place: UnitPlace.deployed,
    ap: ApView(value: ap, at: const Duration(hours: 1), perHour: 1, max: 30),
    morale: 100,
    rounds: 0,
    xpEarned: 0,
    xpUnspent: 0,
  ),
);

/// The red HQ, which the blue section sees with no state of its own
/// (decision 237).
const _redHq = UnitView(
  sectionId: null,
  unitId: 'hq-red',
  unitType: 'hq',
  team: 'red',
  position: Position(90500, 5500, 3000),
  hp: 200,
  maxHp: 200,
);

/// A red soldier within the HQ's heal reach.
const _redNear = UnitView(
  unitId: 'r-2',
  unitType: 'soldier',
  sectionId: 's-red',
  team: 'red',
  position: Position(50500, 7000, 3000),
  hp: 100,
  maxHp: 100,
);

BattleSnapshot _snapshot({required bool managesHq, UnitView? hq}) =>
    BattleSnapshot(
      units: {
        'c-1': blueCommander,
        'g-1': blueGun,
        'r-1': redSoldier,
        'r-2': _redNear,
        _hqId: hq ?? _hq(),
        'hq-red': _redHq,
      },
      relics: const [],
      team: 'blue',
      sectionId: 's-blue',
      managesHq: managesHq,
    );

void main() {
  group('$BattleBloc and the HQ', () {
    setUpAll(registerBattleFallbackValues);

    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;
    late StreamController<BattleSnapshot> snapshots;
    late BattleBloc cubit;

    BattleBloc build({MovePreviewer? previewer}) => BattleBloc(
      repository: repository,
      preCheck: testPreCheck(),
      movePreviewer: previewer,
    );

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
      when(() => repository.stopReason).thenReturn(null);
      when(repository.start).thenReturn(null);
      when(() => repository.send(any())).thenAnswer((_) async => null);
      when(repository.close).thenAnswer((_) async {});
      when(() => repository.battleTime).thenReturn(const Duration(hours: 1));
      when(
        () => repository.apNow(any()),
      ).thenAnswer((call) => (call.positionalArguments.first as ApView).value);
      cubit = build();
    });

    tearDown(() async {
      await cubit.close();
      await connection.close();
      await snapshots.close();
    });

    /// Plays the battle in [into], else in the cubit of [setUp], the blue HQ
    /// selected.
    Future<void> play({
      required bool managesHq,
      UnitView? hq,
      bool select = true,
      BattleBloc? into,
    }) async {
      final played = into ?? cubit;
      await played.run(const BattleSubscriptionRequested());
      connection.add(ConnectionStatus.connected);
      snapshots.add(_snapshot(managesHq: managesHq, hq: hq));
      if (select) await played.run(const BattleUnitSelected(_hqId));
    }

    group('decision 265 the HQ is a unit', () {
      blocTest<BattleBloc, BattleState>(
        "HQ-05 it is among the units, its team's, and the player knows "
        'whether he manages it',
        build: build,
        act: (cubit) => play(managesHq: true, select: false, into: cubit),
        verify: (cubit) {
          expect(cubit.state.units[_hqId], equals(_hq()));
          expect(cubit.state.teamUnits, equals([_hq()]));
          expect(cubit.state.managesHq, isTrue);
        },
      );

      blocTest<BattleBloc, BattleState>(
        "HQ-14 its AP come from the repository for its pool, as a unit's",
        setUp: () =>
            when(() => repository.apNow(_hq().private!.ap)).thenReturn(12.5),
        build: build,
        act: (cubit) => play(managesHq: false, select: false, into: cubit),
        verify: (cubit) {
          expect(cubit.state.apOf(_hqId), equals(12.5));
          expect(cubit.state.ap, isNot(contains('hq-red')));
        },
      );

      blocTest<BattleBloc, BattleState>(
        'HQ-51 allySections lists the other sections of the team and not '
        'the HQ, which has none',
        build: build,
        act: (cubit) async {
          await cubit.run(const BattleSubscriptionRequested());
          snapshots.add(
            BattleSnapshot(
              units: {
                'c-1': blueCommander,
                'a-1': const UnitView(
                  unitId: 'a-1',
                  unitType: 'soldier',
                  sectionId: 's-ally',
                  team: 'blue',
                  hp: 100,
                  maxHp: 100,
                ),
                _hqId: _hq(),
              },
              relics: const [],
              team: 'blue',
              sectionId: 's-blue',
            ),
          );
        },
        verify: (cubit) => expect(cubit.state.allySections, equals(['s-ally'])),
      );
    });

    group('HQ-09 decision 263 the HQ is selected like a unit', () {
      test('its manager selects it, and its bar holds Move, Heal and Hand '
          'over', () async {
        await play(managesHq: true);

        expect(cubit.state.selectedId, _hqId);
        expect(cubit.state.selected, _hq());
        expect(cubit.state.actionBar, const [
          ActionSlot(UnitAction.move),
          ActionSlot(UnitAction.heal),
          ActionSlot(UnitAction.transfer),
        ]);
        expect(cubit.state.apOf(_hqId), 30);
      });

      test(
        'another player of the team selects it too, with no action',
        () async {
          await play(managesHq: false);

          expect(cubit.state.selected, _hq());
          expect(cubit.state.actionBar, isEmpty);
        },
      );

      test('decision 237 an enemy HQ is never selected', () async {
        await play(managesHq: true, select: false);

        await cubit.run(const BattleUnitSelected('hq-red'));

        expect(cubit.state.selectedId, isNull);
      });

      test('HQ-50 decision 245 Heal is off while the HQ cannot pay its '
          'heal_ap', () async {
        await play(managesHq: true, hq: _hq(ap: 5));

        expect(
          cubit.state.actionBar,
          contains(const ActionSlot(UnitAction.heal, 'not_enough_ap')),
        );
        await cubit.run(const BattleActionChosen(UnitAction.heal));
        expect(cubit.state.aiming, isNull);
        expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'heal',
            unitId: _hqId,
            refusal: 'not_enough_ap',
          ),
        );
      });

      test('another player chooses nothing and aims nothing', () async {
        await play(managesHq: false);

        await cubit.run(const BattleActionChosen(UnitAction.move));
        await cubit.run(
          const BattleAimed(AimPoint(place: Position(60500, 7500, 3000))),
        );

        expect(cubit.state.aiming, isNull);
        verifyNever(() => repository.send(any()));
      });

      test("Hand over is the dialog's: choosing it aims nothing", () async {
        await play(managesHq: true);

        await cubit.run(const BattleActionChosen(UnitAction.transfer));

        expect(cubit.state.aiming, isNull);
      });

      test('HQ-05 the role going to someone else drops what the HQ was '
          'aiming, and keeps it selected with no bar', () async {
        await play(managesHq: true);
        await cubit.run(const BattleActionChosen(UnitAction.heal));
        await cubit.run(const BattleAimed(AimPoint(unitId: 'g-1')));

        snapshots.add(_snapshot(managesHq: false));

        expect(cubit.state.selected, isNotNull);
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.actionBar, isEmpty);
      });

      test('Escape gives up the aiming, then the selection', () async {
        await play(managesHq: true);
        await cubit.run(const BattleActionChosen(UnitAction.move));

        await cubit.run(const BattleEscaped());
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.selected, isNotNull);

        await cubit.run(const BattleEscaped());
        expect(cubit.state.selectedId, isNull);
      });
    });

    group("HQ-10 decision 177 the HQ moves the unit's way", () {
      const to = Position(60500, 5500, 3000);

      test('with no preview the move goes to the host, which finds the '
          'path', () async {
        await play(managesHq: true);

        await cubit.run(const BattleActionChosen(UnitAction.move));
        expect(cubit.state.aiming, UnitAction.move);
        await cubit.run(const BattleAimed(AimPoint(place: to)));

        verify(() => repository.send(const Move(unitId: _hqId, to: to)))
            .called(1);
        expect(
          cubit.state.notice,
          const OrderNotice(order: 'move', unitId: _hqId),
        );
      });

      test('choosing Move again gives it up', () async {
        await play(managesHq: true);

        await cubit.run(const BattleActionChosen(UnitAction.move));
        await cubit.run(const BattleActionChosen(UnitAction.move));

        expect(cubit.state.aiming, isNull);
      });

      group('with a preview', () {
        setUp(() async {
          await cubit.close();
          cubit = build(previewer: testMovePreviewer());
        });

        test('HQ-14 a place previews the path and its cost; Confirm sends '
            'it with the path', () async {
          await play(managesHq: true);

          await cubit.run(const BattleActionChosen(UnitAction.move));
          await cubit.run(const BattleAimed(AimPoint(place: to)));

          final pending = cubit.state.pendingMove!;
          expect(pending.unitId, _hqId);
          expect(pending.from, _hq().position);
          final plan = pending.plan as MovePreview;
          // The test planner's one 10 m step, at the HQ's ap_per_m 0.2.
          expect(plan.costAp, closeTo(2, 1e-9));
          expect(cubit.state.hasPendingOrder, isTrue);
          verifyNever(() => repository.send(any()));

          await cubit.run(const BattleConfirmed());

          verify(
            () =>
                repository.send(Move(unitId: _hqId, to: to, path: plan.cells)),
          ).called(1);
          expect(cubit.state.pendingMove, isNull);
          expect(cubit.state.aiming, isNull);
        });

        test('HQ-14 decision 245 a path beyond its AP is refused and not '
            'sent', () async {
          await play(managesHq: true, hq: _hq(ap: 1));

          await cubit.run(const BattleActionChosen(UnitAction.move));
          await cubit.run(const BattleAimed(AimPoint(place: to)));

          expect(
            cubit.state.pendingMove?.plan,
            isA<MoveRefused>().having(
              (plan) => plan.reason,
              'reason',
              PreCheckRefusal.notEnoughAp,
            ),
          );
          await cubit.run(const BattleConfirmed());
          verifyNever(() => repository.send(any()));
        });

        test('the preview goes stale when the HQ moves', () async {
          await play(managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.move));
          await cubit.run(const BattleAimed(AimPoint(place: to)));

          snapshots.add(
            _snapshot(
              managesHq: true,
              hq: _hq(at: const Position(52500, 5500, 3000)),
            ),
          );

          expect(cubit.state.pendingMove, isNull);
        });

        test('a preview confirmed after the role went sends nothing', () async {
          await play(managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.move));
          await cubit.run(const BattleAimed(AimPoint(place: to)));
          final pending = cubit.state.pendingMove;

          snapshots.add(_snapshot(managesHq: false));
          expect(cubit.state.pendingMove, isNull);
          // The panel's button, pressed as the role goes.
          cubit.emit(cubit.state.copyWith(pendingMove: () => pending));
          await cubit.run(const BattleMoveConfirmed());

          verifyNever(() => repository.send(any()));
        });
      });
    });

    group('HQ-50 the HQ heals as a healer does', () {
      blocTest<BattleBloc, BattleState>(
        'Heal then a unit of the team in range prepares it; Confirm sends it',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'g-1')));
          expect(
            cubit.state.pendingAction,
            const PendingAction(
              action: UnitAction.heal,
              unitId: _hqId,
              order: Heal(unitId: _hqId, targetId: 'g-1'),
              targetId: 'g-1',
              place: Position(50500, 6000, 3000),
              distanceM: 5,
              costAp: 10,
            ),
          );
          await cubit.run(const BattleConfirmed());
        },
        verify: (cubit) {
          verify(
            () => repository.send(const Heal(unitId: _hqId, targetId: 'g-1')),
          ).called(1);
          expect(cubit.state.pendingAction, isNull);
          expect(cubit.state.aiming, isNull);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'heal', unitId: _hqId),
          );
        },
      );

      blocTest<BattleBloc, BattleState>(
        'an enemy is refused before it is sent',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'r-2')));
          expect(cubit.state.pendingAction?.refusal, 'target_not_friendly');
          await cubit.run(const BattleConfirmed());
        },
        verify: (cubit) {
          verifyNever(() => repository.send(any()));
          expect(
            cubit.state.notice,
            const OrderNotice(
              order: 'heal',
              unitId: _hqId,
              refusal: 'target_not_friendly',
            ),
          );
        },
      );

      blocTest<BattleBloc, BattleState>(
        'HQ-50 a unit beyond its heal_range_m is refused before it is sent',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'r-1')));
        },
        verify: (cubit) =>
            expect(cubit.state.pendingAction?.refusal, equals('too_far')),
      );

      blocTest<BattleBloc, BattleState>(
        'a place is no unit to heal',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(
            const BattleAimed(AimPoint(place: Position(60500, 7500, 0))),
          );
        },
        verify: (cubit) => expect(cubit.state.pendingAction, isNull),
      );

      blocTest<BattleBloc, BattleState>(
        'the host refusing it shows as the notice',
        setUp: () =>
            when(() => repository.send(any()))
                .thenAnswer((_) async => 'too_far'),
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'c-1')));
          await cubit.run(const BattleConfirmed());
        },
        verify: (cubit) => expect(
          cubit.state.notice,
          const OrderNotice(order: 'heal', unitId: _hqId, refusal: 'too_far'),
        ),
      );

      blocTest<BattleBloc, BattleState>(
        'a heal whose target left the view is not sent',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleActionChosen(UnitAction.heal));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'g-1')));
          final pending = cubit.state.pendingAction;
          snapshots.add(
            BattleSnapshot(
              units: {'c-1': blueCommander, _hqId: _hq()},
              relics: const [],
              team: 'blue',
              sectionId: 's-blue',
              managesHq: true,
            ),
          );
          expect(cubit.state.pendingAction, isNull);
          // The panel's button, pressed as the view comes.
          cubit.emit(cubit.state.copyWith(pendingAction: () => pending));
          await cubit.run(const BattleConfirmed());
        },
        verify: (cubit) {
          verifyNever(() => repository.send(any()));
          expect(cubit.state.notice?.refusal, 'unknown_target');
        },
      );
    });

    group('HQ-51 the HQ is handed over', () {
      blocTest<BattleBloc, BattleState>(
        'the manager hands it to a section of his team',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleHqTransferred('s-ally'));
        },
        verify: (cubit) {
          verify(() => repository.send(const TransferHq(sectionId: 's-ally')))
              .called(1);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'transfer_hq', unitId: _hqId),
          );
        },
      );

      blocTest<BattleBloc, BattleState>(
        'the host refusing it shows as the notice',
        setUp: () =>
            when(() => repository.send(any()))
                .thenAnswer((_) async => 'not_in_team'),
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: true);
          await cubit.run(const BattleHqTransferred('s-red'));
        },
        verify: (cubit) => expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'transfer_hq',
            unitId: _hqId,
            refusal: 'not_in_team',
          ),
        ),
      );

      blocTest<BattleBloc, BattleState>(
        'a player who does not manage the HQ hands over nothing',
        build: build,
        act: (cubit) async {
          await play(into: cubit, managesHq: false);
          await cubit.run(const BattleHqTransferred('s-ally'));
        },
        verify: (_) => verifyNever(() => repository.send(any())),
      );

      blocTest<BattleBloc, BattleState>(
        'with no HQ in the view nothing is handed over',
        build: build,
        act: (cubit) async {
          await cubit.run(const BattleSubscriptionRequested());
          connection.add(ConnectionStatus.connected);
          snapshots.add(
            const BattleSnapshot(
              units: {'c-1': blueCommander},
              relics: [],
              team: 'blue',
              sectionId: 's-blue',
              managesHq: true,
            ),
          );
          await cubit.run(const BattleHqTransferred('s-ally'));
        },
        verify: (_) => verifyNever(() => repository.send(any())),
      );
    });

    group('COMBAT-15 the enemy HQ is fired at as a unit', () {
      blocTest<BattleBloc, BattleState>(
        'Fire then the enemy HQ prepares the shot at its unit ID',
        build: build,
        act: (cubit) async {
          await cubit.run(const BattleSubscriptionRequested());
          connection.add(ConnectionStatus.connected);
          snapshots.add(
            const BattleSnapshot(
              units: {
                'u-1': blueRifleman,
                'hq-red': UnitView(
                  sectionId: null,
                  unitId: 'hq-red',
                  unitType: 'hq',
                  team: 'red',
                  position: Position(50500, 15000, 3000),
                  hp: 200,
                  maxHp: 200,
                ),
              },
              relics: [],
              team: 'blue',
              sectionId: 's-blue',
            ),
          );
          await cubit.run(const BattleUnitSelected('u-1'));
          await cubit.run(const BattleActionChosen(UnitAction.fire));
          await cubit.run(const BattleAimed(AimPoint(unitId: 'hq-red')));
        },
        verify: (cubit) {
          expect(
            cubit.state.pendingAction?.order,
            equals(const Fire(unitId: 'u-1', targetId: 'hq-red')),
          );
          expect(cubit.state.targetId, equals('hq-red'));
          expect(cubit.state.targetTypeOf('hq-red'), equals('hq'));
        },
      );
    });
  });
}
