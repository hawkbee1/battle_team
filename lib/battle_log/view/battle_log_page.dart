import 'dart:async';

import 'package:battle_stats/battle_stats.dart' show LogLine;
import 'package:battle_team/battle_log/cubit/battle_log_cubit.dart';
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/model/log_line_texts.dart';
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
            BattleLogLoaded(log: (:final sectionId, :final lines)) => _Lines(
              sectionId: sectionId,
              lines: lines,
            ),
          },
        ),
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const new({required this.sectionId, required this.lines});

  final String sectionId;
  final List<LogLine> lines;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final texts = LogLineTexts(
      l10n,
      locale: Localizations.localeOf(context).toLanguageTag(),
      ownSectionId: sectionId,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= logTableWidth;
        return ListView.separated(
          itemCount: lines.length + (wide ? 1 : 0),
          separatorBuilder: (context, index) => const Divider(height: 1),
          itemBuilder: (context, index) => wide && index == 0
              ? LogHeaderRow(
                  names: [
                    l10n.battleLogTime,
                    l10n.battleLogSection,
                    l10n.battleLogUnit,
                    l10n.battleLogAction,
                    l10n.battleLogResult,
                  ],
                )
              : LogLineView(
                  line: lines[wide ? index - 1 : index],
                  texts: texts,
                ),
        );
      },
    );
  }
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
