// The models units are drawn with: the armies, the looks of their own that
// the scout and the jeep of the first two teams take, the toon soldier, the
// shared vehicle and the HQ's building, kept apart from the GPU code so they
// are tested.

import 'package:battle_team/battle/world/team_colours.dart';
import 'package:equatable/equatable.dart';

/// An army: the models the designer made for the units of one team.
enum Army {
  /// The first team's: worms.
  worms,

  /// The second team's: spiders.
  spiders,
}

/// The unit types each army has a model of: only the jeep and the scout
/// (Q-SOC-20, the designer, 2026-12-14). A unit of another type keeps a
/// model every team shares (`modelOf`).
const armyUnitTypes = <Army, Set<String>>{
  .worms: {'jeep', 'scout'},
  .spiders: {'jeep', 'scout'},
};

/// The army of [team]: the worms for the first team and the spiders for the
/// second, by their place among the teams (`teamIndex`, which places `blue`
/// first and `red` second); null for the other teams.
Army? armyOf(String? team) => switch (teamIndex(team)) {
  0 => .worms,
  1 => .spiders,
  _ => null,
};

/// The model of its army that a unit of [team] and of [unitType] is drawn
/// with. Null when the unit keeps a shared model: its team has no army, or
/// its army no model of its type.
ArmyModel? armyModelOf(String? team, String unitType) {
  final army = armyOf(team);
  if (army == null || !armyUnitTypes[army]!.contains(unitType)) return null;
  return ArmyModel(army, unitType);
}

/// {@template drawn_model}
/// The model a unit is drawn with (`modelOf`).
/// {@endtemplate}
sealed class DrawnModel extends Equatable {
  /// {@macro drawn_model}
  const new();

  /// The model's name, as the scene names what draws it.
  String get name;

  @override
  List<Object?> get props => const [];
}

/// The model of an [army] for its units of [unitType].
final class ArmyModel extends DrawnModel {
  /// The model [army] made for [unitType].
  const new(this.army, this.unitType);

  /// The army whose model it is.
  final Army army;

  /// The unit type the model is of.
  final String unitType;

  @override
  String get name => '${army.name}_$unitType';

  @override
  List<Object?> get props => [army, unitType];
}

/// The toon soldier, in its team's colour: every unit on foot.
final class SoldierModel extends DrawnModel {
  /// The toon soldier.
  const new();

  @override
  String get name => 'soldier';
}

/// The HQ: the building, 12 m tall and about 10 m wide, which fits inside
/// the ring of its team; its hit volume is the same (decision 248).
const ({String asset, double heightM, double widthM}) hqKind = (
  asset: 'assets/3d_models/hq_near.glb',
  heightM: 12,
  widthM: 10,
);

/// The unit types drawn as a building, by type: their model is a block a
/// shot ends on and a mark hides inside (decision 265: the HQ is a unit,
/// and its model by type is its building).
const buildingKinds = <String, ({String asset, double heightM, double widthM})>{
  'hq': hqKind,
};

/// The building a unit of [unitType] is drawn as (`buildingKinds`): the HQ
/// (decision 265). It is no instance: the world draws it whole, with its
/// team's ring and flag.
final class BuildingModel extends DrawnModel {
  /// The building of [unitType].
  const new(this.unitType);

  /// The unit type the building is of.
  final String unitType;

  @override
  String get name => 'building_$unitType';

  @override
  List<Object?> get props => [unitType];
}

/// The vehicle every team shares: every other unit.
final class VehicleModel extends DrawnModel {
  /// The shared vehicle.
  const new();

  @override
  String get name => 'vehicle';
}

/// The model a unit of [team] and of [unitType] is drawn with (Q-SOC-20):
/// its building for a type drawn as one (`buildingKinds`: the HQ), its
/// army's for the jeep and the scout of the first two teams, the toon
/// soldier for every unit [onFoot] (`movement_class: foot`), and the shared
/// vehicle for every other.
DrawnModel modelOf(String? team, String unitType, {required bool onFoot}) {
  if (buildingKinds.containsKey(unitType)) return BuildingModel(unitType);
  return armyModelOf(team, unitType) ??
      (onFoot ? const SoldierModel() : const VehicleModel());
}
