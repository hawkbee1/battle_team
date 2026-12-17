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

import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/move_previewer.dart';
import '../../helpers/pre_check.dart';

const _hqId = 'hq-blue';

/// The blue HQ, with [ap] AP at hour 1.
HqView _hq({double ap = 30, Position at = const Position(50500, 5500, 3000)}) =>
    HqView(
      team: 'blue',
      position: at,
      hp: 1000,
      maxHp: 1000,
      ap: ApView(value: ap, at: const Duration(hours: 1), perHour: 1, max: 30),
    );

BattleSnapshot _snapshot({
  required bool managesHq,
  HqView? hq,
  Map<String, Duration> hqArrivals = const {},
}) => BattleSnapshot(
  units: const {'c-1': blueCommander, 'g-1': blueGun, 'r-1': redSoldier},
  hqs: [
    hq ?? _hq(),
    const HqView(
      team: 'red',
      position: Position(90500, 5500, 3000),
      hp: 1000,
      maxHp: 1000,
    ),
  ],
  relics: const [],
  team: 'blue',
  sectionId: 's-blue',
  managesHq: managesHq,
  hqArrivals: hqArrivals,
);

void main() {
  setUpAll(registerBattleFallbackValues);

  group('$BattleCubit and the HQ', () {
    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;
    late StreamController<BattleSnapshot> snapshots;
    late BattleCubit cubit;

    BattleCubit build({MovePreviewer? previewer}) => BattleCubit(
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

    /// Plays the battle, the blue HQ selected.
    void play({required bool managesHq, HqView? hq, bool select = true}) {
      cubit.start();
      connection.add(ConnectionStatus.connected);
      snapshots.add(_snapshot(managesHq: managesHq, hq: hq));
      if (select) cubit.select(_hqId);
    }

    test('HQ-05 knows the HQ of its own team, and whether it manages it', () {
      play(managesHq: true, select: false);

      expect(cubit.state.ownHq, _hq());
      expect(cubit.state.ownHqId, _hqId);
      expect(cubit.state.managesHq, isTrue);
      expect(const BattleState().ownHq, isNull);
      expect(const BattleState().ownHqId, isNull);
    });

    group('HQ-09 decision 263 the HQ is selected like a unit', () {
      test('its manager selects it, and its bar holds Move, Heal and Hand '
          'over', () {
        play(managesHq: true);

        expect(cubit.state.selectedId, _hqId);
        expect(cubit.state.selectedHq, _hq());
        expect(cubit.state.selected, isNull);
        expect(cubit.state.actionBar, const [
          ActionSlot(UnitAction.move),
          ActionSlot(UnitAction.heal),
          ActionSlot(UnitAction.transfer),
        ]);
        expect(cubit.state.apOf(_hqId), 30);
      });

      test('another player of the team selects it too, with no action', () {
        play(managesHq: false);

        expect(cubit.state.selectedHq, _hq());
        expect(cubit.state.actionBar, isEmpty);
      });

      test('decision 237 an enemy HQ is never selected', () {
        play(managesHq: true, select: false);

        cubit.select('hq-red');

        expect(cubit.state.selectedId, isNull);
        expect(cubit.state.selectedHq, isNull);
      });

      test('HQ-50 decision 245 Heal is off while the HQ cannot pay '
          'hq.heal_ap', () async {
        play(managesHq: true, hq: _hq(ap: 5));

        expect(
          cubit.state.actionBar,
          contains(const ActionSlot(UnitAction.heal, 'not_enough_ap')),
        );
        await cubit.chooseAction(UnitAction.heal);
        expect(cubit.state.aiming, isNull);
        expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'hq_heal',
            unitId: _hqId,
            refusal: 'not_enough_ap',
          ),
        );
      });

      test('another player chooses nothing and aims nothing', () async {
        play(managesHq: false);

        await cubit.chooseAction(UnitAction.move);
        await cubit.aimAt(const AimPoint(place: Position(60500, 7500, 3000)));

        expect(cubit.state.aiming, isNull);
        verifyNever(() => repository.send(any()));
      });

      test("Hand over is the dialog's: choosing it aims nothing", () async {
        play(managesHq: true);

        await cubit.chooseAction(UnitAction.transfer);

        expect(cubit.state.aiming, isNull);
      });

      test('HQ-05 the role going to someone else drops what the HQ was '
          'aiming, and keeps it selected with no bar', () async {
        play(managesHq: true);
        await cubit.chooseAction(UnitAction.heal);
        await cubit.aimAt(const AimPoint(unitId: 'g-1'));

        snapshots.add(_snapshot(managesHq: false));

        expect(cubit.state.selectedHq, isNotNull);
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.pendingAction, isNull);
        expect(cubit.state.actionBar, isEmpty);
      });

      test('Escape gives up the aiming, then the selection', () async {
        play(managesHq: true);
        await cubit.chooseAction(UnitAction.move);

        cubit.escape();
        expect(cubit.state.aiming, isNull);
        expect(cubit.state.selectedHq, isNotNull);

        cubit.escape();
        expect(cubit.state.selectedId, isNull);
      });
    });

    group("HQ-10 decision 177 the HQ moves the unit's way", () {
      const to = Position(60500, 5500, 3000);

      test('with no preview the move goes to the host, which finds the '
          'path', () async {
        play(managesHq: true);

        await cubit.chooseAction(UnitAction.move);
        expect(cubit.state.aiming, UnitAction.move);
        await cubit.aimAt(const AimPoint(place: to));

        verify(() => repository.send(const MoveHq(to: to))).called(1);
        expect(cubit.state.aiming, isNull);
        expect(
          cubit.state.notice,
          const OrderNotice(order: 'move_hq', unitId: _hqId),
        );
      });

      test('choosing Move again gives it up', () async {
        play(managesHq: true);

        await cubit.chooseAction(UnitAction.move);
        await cubit.chooseAction(UnitAction.move);

        expect(cubit.state.aiming, isNull);
      });

      group('with a preview', () {
        setUp(() async {
          await cubit.close();
          cubit = build(previewer: testMovePreviewer());
        });

        test('HQ-14 a place previews the path and its cost; Confirm sends '
            'it with the path', () async {
          play(managesHq: true);

          await cubit.chooseAction(UnitAction.move);
          await cubit.aimAt(const AimPoint(place: to));

          final pending = cubit.state.pendingMove!;
          expect(pending.unitId, _hqId);
          expect(pending.from, _hq().position);
          final plan = pending.plan as MovePreview;
          // The test planner's one 10 m step, at hq.ap_per_m 0.2.
          expect(plan.costAp, closeTo(2, 1e-9));
          expect(cubit.state.hasPendingOrder, isTrue);
          verifyNever(() => repository.send(any()));

          await cubit.confirm();

          verify(() => repository.send(MoveHq(to: to, path: plan.cells)))
              .called(1);
          expect(cubit.state.pendingMove, isNull);
          expect(cubit.state.aiming, isNull);
        });

        test('HQ-14 decision 245 a path beyond its AP is refused and not '
            'sent', () async {
          play(managesHq: true, hq: _hq(ap: 1));

          await cubit.chooseAction(UnitAction.move);
          await cubit.aimAt(const AimPoint(place: to));

          expect(
            cubit.state.pendingMove?.plan,
            isA<MoveRefused>().having(
              (plan) => plan.reason,
              'reason',
              PreCheckRefusal.notEnoughAp,
            ),
          );
          await cubit.confirm();
          verifyNever(() => repository.send(any()));
        });

        test('the preview goes stale when the HQ moves', () async {
          play(managesHq: true);
          await cubit.chooseAction(UnitAction.move);
          await cubit.aimAt(const AimPoint(place: to));

          snapshots.add(
            _snapshot(
              managesHq: true,
              hq: _hq(at: const Position(52500, 5500, 3000)),
            ),
          );

          expect(cubit.state.pendingMove, isNull);
        });

        test('a preview confirmed after the role went sends nothing', () async {
          play(managesHq: true);
          await cubit.chooseAction(UnitAction.move);
          await cubit.aimAt(const AimPoint(place: to));
          final pending = cubit.state.pendingMove;

          snapshots.add(_snapshot(managesHq: false));
          expect(cubit.state.pendingMove, isNull);
          // The panel's button, pressed as the role goes.
          cubit.emit(cubit.state.copyWith(pendingMove: () => pending));
          await cubit.confirmMove();

          verifyNever(() => repository.send(any()));
        });
      });
    });

    group('HQ-50 the HQ heals', () {
      blocTest<BattleCubit, BattleState>(
        'Heal then a unit of the team in range prepares it; Confirm sends it',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          await cubit.chooseAction(UnitAction.heal);
          await cubit.aimAt(const AimPoint(unitId: 'g-1'));
          expect(
            cubit.state.pendingAction,
            const PendingAction(
              action: UnitAction.heal,
              unitId: _hqId,
              order: HqHeal(targetId: 'g-1'),
              targetId: 'g-1',
              place: Position(50500, 6000, 3000),
              distanceM: 5,
              costAp: 10,
            ),
          );
          await cubit.confirm();
        },
        verify: (cubit) {
          verify(() => repository.send(const HqHeal(targetId: 'g-1')))
              .called(1);
          expect(cubit.state.pendingAction, isNull);
          expect(cubit.state.aiming, isNull);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'hq_heal', unitId: _hqId),
          );
        },
      );

      blocTest<BattleCubit, BattleState>(
        'decision 139 an enemy is refused before it is sent',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          await cubit.chooseAction(UnitAction.heal);
          await cubit.aimAt(const AimPoint(unitId: 'r-1'));
          expect(cubit.state.pendingAction?.refusal, 'target_not_friendly');
          await cubit.confirm();
        },
        verify: (cubit) {
          verifyNever(() => repository.send(any()));
          expect(
            cubit.state.notice,
            const OrderNotice(
              order: 'hq_heal',
              unitId: _hqId,
              refusal: 'target_not_friendly',
            ),
          );
        },
      );

      blocTest<BattleCubit, BattleState>(
        'a place or an HQ is no unit to heal',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          await cubit.chooseAction(UnitAction.heal);
          await cubit.aimAt(const AimPoint(place: Position(60500, 7500, 0)));
          await cubit.aimAt(const AimPoint(hqTeam: 'red'));
        },
        verify: (cubit) => expect(cubit.state.pendingAction, isNull),
      );

      blocTest<BattleCubit, BattleState>(
        'the host refusing it shows as the notice',
        setUp: () =>
            when(() => repository.send(any()))
                .thenAnswer((_) async => 'too_far'),
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          await cubit.chooseAction(UnitAction.heal);
          await cubit.aimAt(const AimPoint(unitId: 'c-1'));
          await cubit.confirm();
        },
        verify: (cubit) => expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'hq_heal',
            unitId: _hqId,
            refusal: 'too_far',
          ),
        ),
      );

      blocTest<BattleCubit, BattleState>(
        'a heal whose target left the view is not sent',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          await cubit.chooseAction(UnitAction.heal);
          await cubit.aimAt(const AimPoint(unitId: 'g-1'));
          final pending = cubit.state.pendingAction;
          snapshots.add(
            BattleSnapshot(
              units: const {'c-1': blueCommander},
              hqs: [_hq()],
              relics: const [],
              team: 'blue',
              sectionId: 's-blue',
              managesHq: true,
            ),
          );
          expect(cubit.state.pendingAction, isNull);
          // The panel's button, pressed as the view comes.
          cubit.emit(cubit.state.copyWith(pendingAction: () => pending));
          await cubit.confirm();
        },
        verify: (cubit) {
          verifyNever(() => repository.send(any()));
          expect(cubit.state.notice?.refusal, 'unknown_target');
        },
      );
    });

    group('HQ-51 the HQ is handed over', () {
      blocTest<BattleCubit, BattleState>(
        'the manager hands it to a section of his team',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit.transferHq('s-ally'),
        verify: (cubit) {
          verify(() => repository.send(const TransferHq(sectionId: 's-ally')))
              .called(1);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'transfer_hq', unitId: _hqId),
          );
        },
      );

      blocTest<BattleCubit, BattleState>(
        'the host refusing it shows as the notice',
        setUp: () =>
            when(() => repository.send(any()))
                .thenAnswer((_) async => 'not_in_team'),
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit.transferHq('s-red'),
        verify: (cubit) => expect(
          cubit.state.notice,
          const OrderNotice(
            order: 'transfer_hq',
            unitId: _hqId,
            refusal: 'not_in_team',
          ),
        ),
      );

      blocTest<BattleCubit, BattleState>(
        'a player who does not manage the HQ hands over nothing',
        build: () {
          play(managesHq: false);
          return cubit;
        },
        act: (cubit) => cubit.transferHq('s-ally'),
        verify: (_) => verifyNever(() => repository.send(any())),
      );
    });

    test('HQ-14 the AP of the HQ come from the repository for its pool', () {
      const ap = ApView(value: 10, at: Duration.zero, perHour: 1, max: 30);
      when(() => repository.apNow(ap)).thenReturn(12.5);
      cubit.start();

      snapshots.add(
        const BattleSnapshot(
          units: {},
          hqs: [
            HqView(
              team: 'blue',
              position: Position(50500, 5500, 3000),
              hp: 1000,
              maxHp: 1000,
              ap: ap,
            ),
          ],
          relics: [],
          team: 'blue',
          sectionId: 's-blue',
        ),
      );

      expect(cubit.state.hqAp, 12.5);
    });

    test('HQ-10 decision 236 when a moving HQ arrives goes in the state, '
        'for the world to glide it', () {
      cubit.start();

      snapshots.add(
        _snapshot(
          managesHq: true,
          hqArrivals: const {'blue': Duration(hours: 5)},
        ),
      );

      expect(cubit.state.hqArrivals, const {'blue': Duration(hours: 5)});
      expect(hqTargetId('blue'), _hqId);
    });
  });
}
