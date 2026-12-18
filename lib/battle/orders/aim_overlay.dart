import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart'
    show MovementCost, Mover, PathSample;
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:equatable/equatable.dart';

/// {@template aim_target}
/// A valid target of the action being aimed (M7 Issue 17): a unit or a relic
/// of the section's view, and where it stands.
/// {@endtemplate}
final class AimTarget extends Equatable {
  /// {@macro aim_target}
  const new(this.id, this.position);

  /// The unit or the relic.
  final String id;

  /// Where it stands.
  final Position position;

  @override
  List<Object?> get props => [id, position];
}

/// {@template aim_overlay}
/// What the map shows while an action is being aimed (M7 Issue 17): the
/// [rangeM] ring around the unit at [center], how far its AP take it
/// ([reachM], on flat open ground), the valid [targets], and, once a place was
/// aimed at, where a pound lands ([impact], [impactRadiusM]). The view hands it
/// to `BattleWorld.showAim`, which only draws it.
///
/// It holds only what the section sees (decision 237): the targets are units
/// and relics of its view, so an enemy it does not see is not marked, nor does
/// its absence tell anything.
/// {@endtemplate}
final class AimOverlay extends Equatable {
  /// {@macro aim_overlay}
  const new({
    required this.action,
    required this.center,
    this.rangeM,
    this.reachM,
    this.targets = const [],
    this.impact,
    this.impactRadiusM,
  });

  /// The action being aimed.
  final UnitAction action;

  /// Where the unit stands.
  final Position center;

  /// The range of its weapon, or the radius it acts in, in metres.
  final double? rangeM;

  /// How far its AP take it on flat grass, in metres.
  final double? reachM;

  /// What the action can be aimed at.
  final List<AimTarget> targets;

  /// Where a pound lands, once aimed.
  final Position? impact;

  /// The radius of what a pound hits around [impact], in metres.
  final double? impactRadiusM;

  @override
  List<Object?> get props => [
    action,
    center,
    rangeM,
    reachM,
    targets,
    impact,
    impactRadiusM,
  ];

  /// The overlay of [action] for [unit] at battle time [time] with [ap] AP,
  /// over [units] and [relics] of the section's view; null for an action that
  /// is not aimed. [pending] is what the player aimed at already.
  static AimOverlay? of({
    required UnitView unit,
    required UnitAction action,
    required OrderPreCheck preCheck,
    required OrderPlanner planner,
    required Duration time,
    required double? ap,
    required Iterable<UnitView> units,
    required Iterable<RelicView> relics,
    MovePreviewer? previewer,
    PendingAction? pending,
  }) {
    final center = unit.position;
    if (center == null) return null;
    final weapon = preCheck.weaponType(unit.weapon);
    AimOverlay overlay({
      double? range,
      double? reach,
      List<AimTarget> targets = const [],
    }) => AimOverlay(
      action: action,
      center: center,
      rangeM: range,
      reachM: reach,
      targets: targets,
      impact: pending?.place,
      impactRadiusM: pending?.impactRadiusM,
    );
    switch (action) {
      case UnitAction.move:
        return overlay(reach: _reachM(unit, previewer, ap));
      case UnitAction.fire:
        return overlay(
          range: weapon?.rangeM,
          targets: [
            // The pre-check passes enemies only (decision 247).
            for (final other in units)
              if (other.position != null &&
                  preCheck.fire(shooter: unit, target: other, time: time)
                      is PreCheckPassed)
                AimTarget(other.unitId, other.position!),
          ],
        );
      case UnitAction.pound:
        return overlay(range: weapon?.rangeM);
      case UnitAction.capture || UnitAction.push:
        return overlay(
          range: preCheck.capture.radiusM,
          targets: [
            for (final relic in relics)
              if (planner
                      .plan(
                        unit: unit,
                        action: action,
                        time: time,
                        relic: relic,
                      )
                      ?.isAllowed ??
                  false)
                AimTarget(relic.relicId, relic.position),
          ],
        );
      // Friends, but never a type that is not healed nor repaired: the HQ
      // (decision 139).
      case UnitAction.repair || UnitAction.heal:
        return overlay(
          targets: [
            for (final other in units)
              if (other.unitId != unit.unitId &&
                  other.team == unit.team &&
                  other.position != null &&
                  preCheck.units.unitTypes[other.unitType]?.life.healable !=
                      false)
                AimTarget(other.unitId, other.position!),
          ],
        );
      case _:
        return null;
    }
  }

  /// How far [ap] AP take [unit] over flat grass: display only, the host
  /// prices the real path (decision 3).
  static double? _reachM(UnitView unit, MovePreviewer? previewer, double? ap) {
    final type = previewer?.units.unitTypes[unit.unitType];
    if (previewer == null || type == null || ap == null) return null;
    if (unit.flying && !type.canFly) return null;
    final perMetre = MovementCost(previewer.terrain).ofSample(
      Mover.unit(type, flying: unit.flying),
      const PathSample(terrainType: 'grass', slopeDegrees: 0, lengthM: 1),
    );
    return perMetre == null || perMetre <= 0 ? null : ap / perMetre;
  }
}
