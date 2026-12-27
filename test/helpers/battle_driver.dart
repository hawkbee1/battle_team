import 'package:battle_team/battle/battle.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drives a battle bloc as the player does.
extension BattleBlocDriver on BattleBloc {
  /// Adds [event] and lets it run, the orders it sends answered: in real
  /// time.
  Future<void> run(BattleBlocEvent event) async {
    add(event);
    await pumpEventQueue();
  }
}
