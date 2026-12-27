import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle_log/view/battle_log_page.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the battle's log (M7.18, decision 249): the whole log once the battle
/// has ended, the section's so far, cut to what it learned, while it runs.
/// Does nothing before the battle is known.
void openBattleLog(BuildContext context, BattleState state) {
  final battleId = state.battleId;
  if (battleId == null) return;
  final section = state.sectionId;
  Navigator.of(context).push(
    state.ended || section == null
        ? BattleLogPage.route(battleId)
        : BattleLogPage.liveRoute(context.read<BattleRepository>(), section),
  );
}
