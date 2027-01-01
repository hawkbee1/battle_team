import 'dart:async';

import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle_log/cubit/battle_log_cubit.dart';
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:battle_team/battle_log/model/log_line_texts.dart';
import 'package:battle_team/battle_log/model/log_selection.dart';
import 'package:battle_team/battle_log/widgets/copy_lines_button.dart';
import 'package:battle_team/battle_log/widgets/log_line_view.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template battle_log_page}
/// The "Battle log" screen (M7.18): the whole log of an ended battle (decision
/// 249), one line per row with its date and time, section (the player's
/// name, never the account: UNIT-32), unit, action and result. Reached
/// from the list of ended battles and from the battle screen once the battle
/// has ended. Needs a `BattleLogRepository` and a `NamesRepository` above
/// it: a unit is named by the name its player gave it (decision 260).
///
/// The player filters the lines by words typed in a field and orders them by
/// any column, ascending or descending (M7.19). He selects the lines he wants
/// and copies them, to paste them in another app (`CopyableArea`), or copies
/// all those the filter keeps with one button (`CopyLinesButton`).
///
/// With a [sectionId] the battle still runs: the log holds what that section
/// learned so far, and may be read again for the lines since (decision 249);
/// it needs the battle's `BattleRepository` above it too.
/// {@endtemplate}
class BattleLogPage extends StatelessWidget {
  /// {@macro battle_log_page}
  const new({required this.battleId, this.sectionId, super.key});

  /// The battle whose log it is.
  final String battleId;

  /// The player's own section, while the battle runs; null once it ended.
  final String? sectionId;

  /// The route to the whole log of the ended battle [battleId].
  static Route<void> route(String battleId) =>
      MaterialPageRoute(builder: (_) => BattleLogPage(battleId: battleId));

  /// The route to the log of [sectionId] so far, during the battle of
  /// [battle], which the page pushed above the battle's screen reads it from.
  static Route<void> liveRoute(BattleRepository battle, String sectionId) =>
      MaterialPageRoute(
        builder: (_) => RepositoryProvider.value(
          value: battle,
          child: BattleLogPage(battleId: battle.battleId, sectionId: sectionId),
        ),
      );

  @override
  Widget build(BuildContext context) => MultiBlocProvider(
    providers: [
      BlocProvider(
        create: (context) {
          final section = sectionId;
          final cubit = BattleLogCubit(
            logs: context.read<BattleLogRepository>(),
            battleId: battleId,
            live: section == null
                ? null
                : (
                    battle: context.read<BattleRepository>(),
                    sectionId: section,
                  ),
          );
          unawaited(cubit.load());
          return cubit;
        },
      ),
      // Not lazy: the names are read while the log is.
      BlocProvider(
        lazy: false,
        create: (context) {
          final cubit = NamesCubit(
            repository: context.read<NamesRepository>(),
            battleId: battleId,
          );
          unawaited(cubit.load());
          return cubit;
        },
      ),
    ],
    child: BattleLogView(live: sectionId != null),
  );
}

/// {@template battle_log_view}
/// What [BattleLogPage] shows of its `BattleLogCubit`.
/// {@endtemplate}
class BattleLogView extends StatelessWidget {
  /// {@macro battle_log_view}
  const new({this.live = false, super.key});

