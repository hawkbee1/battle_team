import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/battle_log.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _first = LogLine(
  at: Duration(seconds: 30),
  sectionId: 's-blue',
  player: 'Camille',
  unitId: 'mortar-1',
  unitType: 'mortar',
  action: LogAction('move', target: '10, 20'),
  results: [LogResult('moving', detail: '0:02:00')],
);
const _second = LogLine(
  at: Duration(seconds: 10),
  sectionId: 's-red',
  player: 'Lou',
  unitId: 'soldier-2',
  unitType: 'soldier',
  results: [LogResult('moving', detail: '0:01:00')],
);
const _third = LogLine(
  at: Duration(seconds: 20),
  sectionId: 's-blue',
  player: 'Camille',
  unitId: 'soldier-3',
  unitType: 'soldier',
  action: LogAction('capture', target: 'relic-1'),
  results: [LogResult('capturing', subject: 'relic-1')],
);
const List<LogLine> _lines = [_first, _second, _third];

void main() {
  late LogLineTexts texts;

  setUp(() async {
    texts = LogLineTexts(
      await AppLocalizations.delegate.load(const Locale('en')),
      locale: 'en',
      ownSectionId: 's-blue',
    );
  });

  LogSelection selection({
    String query = '',
    LogColumn column = LogColumn.time,
    bool ascending = true,
  }) => LogSelection(
    texts: texts,
    query: query,
    column: column,
    ascending: ascending,
  );

  group(LogSelection, () {
    test('M7.19 orders by time, ascending, by default', () {
      expect(selection().of(_lines), [_second, _third, _first]);
    });

    test('M7.19 orders by time, descending the exact reverse', () {
      expect(selection(ascending: false).of(_lines), [_first, _third, _second]);
    });

    test('M7.19 orders by each text column, in either direction', () {
      expect(selection(column: LogColumn.section).of(_lines), [
        _first,
        _third,
        _second,
      ]);
      expect(selection(column: LogColumn.unit, ascending: false).of(_lines), [
        _third,
        _second,
        _first,
      ]);
      expect(selection(column: LogColumn.action).of(_lines), [
        _second,
        _third,
        _first,
      ]);
      expect(selection(column: LogColumn.result, ascending: false).of(_lines), [
        _first,
        _second,
        _third,
      ]);
    });

    test('M7.19 lines that tie stay in log order in both directions', () {
      expect(selection(column: LogColumn.section).of([_third, _first]), [
        _third,
        _first,
      ]);
      expect(
        selection(
          column: LogColumn.section,
          ascending: false,
        ).of([_third, _first]),
        [_third, _first],
      );
    });

    test('M7.19 keeps the lines that hold every word, in any case', () {
      expect(selection(query: 'SOLDIER moving').of(_lines), [_second]);
      expect(selection(query: '  camille  ').of(_lines), [_third, _first]);
      expect(selection(query: 'relic-1').of(_lines), [_third]);
      expect(selection(query: 'move to 10').of(_lines), [_first]);
      expect(selection(query: 'nothing like it').of(_lines), isEmpty);
    });
  });
}
