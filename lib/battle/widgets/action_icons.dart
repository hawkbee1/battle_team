import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:material_ui/material_ui.dart';

/// The icon of each action of a unit's bar (M7 Issue 17, designer,
/// 2026-11-30: icons, not text). Material icons of the app's theme; the one
/// place to change an icon, which the session log lists for the designer.
IconData actionIcon(UnitAction action) => switch (action) {
  UnitAction.move => Icons.near_me,
  UnitAction.fire => Icons.gps_fixed,
  UnitAction.pound => Icons.crisis_alert,
  UnitAction.reload => Icons.autorenew,
  UnitAction.capture => Icons.flag,
  UnitAction.push => Icons.keyboard_double_arrow_right,
  UnitAction.build => Icons.construction,
  UnitAction.repair => Icons.build,
  UnitAction.heal => Icons.medical_services,
  UnitAction.observe => Icons.radar,
  UnitAction.view => Icons.visibility,
  UnitAction.store => Icons.inventory_2,
  UnitAction.transfer => Icons.swap_horiz,
};

/// The icon of the selected unit panel's button that centres the view on the
/// unit: the side panel's centre buttons' own.
const IconData centreIcon = Icons.my_location;

/// The icon of the button that lists what is around the selected unit.
const IconData surroundingsIcon = Icons.explore;

/// The icon of the button that deploys the selected stored unit (HQ-33): the
/// box of storing, opened.
const IconData deployIcon = Icons.unarchive;
