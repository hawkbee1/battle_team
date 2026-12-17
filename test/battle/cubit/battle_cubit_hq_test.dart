import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/pre_check.dart';

const _hq = HqView(
  team: 'blue',
  position: Position(50500, 5500, 3000),
  hp: 1000,
  maxHp: 1000,
);

BattleSnapshot _snapshot({required bool managesHq}) => BattleSnapshot(
  units: const {'c-1': blueCommander, 'g-1': blueGun, 'r-1': redSoldier},
  hqs: const [
    _hq,
    HqView(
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
);

void main() {
  setUpAll(registerBattleFallbackValues);

  group('$BattleCubit and the HQ', () {
    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;
    late StreamController<BattleSnapshot> snapshots;
    late BattleCubit cubit;

    setUp(() {
      repository = MockBattleRepository();
      connection = StreamController<ConnectionStatus>.broadcast(sync: true);
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      when(() => repository.connection).thenAnswer((_) => connection.stream);
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
      when(() => repository.ended).thenAnswer((_) => const Stream.empty());
      when(() => repository.stopReason).thenReturn(null);
      when(repository.start).thenReturn(null);
      when(() => repository.send(any())).thenAnswer((_) async => null);
      when(repository.close).thenAnswer((_) async {});
      when(() => repository.battleTime).thenReturn(const Duration(hours: 1));
      when(
        () => repository.apNow(any()),
      ).thenAnswer((call) => (call.positionalArguments.first as ApView).value);
      cubit = BattleCubit(repository: repository, preCheck: testPreCheck());
    });

    tearDown(() async {
      await cubit.close();
      await connection.close();
      await snapshots.close();
    });

    void play({required bool managesHq}) {
      cubit.start();
      connection.add(ConnectionStatus.connected);
      snapshots.add(_snapshot(managesHq: managesHq));
    }

    test('HQ-05 knows the HQ of its own team, and whether it manages it', () {
      play(managesHq: true);

      expect(cubit.state.ownHq, _hq);
      expect(cubit.state.managesHq, isTrue);
      expect(const BattleState().ownHq, isNull);
    });

    test('HQ-10 the manager arms a move of the HQ, and the next tap on the '
        'ground sends it', () async {
      play(managesHq: true);
      const to = Position(60500, 7500, 3000);

      cubit.toggleHqMove();
      expect(cubit.state.hqMove, isTrue);
      await cubit.moveHqTo(to);

      verify(() => repository.send(const MoveHq(to: to))).called(1);
      expect(cubit.state.hqMove, isFalse);
      expect(
        cubit.state.notice,
        const OrderNotice(order: 'move_hq', unitId: 'hq'),
      );
    });

    test('HQ-10 the manager disarms the move by pressing again', () {
      play(managesHq: true);

      cubit
        ..toggleHqMove()
        ..toggleHqMove();

      expect(cubit.state.hqMove, isFalse);
    });

    test('HQ-10 a player who does not manage the HQ arms nothing and sends '
        'nothing', () async {
      play(managesHq: false);

      cubit.toggleHqMove();
      await cubit.moveHqTo(const Position(60500, 7500, 3000));

      expect(cubit.state.hqMove, isFalse);
      verifyNever(() => repository.send(any()));
    });

    test('HQ-10 selecting a unit or choosing an action gives up the move of '
        'the HQ', () async {
      play(managesHq: true);

      cubit
        ..toggleHqMove()
        ..select('g-1');
      expect(cubit.state.hqMove, isFalse);

      cubit.toggleHqMove();
      await cubit.chooseAction(UnitAction.pound);
      expect(cubit.state.aiming, UnitAction.pound);
      expect(cubit.state.hqMove, isFalse);

      // And the other way round: arming the HQ's move gives up the aiming.
      cubit.toggleHqMove();
      expect(cubit.state.hqMove, isTrue);
      expect(cubit.state.aiming, isNull);
      cubit.escape();
      expect(cubit.state.hqMove, isFalse);
    });

    group('HQ-50 the HQ heals', () {
      blocTest<BattleCubit, BattleState>(
        'the manager arms the heal',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit.toggleHqHeal(),
        expect: () => [
          isA<BattleState>().having((state) => state.hqHeal, 'hqHeal', isTrue),
        ],
      );

      blocTest<BattleCubit, BattleState>(
        'the manager disarms it by pressing again',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit
          ..toggleHqHeal()
          ..toggleHqHeal(),
        verify: (cubit) => expect(cubit.state.hqHeal, isFalse),
      );

      blocTest<BattleCubit, BattleState>(
        'the next tap on a unit sends the heal and disarms it',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          cubit.toggleHqHeal();
          await cubit.healWithHq('c-1');
        },
        verify: (cubit) {
          verify(() => repository.send(const HqHeal(targetId: 'c-1')))
              .called(1);
          expect(cubit.state.hqHeal, isFalse);
          expect(
            cubit.state.notice,
            const OrderNotice(order: 'hq_heal', unitId: 'hq'),
          );
        },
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
        act: (cubit) => cubit.healWithHq('c-1'),
        verify: (cubit) => expect(
          cubit.state.notice,
          const OrderNotice(order: 'hq_heal', unitId: 'hq', refusal: 'too_far'),
        ),
      );

      blocTest<BattleCubit, BattleState>(
        'a player who does not manage the HQ arms nothing and sends nothing',
        build: () {
          play(managesHq: false);
          return cubit;
        },
        act: (cubit) async {
          cubit.toggleHqHeal();
          await cubit.healWithHq('c-1');
        },
        verify: (cubit) {
          expect(cubit.state.hqHeal, isFalse);
          verifyNever(() => repository.send(any()));
        },
      );

      blocTest<BattleCubit, BattleState>(
        'selecting a unit gives it up',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit
          ..toggleHqHeal()
          ..select('g-1'),
        verify: (cubit) => expect(cubit.state.hqHeal, isFalse),
      );

      blocTest<BattleCubit, BattleState>(
        'choosing an action gives it up',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) async {
          cubit.toggleHqHeal();
          await cubit.chooseAction(UnitAction.pound);
        },
        verify: (cubit) => expect(cubit.state.hqHeal, isFalse),
      );

      blocTest<BattleCubit, BattleState>(
        'arming the move of the HQ gives it up, and arming it gives up the '
        'move',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit
          ..toggleHqHeal()
          ..toggleHqMove()
          ..toggleHqHeal(),
        verify: (cubit) {
          expect(cubit.state.hqHeal, isTrue);
          expect(cubit.state.hqMove, isFalse);
        },
      );

      blocTest<BattleCubit, BattleState>(
        'Escape gives it up',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) => cubit
          ..toggleHqHeal()
          ..escape(),
        verify: (cubit) => expect(cubit.state.hqHeal, isFalse),
      );

      blocTest<BattleCubit, BattleState>(
        'it is lost when the role goes to someone else',
        build: () {
          play(managesHq: true);
          return cubit;
        },
        act: (cubit) {
          cubit.toggleHqHeal();
          snapshots.add(_snapshot(managesHq: false));
        },
        verify: (cubit) => expect(cubit.state.hqHeal, isFalse),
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
            const OrderNotice(order: 'transfer_hq', unitId: 'hq'),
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
            unitId: 'hq',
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

    test('HQ-05 loses the armed move when the role goes to someone else', () {
      play(managesHq: true);
      cubit.toggleHqMove();

      snapshots.add(_snapshot(managesHq: false));

      expect(cubit.state.managesHq, isFalse);
      expect(cubit.state.hqMove, isFalse);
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
  });
}
