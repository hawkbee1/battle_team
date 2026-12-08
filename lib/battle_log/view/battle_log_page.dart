import 'dart:async';

import 'package:battle_team/battle_log/cubit/battle_log_cubit.dart';
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_column.dart';
import 'package:battle_team/battle_log/model/log_line_texts.dart';
import 'package:battle_team/battle_log/model/log_selection.dart';
import 'package:battle_team/battle_log/widgets/log_line_view.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template battle_log_page}
/// The "Battle log" screen (M7.18): the account's own section's log of an
/// ended battle, one line per row with its date and time, section (the
/// player's name, never the account: UNIT-32), unit, action and result, cut
/// by the host to what the section learned (decisions 234, 237). Reached
/// from the list of ended battles and from the battle screen once the battle
/// has ended. Needs a `BattleLogRepository` above it.
///
/// The player filters the lines by words typed in a field and orders them by
/// any column, ascending or descending (M7.19).
/// {@endtemplate}
class BattleLogPage extends StatelessWidget {
  /// {@macro battle_log_page}
  const new({required this.battleId, super.key});

  /// The battle.
  final String battleId;

  /// The route to this page for [battleId].
  static Route<void> route(String battleId) => MaterialPageRoute(
    builder: (context) => BattleLogPage(battleId: battleId),
  );

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) {
      final cubit = BattleLogCubit(
        repository: context.read<BattleLogRepository>(),
        battleId: battleId,
      );
      unawaited(cubit.load());
      return cubit;
    },
    child: const BattleLogView(),
  );
}

/// {@template battle_log_view}
/// What [BattleLogPage] shows of its `BattleLogCubit`.
/// {@endtemplate}
class BattleLogView extends StatelessWidget {
  /// {@macro battle_log_view}
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.battleLogTitle)),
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
              Center(child: Text(l10n.battleLogEmpty)),
            final BattleLogLoaded loaded => _Lines(loaded),
          },
        ),
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const new(this.loaded);

  final BattleLogLoaded loaded;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.read<BattleLogCubit>();
    final texts = LogLineTexts(
      l10n,
      locale: Localizations.localeOf(context).toLanguageTag(),
      ownSectionId: loaded.log.sectionId,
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
            _FilterBar(
              query: loaded.query,
              onQuery: cubit.filter,
              sort: wide
                  ? null
                  : _SortMenu(
                      names: names,
                      sorted: loaded.column,
                      ascending: loaded.ascending,
                      onSort: cubit.sortBy,
                    ),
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
                  ? Center(child: Text(l10n.battleLogNoMatch))
                  : ListView.separated(
                      itemCount: shown.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1),
                      itemBuilder: (context, index) =>
                          LogLineView(line: shown[index], texts: texts),
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// The field the player types the words to find in, and on a phone the menu
/// that orders the lines.
class _FilterBar extends StatefulWidget {
  const new({required this.query, required this.onQuery, required this.sort});

  final String query;
  final ValueChanged<String> onQuery;
  final Widget? sort;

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
        ?widget.sort,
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
          Text(text, textAlign: TextAlign.center),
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
