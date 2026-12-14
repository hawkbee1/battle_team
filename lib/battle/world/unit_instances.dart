// coverage:ignore-file
// Draws through flutter_scene, which needs a GPU context that
// `flutter test` does not have.
//
// POC (branch poc/streamed-world).

import 'package:battle_team/battle/world/animated_soldiers.dart';
import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/team_colours.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// {@template unit_instances}
/// Draws the units as instances: one `InstancedMesh` per unit model, per
/// level and per part of the model, with one instance per unit. A thousand
/// units then cost the draws of the models, whatever their number.
///
/// A unit within [nearM] of the eye is drawn with its near model, the others
/// with the far one (`unitLevelAt`, which the caller computes once per unit
/// and hands to [place]). A near unit on foot is not an instance: [near]
/// draws it, animated, so that no unit is drawn twice or skipped for a
/// frame.
///
/// Each unit shows its team by its model (`modelOf`), tinted in the team's
/// colour (the far one whole, the near one on some parts and mixed with
/// white: see `UnitShape.tint`).
/// {@endtemplate}
class UnitInstances {
  /// {@macro unit_instances}
  new({required this.scene, required this.models, this.near, this.nearM = 100});

  /// The scene the meshes are added to.
  final Scene scene;

  /// The models of the units.
  final UnitModels models;

  /// How the near units on foot are drawn; none drawn when null.
  final NearUnitDrawing? near;

  /// How far from the eye a unit is drawn with its near model, in metres.
  final double nearM;

  final _units = <String, _Unit>{};
  final _batches = <UnitShape, _Batch>{};

  final _base = Matrix4.identity();
  final _turn = Quaternion.identity();
  final _scale = Vector3.all(1);
  final _up = Vector3(0, 1, 0);

  /// The units drawn as instances of their near model and of their far
  /// model, the near units on foot drawn animated, and the instanced meshes
  /// that draw the instances: for a debug overlay.
  ({int near, int far, int animated, int meshes}) get counts {
    var near = 0;
    var far = 0;
    for (final unit in _units.values) {
      if (unit.shape == null) continue;
      unit.level == .near ? near++ : far++;
    }
    return (
      near: near,
      far: far,
      animated: this.near?.count ?? 0,
      meshes: [..._batches.values]
          .fold(0, (sum, batch) => sum + (batch.isEmpty ? 0 : batch.meshes)),
    );
  }

  /// Draws the unit [id] of [team] with its [model] at [level], standing at
  /// [at], facing [yaw] (radians around +Y from +Z), [scale] times a
  /// soldier's size (`UnitBodies.drawScaleOf`), in its team's [color]
  /// (linear RGB, `teamColor`), [moving] or not and holding [weapon] (both
  /// shown only by a near unit on foot). Call it every frame: it does
  /// nothing to an instance that did not move nor change colour. The unit
  /// the eye is inside ([insideEye], first person) is not drawn.
  void place(
    String id, {
    required DrawnModel model,
    required String? team,
    required Vector4 color,
    required Vector3 at,
    required double yaw,
    required double scale,
    required UnitLevel level,
    required bool moving,
    required String? weapon,
    bool insideEye = false,
  }) {
    final unit = _units[id] ??= _Unit();
    final animated =
        near != null &&
        animatesAt(
          onFoot: model is SoldierModel,
          level: level,
          insideEye: insideEye,
        );
    if (animated) {
      near!.place(
        id,
        team: team,
        color: color,
        at: at,
        yaw: yaw,
        scale: scale,
        moving: moving,
        weapon: weapon,
      );
    } else if (unit.animated) {
      near?.remove(id);
    }
    unit.animated = animated;
    final shape = animated || insideEye ? null : models.of(model)?[level];
    final moved = unit.at != at || unit.yaw != yaw || unit.scale != scale;
    final recoloured = unit.color != color;
    unit
      ..at.setFrom(at)
      ..yaw = yaw
      ..scale = scale
      ..level = level;
    if (!identical(shape, unit.shape)) {
      _leave(id, unit.shape);
      unit.shape = shape;
      if (shape != null) {
        (_batches[shape] ??= _Batch(
          scene,
          'units_${model.runtimeType}_${level.name}',
          shape.parts,
          (team, part) => shape.tint[part] == 0
              ? null
              : mixedWithWhite(team, shape.tint[part]),
        )).add(id, _baseOf(unit), color);
      }
    } else if (shape != null) {
      if (moved) _batches[shape]!.move(id, _baseOf(unit));
      if (recoloured) _batches[shape]!.colour(id, color);
    }
    unit.color.setFrom(color);
  }

