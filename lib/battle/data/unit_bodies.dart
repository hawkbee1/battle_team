import 'dart:math' as math;

import 'package:battle_rules/battle_rules.dart';
import 'package:flutter/services.dart';

/// Where the unit types' data is in the app's assets: the plan's own file.
const unitsAsset = 'plan/data/units.yaml';

/// {@template unit_bodies}
/// The bodies of the unit types, from `hit_box_m` and `movement_class` of
/// `units.yaml`: what the first-person camera and the drawing need of a
/// unit. The eye sits at the top of the hit volume, the height a sight line
/// starts from (decision 235). The app reads the values and computes no rule
/// with them (decision 3).
/// {@endtemplate}
class UnitBodies {
  /// {@macro unit_bodies}
  const new(this._heights, {this._onFoot = const {}, this._reaches = const {}});

  /// The bodies of every unit type of [units].
  factory fromUnits(UnitsData units) => UnitBodies(
    {
      for (final MapEntry(:key, :value) in units.unitTypes.entries)
        key: value.hitBox.height,
    },
    onFoot: {
      for (final MapEntry(:key, :value) in units.unitTypes.entries)
        if (value.movement.movementClass == footClass) key,
    },
    reaches: {
      for (final MapEntry(:key, :value) in units.unitTypes.entries)
        key:
            math.sqrt(
              value.hitBox.width * value.hitBox.width +
                  value.hitBox.length * value.hitBox.length,
            ) /
            2,
    },
  );

  /// The movement class of the units on foot, which are drawn as the toon
  /// soldier (Q-SOC-20).
  static const footClass = 'foot';

  /// The unit type every unit on foot is drawn to the size of.
  static const soldierType = 'soldier';

  final Map<String, double> _heights;
  final Set<String> _onFoot;
  final Map<String, double> _reaches;

  /// The height of a [unitType]'s hit volume, in metres, which is where its
  /// eyes are; null for a type the data does not know.
  double? eyeHeightOf(String unitType) => _heights[unitType];

  /// How far the hit volume of a [unitType] reaches from its centre on the
  /// ground, in metres: half the diagonal of its footprint, which the rings
  /// around a unit are sized to (the HQ's 10 m by 10 m, decision 248); null
  /// for a type the data does not know.
  double? reachOf(String unitType) => _reaches[unitType];

  /// Whether a [unitType] moves on foot (`movement_class: foot`).
  bool isOnFoot(String unitType) => _onFoot.contains(unitType);

  /// How much bigger than the soldier a unit on foot of [unitType] is
  /// drawn, all of them being the toon soldier: the height of its hit volume
  /// over the soldier's (decision 259: the commander 1.5 times). 1 for every
  /// other type, whose model is fitted to its own size, and when either
  /// height is unknown.
  double drawScaleOf(String unitType) {
    final height = _heights[unitType];
    final soldier = _heights[soldierType];
    if (!isOnFoot(unitType) || height == null || soldier == null) return 1;
    return height / soldier;
  }
}

/// The unit types' bodies from the app's assets.
///
/// Throws a `GameDataException` for a file out of the format.
Future<UnitBodies> loadUnitBodies(AssetBundle bundle) async =>
    UnitBodies.fromUnits(UnitsData.parse(await bundle.loadString(unitsAsset)));
