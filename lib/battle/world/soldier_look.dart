// How a unit on foot drawn as the toon soldier looks: the weapon it holds and
// the animation it plays, kept apart from the GPU code so they are tested.

import 'package:battle_team/battle/world/unit_levels.dart';

/// The weapon models of the toon soldier, by the weapon types they stand
/// for (the designer, 2026-12-14). A type not listed, or no weapon, is an
/// empty hand.
const soldierWeaponModels = <String, String>{
  'rifle': 'AK',
  'machine_gun': 'SMG',
  'anti_tank': 'RocketLauncher',
  'anti_air': 'RocketLauncher',
  'mortar': 'GrenadeLauncher',
  'explosive': 'Shovel',
};

/// The weapon model a unit holding [weapon] (its slot, `UnitView.weapon`)
/// shows; null for an empty hand: no weapon, or one the table does not
/// know.
String? weaponModelOf(String? weapon) => soldierWeaponModels[weapon];

/// The material of the toon soldier that takes the team's colour: its vest
/// and its helmet.
const soldierTeamMaterial = 'Character_Main';

/// The animations of the toon soldier.
enum SoldierClip {
  /// Standing.
  idle('Idle'),

  /// Running with an empty hand.
  run('Run'),

  /// Running with a weapon.
  runGun('Run_Gun');

  new(this.animation);

  /// The animation's name in the model.
  final String animation;
}

/// The animation a near soldier loops: [SoldierClip.runGun] while it is
/// [moving] holding a weapon ([weaponModel]), [SoldierClip.run] with an
/// empty hand, and [SoldierClip.idle] while it stands.
SoldierClip soldierClipOf({
  required bool moving,
  required String? weaponModel,
}) => switch ((moving, weaponModel)) {
  (false, _) => .idle,
  (true, null) => .run,
  (true, _) => .runGun,
};

/// Whether a unit is drawn animated: a unit [onFoot] at the
/// [UnitLevel.near] level. A far unit is an instance of a still model, and
/// the unit the eye is inside ([insideEye], first person) is not drawn.
bool animatesAt({
  required bool onFoot,
  required UnitLevel level,
  required bool insideEye,
}) => onFoot && level == .near && !insideEye;