  /// Stops drawing the unit [id].
  void remove(String id) {
    final unit = _units.remove(id);
    if (unit == null) return;
    if (unit.animated) near?.remove(id);
    _leave(id, unit.shape);
  }

  void _leave(String id, UnitShape? shape) {
    if (shape == null) return;
    // The instance that took the place of the one removed is written again.
    final moved = _batches[shape]!.remove(id);
    if (moved == null) return;
    final unit = _units[moved]!;
    _batches[shape]!
      ..move(moved, _baseOf(unit))
      ..colour(moved, unit.color);
  }

  /// From the unit's frame to the world. The matrix is reused: read it
  /// before the next call.
  Matrix4 _baseOf(_Unit unit) {
    _turn.setAxisAngle(_up, unit.yaw);
    _scale.setValues(unit.scale, unit.scale, unit.scale);
    return _base..setFromTranslationRotationScale(unit.at, _turn, _scale);
  }
}

/// What is drawn of a unit now.
class _Unit {
  final Vector3 at = Vector3.all(double.nan);
  final Vector4 color = Vector4.zero();
  double yaw = 0;
  double scale = 1;
  UnitLevel? level;

  /// Whether the near drawing draws it.
  bool animated = false;

  /// The shape it has an instance of, null when it has none.
  UnitShape? shape;
}

/// The colour of one part of an instance, from its team's colour, or null to
/// leave the part as it is.
typedef _Paint = Vector4? Function(Vector4 team, int part);

/// The instances of one set of parts: an instanced mesh per part, and which
/// instance is which unit's.
class _Batch {
  new(Scene scene, String name, this.parts, this.paint)
    : _meshes = [
        for (final part in parts)
          InstancedMesh(geometry: part.geometry, material: part.material),
      ] {
    final node = Node(name: name);
    for (final mesh in _meshes) {
      node.add(Node()..addComponent(InstancedMeshComponent(mesh)));
    }
    scene.add(node);
  }

  final List<TreePart> parts;
  final _Paint paint;
  final List<InstancedMesh> _meshes;
  final _slots = InstanceSlots<String>();
  final _scratch = Matrix4.identity();

  int get meshes => _meshes.length;

  bool get isEmpty => _slots.length == 0;

  void add(String id, Matrix4 base, Vector4 team) {
    _slots.add(id);
    for (final (index, mesh) in _meshes.indexed) {
      mesh.addInstance(_at(base, index), color: paint(team, index));
    }
  }

  void move(String id, Matrix4 base) {
    final slot = _slots.indexOf(id)!;
    for (final (index, mesh) in _meshes.indexed) {
      mesh.setInstanceTransform(slot, _at(base, index));
    }
  }

  void colour(String id, Vector4 team) {
    final slot = _slots.indexOf(id)!;
    for (final (index, mesh) in _meshes.indexed) {
      // A part left as it is never had a colour of its own.
      if (paint(team, index) case final color?) {
        mesh.setInstanceColor(slot, color);
      }
    }
  }

  /// Removes the instance of [id] and returns the unit whose instance took
  /// its index and still holds [id]'s transform and colour, if any.
  String? remove(String id) {
    final freed = _slots.remove(id);
    if (freed == null) return null;
    for (final mesh in _meshes) {
      mesh.removeInstanceAt(freed.last);
    }
    return freed.index == freed.last ? null : _slots.keyAt(freed.index);
  }

  Matrix4 _at(Matrix4 base, int part) => _scratch
    ..setFrom(base)
    ..multiply(parts[part].transform);
}
