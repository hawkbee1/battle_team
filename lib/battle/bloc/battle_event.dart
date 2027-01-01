part of 'battle_bloc.dart';

/// What the player, or the battle's clock, asks of the battle.
sealed class BattleBlocEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Connect to the battle, follow its view, and the battle time every second.
final class BattleSubscriptionRequested extends BattleBlocEvent {
  /// Start.
  const new();
}

/// A second went by: what runs on between the host's messages is read again.
final class BattleTicked extends BattleBlocEvent {
  /// A second went by.
  const new();
}

/// Select [unitId]: one of the section's units, one its team owns (the HQ) or
/// a teammate's, to see it; anything else, or null, clears the selection.
final class BattleUnitSelected extends BattleBlocEvent {
  /// Select [unitId].
  const new(this.unitId);

  /// The unit; null clears the selection.
  final String? unitId;

  @override
  List<Object?> get props => [unitId];
}

/// See the battle through the eyes of the selected unit (decision 5).
final class BattleFirstPersonEntered extends BattleBlocEvent {
  /// Through the selected unit's eyes.
  const new();
}

/// Back to the overview from a unit's eyes.
final class BattleFirstPersonLeft extends BattleBlocEvent {
  /// Back to the overview.
  const new();
}

/// Plan the move of the selected unit to [to] and show it, sending nothing.
final class BattleMovePreviewRequested extends BattleBlocEvent {
  /// Preview a move to [to].
  const new(this.to);

  /// Where to.
  final Position to;

  @override
  List<Object?> get props => [to];
}

/// Send the previewed move.
final class BattleMoveConfirmed extends BattleBlocEvent {
  /// Send the move.
  const new();
}

/// Drop the previewed move.
final class BattleMoveCancelled extends BattleBlocEvent {
  /// Drop the move.
  const new();
}

/// Choose [action] for the selected unit.
final class BattleActionChosen extends BattleBlocEvent {
  /// Choose [action].
  const new(this.action);

  /// The action.
  final UnitAction action;

  @override
  List<Object?> get props => [action];
}

/// Aim the chosen action at [point]: a place, a unit or a relic.
final class BattleAimed extends BattleBlocEvent {
  /// Aim at [point].
  const new(this.point);

  /// What is aimed at.
  final AimPoint point;

  @override
  List<Object?> get props => [point];
}

/// The pointer is over [point]; null: it left.
final class BattleHovered extends BattleBlocEvent {
  /// The pointer at [point].
  const new(this.point);

  /// Where the pointer is; null when it left.
  final AimPoint? point;

  @override
  List<Object?> get props => [point];
}

/// The player tapped [pick]: with an action chosen it aims it there, as the
/// action asks (a place, a unit, a relic); with none it selects the unit
/// there, or lets it go. [firstPerson]: the battle is seen from a unit's eyes,
/// where a move goes at once.
final class BattleTapped extends BattleBlocEvent {
  /// A tap on [pick].
  const new(this.pick, {this.firstPerson = false});

  /// What the tap is on.
  final BattlePick pick;

  /// Whether the battle is seen from a unit's eyes.
  final bool firstPerson;

  @override
  List<Object?> get props => [pick, firstPerson];
}

/// The player pressed [pick] (a right-click, a long press): a teammate's unit
/// is selected, to see it (decision 270); elsewhere the place menu of the
/// selected unit opens.
final class BattlePressed extends BattleBlocEvent {
  /// A press on [pick].
  const new(this.pick);

  /// What the press is on.
  final BattlePick pick;

  @override
  List<Object?> get props => [pick];
}

/// The pointer is over [pick] while an action is aimed.
final class BattlePointed extends BattleBlocEvent {
  /// The pointer over [pick].
  const new(this.pick);

  /// What the pointer is over.
  final BattlePick pick;

  @override
  List<Object?> get props => [pick];
}

/// Send what the player prepared.
final class BattleConfirmed extends BattleBlocEvent {
  /// Send it.
  const new();
}

/// Escape and the back button: give up what is under way, one step at a
/// time.
final class BattleEscaped extends BattleBlocEvent {
  /// Give up one step.
  const new();
}

/// The player chose [place] in the list of what is around the selected unit:
/// show what the unit can do there, and, when it cannot go there, how near its
/// AP take it. [unitAt], [enemyAt] and [relicAt] are what stands there in the
/// section's view.
final class BattlePlaceMenuOpened extends BattleBlocEvent {
  /// Open the place menu at [place].
  const new(this.place, {this.unitAt, this.enemyAt, this.relicAt});

  /// The place chosen.
  final Position place;

  /// The unit there.
  final UnitView? unitAt;

  /// The enemy unit there, its HQ included, which Fire aims at.
  final UnitView? enemyAt;

  /// The relic there.
  final RelicView? relicAt;

  @override
  List<Object?> get props => [place, unitAt, enemyAt, relicAt];
}

/// The place menu closed with nothing taken.
final class BattlePlaceMenuClosed extends BattleBlocEvent {
  /// Close the place menu.
  const new();
}

/// Take the line [option] of the place menu.
final class BattlePlaceOptionChosen extends BattleBlocEvent {
  /// Take [option].
  const new(this.option);

  /// The line taken.
  final PlaceOption option;

  @override
  List<Object?> get props => [option];
}

/// Order the selected unit to move to [to] at once, without a preview: from
/// first person.
final class BattleMoveOrdered extends BattleBlocEvent {
  /// Move to [to].
  const new(this.to);

  /// Where to.
  final Position to;

  @override
  List<Object?> get props => [to];
}

/// Hand the HQ to the player of the section [sectionId] (HQ-51).
final class BattleHqTransferred extends BattleBlocEvent {
  /// Hand the HQ to [sectionId].
  const new(this.sectionId);

  /// The section.
  final String sectionId;

  @override
  List<Object?> get props => [sectionId];
}

/// Fire the selected unit's weapon toward [aim], from first person.
final class BattleFiredAimed extends BattleBlocEvent {
  /// Fire toward [aim].
  const new(this.aim);

  /// The direction.
  final Direction aim;

  @override
  List<Object?> get props => [aim];
}

/// Reload the selected unit's weapon.
final class BattleReloaded extends BattleBlocEvent {
  /// Reload.
  const new();
}

/// Take [weapon] from the section's storage for the selected unit.
final class BattleWeaponSwapped extends BattleBlocEvent {
  /// Swap for [weapon].
  const new(this.weapon);

  /// The weapon.
  final String weapon;

  @override
  List<Object?> get props => [weapon];
}
