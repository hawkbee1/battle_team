import 'package:battle_rules/battle_rules.dart' as rules show UnitAction;

/// What a chosen action asks of the player before it can be sent (M7 Issue 17).
enum ActionAim {
  /// A place on the ground.
  place,

  /// A unit of the section's view: an enemy to fire at, a friend to repair or
  /// to heal.
  unit,

  /// A relic.
  relic,

  /// Nothing: the action is the unit's own, and only wants confirming.
  itself,

  /// Nothing, and no confirming: it happens as soon as it is chosen.
  atOnce,
}

/// {@template unit_action}
/// What the player can order the selected own unit, or the team's HQ, to do:
/// the actions of the bar of its card (M7 Issue 17, the unit, then the
/// action, then the place).
/// Pure Dart: its icon is the view's (`actionIcon`), its name the
/// localization's (`battleActionName`), and whether the unit can do it now is
/// the pre-check's (`ActionBar`).
///
/// The unit, then the action, then the place: choosing an action puts the map
/// in an aiming mode that asks for what its [aim] says, a preview confirms,
/// and only then is an order sent (decisions 3 and 245: the host decides).
/// {@endtemplate}
enum UnitAction {
  /// Moves to a place (COMBAT-03, MAP-20).
  move(ActionAim.place),

  /// Fires at a unit the section sees (COMBAT-11).
  fire(ActionAim.unit),

  /// Pounds a place with an indirect weapon: one shot per order (COMBAT-12,
  /// COMBAT-55, decision 244).
  pound(ActionAim.place),

  /// Reloads the weapon (COMBAT-33).
  reload(ActionAim.atOnce),

  /// Adds to a relic's capture pot (RELIC-05).
  capture(ActionAim.relic),

  /// Adds to a relic's push pot (RELIC-24).
  push(ActionAim.relic),

  /// Builds a construction (UNIT-33).
  build(ActionAim.place),

  /// Repairs a friendly unit (COMBAT-07).
  repair(ActionAim.unit),

  /// Heals a friendly unit (UNIT-35).
  heal(ActionAim.unit),

  /// Raises the vision of the unit for a while (UNIT-34).
  observe(ActionAim.itself),

  /// Sees the battle through the unit's eyes (decision 5).
  view(ActionAim.atOnce),

  /// Stores the unit, or recalls it (HQ-31, HQ-32).
  store(ActionAim.atOnce),

  /// Hands the HQ to another section of the team (HQ-51): the HQ's bar only,
  /// and the section is picked in a dialog.
  transfer(ActionAim.atOnce);

  new(this.aim);

  /// What it asks of the player.
  final ActionAim aim;

  /// The role action of `battle_rules` it is, which a unit's type lists
  /// (UNIT-38); null for the actions every unit has.
  rules.UnitAction? get role => switch (this) {
    capture => rules.UnitAction.capture,
    push => rules.UnitAction.push,
    build => rules.UnitAction.build,
    repair => rules.UnitAction.repair,
    heal => rules.UnitAction.heal,
    observe => rules.UnitAction.observe,
    _ => null,
  };

  /// The name the order has in the answers and the logs: `move`, `fire`,
  /// `fireAtPosition`... as `OrderNotice.order` says.
  String get orderName => switch (this) {
    pound => 'fireAtPosition',
    _ => name,
  };
}
