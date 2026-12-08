import 'package:battle_stats/battle_stats.dart' show LogLine;
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:battle_team/battle_log/model/log_line_texts.dart';

/// {@template log_selection}
/// The lines of a battle log a player asks to see (M7.19): those whose texts
/// hold every word of a [query], ordered by a [column], ascending or
/// descending. Pure: it works on the words [LogLineTexts] gives a line, the
/// ones the screen shows.
/// {@endtemplate}
class LogSelection {
  /// {@macro log_selection}
  const new({
    required this.texts,
    this.query = '',
    this.column = LogColumn.time,
    this.ascending = true,
  });

  /// The words of a line.
  final LogLineTexts texts;

  /// The words to find, separated by spaces, in any order and case; empty
  /// keeps every line.
  final String query;

  /// What the lines are ordered by.
  final LogColumn column;

  /// Whether the order goes up; a descending order is the exact reverse.
  final bool ascending;

  /// The lines of [lines] to show, in order.
  ///
  /// Lines that tie are kept in log order, whatever the direction.
  List<LogLine> of(List<LogLine> lines) {
    final words = query.toLowerCase().split(' ').where((word) => word != '');
    final kept = <(int, LogLine, String)>[
      for (final (index, line) in lines.indexed)
        if (_matches(line, words)) (index, line, _key(line)),
    ];
    final sign = ascending ? 1 : -1;
    kept.sort((a, b) {
      final order = column == LogColumn.time
          ? a.$2.at.compareTo(b.$2.at)
          : a.$3.compareTo(b.$3);
      return order == 0 ? a.$1.compareTo(b.$1) : sign * order;
    });
    return [for (final (_, line, _) in kept) line];
  }

  bool _matches(LogLine line, Iterable<String> words) {
    if (words.isEmpty) return true;
    final text = [
      texts.time(line),
      texts.section(line),
      texts.unit(line),
      texts.action(line),
      ...texts.results(line),
    ].join('\n').toLowerCase();
    return words.every(text.contains);
  }

  String _key(LogLine line) => switch (column) {
    LogColumn.time => '',
    LogColumn.section => texts.section(line),
    LogColumn.unit => texts.unit(line),
    LogColumn.action => texts.action(line),
    LogColumn.result => texts.results(line).join('\n'),
  }.toLowerCase();
}
