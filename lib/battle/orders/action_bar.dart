import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:equatable/equatable.dart';

/// {@template action_slot}
/// One action of a unit's bar and whether the unit can do it now (M7 Issue
/// 17): on, or off for the [refusal] the pre-check expects the host to give
/// (decision 245: an action the AP or the state cannot pay for is off, and
/// says why).
/// {@endtemplate}
final class ActionSlot extends Equatable {
  /// {@macro action_slot}
  const new(this.action, [this.refusal]);

  /// The action.
  final UnitAction action;

  /// The refusal code the pre-check expects, the host's own; null when the
  /// action is on.
  final String? refusal;

  /// Whether the unit can do it now.
  bool get isOn => refusal == null;

  @override
  List<Object?> get props => [action, refusal];
}

/// The refusal code of an action the app does not order yet: choosing what to
/// build and where comes later (`battleRefusal` says so).
const buildLaterCode = 'build_later';

/// {@template action_bar}
/// The bar of a selected own unit (M7 Issue 17): its own actions only, in a
/// fixed order, each with whether it can be done now. A function of the unit's
/// type, which lists its role actions (UNIT-38) and its weapon, and of its
/// private view: where it is, its rounds and its AP now. Pure Dart, and no
/// rule of its own: `OrderPreCheck` of `battle_client` says what the host
/// would refuse, for display only (decision 3), and a refusal it cannot see
/// is the host's to give (decision 237).
///
/// A unit that is not on the field (stored, carried, a prisoner) has no bar:
/// deploying a stored one is the storage's (`StorageBloc`). A unit its team
/// owns, which no section does (the HQ, decision 265), is neither seen from
/// nor stored: its bar is its actions and Hand over, for its manager (HQ-09,
/// HQ-51).
/// {@endtemplate}
abstract final class ActionBar {
  /// The bar of [unit] at battle time [time]. [canView] is whether the battle
  /// can be seen through its eyes now, and [store] what storing it would do
  /// (`StorageBloc's store plan`).
  static List<ActionSlot> of({
    required UnitView unit,
    required OrderPreCheck preCheck,
    required Duration time,
    required bool canView,
    required StorePlan store,
  }) {
    final private = unit.private;
    if (private == null ||
        unit.position == null ||
        private.place != UnitPlace.deployed) {
      return const [];
    }
    final type = preCheck.units.unitTypes[unit.unitType];
    final weapon = preCheck.weaponType(unit.weapon);
    final armed =
        unit.weapon != null || (type?.weapons.allowed.isNotEmpty ?? false);
    // A weapon fires at a unit, or, when it is indirect, pounds a place.
    final pounds = weapon?.indirectFire ?? false;
    final teamOwned = unit.isTeamOwned;
    return [
      const ActionSlot(UnitAction.move),
      if (armed)
        _slot(
          pounds ? UnitAction.pound : UnitAction.fire,
          preCheck.shoot(shooter: unit, time: time),
        ),
      if (unit.weapon != null) _slot(UnitAction.reload, preCheck.reload(unit)),
      for (final action in [
        UnitAction.capture,
        UnitAction.push,
        UnitAction.build,
        UnitAction.repair,
        UnitAction.heal,
        UnitAction.observe,
      ])
        if (type == null || type.actions.contains(action.role))
          if (action == UnitAction.build)
            const ActionSlot(UnitAction.build, buildLaterCode)
          else
            _slot(
              action,
              preCheck.act(unit: unit, action: action.role!, time: time),
            ),
      if (teamOwned)
        const ActionSlot(UnitAction.transfer)
      else ...[
        ActionSlot(UnitAction.view, canView ? null : 'not_on_field'),
        switch (store) {
          StoredNow() || RecalledAfter() => const ActionSlot(UnitAction.store),
          StoreNotPossible(:final reason) => ActionSlot(
            UnitAction.store,
            reason.code,
          ),
        },
      ],
    ];
  }

  static ActionSlot _slot(UnitAction action, PreChecked checked) =>
      switch (checked) {
        PreCheckPassed() => ActionSlot(action),
        PreCheckRefused(:final reason) => ActionSlot(action, reason.code),
      };
}
