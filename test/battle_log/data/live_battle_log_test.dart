import 'package:battle_protocol/battle_protocol.dart' show LogReply;
import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../helpers/helpers.dart';

const _mine = LogLine(
  at: Duration(seconds: 1),
  sectionId: 's-1',
  player: 'a-1',
  unitId: 'soldier-1',
);
const _seen = LogLine(
  at: Duration(seconds: 2),
  sectionId: 's-2',
  player: 'a-2',
  unitId: 'soldier-2',
);
const _alone = LogLine(at: Duration(seconds: 3), unitId: 'relic-1');

void main() {
  late MockBattleLogRepository repository;
  late LogCapture log;

  setUp(() {
    repository = MockBattleLogRepository();
    log = LogCapture();
  });

  tearDown(() => log.cancel());

  LiveBattleLog live(Future<LogReply?> Function(int from) page) =>
      LiveBattleLog(
        battleId: 'b-1',
        sectionId: 's-1',
        page: page,
        repository: repository,
      );

  group(LiveBattleLog, () {
    test('decision 249 reads every page of the log, and names the players, '
        'never showing an account', () async {
      final asked = <int>[];
      when(() => repository.playerNames('b-1', {'a-1', 'a-2'}))
          .thenAnswer((_) async => {'a-1': 'Camille'});

      final read = await live((from) async {
        asked.add(from);
        return from == 0
            ? LogReply(from: 0, total: 3, lines: encodeLogLines([_mine, _seen]))
            : LogReply(from: 2, total: 3, lines: encodeLogLines([_alone]));
      }).read();

      expect(asked, [0, 2]);
      expect(read.sectionId, 's-1');
      expect(read.lines.map((line) => line.player), ['Camille', '', null]);
      expect(read.lines.map((line) => line.unitId), [
        'soldier-1',
        'soldier-2',
        'relic-1',
      ]);
      expect(log.lines, ['INFO live battle log read: 3 lines']);
      expect(log.texts.join(), isNot(contains('soldier')));
    });

    test('decision 249 an empty log needs no names, and ends at an empty '
        'page', () async {
      when(() => repository.playerNames('b-1', <String>{}))
          .thenAnswer((_) async => const {});

      final read = await live(
        (from) async => const LogReply(from: 0, total: 9, lines: ''),
      ).read();

      expect(read.lines, isEmpty);
    });

    test('says why it cannot read the log', () async {
      await expectLater(
        live((from) async => null).read(),
        throwsA(
          isA<BattleLogFailure>().having(
            (f) => f.reason,
            'reason',
            BattleLogFailureReason.unreachable,
          ),
        ),
      );
      await expectLater(
        live(
          (from) async => const LogReply(from: 0, total: 1, lines: 'not json'),
        ).read(),
        throwsA(
          isA<BattleLogFailure>().having(
            (f) => f.reason,
            'reason',
            BattleLogFailureReason.other,
          ),
        ),
      );
    });
  });
}
