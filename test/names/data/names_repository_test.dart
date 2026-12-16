import 'package:appwrite_api_client/appwrite_api_client.dart';
import 'package:battle_rules/battle_rules.dart' show drawnSectionName;
import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hawkbee_schema/hawkbee_schema.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

AppwriteRow _section(String id, {String? name, Map<String, String>? units}) =>
    AppwriteRow(
      id: id,
      data: SectionRow(
        id: id,
        warId: 'w-1',
        accountId: 'a-$id',
        kept: const KeptSection(money: 500, xp: 0),
        name: name,
        unitNames: units ?? const {},
      ).toData(),
    );

AppwriteRow _battle(Map<String, List<String>> teams) => AppwriteRow(
  id: 'b-1',
  data: BattleRow(
    id: 'b-1',
    warId: 'w-1',
    mapId: 'valley',
    seed: 7,
    status: BattleStatus.running,
    teams: teams,
  ).toData(),
);

void main() {
  group(AppwriteNamesRepository, () {
    late MockAppwriteApiClient apiClient;
    late AppwriteNamesRepository repository;
    late LogCapture log;

    setUp(() {
      apiClient = MockAppwriteApiClient();
      repository = AppwriteNamesRepository(apiClient: apiClient);
      log = LogCapture();
    });

    tearDown(() => log.cancel());

    void stubBattles(List<AppwriteRow> battles) => when(
      () => apiClient.findRows(
        databaseId: AppwriteIds.databaseId,
        tableId: AppwriteIds.battlesTableId,
        equal: {
          r'$id': ['b-1'],
        },
      ),
    ).thenAnswer((_) async => battles);

    group('namesOf', () {
      test('UNIT-45, UNIT-46 reads the names of both teams', () async {
        stubBattles([
          _battle({
            'blue': ['s-1'],
            'red': ['s-2'],
          }),
        ]);
        when(
          () => apiClient.findRows(
            databaseId: AppwriteIds.databaseId,
            tableId: AppwriteIds.sectionsTableId,
            equal: {
              r'$id': ['s-1', 's-2'],
            },
          ),
        ).thenAnswer(
          (_) async => [
            _section('s-1', name: 'Blue One', units: {'u-1': 'Big Joe'}),
            _section('s-2'),
          ],
        );

        final names = await repository.namesOf('b-1');

        expect(names.sectionName('s-1'), equals('Blue One'));
        expect(names.unitName('s-1', 'u-1'), equals('Big Joe'));
        expect(names.sectionName('s-2'), equals(drawnSectionName('s-2')));
      });

      test(
        'an unknown battle, or one with no team, has no name given',
        () async {
          stubBattles([]);

          expect(await repository.namesOf('b-1'), equals(const BattleNames()));
          verifyNever(
            () => apiClient.findRows(
              databaseId: AppwriteIds.databaseId,
              tableId: AppwriteIds.sectionsTableId,
              equal: any(named: 'equal'),
            ),
          );
        },
      );

      for (final (kind, reason) in [
        (AppwriteFailureKind.unreachable, NamesFailureReason.unreachable),
        (AppwriteFailureKind.other, NamesFailureReason.other),
      ]) {
        test('a failed read is a $reason', () async {
          when(
            () => apiClient.findRows(
              databaseId: any(named: 'databaseId'),
              tableId: any(named: 'tableId'),
              equal: any(named: 'equal'),
            ),
          ).thenThrow(AppwriteRowsFailure('failed', kind: kind));

          await expectLater(
            repository.namesOf('b-1'),
            throwsA(
              isA<NamesFailure>().having((f) => f.reason, 'reason', reason),
            ),
          );
          expect(log.lines, contains('WARNING names not read: ${kind.name}'));
        });
      }

      test('a row it cannot read is an other failure', () async {
        stubBattles([
          const AppwriteRow(id: 'b-1', data: {'war_id': 3}),
        ]);

        await expectLater(
          repository.namesOf('b-1'),
          throwsA(
            isA<NamesFailure>().having(
              (f) => f.reason,
              'reason',
              NamesFailureReason.other,
            ),
          ),
        );
        expect(
          log.lines,
          contains('SEVERE names not read: a row is not readable'),
        );
      });
    });

    group('rename', () {
      void stubExecution(AppwriteExecution answer) => when(
        () => apiClient.execute(
          functionId: AppwriteIds.namesFunctionId,
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => answer);

      test('UNIT-45 names a unit through bt_names', () async {
        stubExecution(
          const AppwriteExecution(
            statusCode: 200,
            body: {
              'name': null,
              'unitNames': {'u-1': 'Big Joe'},
            },
          ),
        );

        final section = await repository.rename(
          sectionId: 's-1',
          unitId: 'u-1',
          name: 'Big Joe',
        );

        expect(section, equals(const SectionNames(units: {'u-1': 'Big Joe'})));
        verify(
          () => apiClient.execute(
            functionId: AppwriteIds.namesFunctionId,
            body: {'sectionId': 's-1', 'name': 'Big Joe', 'unitId': 'u-1'},
          ),
        ).called(1);
      });

      test('UNIT-46 names the section, with no unit in the body', () async {
        stubExecution(
          const AppwriteExecution(
            statusCode: 200,
            body: {'name': 'Blue One', 'unitNames': <String, String>{}},
          ),
        );

        final section = await repository.rename(
          sectionId: 's-1',
          name: 'Blue One',
        );

        expect(section, equals(const SectionNames(name: 'Blue One')));
        verify(
          () => apiClient.execute(
            functionId: AppwriteIds.namesFunctionId,
            body: {'sectionId': 's-1', 'name': 'Blue One'},
          ),
        ).called(1);
      });

      for (final (error, reason) in [
        ('bad_name', NamesFailureReason.badName),
        ('not_your_section', NamesFailureReason.other),
      ]) {
        test('Q-UNIT-34 a refusal $error is a $reason', () async {
          stubExecution(
            AppwriteExecution(statusCode: 400, body: {'error': error}),
          );

          await expectLater(
            repository.rename(sectionId: 's-1', name: 'x'),
            throwsA(
              isA<NamesFailure>().having((f) => f.reason, 'reason', reason),
            ),
          );
          expect(log.lines, contains('WARNING rename refused: $error'));
        });
      }

      for (final body in <Map<String, Object?>>[
        {'name': 3, 'unitNames': <String, Object?>{}},
        {'name': null, 'unitNames': 'none'},
        {
          'name': null,
          'unitNames': {'u-1': 3},
        },
        {'name': null},
      ]) {
        test('an answer it cannot read, $body, is an other failure', () async {
          stubExecution(AppwriteExecution(statusCode: 200, body: body));

          await expectLater(
            repository.rename(sectionId: 's-1', name: 'x'),
            throwsA(
              isA<NamesFailure>().having(
                (f) => f.reason,
                'reason',
                NamesFailureReason.other,
              ),
            ),
          );
          expect(
            log.lines,
            contains('SEVERE rename answered with a body it cannot read'),
          );
        });
      }

      for (final (kind, reason) in [
        (AppwriteFailureKind.unreachable, NamesFailureReason.unreachable),
        (AppwriteFailureKind.other, NamesFailureReason.other),
      ]) {
        test('a failed execution is a $reason', () async {
          when(
            () => apiClient.execute(
              functionId: AppwriteIds.namesFunctionId,
              body: any(named: 'body'),
            ),
          ).thenThrow(AppwriteExecutionFailure('failed', kind: kind));

          await expectLater(
            repository.rename(sectionId: 's-1', name: 'x'),
            throwsA(
              isA<NamesFailure>().having((f) => f.reason, 'reason', reason),
            ),
          );
          expect(log.lines, contains('WARNING rename failed: ${kind.name}'));
        });
      }
    });
  });

  group(NamesFailure, () {
    test('says its reason', () {
      expect(
        const NamesFailure(NamesFailureReason.badName).toString(),
        equals('NamesFailure: badName'),
      );
    });
  });
}
