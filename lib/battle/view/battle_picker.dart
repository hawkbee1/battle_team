import 'dart:ui' show Offset;

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/orders/battle_pick.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/battle_world.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:vector_math/vector_math.dart' show Vector3;

/// {@template battle_picker}
/// Finds what a point of the screen is on in [world]: the raycast of the
/// battle's view, which sends the bloc what a tap, a press or the pointer
/// is on, and decides nothing.
/// {@endtemplate}
final class BattlePicker {
  /// {@macro battle_picker}
  const new({required this.world, required this.bodies});

  /// The world drawn.
  final BattleWorld world;

  /// The unit types' bodies, which tell how tall a unit is drawn.
  final UnitBodies bodies;

  /// What is under [at], seen through [view], in [state]: the unit, the
  /// nearest enemy, the relic and the place of the ground there. The unit
  /// the view is from, [inside], is never picked.
  BattlePick pickAt(
    BattleState state,
    ViewProjection view,
    Offset at, {
    String? inside,
  }) {
    final hit = pick(state, view, at, inside: inside);
    final ground = hit.ground;
    return BattlePick(
      unitId: hit.unitId,
      enemyId: pick(state, view, at, inside: inside, enemiesOnly: true).unitId,
      relicId: hit.relicId,
      place: ground == null ? null : positionOf(ground),
    );
  }

  /// What is under [at] on the screen, seen through [view]: the unit and the
  /// relic nearest to it
  /// within 28 px, the unit drawn as a building (the HQ) it points at when
  /// no other unit is that near, and the ground it points at. A unit is as
  /// near as its body, from its feet to the top of its hit volume: close up
  /// it is taller than the margin, and a tap on it must not miss it. With
  /// [enemiesOnly] the unit is of another team than the selected unit's: a
  /// fire order aims at enemies only (decision 247), so a friend beside the
  /// enemy does not take the tap. The unit the view is from, [inside], is
  /// never picked.
  ({String? unitId, String? relicId, Vector3? ground}) pick(
    BattleState state,
    ViewProjection view,
    Offset at, {
    String? inside,
    bool enemiesOnly = false,
  }) {
    final friends = enemiesOnly ? state.selected?.team : null;
    String? unitId;
    var best = 28.0;
    final buildings =
        <(String, Vector3, ({String asset, double heightM, double widthM}))>[];
    for (final MapEntry(key: id, value: drawn) in world.drawn.entries) {
      if (id == inside) continue;
      final unit = state.units[id];
      if (friends != null && unit?.team == friends) continue;
      final type = unit?.unitType;
      if (buildingKinds[type] case final block?) {
        buildings.add((id, drawn, block));
        continue;
      }
      final height = type == null ? null : bodies.eyeHeightOf(type);
      final feet = view.project(drawn);
      final top = view.project(drawn + Vector3(0, height ?? 2, 0));
      if (feet == null || top == null) continue;
      final distance = _toSegment(at, feet, top);
      if (distance < best) {
        best = distance;
        unitId = id;
      }
    }
    if (unitId == null) {
      final direction = view.directionAt(at);
      var nearest = double.infinity;
      for (final (id, base, block) in buildings) {
        final half = block.widthM / 2;
        final distance = rayEntersBox(
          view.position,
          direction,
          base + Vector3(-half, 0, -half),
          base + Vector3(half, block.heightM, half),
        );
        if (distance != null && distance < nearest) {
          nearest = distance;
          unitId = id;
        }
      }
    }
    String? relicId;
    best = 28.0;
    for (final relic in state.relics) {
      final onScreen = view.project(
        groundOf(relic.position) + Vector3(0, 3, 0),
      );
      if (onScreen == null) continue;
      final distance = (onScreen - at).distance;
      if (distance < best) {
        best = distance;
        relicId = relic.relicId;
      }
    }
    return (
      unitId: unitId,
      relicId: relicId,
      ground: world.surface.hit(view.position, view.directionAt(at)),
    );
  }

  /// Where in the world the place [at] of the battle stands, on the ground.
  Vector3 groundOf(Position at) {
    final point = worldOf(at);
    return point..y = world.surface.heightAt(point.x, point.z);
  }
}

/// How far the screen point [at] is from the segment from [a] to [b], in
/// pixels: a unit's body on the screen, from its feet to its top.
double _toSegment(Offset at, Offset a, Offset b) {
  final along = b - a;
  final length = along.distanceSquared;
  final from = at - a;
  final t = length == 0
      ? 0.0
      : ((from.dx * along.dx + from.dy * along.dy) / length).clamp(0.0, 1.0);
  return (at - (a + along * t)).distance;
}
