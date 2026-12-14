// Which way a unit is drawn each frame, as an instance or by the near
// drawing, kept apart from the GPU code so the hand-over between the two is
// tested.

import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:vector_math/vector_math.dart';

/// {@template near_unit_drawing}
/// How the near units on foot are drawn: a Strategy behind `UnitInstances`,
/// which hands it the units it does not instance, so that the drawing can
/// be swapped after a measurement without touching its callers.
/// `AnimatedSoldiers` draws them animated.
/// {@endtemplate}
abstract interface class NearUnitDrawing {
  /// Draws the unit [id] of [team], in its team's [color] (linear RGB),
  /// standing at [at], facing [yaw] (radians around +Y from +Z), [scale]
  /// times a soldier's size, [moving] or not, holding [weapon] (its slot,
  /// `UnitView.weapon`). Call it every frame the unit is drawn this way.
  void place(
    String id, {
    required String? team,
    required Vector4 color,
    required Vector3 at,
    required double yaw,
    required double scale,
    required bool moving,
    required String? weapon,
  });

  /// Stops drawing the unit [id]; nothing when it is not drawn this way.
  void remove(String id);

  /// The units drawn now.
  int get count;
}

/// How a unit is drawn this frame: by the near drawing (`animated`), and
/// whether it must `leaveNear` (it was animated and no longer is), or as an
/// instance at `instanceLevel` (none for an animated unit and for the unit
/// the eye is inside). No unit is drawn both ways, nor skipped.
typedef UnitDrawing = ({
  bool animated,
  bool leaveNear,
  UnitLevel? instanceLevel,
});

/// How a unit [onFoot] or not, at [level], is drawn this frame, when it
/// [wasAnimated] the frame before; [insideEye] is the unit the first-person
/// eye is inside, which is not drawn. Without a near drawing ([canAnimate]
/// false) every unit is an instance.
UnitDrawing drawingOf({
  required bool onFoot,
  required UnitLevel level,
  required bool insideEye,
  required bool wasAnimated,
  required bool canAnimate,
}) {
  final animated =
      canAnimate &&
      animatesAt(onFoot: onFoot, level: level, insideEye: insideEye);
  return (
    animated: animated,
    leaveNear: wasAnimated && !animated,
    instanceLevel: animated || insideEye ? null : level,
  );
}
