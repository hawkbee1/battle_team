import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

void main() {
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
  });

  group(BattleLogCubit, () {
    const log = (sectionId: 's-1', lines: [LogLine(at: Duration(seconds: 1))]);

    blocTest<BattleLogCubit, BattleLogState>(
      "M7.18 reads the section's log of the battle",
      setUp: () =>
          when(() => repository.read('b-1')).thenAnswer((_) async => log),
      build: () => BattleLogCubit(read: () => repository.read('b-1')),
      act: (cubit) => cubit.load(),
      expect: () => [const BattleLogLoading(), const BattleLogLoaded(log)],
    );

    blocTest<BattleLogCubit, BattleLogState>(
      'M7.18 says why it cannot read it, and reads again',
      setUp: () => when(() => repository.read('b-1'))
          .thenThrow(const BattleLogFailure(BattleLogFailureReason.notReady)),
      build: () => BattleLogCubit(read: () => repository.read('b-1')),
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
      build: () => BattleLogCubit(read: () => repository.read('b-1')),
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
      build: () => BattleLogCubit(read: () => repository.read('b-1')),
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
      build: () => BattleLogCubit(read: () => repository.read('b-1')),
      act: (cubit) => cubit
        ..filter('mortar')
        ..sortBy(LogColumn.unit),
      expect: () => const <BattleLogState>[],
    );
  });
}
