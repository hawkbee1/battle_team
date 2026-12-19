import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:equatable/equatable.dart';

/// {@template pending_action}
/// An order the player prepared and has not confirmed (M7 Issue 17): the
/// action of the unit [unitId] at what it was aimed at, with its cost and
/// what the pre-check expects of it. Nothing is sent until the player confirms
/// (decision 3: the host decides, and its answer wins). A move has its own,
/// `PendingMove`, which carries its path.
///
/// It holds only what the section sees (decision 237): the [targetId] of a
/// unit is one of the section's view, the [place] a position the player chose
/// or that a unit or relic of the view stands on.
/// {@endtemplate}
final class PendingAction extends Equatable {
  /// {@macro pending_action}
  const new({
    required this.action,
    required this.unitId,
    required this.order,
    this.targetId,
    this.place,
    this.distanceM,
    this.costAp,
    this.impactRadiusM,
    this.refusal,
  });

  /// What the unit would do.
  final UnitAction action;

  /// The unit.
  final String unitId;

  /// The order that confirming sends.
  final Order order;

  /// The unit or the relic aimed at; null for a place or for the unit itself.
  final String? targetId;

  /// Where it goes: the ground aimed at, or where the target stands.
  final Position? place;

  /// How far the unit is from [place], in metres.
  final double? distanceM;

  /// The AP it costs, when the data says.
  final double? costAp;

  /// The radius a pound hits around [place], in metres.
  final double? impactRadiusM;

  /// The refusal code the pre-check expects, the host's own; null when it
  /// sees nothing against the order.
  final String? refusal;

  /// Whether the pre-check sees nothing against it.
  bool get isAllowed => refusal == null;

  @override
  List<Object?> get props => [
    action,
    unitId,
    order,
    targetId,
    place,
    distanceM,
    costAp,
    impactRadiusM,
    refusal,
  ];
}

/// {@template order_planner}
/// Prepares what a chosen action does at what the player aimed at (M7 Issue
/// 17): which order it would be, what it costs and whether the pre-check
/// expects the host to refuse it. Pure Dart, no rule of its own: the numbers
/// and the refusals are `OrderPreCheck`'s, for display only (decision 3). A
/// refusal it cannot see (an enemy that is not in the view) is the host's to
/// give (decision 237).
/// {@endtemplate}
final class OrderPlanner {
  /// {@macro order_planner}
  const new(this.preCheck);

  /// What the client expects the host to refuse.
  final OrderPreCheck preCheck;

  /// The order of [action] for [unit] aimed at [target] (a unit of the view,
  /// an HQ among them), [relic] or [place], at battle time [time]; null when
  /// [action] asks for something else or none of them was given.
  PendingAction? plan({
    required UnitView unit,
    required UnitAction action,
    required Duration time,
    UnitView? target,
    RelicView? relic,
    Position? place,
  }) {
    final from = unit.position;
    if (from == null) return null;
    PendingAction pending(
      Order order, {
      String? targetId,
      Position? at,
      double? cost,
      double? impact,
      String? refusal,
    }) => PendingAction(
      action: action,
      unitId: unit.unitId,
      order: order,
      targetId: targetId,
      place: at,
      distanceM: at == null ? null : preCheck.distanceM(from, at),
      costAp: cost,
      impactRadiusM: impact,
      refusal: refusal,
    );
    final weapon = preCheck.weaponType(unit.weapon);
    switch (action) {
      case UnitAction.fire when target?.position != null:
        return pending(
          Fire(unitId: unit.unitId, targetId: target!.unitId),
          targetId: target.unitId,
          at: target.position,
          cost: weapon?.apPerShot,
          refusal: _code(
            preCheck.fire(shooter: unit, target: target, time: time),
          ),
        );
      case UnitAction.pound when place != null:
        return pending(
          FireAtPosition(unitId: unit.unitId, target: place),
          at: place,
          cost: weapon?.apPerShot,
          impact: weapon?.splashRadiusM,
          refusal: _code(
            preCheck.fireAtPosition(shooter: unit, target: place, time: time),
          ),
        );
      case UnitAction.capture when relic != null:
        return pending(
          Capture(unitId: unit.unitId, relicId: relic.relicId),
          targetId: relic.relicId,
          at: relic.position,
          cost: preCheck.capture.contributionAp,
          refusal: _code(
            preCheck.contributeToCapture(unit: unit, relic: relic, time: time),
          ),
        );
      case UnitAction.push when relic != null:
        return pending(
          Push(unitId: unit.unitId, relicId: relic.relicId),
          targetId: relic.relicId,
          at: relic.position,
          cost: preCheck.combat.push.contributionAp,
          refusal: _pushRefusal(unit, relic, time, from),
        );
      // The HQ heals as any healer does (decision 265).
      case UnitAction.heal when target?.position != null:
        return pending(
          Heal(unitId: unit.unitId, targetId: target!.unitId),
          targetId: target.unitId,
          at: target.position,
          cost: preCheck.roleCostAp(unit, action.role!),
          refusal: _code(
            preCheck.heal(healer: unit, target: target, time: time),
          ),
        );
      case UnitAction.repair when target?.position != null:
        return pending(
          Repair(unitId: unit.unitId, targetId: target!.unitId),
          targetId: target.unitId,
          at: target.position,
          cost: preCheck.roleCostAp(unit, action.role!),
          refusal:
              _code(
                preCheck.act(unit: unit, action: action.role!, time: time),
              ) ??
              (target.team != unit.team
                  ? PreCheckRefusal.targetNotFriendly.code
                  : _neverRepaired(target)),
        );
      case UnitAction.observe:
        return pending(
          Observe(unitId: unit.unitId),
          cost: preCheck.roleCostAp(unit, action.role!),
          refusal: _code(
            preCheck.act(unit: unit, action: action.role!, time: time),
          ),
        );
      case _:
        return null;
    }
  }

  /// A push goes on the relic of the unit's own team within the radius
  /// (RELIC-19, RELIC-24), in the host's order of refusals.
  String? _pushRefusal(
    UnitView unit,
    RelicView relic,
    Duration time,
    Position from,
  ) {
    final acted = _code(
      preCheck.act(unit: unit, action: UnitAction.push.role!, time: time),
    );
    if (acted != null) return acted;
    if (relic.owner != unit.team) return 'not_owner';
    if (preCheck.distanceM(from, relic.position) > preCheck.capture.radiusM) {
      return 'outside_radius';
    }
    return null;
  }

  /// The refusal of a repair of [target] when its type is never repaired:
  /// the HQ (decision 139).
  String? _neverRepaired(UnitView target) =>
      preCheck.units.unitTypes[target.unitType]?.life.healable == false
      ? PreCheckRefusal.targetNotHealable.code
      : null;

  static String? _code(PreChecked checked) => switch (checked) {
    PreCheckPassed() => null,
    PreCheckRefused(:final reason) => reason.code,
  };
}
