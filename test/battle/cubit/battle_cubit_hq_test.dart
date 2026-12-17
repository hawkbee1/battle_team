import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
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

    test('HQ-50 the manager arms the heal of the HQ, and the next tap on a '
        'unit sends it', () async {
      play(managesHq: true);

      cubit.toggleHqHeal();
      expect(cubit.state.hqHeal, isTrue);
      await cubit.healWithHq('c-1');

      verify(() => repository.send(const HqHeal(targetId: 'c-1'))).called(1);
      expect(cubit.state.hqHeal, isFalse);
      expect(
        cubit.state.notice,
        const OrderNotice(order: 'hq_heal', unitId: 'hq'),
      );
    });

    test('HQ-50 a player who does not manage the HQ arms no heal and sends '
        'none', () async {
      play(managesHq: false);

      cubit.toggleHqHeal();
      await cubit.healWithHq('c-1');

      expect(cubit.state.hqHeal, isFalse);
      verifyNever(() => repository.send(any()));
    });

    test('HQ-50 the armed heal gives way to a selection, an action, the '
        'move of the HQ and Escape, and the move gives way to it', () async {
      play(managesHq: true);

      cubit
        ..toggleHqHeal()
        ..select('g-1');
      expect(cubit.state.hqHeal, isFalse);

      cubit.toggleHqHeal();
      await cubit.chooseAction(UnitAction.pound);
      expect(cubit.state.hqHeal, isFalse);

      cubit
        ..toggleHqHeal()
        ..toggleHqMove();
      expect(cubit.state.hqHeal, isFalse);
      expect(cubit.state.hqMove, isTrue);

      cubit.toggleHqHeal();
      expect(cubit.state.hqMove, isFalse);
      cubit.escape();
      expect(cubit.state.hqHeal, isFalse);
    });

    test('HQ-50 loses the armed heal when the role goes to someone else', () {
      play(managesHq: true);
      cubit.toggleHqHeal();

      snapshots.add(_snapshot(managesHq: false));

      expect(cubit.state.hqHeal, isFalse);
    });

    test('HQ-51 the manager hands the HQ to a section of his team', () async {
      play(managesHq: true);

      await cubit.transferHq('s-ally');

      verify(() => repository.send(const TransferHq(sectionId: 's-ally')))
          .called(1);
      expect(
        cubit.state.notice,
        const OrderNotice(order: 'transfer_hq', unitId: 'hq'),
      );
    });

    test(
      'HQ-51 a player who does not manage the HQ hands over nothing',
      () async {
        play(managesHq: false);

        await cubit.transferHq('s-ally');

        verifyNever(() => repository.send(any()));
      },
    );

    test('HQ-51 the sections the HQ can go to are the other sections of its '
        'team that the section sees, in order', () {
      const unit = UnitView(
        unitId: 'a-1',
        unitType: 'soldier',
        sectionId: 's-b',
        team: 'blue',
        hp: 1,
        maxHp: 1,
      );
      const state = BattleState(
        team: 'blue',
        sectionId: 's-blue',
        units: {
          'c-1': blueCommander,
          'r-1': redSoldier,
          'a-1': unit,
          'a-2': UnitView(
            unitId: 'a-2',
            unitType: 'soldier',
            sectionId: 's-a',
            team: 'blue',
            hp: 1,
            maxHp: 1,
          ),
          'a-3': unit,
        },
      );

      expect(state.allySections, ['s-a', 's-b']);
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