  /// Whether the log is the section's so far: it says so, and can be read
  /// again.
  final bool live;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.battleLogTitle),
        actions: [
          if (live)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: l10n.battleLogRefresh,
              onPressed: () => unawaited(context.read<BattleLogCubit>().load()),
            ),
        ],
      ),
      body: SafeArea(
        child: BlocBuilder<BattleLogCubit, BattleLogState>(
          builder: (context, state) => switch (state) {
            BattleLogLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            BattleLogFailed(:final reason) => _Problem(
              text: l10n.battleLogProblem(reason.name),
            ),
            BattleLogLoaded(log: (sectionId: _, :final lines))
                when lines.isEmpty =>
              Center(child: CopyableArea(child: Text(l10n.battleLogEmpty))),
            final BattleLogLoaded loaded => _Lines(loaded, live: live),
          },
        ),
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const new(this.loaded, {required this.live});

  final BattleLogLoaded loaded;
  final bool live;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<BattleLogCubit>();
    final texts = LogLineTexts(
      l10n,
      locale: Localizations.localeOf(context).toLanguageTag(),
      ownSectionId: loaded.log.sectionId,
      names: context.watch<NamesCubit>().state.names,
    );
    final shown = LogSelection(
      texts: texts,
      query: loaded.query,
      column: loaded.column,
      ascending: loaded.ascending,
    ).of(loaded.log.lines);
    final names = [
      l10n.battleLogTime,
      l10n.battleLogSection,
      l10n.battleLogUnit,
      l10n.battleLogAction,
      l10n.battleLogResult,
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= logTableWidth;
        return Column(
          children: [
            if (live)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: CopyableArea(
                  child: Text(
                    l10n.battleLogLiveNote,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
            _FilterBar(
              query: loaded.query,
              onQuery: cubit.filter,
              buttons: [
                if (!wide)
                  _SortMenu(
                    names: names,
                    sorted: loaded.column,
                    ascending: loaded.ascending,
                    onSort: cubit.sortBy,
                  ),
                CopyLinesButton(lines: shown, texts: texts),
              ],
            ),
            if (wide)
              LogHeaderRow(
                names: names,
                sorted: loaded.column,
                ascending: loaded.ascending,
                onSort: cubit.sortBy,
              ),
            const Divider(height: 1),
            Expanded(
              child: shown.isEmpty
                  ? Center(
                      child: CopyableArea(child: Text(l10n.battleLogNoMatch)),
                    )
                  : CopyableArea.lazy(
                      child: ListView.separated(
                        itemCount: shown.length,
                        separatorBuilder: (context, index) =>
                            const Divider(height: 1),
                        itemBuilder: (context, index) => CopyableBlock(
                          child: LogLineView(line: shown[index], texts: texts),
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// The field the player types the words to find in, and the buttons beside
/// it: what copies the lines, and on a phone the menu that orders them.
class _FilterBar extends StatefulWidget {
  const new({
    required this.query,
    required this.onQuery,
    required this.buttons,
  });

  final String query;
  final ValueChanged<String> onQuery;
  final List<Widget> buttons;

  @override
  State<_FilterBar> createState() => _FilterBarState();
}

class _FilterBarState extends State<_FilterBar> {
  late final _controller = TextEditingController(text: widget.query);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    child: Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            onChanged: widget.onQuery,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: context.l10n.battleLogFilter,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ),
        ...widget.buttons,
      ],
    ),
  );
}

/// The columns to order the lines by, on a screen too narrow for a header.
class _SortMenu extends StatelessWidget {
  const new({
    required this.names,
    required this.sorted,
    required this.ascending,
    required this.onSort,
  });

  final List<String> names;
  final LogColumn sorted;
  final bool ascending;
  final ValueChanged<LogColumn> onSort;

  @override
  Widget build(BuildContext context) => PopupMenuButton<LogColumn>(
    icon: const Icon(Icons.sort),
    tooltip: context.l10n.battleLogSortBy,
    onSelected: onSort,
    itemBuilder: (context) => [
      for (final column in LogColumn.values)
        PopupMenuItem(
          value: column,
          child: Row(
            children: [
              Expanded(child: Text(names[column.index])),
              if (column == sorted)
                Icon(
                  ascending ? Icons.arrow_upward : Icons.arrow_downward,
                  size: 16,
                ),
            ],
          ),
        ),
    ],
  );
}

class _Problem extends StatelessWidget {
  const new({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CopyableArea(child: Text(text, textAlign: TextAlign.center)),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => unawaited(context.read<BattleLogCubit>().load()),
            child: Text(context.l10n.battleLogRetry),
          ),
        ],
      ),
    ),
  );
}
