import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart' show LogReply;
import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
  group('the battle log cubits', () {
    late MockBattleLogRepository repository;

    setUp(() => repository = MockBattleLogRepository());

    group(BattleLogsCubit, () {
      const ended = (battleId: 'b-1', mapId: 'valley', warId: 'w-1');

      blocTest<BattleLogsCubit, BattleLogsState>(
        'M7.18 lists the ended battles of the account',
        setUp: () =>
            when(() => repository.endedBattles('a-1'))
                .thenAnswer((_) async => [ended]),
        build: () => BattleLogsCubit(repository: repository, accountId: 'a-1'),
        act: (cubit) => cubit.load(),
        expect: () => [
          const BattleLogsLoading(),
          const BattleLogsListed([ended]),
        ],
      );

      blocTest<BattleLogsCubit, BattleLogsState>(
        'M7.18 says why it cannot list them',
        setUp: () => when(
          () => repository.endedBattles('a-1'),
        ).thenThrow(const BattleLogFailure(BattleLogFailureReason.unreachable)),
        build: () => BattleLogsCubit(repository: repository, accountId: 'a-1'),
        act: (cubit) => cubit.load(),
        expect: () => [
          const BattleLogsLoading(),
          const BattleLogsFailed(BattleLogFailureReason.unreachable),
        ],
      );

      test('keeps quiet when the battles come after the page closed', () async {
        final battles = Completer<List<EndedBattle>>();
        when(() => repository.endedBattles('a-1'))
            .thenAnswer((_) => battles.future);
        final cubit = BattleLogsCubit(repository: repository, accountId: 'a-1');
        final loading = cubit.load();

        await cubit.close();
        battles.complete([ended]);

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLogsLoading()));
      });

      test('keeps quiet when the lookup fails after the page closed', () async {
        final battles = Completer<List<EndedBattle>>();
        when(() => repository.endedBattles('a-1'))
            .thenAnswer((_) => battles.future);
        final cubit = BattleLogsCubit(repository: repository, accountId: 'a-1');
        final loading = cubit.load();

        await cubit.close();
        battles.completeError(
          const BattleLogFailure(BattleLogFailureReason.unreachable),
        );

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLogsLoading()));
      });
    });

    group(BattleLogCubit, () {
      const log = (
        sectionId: 's-1',
        lines: [LogLine(at: Duration(seconds: 1))],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        "M7.18 reads the section's log of the battle",
        setUp: () =>
            when(() => repository.read('b-1')).thenAnswer((_) async => log),
        build: () => BattleLogCubit(logs: repository, battleId: 'b-1'),
        act: (cubit) => cubit.load(),
        expect: () => [const BattleLogLoading(), const BattleLogLoaded(log)],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'M7.18 says why it cannot read it, and reads again',
        setUp: () => when(() => repository.read('b-1'))
            .thenThrow(const BattleLogFailure(BattleLogFailureReason.notReady)),
        build: () => BattleLogCubit(logs: repository, battleId: 'b-1'),
        act: (cubit) async {
          await cubit.load();
          when(() => repository.read('b-1')).thenAnswer((_) async => log);
          await cubit.load();
        },
        expect: () => [
          const BattleLogLoading(),
          const BattleLogFailed(BattleLogFailureReason.notReady),
          const BattleLogLoading(),
          const BattleLogLoaded(log),
        ],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'M7.19 filters the lines, and orders them by a column, the other way '
        'round when asked again',
        setUp: () =>
            when(() => repository.read('b-1')).thenAnswer((_) async => log),
        build: () => BattleLogCubit(logs: repository, battleId: 'b-1'),
        act: (cubit) async {
          await cubit.load();
          cubit
            ..filter('mortar')
            ..sortBy(LogColumn.unit)
            ..sortBy(LogColumn.unit)
            ..sortBy(LogColumn.result);
        },
        skip: 2,
        expect: () => [
          const BattleLogLoaded(log, query: 'mortar'),
          const BattleLogLoaded(log, query: 'mortar', column: LogColumn.unit),
          const BattleLogLoaded(
            log,
            query: 'mortar',
            column: LogColumn.unit,
            ascending: false,
          ),
          const BattleLogLoaded(log, query: 'mortar', column: LogColumn.result),
        ],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'decision 249 reads the log again, keeping the filter and the order',
        setUp: () =>
            when(() => repository.read('b-1')).thenAnswer((_) async => log),
        build: () => BattleLogCubit(logs: repository, battleId: 'b-1'),
        act: (cubit) async {
          await cubit.load();
          cubit
            ..filter('mortar')
            ..sortBy(LogColumn.unit);
          await cubit.load();
        },
        skip: 4,
        expect: () => [
          const BattleLogLoading(),
          const BattleLogLoaded(log, query: 'mortar', column: LogColumn.unit),
        ],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'M7.19 has nothing to filter or order before the log is read',
        build: () => BattleLogCubit(logs: repository, battleId: 'b-1'),
        act: (cubit) => cubit
          ..filter('mortar')
          ..sortBy(LogColumn.unit),
        expect: () => const <BattleLogState>[],
      );

      test('keeps quiet when the log comes after the page closed', () async {
        final read = Completer<SectionLog>();
        when(() => repository.read('b-1')).thenAnswer((_) => read.future);
        final cubit = BattleLogCubit(logs: repository, battleId: 'b-1');
        final loading = cubit.load();

        await cubit.close();
        read.complete(log);

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLogLoading()));
      });

      test('keeps quiet when the read fails after the page closed', () async {
        final read = Completer<SectionLog>();
        when(() => repository.read('b-1')).thenAnswer((_) => read.future);
        final cubit = BattleLogCubit(logs: repository, battleId: 'b-1');
        final loading = cubit.load();

        await cubit.close();
        read.completeError(
          const BattleLogFailure(BattleLogFailureReason.notReady),
        );

        await expectLater(loading, completes);
        expect(cubit.state, equals(const BattleLogLoading()));
      });
    });

    group('$BattleLogCubit while the battle runs (decision 249)', () {
      const mine = LogLine(
        at: Duration(seconds: 1),
        sectionId: 's-1',
        player: 'a-1',
        unitId: 'soldier-1',
      );
      const seen = LogLine(
        at: Duration(seconds: 2),
        sectionId: 's-2',
        player: 'a-2',
        unitId: 'soldier-2',
      );
      const alone = LogLine(at: Duration(seconds: 3), unitId: 'relic-1');
      late MockBattleRepository battle;
      late LogCapture log;

      setUp(() {
        battle = MockBattleRepository();
        log = LogCapture();
        addTearDown(log.cancel);
      });

      BattleLogCubit build() => BattleLogCubit(
        logs: repository,
        battleId: 'b-1',
        live: (battle: battle, sectionId: 's-1'),
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'reads every page of the log from the host, and names the players, '
        'never showing an account',
        setUp: () {
          when(() => battle.requestLog(0)).thenAnswer(
            (_) async => LogReply(
              from: 0,
              total: 3,
              lines: encodeLogLines([mine, seen]),
            ),
          );
          when(() => battle.requestLog(2)).thenAnswer(
            (_) async =>
                LogReply(from: 2, total: 3, lines: encodeLogLines([alone])),
          );
          when(() => repository.playerNames('b-1', {'a-1', 'a-2'}))
              .thenAnswer((_) async => {'a-1': 'Camille'});
        },
        build: build,
        act: (cubit) => cubit.load(),
        skip: 1,
        verify: (cubit) {
          final loaded = cubit.state as BattleLogLoaded;
          expect(loaded.log.sectionId, equals('s-1'));
          expect(
            loaded.log.lines.map((line) => line.player),
            equals(['Camille', '', null]),
          );
          expect(
            loaded.log.lines.map((line) => line.unitId),
            equals(['soldier-1', 'soldier-2', 'relic-1']),
          );
          verify(() => battle.requestLog(0)).called(1);
          verify(() => battle.requestLog(2)).called(1);
          expect(log.lines, equals(['INFO live battle log read: 3 lines']));
          expect(log.texts.join(), isNot(contains('soldier')));
        },
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'an empty log needs no names, and ends at an empty page',
        setUp: () {
          when(() => battle.requestLog(0)).thenAnswer(
            (_) async => const LogReply(from: 0, total: 9, lines: ''),
          );
          when(() => repository.playerNames('b-1', <String>{}))
              .thenAnswer((_) async => const {});
        },
        build: build,
        act: (cubit) => cubit.load(),
        expect: () => [
          const BattleLogLoading(),
          isA<BattleLogLoaded>()
              .having((loaded) => loaded.log.sectionId, 'section', 's-1')
              .having((loaded) => loaded.log.lines, 'lines', isEmpty),
        ],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'says the host could not be reached when the socket is lost',
        setUp: () =>
            when(() => battle.requestLog(0)).thenAnswer((_) async => null),
        build: build,
        act: (cubit) => cubit.load(),
        expect: () => const [
          BattleLogLoading(),
          BattleLogFailed(BattleLogFailureReason.unreachable),
        ],
      );

      blocTest<BattleLogCubit, BattleLogState>(
        'says it could not read a page the host sent that is not a log',
        setUp: () => when(() => battle.requestLog(0)).thenAnswer(
          (_) async => const LogReply(from: 0, total: 1, lines: 'not json'),
        ),
        build: build,
        act: (cubit) => cubit.load(),
        expect: () => const [
          BattleLogLoading(),
          BattleLogFailed(BattleLogFailureReason.other),
        ],
      );
    });
  });
}
