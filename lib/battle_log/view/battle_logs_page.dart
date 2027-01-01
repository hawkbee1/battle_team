import 'dart:async';

import 'package:battle_team/battle_log/cubit/battle_logs_cubit.dart';
import 'package:battle_team/battle_log/data/battle_log_repository.dart';
import 'package:battle_team/battle_log/view/battle_log_page.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template battle_logs_page}
/// The ended battles the account had a section in (M7.18), reached from the
/// battle list: each opens its "Battle log" screen. Needs a
/// `BattleLogRepository` above it.
/// {@endtemplate}
class BattleLogsPage extends StatelessWidget {
  /// {@macro battle_logs_page}
  const new({required this.accountId, super.key});

  /// The signed-in account.
  final String accountId;

  /// The route to this page for [accountId].
  static Route<void> route(String accountId) => MaterialPageRoute(
    builder: (context) => BattleLogsPage(accountId: accountId),
  );

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (context) {
      final cubit = BattleLogsCubit(
        repository: context.read<BattleLogRepository>(),
        accountId: accountId,
      );
      unawaited(cubit.load());
      return cubit;
    },
    child: const BattleLogsView(),
  );
}

/// {@template battle_logs_view}
/// What [BattleLogsPage] shows of its `BattleLogsCubit`.
/// {@endtemplate}
class BattleLogsView extends StatelessWidget {
  /// {@macro battle_logs_view}
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.battleLogsTitle)),
      body: SafeArea(
        child: BlocBuilder<BattleLogsCubit, BattleLogsState>(
          builder: (context, state) => switch (state) {
            BattleLogsLoading() => const Center(
              child: CircularProgressIndicator(),
            ),
            BattleLogsFailed(:final reason) => _Message(
              text: l10n.battleLogsProblem(reason.name),
              retry: true,
            ),
            BattleLogsListed(:final battles) when battles.isEmpty => _Message(
              text: l10n.battleLogsNone,
            ),
            BattleLogsListed(:final battles) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                for (final battle in battles)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.receipt_long),
                      title: Text(l10n.battleEntryBattleOn(battle.mapId)),
                      subtitle: Text(l10n.battleEntryWar(battle.warId)),
                      onTap: () =>
                          Navigator.of(context)
                              .push(BattleLogPage.route(battle.battleId)),
                    ),
                  ),
              ],
            ),
          },
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const new({required this.text, this.retry = false});

  final String text;
  final bool retry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          CopyableArea(child: Text(text, textAlign: TextAlign.center)),
          if (retry) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () =>
                  unawaited(context.read<BattleLogsCubit>().load()),
              child: Text(context.l10n.battleLogRetry),
            ),
          ],
        ],
      ),
    ),
  );
}
