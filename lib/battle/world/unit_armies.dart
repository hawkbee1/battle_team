// The armies, the looks of their own that the units of the first two teams
// take, kept apart from the GPU code so they are tested.

import 'package:battle_team/battle/world/team_colours.dart';

/// An army: the models the designer made for the units of one team.
enum Army {
  /// The first team's: worms.
  worms,

  /// The second team's: spiders.
  spiders,
}

/// The unit types each army has a model of. A unit of another type keeps
/// the model every team shares (`UnitModels`).
const armyUnitTypes = <Army, Set<String>>{
  .worms: {'commander', 'soldier', 'engineer', 'jeep', 'mortar', 'scout'},
  .spiders: {'commander', 'soldier', 'engineer', 'jeep', 'mortar', 'scout'},
};

/// The unit types drawn with the model of another: the medic is a soldier
/// (decision 60), the test unit looks like an engineer (the designer,
/// 2026-12-05).
const drawnAs = {'medic': 'soldier', 'test_unit': 'engineer'};

/// The army of [team]: the worms for the first team and the spiders for the
/// second, by their place among the teams (`teamIndex`) or by the names the
/// playtest gives them, `blue` and `red`; null for the other teams.
Army? armyOf(String? team) => switch (team) {
  'blue' => .worms,
  'red' => .spiders,
  _ => switch (teamIndex(team)) {
    0 => .worms,
    1 => .spiders,
    _ => null,
  },
};

/// The model of its army that a unit of [team] and of [unitType] is drawn
/// with: the army, and the unit type whose model it is. Null when the unit
/// keeps the shared model: its team has no army, or its army no model of
/// its type.
({Army army, String model})? armyModelOf(String? team, String unitType) {
  final army = armyOf(team);
  if (army == null) return null;
  final model = drawnAs[unitType] ?? unitType;
  return armyUnitTypes[army]!.contains(model)
      ? (army: army, model: model)
      : null;
}
