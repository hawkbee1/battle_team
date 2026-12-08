import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hawkbee_schema/hawkbee_schema.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

AppwriteRow _section(String id, String warId) => AppwriteRow(
  id: id,
  data: SectionRow(
    id: id,
    warId: warId,
    accountId: 'a-1',
    kept: const KeptSection(money: 500, xp: 0),
  ).toData(),
);

AppwriteRow _battle(String id, String warId, List<String> sections) =>
    AppwriteRow(
      id: id,
      data: BattleRow(
        id: id,
        warId: warId,
        mapId: 'valley',
        seed: 7,
        status: BattleStatus.ended,
        teams: {'red': sections},
      ).toData(),
    );

void main() {
  group(AppwriteBattleLogRepository, () {
    late MockAppwriteApiClient apiClient;
    late AppwriteBattleLogRepository repository;
    late LogCapture log;

    setUp(() {
      apiClient = MockAppwriteApiClient();
      repository = AppwriteBattleLogRepository(apiClient: apiClient);
      log = LogCapture();
    });

    tearDown(() => log.cancel());

    void stubRows({
      List<AppwriteRow> sections = const [],
      List<AppwriteRow> battles = const [],
    }) {
      when(
        () => apiClient.findRows(
          databaseId: AppwriteIds.databaseId,
          tableId: AppwriteIds.sectionsTableId,
          equal: {
            'account_id': ['a-1'],
          },
        ),
      ).thenAnswer((_) async => sections);
      when(
        () => apiClient.findRows(
          databaseId: AppwriteIds.databaseId,
          tableId: AppwriteIds.battlesTableId,
          equal: any(named: 'equal'),
        ),
      ).thenAnswer((_) async => battles);
    }

    group('endedBattles', () {
      test("M7.18 lists the ended battles of the account's wars that it "
          'had a section in', () async {
        stubRows(
          sections: [_section('s-1', 'w-1'), _section('s-2', 'w-2')],
          battles: [
            _battle('b-1', 'w-1', ['s-1']),
            _battle('b-2', 'w-1', ['s-9']),
            _battle('b-3', 'w-2', ['s-2']),
          ],
        );

        expect(await repository.endedBattles('a-1'), [
          (battleId: 'b-1', mapId: 'valley', warId: 'w-1'),
          (battleId: 'b-3', mapId: 'valley', warId: 'w-2'),
        ]);
        verify(
          () => apiClient.findRows(
            databaseId: AppwriteIds.databaseId,
            tableId: AppwriteIds.battlesTableId,
            equal: {
              'status': ['ended'],
              'war_id': ['w-1', 'w-2'],
            },
          ),
        ).called(1);
      });

      test('M7.18 has none for an account with no section', () async {
        stubRows();

        expect(await repository.endedBattles('a-1'), isEmpty);
        verifyNever(
          () => apiClient.findRows(
            databaseId: any(named: 'databaseId'),
            tableId: AppwriteIds.battlesTableId,
            equal: any(named: 'equal'),
          ),
        );
      });

      test('M7.18 says why it cannot list them', () async {
        for (final (kind, reason) in [
          (AppwriteFailureKind.unreachable, BattleLogFailureReason.unreachable),
          (AppwriteFailureKind.other, BattleLogFailureReason.other),
        ]) {
          when(
            () => apiClient.findRows(
              databaseId: any(named: 'databaseId'),
              tableId: any(named: 'tableId'),
              equal: any(named: 'equal'),
            ),
          ).thenThrow(AppwriteRowsFailure('failed', kind: kind));

          await expectLater(
            repository.endedBattles('a-1'),
            throwsA(
              isA<BattleLogFailure>().having((f) => f.reason, 'reason', reason),
            ),
          );
        }
        stubRows(
          sections: [const AppwriteRow(id: 's-1', data: {})],
        );
        await expectLater(
          repository.endedBattles('a-1'),
          throwsA(isA<BattleLogFailure>()),
        );
        expect(
          log.lines,
          contains('SEVERE ended battles: a row is not readable'),
        );
      });
    });

    group('read', () {
      void answer(int status, Map<String, Object?> body) =>
          when(
            () => apiClient.execute(
              functionId: AppwriteIds.battleLogFunctionId,
              body: {'battle': 'b-1'},
            ),
          ).thenAnswer(
            (_) async => AppwriteExecution(statusCode: status, body: body),
          );

      test("M7.18 reads the section's log through bt_battle_log, and logs "
          'no line of it (decision 237)', () async {
        const line = LogLine(
          at: Duration(seconds: 3),
          sectionId: 's-1',
          player: 'Camille',
          unitId: 'soldier-1',
        );
        answer(200, {
          'section': 's-1',
          'lines': [line.toJson()],
        });

        final read = await repository.read('b-1');

        expect(read.sectionId, 's-1');
        expect(read.lines, [line]);
        expect(log.lines, ['INFO battle log read: 1 lines']);
        expect(log.texts.join(), isNot(contains('soldier-1')));
        expect(log.texts.join(), isNot(contains('Camille')));
      });

      test('M7.18 says why it cannot read it', () async {
        Future<void> refused(Object reason) => expectLater(
          repository.read('b-1'),
          throwsA(
            isA<BattleLogFailure>().having((f) => f.reason, 'reason', reason),
          ),
        );
        for (final (code, reason) in [
          ('battle_not_ended', BattleLogFailureReason.notReady),
          ('unknown_battle_log', BattleLogFailureReason.notReady),
          ('not_in_battle', BattleLogFailureReason.notInBattle),
          ('unknown_battle', BattleLogFailureReason.other),
        ]) {
          answer(409, {'error': code});
          await refused(reason);
        }
        answer(200, {'section': 's-1'});
        await refused(BattleLogFailureReason.other);
        answer(200, {
          'section': 's-1',
          'lines': [1],
        });
        await refused(BattleLogFailureReason.other);
        when(
          () => apiClient.execute(
            functionId: any(named: 'functionId'),
            body: any(named: 'body'),
          ),
        ).thenThrow(
          const AppwriteExecutionFailure(
            'down',
            kind: AppwriteFailureKind.unreachable,
          ),
        );
        await refused(BattleLogFailureReason.unreachable);
      });

      test('decision 249 asks bt_battle_log for the names of the players, '
          'and has none to ask for no account', () async {
        when(
          () => apiClient.execute(
            functionId: AppwriteIds.battleLogFunctionId,
            body: {
              'battle': 'b-1',
              'names': ['a-1', 'a-2'],
            },
          ),
        ).thenAnswer(
          (_) async => const AppwriteExecution(
            statusCode: 200,
            body: {
              'names': {'a-1': 'Camille', 'a-2': 3},
            },
          ),
        );

        expect(await repository.playerNames('b-1', {'a-1', 'a-2'}), {
          'a-1': 'Camille',
        });
        expect(await repository.playerNames('b-1', {}), isEmpty);
      });

      test('decision 249 says why it cannot name the players', () async {
        Future<void> refused(Object reason) => expectLater(
          repository.playerNames('b-1', {'a-1'}),
          throwsA(
            isA<BattleLogFailure>().having((f) => f.reason, 'reason', reason),
          ),
        );
        for (final answer in [
          const AppwriteExecution(statusCode: 403, body: {'error': 'no'}),
          const AppwriteExecution(statusCode: 200, body: {}),
        ]) {
          when(
            () => apiClient.execute(
              functionId: AppwriteIds.battleLogFunctionId,
              body: any(named: 'body'),
            ),
          ).thenAnswer((_) async => answer);
          await refused(BattleLogFailureReason.other);
        }
        when(
          () => apiClient.execute(
            functionId: any(named: 'functionId'),
            body: any(named: 'body'),
          ),
        ).thenThrow(
          const AppwriteExecutionFailure(
            'down',
            kind: AppwriteFailureKind.unreachable,
          ),
        );
        await refused(BattleLogFailureReason.unreachable);
      });

      test('a failure names its reason', () {
        expect(
          const BattleLogFailure(BattleLogFailureReason.notReady).toString(),
          'BattleLogFailure: notReady',
        );
      });
    });
  });
}
