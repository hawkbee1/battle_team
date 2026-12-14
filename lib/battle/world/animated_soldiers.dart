// coverage:ignore-file
// Draws through flutter_scene, which needs a GPU context that
// `flutter test` does not have. What it draws is decided by the tested
// `soldier_look.dart` (`weaponModelOf`, `soldierClipOf`, `animatesAt`).

import 'package:battle_team/battle/world/soldier_look.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// {@template near_unit_drawing}
/// How the near units on foot are drawn: a Strategy behind `UnitInstances`,
/// which hands it the units it does not instance, so that the drawing can
/// be swapped after a measurement without touching its callers.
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

/// {@template animated_soldiers}
/// Near units on foot drawn as the toon soldier, animated (the
/// [NearUnitDrawing] Strategy of M7.26): a `Node.clone()` of the skinned
/// [template] each, made when the unit comes near and removed when it goes
/// far or away. It loops `Run_Gun` while it moves (`Run` with an empty hand)
/// and `Idle` while it stands, switching with no blend; it shows only the
/// weapon of its slot. The parts of its team's material take the team's
/// colour whole, through one copy of that material per team: clones share
/// the template's materials, which are never changed.
///
/// A skinned model reports no bounds, so frustum culling never skips one:
/// each near unit on foot costs its draws wherever it is.
/// {@endtemplate}
class AnimatedSoldiers implements NearUnitDrawing {
  /// {@macro animated_soldiers}
  new({required this.scene, required this.template});

  /// The scene the soldiers are added to.
  final Scene scene;

  /// The model each soldier is a clone of.
  final SoldierTemplate template;

  final _units = <String, _Soldier>{};
  final _teamMaterials = <String?, PhysicallyBasedMaterial>{};
  final _turn = Quaternion.identity();
  final _up = Vector3(0, 1, 0);

  @override
  int get count => _units.length;

  @override
  void place(
    String id, {
    required String? team,
    required Vector4 color,
    required Vector3 at,
    required double yaw,
    required double scale,
    required bool moving,
    required String? weapon,
  }) {
    final soldier = _units[id] ??= _make(team, color);
    if (soldier.at != at || soldier.yaw != yaw || soldier.scale != scale) {
      _turn.setAxisAngle(_up, yaw);
      soldier.at.setFrom(at);
      soldier
        ..yaw = yaw
        ..scale = scale
        ..node.localTransform = Matrix4.compose(at, _turn, Vector3.all(scale));
    }
    final model = weaponModelOf(weapon);
    if (!soldier.weaponShown || soldier.weapon != model) {
      for (final MapEntry(key: name, value: node) in soldier.weapons.entries) {
        node.visible = name == model;
      }
      soldier
        ..weapon = model
        ..weaponShown = true;
    }
    final clip = soldierClipOf(moving: moving, weaponModel: model);
    if (soldier.clip != clip) {
      // No blend: the clip left weighs nothing, even stopped at its start.
      if (soldier.clips[soldier.clip] case final playing?) {
        playing
          ..stop()
          ..weight = 0;
      }
      soldier.clips[clip]
        ?..weight = 1
        ..play();
      soldier.clip = clip;
    }
  }

  @override
  void remove(String id) {
    final soldier = _units.remove(id);
    if (soldier != null) scene.remove(soldier.node);
  }

  _Soldier _make(String? team, Vector4 color) {
    final body = template.node.clone();
    final material = _teamMaterialOf(team, color);
    if (material != null) _paint(body, material);
    final clips = <SoldierClip, AnimationClip>{
      for (final clip in SoldierClip.values)
        if (body.findAnimationByName(clip.animation) case final animation?)
          clip: body.createAnimationClip(animation)
            ..loop = true
            ..weight = 0,
    };
    final weapons = <String, Node>{
      for (final name in soldierWeaponModels.values.toSet())
        name: ?body.getChildByName(name),
    };
    final node = Node(name: 'soldier')
      ..add(Node(localTransform: template.fit)..add(body));
    scene.add(node);
    return _Soldier(node, clips, weapons);
  }

  /// The copy of the template's team material in [team]'s [color], made
  /// once per team.
  PhysicallyBasedMaterial? _teamMaterialOf(String? team, Vector4 color) {
    final source = template.teamMaterial;
    if (source == null) return null;
    return _teamMaterials[team] ??= PhysicallyBasedMaterial()
      ..name = source.name
      ..baseColorFactor = color.clone()
      ..metallicFactor = source.metallicFactor
      ..roughnessFactor = source.roughnessFactor
      ..doubleSided = source.doubleSided;
  }

  /// Puts [material] on the parts of [node] and of its children that have
  /// the template's team material.
  void _paint(Node node, PhysicallyBasedMaterial material) {
    for (final primitive in node.mesh?.primitives ?? const <MeshPrimitive>[]) {
      if (identical(primitive.material, template.teamMaterial)) {
        primitive.material = material;
      }
    }
    for (final child in node.children) {
      _paint(child, material);
    }
  }
}

/// A soldier drawn: its node, its clips and its weapons, and what it shows
/// now.
class _Soldier {
  new(this.node, this.clips, this.weapons);

  final Node node;
  final Map<SoldierClip, AnimationClip> clips;
  final Map<String, Node> weapons;
  final Vector3 at = Vector3.all(double.nan);
  double yaw = double.nan;
  double scale = double.nan;
  SoldierClip? clip;
  String? weapon;
  bool weaponShown = false;
}
