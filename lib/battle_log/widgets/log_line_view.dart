import 'package:battle_stats/battle_stats.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:battle_team/battle_log/model/log_line_texts.dart';
import 'package:material_ui/material_ui.dart';

/// The width from which a line shows as a row of columns.
const logTableWidth = 720.0;

/// The header of the log's columns, on a wide screen: each name orders the
/// lines by its column (M7.19).
class LogHeaderRow extends StatelessWidget {
  /// The header with the column names of [names] in the order of
  /// [LogColumn.values]: date and time, section, unit, action, result. A tap
  /// on one calls [onSort]; the column the lines are ordered by, [sorted],
  /// shows its direction, [ascending].
  const new({
    required this.names,
    required this.sorted,
    required this.ascending,
    required this.onSort,
    super.key,
  });

  /// The column names, in order.
  final List<String> names;

  /// The column the lines are ordered by.
  final LogColumn sorted;

  /// Whether the order goes up.
  final bool ascending;

  /// Called with the column the player tapped.
  final ValueChanged<LogColumn> onSort;

  @override
  Widget build(BuildContext context) => _Columns(
    cells: [
      for (final column in LogColumn.values)
        InkWell(
          onTap: () => onSort(column),
          child: Row(
            children: [
              Flexible(child: Text(names[column.index])),
              if (column == sorted)
                Icon(
                  ascending ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 16,
                ),
            ],
          ),
        ),
    ],
    style: Theme.of(context).textTheme.labelLarge,
  );
}

/// {@template log_line_view}
/// One line of a battle log: on a wide screen a row of five columns (date
/// and time, section, unit, action, result), on a narrow one a tile.
/// {@endtemplate}
class LogLineView extends StatelessWidget {
  /// {@macro log_line_view}
  const new({required this.line, required this.texts, super.key});

  /// The line.
  final LogLine line;

  /// Its words.
  final LogLineTexts texts;

  @override
  Widget build(BuildContext context) {
    final results = texts.results(line).join('\n');
    final action = texts.action(line);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= logTableWidth) {
          return _Columns(
            cells: [
              Text(texts.time(line)),
              Text(texts.section(line)),
              Text(texts.unit(line)),
              Text(action),
              Text(results),
            ],
          );
        }
        final who = [
          texts.section(line),
          texts.unit(line),
        ].where((text) => text.isNotEmpty).join(' · ');
        return ListTile(
          dense: true,
          title: Text(
            [
              texts.time(line),
              who,
            ].where((text) => text.isNotEmpty).join(' — '),
          ),
          subtitle: Text(
            [action, results].where((text) => text.isNotEmpty).join('\n'),
          ),
        );
      },
    );
  }
}

class _Columns extends StatelessWidget {
  const new({required this.cells, this.style});

  final List<Widget> cells;
  final TextStyle? style;

  static const _flex = [3, 3, 3, 3, 5];

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
    child: DefaultTextStyle.merge(
      style: style,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (index, cell) in cells.indexed)
            Expanded(
              flex: _flex[index],
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: cell,
              ),
            ),
        ],
      ),
    ),
  );
}
