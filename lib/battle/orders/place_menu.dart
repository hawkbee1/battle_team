import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:equatable/equatable.dart';

/// {@template aim_point}
/// What the player aimed an action at (M7 Issue 17): a place of the ground, a
/// unit of the section's view, or a relic. One of the three.
/// {@endtemplate}
final class AimPoint extends Equatable {
  /// {@macro aim_point}
  const new({this.place, this.unitId, this.relicId});

  /// The ground aimed at.
  final Position? place;

  /// The unit aimed at, an HQ among them.
  final String? unitId;

  /// The relic aimed at.
  final String? relicId;

  @override
  List<Object?> get props => [place, unitId, relicId];
}

/// {@template place_option}
/// One line of the place menu (M7 Issue 17): an action of the chosen unit
/// possible at the place the player pressed, aimed at [point], with its AP
/// cost and, when the pre-check expects the host to refuse it, the [refusal]
/// that says why it is off.
/// {@endtemplate}
final class PlaceOption extends Equatable {
  /// {@macro place_option}
  const new({
    required this.action,
    required this.point,
    this.costAp,
    this.refusal,
    this.targetType,
    this.towardsM,
  });

  /// The action.
  final UnitAction action;

  /// What it is aimed at.
  final AimPoint point;

  /// The AP it costs, when known.
  final double? costAp;

  /// The refusal code the pre-check expects; null when the option is on.
  final String? refusal;

  /// The type of the unit aimed at, when it is one.
  final String? targetType;

  /// For a move that goes toward the place pressed and stops on the way, how
  /// far it goes, in metres; null for every other line.
  final double? towardsM;

  /// Whether the pre-check sees nothing against it.
  bool get isOn => refusal == null;

  @override
  List<Object?> get props => [
    action,
    point,
    costAp,
    refusal,
    targetType,
    towardsM,
  ];
}

/// The refusal code of a capture or a push where no relic is: the menu keeps
/// the line, off, and says so (the mockup's "no relic here").
const noRelicHereCode = 'no_relic_here';

/// {@template place_menu}
/// The place menu of M7 Issue 17: what the chosen unit can do at the place the
/// player pressed (a right-click on the web or a desktop, a long press on a
/// phone), each with its cost; what it cannot do there stays, off, with the
/// reason. Pure Dart: the planners and the pre-check say everything (decision
/// 3), and only what the section sees is offered (decision 237): the unit and
/// the relic at the place are of its view.
/// {@endtemplate}
final class PlaceMenu {
  /// {@macro place_menu}
  const new({required this.planner, this.previewer});

  /// Prepares the orders that are not moves.
  final OrderPlanner planner;

  /// Plans a move; without one the menu knows no cost of a move.
  final MovePreviewer? previewer;

  /// The options of [unit] at [place] at battle time [time]. [unitAt] is the
  /// unit the player pressed on and [relicAt] the relic, when there is one;
  /// [enemyAt] is the enemy unit there when one is, an HQ among them (a
  /// friend standing beside it is [unitAt] and must not hide it); [seen] are
  /// the units the section sees. With [towards], a place the unit cannot go to
  /// (too far for its AP, or taken) has one more line: the move as near to it
  /// as the AP pay for.
  List<PlaceOption> options({
    required UnitView unit,
    required Position place,
    required Duration time,
    required Iterable<UnitView> seen,
    UnitView? unitAt,
    UnitView? enemyAt,
    RelicView? relicAt,
    Iterable<UnitAction> actions = const [],
    bool towards = false,
  }) {
    if (unit.position == null) return const [];
    final plan = previewer?.preview(
      unit: unit,
      destination: place,
      seen: seen,
      time: time,
    );
    final move = PlaceOption(
      action: UnitAction.move,
      point: AimPoint(place: place),
      costAp: switch (plan) {
        MovePreview(:final costAp) || MoveRefused(:final costAp?) => costAp,
        _ => null,
      },
      refusal: switch (plan) {
        MoveRefused(:final reason) => reason.code,
        _ => null,
      },
    );
    final nearer = towards && plan is MoveRefused
        ? previewer?.towards(
            unit: unit,
            destination: place,
            seen: seen,
            time: time,
          )
        : null;
    return [
      move,
      if (nearer != null)
        PlaceOption(
          action: UnitAction.move,
          point: AimPoint(place: nearer.destination),
          costAp: nearer.costAp,
          towardsM: nearer.lengthM,
        ),
      for (final action in actions)
        ?_option(
          action: action,
          unit: unit,
          place: place,
          time: time,
          unitAt: unitAt,
          enemyAt: enemyAt,
          relicAt: relicAt,
        ),
    ];
  }

  PlaceOption? _option({
    required UnitAction action,
    required UnitView unit,
    required Position place,
    required Duration time,
    UnitView? unitAt,
    UnitView? enemyAt,
    RelicView? relicAt,
  }) {
    final other = unitAt != null && unitAt.unitId != unit.unitId
        ? unitAt
        : null;
    final enemy = switch ((enemyAt, other)) {
      (final enemy?, _) when enemy.team != unit.team => enemy,
      (_, final other?) when other.team != unit.team => other,
      _ => null,
    };
    switch (action) {
      case UnitAction.pound:
        return _from(
          planner.plan(unit: unit, action: action, time: time, place: place),
          AimPoint(place: place),
        );
      // A fire order aims at enemies only (decision 247).
      case UnitAction.fire when enemy != null:
        return _from(
          planner.plan(unit: unit, action: action, time: time, target: enemy),
          AimPoint(unitId: enemy.unitId),
          enemy.unitType,
        );
      case UnitAction.repair || UnitAction.heal when other != null:
        return _from(
          planner.plan(unit: unit, action: action, time: time, target: other),
          AimPoint(unitId: other.unitId),
          other.unitType,
        );
      case UnitAction.capture || UnitAction.push:
        // An action of the unit's with no relic at the place stays, off.
        if (relicAt == null) {
          return PlaceOption(
            action: action,
            point: const AimPoint(),
            refusal: noRelicHereCode,
          );
        }
        return _from(
          planner.plan(unit: unit, action: action, time: time, relic: relicAt),
          AimPoint(relicId: relicAt.relicId),
        );
      case _:
        return null;
    }
  }

  static PlaceOption? _from(
    PendingAction? pending,
    AimPoint point, [
    String? targetType,
  ]) => pending == null
      ? null
      : PlaceOption(
          action: pending.action,
          point: point,
          costAp: pending.costAp,
          refusal: pending.refusal,
          targetType: targetType,
        );
}
