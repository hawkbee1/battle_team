import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/battle_driver.dart';
import '../../helpers/fake_host.dart';
import '../../helpers/mocks.dart';
import '../../helpers/pre_check.dart';

const _sharing = RosterSharing(radiusM: 10, unitFeePerLevel: 10);

/// A unit of the green section, blue's teammate, [metres] east of the blue
/// commander.
UnitView _green(String id, {String type = 'commander', double metres = 8}) =>
    UnitView(
      unitId: id,
      unitType: type,
      sectionId: 's-green',
      team: 'blue',
      hp: 200,
      maxHp: 200,
      position: Position(50500 + (metres * 100).round(), 5500, 3000),
      level: 3,
    );

BattleSnapshot _snapshot(List<UnitView> teammates, {bool sharing = true}) =>
    BattleSnapshot(
      units: {
        'c-1': blueCommander,
        for (final unit in teammates) unit.unitId: unit,
      },
      relics: const [],
      team: 'blue',
      sectionId: 's-blue',
      roster: Roster(
        units: const [],
        weapons: const [],
        sharing: sharing ? _sharing : null,
      ),
    );

void main() async {
  setUpAll(registerBattleFallbackValues);

  group('$BattleBloc and teammates (decision 270)', () {
    late MockBattleRepository repository;
    late StreamController<ConnectionStatus> connection;
    late StreamController<BattleSnapshot> snapshots;

    BattleBloc build() =>
        BattleBloc(repository: repository, preCheck: testPreCheck());

    setUp(() {
      repository = MockBattleRepository();
      connection = StreamController<ConnectionStatus>.broadcast(sync: true);
      snapshots = StreamController<BattleSnapshot>.broadcast(sync: true);
      when(() => repository.connection).thenAnswer((_) => connection.stream);
      when(() => repository.snapshots).thenAnswer((_) => snapshots.stream);
      when(() => repository.ended).thenAnswer((_) => const Stream.empty());
      when(repository.start).thenReturn(null);
      when(() => repository.stopReason).thenReturn(null);
      when(repository.close).thenAnswer((_) async {});
      when(() => repository.battleTime).thenReturn(const Duration(hours: 1));
      when(
        () => repository.apNow(any()),
      ).thenAnswer((call) => (call.positionalArguments.first as ApView).value);
    });

    tearDown(() async {
      await connection.close();
      await snapshots.close();
    });

    /// Plays the battle with [teammates] in sight, then selects [select].
    Future<void> play(
      BattleBloc cubit,
      List<UnitView> teammates, {
      required String select,
      bool sharing = true,
    }) async {
      await cubit.run(const BattleSubscriptionRequested());
      connection.add(ConnectionStatus.connected);
      snapshots.add(_snapshot(teammates, sharing: sharing));
      await cubit.run(BattleUnitSelected(select));
    }

    blocTest<BattleBloc, BattleState>(
      "selects a teammate's unit to see it, and never orders it",
      build: build,
      act: (cubit) =>
          play(cubit, [_green('t-1', type: 'soldier')], select: 't-1'),
      verify: (cubit) {
        final state = cubit.state;
        expect(state.selectedId, equals('t-1'));
        expect(state.isTeammate(state.selected!), isTrue);
        expect(state.orders(state.selected!), isFalse);
        expect(state.actionBar, isEmpty);
      },
    );

    blocTest<BattleBloc, BattleState>(
      'a teammate commander within 10 m of the own commander is one to '
      'share with',
      build: build,
      act: (cubit) => play(cubit, [_green('c-green')], select: 'c-green'),
      verify: (cubit) {
        expect(cubit.state.sharing, equals(_sharing));
        expect(cubit.state.shareWith, equals('c-green'));
      },
    );

    blocTest<BattleBloc, BattleState>(
      'a teammate commander 20 m away is not',
      build: build,
      act: (cubit) =>
          play(cubit, [_green('c-green', metres: 20)], select: 'c-green'),
      verify: (cubit) => expect(cubit.state.shareWith, isNull),
    );

    blocTest<BattleBloc, BattleState>(
      "a teammate's soldier within 10 m is not",
      build: build,
      act: (cubit) =>
          play(cubit, [_green('t-1', type: 'soldier')], select: 't-1'),
      verify: (cubit) => expect(cubit.state.shareWith, isNull),
    );

    blocTest<BattleBloc, BattleState>(
      'without the sharing of the host nobody is',
      build: build,
      act: (cubit) =>
          play(cubit, [_green('c-green')], select: 'c-green', sharing: false),
      verify: (cubit) => expect(cubit.state.shareWith, isNull),
    );

    blocTest<BattleBloc, BattleState>(
      'an own unit is no one to share with',
      build: build,
      act: (cubit) => play(cubit, [_green('c-green')], select: 'c-1'),
      verify: (cubit) => expect(cubit.state.shareWith, isNull),
    );
  });
}
