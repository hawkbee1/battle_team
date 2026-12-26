// coverage:ignore-file
// Draws through flutter_scene, which needs a GPU context that
// `flutter test` does not have.

import 'dart:math' as math;

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/shots/shot_effect.dart';
import 'package:battle_team/battle/world/animated_soldiers.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/battle_world.dart';
import 'package:battle_team/battle/world/glide.dart';
import 'package:battle_team/battle/world/ground_material.dart';
import 'package:battle_team/battle/world/ground_streamer.dart';
import 'package:battle_team/battle/world/kit_models.dart';
import 'package:battle_team/battle/world/live_shots.dart';
import 'package:battle_team/battle/world/relic_statues.dart';
import 'package:battle_team/battle/world/team_colours.dart';
import 'package:battle_team/battle/world/tree_model.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:battle_team/battle/world/unit_instances.dart';
import 'package:battle_team/battle/world/unit_levels.dart';
import 'package:battle_team/battle/world/unit_model.dart';
import 'package:battle_team/battle/world/unit_routes.dart';
import 'package:battle_team/battle/world/weather_look.dart';
import 'package:battle_team/fog/model/fog_model.dart';
import 'package:flutter_scene/scene.dart';
import 'package:vector_math/vector_math.dart';

/// {@template scene_battle_world}
/// The battle in 3D with flutter_scene, the renderer behind the `BattleWorld`
/// Strategy: the map's ground, its trees and buildings, and what the section
/// sees (units, HQs, relics), each unit gliding to where the host put it by
/// its move's arrival time (decision 236) along the way [routes] plans, on
/// the ground and over the bridges' decks, and the shots it sees for a
/// moment each (`LiveShots` keeps their lives; this class only draws them).
/// Units are drawn at their size (each type at its hit-box height over the
/// soldier's, [bodies]), with the model of their type and team (`modelOf`),
/// as instances (POC: see `UnitInstances`) but the near units on foot, which
/// are animated (`AnimatedSoldiers`), each in its team's colour
/// (`teamColor`), under a sky and a far haze of the battle's weather.
/// {@endtemplate}
class SceneBattleWorld implements BattleWorld {
  /// {@macro scene_battle_world}
  new(
    this.map,
    this.trees,
    this.kit,
    this.unitModels,
    this.bodies,
    this.ground,
    this.routes,
    this.battleId,
  ) : surface = TerrainSurface(map);

  /// The map.
  final MapData map;

  /// The tree models the trees of the map are drawn with.
  final List<TreeModel> trees;

  /// The kit's models the buildings of the map are drawn with (M7.36).
  final KitModels kit;

  /// The models the units are drawn with.
  final UnitModels unitModels;

  /// What the drawing needs of each unit type: whether it is on foot, and
  /// how big it is drawn.
  final UnitBodies bodies;

  /// How far from the eye a unit is drawn with its near model, in metres:
  /// animated for a unit on foot (`UnitInstances`).
  final double nearM = 100;

  /// The materials the ground is drawn with, and their textures.
  final GroundMaterials ground;

  /// The ways moving units are drawn going.
  final UnitRoutes routes;

  /// The battle, which draws its relics' statues (`relicStatueOf`).
  final String battleId;

  @override
  final TerrainSurface surface;

  /// The scene, built on first use: read it only once
  /// `Scene.initializeStaticResources()` completed.
  late final Scene scene = Scene();

  final _units = <String, _Unit>{};
  final _relics = <String, _Relic>{};
  final _shots = LiveShots();
  final _shotNodes = <LiveShot, _ShotNode>{};
  final _pathNodes = <Node>[];
  List<Position>? _pathPoints;
  final _aimNodes = <Node>[];
  final _targetRings = <AimTarget, Node>{};
  AimOverlay? _aim;
  double _clock = 0;
  String? _insideUnit;
  BattleCamera? _camera;
  String? _selected;
  String? _target;
  late final UnitInstances _instances = UnitInstances(
    scene: scene,
    models: unitModels,
    near: switch (unitModels.soldierNear) {
      final template? => AnimatedSoldiers(scene: scene, template: template),
      null => null,
    },
  );

  /// The units drawn as instances and animated, and the instanced meshes:
  /// for a debug overlay or a measurement.
  ({int near, int far, int animated, int meshes}) get unitCounts =>
      _instances.counts;
  late final Node _selectedMark = _mark(Vector4(1, 1, 0.3, 1))..also(scene.add);
  late final Node _targetMark = _mark(Vector4(1, 1, 1, 1))..also(scene.add);

  @override
  Map<String, Vector3> get drawn => {
    for (final MapEntry(:key, :value) in _units.entries) key: _drawnAt(value),
  };

  /// Where [unit] is drawn now: on its route, at the height of what it
  /// stands on there.
  Vector3 _drawnAt(_Unit unit) {
    final at = unit.glide.at(_clock);
    return at..y = surface.heightAt(at.x, at.z);
  }

  /// The points [unit] goes through from where it is drawn, [from], to
  /// [to], both included: by the path from the host's last position of it,
  /// [was], to its new one. A move the player confirmed was searched from
  /// and to the same cells by its preview, whose answer the planner keeps:
  /// the start of the glide does not search it again.
  List<Vector3> _route(UnitView unit, Position was, Vector3 from, Vector3 to) {
    final points = routes.route(
      unitType: unit.unitType,
      flying: unit.flying,
      from: was,
      to: unit.position!,
    );
    return [
      from,
      for (final point in points.sublist(1, points.length - 1))
        _onGround(point),
      to,
    ];
  }

  /// The ground, the trees and the buildings, as much of them as the eye
  /// needs (POC: see `GroundStreamer`).
  late final GroundStreamer _streamer = GroundStreamer(
    scene: scene,
    map: map,
    surface: surface,
    trees: trees,
    ground: ground,
    kit: kit,
  );

  @override
  void show({
    required Iterable<UnitView> units,
    required Iterable<RelicView> relics,
    required String? selected,
    required String? target,
    required Duration? battleTime,
  }) {
    final placed = <String, Vector3>{
      for (final unit in units)
        if (unit.position case final position?)
          unit.unitId: _onGround(position),
    };
    // A building stands on its own spot, where the others deploy.
    final spread = fanOut(
      placed,
      keep: {
        for (final unit in units)
          if (modelOf(
            unit.team,
            unit.unitType,
            onFoot: bodies.isOnFoot(unit.unitType),
          ) is BuildingModel)
            unit.unitId,
      },
    );
    for (final unit in units) {
      final to = spread[unit.unitId];
      if (to == null) continue;
      to.y = surface.heightAt(to.x, to.z);
      // Only units with a position are spread.
      final position = unit.position!;
      final drawn = _units[unit.unitId] ??= _unit(
        unit,
        to,
        position,
        battleTime,
      );
      if (drawn.glide.to != to) {
        final until = unit.movingUntil;
        final seconds = until != null && battleTime != null
            ? math.max(0, (until - battleTime).inMilliseconds / 1000)
            : 0.5;
        drawn.glide.retarget(
          _route(unit, drawn.at, _drawnAt(drawn), to),
          now: _clock,
          seconds: seconds.toDouble(),
        );
      }
      drawn
        ..at = position
        ..weapon = unit.weapon;
    }
    _selected = selected;
    _target = target;
    for (final id in _units.keys.toList()) {
      if (!spread.containsKey(id)) {
        if (_units.remove(id)!.building case final building?) {
          scene.remove(building);
        }
        _instances.remove(id);
      }
    }
    _placeRelics(relics);
    tick(0);
  }

  /// A unit drawn for [unit], going to [to], where the host has it at
  /// [position] at [battleTime]: an instance of its model, or, for a
  /// building (the HQ), the building whole with its team's ring and flag.
  _Unit _unit(
    UnitView unit,
    Vector3 to,
    Position position,
    Duration? battleTime,
  ) {
    final model = modelOf(
      unit.team,
      unit.unitType,
      onFoot: bodies.isOnFoot(unit.unitType),
    );
    final color = teamColor(unit.team);
    return _Unit(
      model,
      bodies.drawScaleOf(unit.unitType),
      unit.team,
      color,
      _glideOf(unit, to, battleTime),
      position,
      reachM: bodies.reachOf(unit.unitType) ?? 0,
      building: model is BuildingModel
          ? (_building(color)..also(scene.add))
          : null,
    );
  }

  /// The glide of [unit] when it is first drawn, going to [to]: standing
  /// there, or, seen first during its move (a section that signs in, a unit
  /// that comes in sight), on its route from where its move started, as far
  /// along as the time gone since at [battleTime], to arrive when the host
  /// says (decision 236). A take-off or a landing starts where it stands.
  Glide _glideOf(UnitView unit, Vector3 to, Duration? battleTime) {
    final UnitView(:movingFrom, :movingSince, :movingUntil) = unit;
    if (movingFrom == null ||
        movingSince == null ||
        movingUntil == null ||
        battleTime == null ||
        movingUntil <= battleTime ||
        movingFrom == unit.position) {
      return Glide(to);
    }
    final start = _onGround(movingFrom);
    return Glide(start)..retarget(
      _route(unit, movingFrom, start, to),
      now: _clock - _secondsOf(battleTime - movingSince),
      seconds: _secondsOf(movingUntil - movingSince),
    );
  }

  static double _secondsOf(Duration duration) =>
      duration.inMicroseconds / Duration.microsecondsPerSecond;

  @override
  void useCamera(BattleCamera camera) {
    _camera = camera;
    _insideUnit = camera.insideUnit;
  }

  late final GradientSkySource _sky = GradientSkySource(
    // The sun where the ground's shading puts the light: high in the
    // north-west.
    sunDirection: Vector3(-1, 2, -1),
  );

  @override
  void showWeather(String? weather) {
    final look = weatherLookOf(weather);
    _sky
      ..zenithColor = vectorOf(look.zenith)
      ..horizonColor = vectorOf(look.horizon)
      ..groundColor = vectorOf(look.below)
      ..sunColor = vectorOf(look.sun);
    scene.skybox ??= Skybox(_sky);
    scene.fog
      ..enabled = true
      ..mode = FogMode.exponential
      ..color = vectorOf(look.haze)
      ..start = WeatherLook.hazeStartM
      ..density = look.hazeDensity;
    _streamer.showHaze(look);
  }

  @override
  void showShots(Iterable<ShotEffect> effects) {
    for (final shot in _shots.add(effects)) {
      final drawn = _shotNode(shot.effect);
      scene.add(drawn.node);
      _shotNodes[shot] = drawn;
    }
    _fadeShots();
  }

  @override
  void showPath(List<Position>? points) {
    if (_pathPoints == points) return;
    _pathPoints = points;
    _pathNodes
      ..forEach(scene.remove)
      ..clear();
    if (points == null) return;
    final material = _lineMaterial(Vector4(0.35, 0.9, 1, 0.85));
    for (var i = 0; i + 1 < points.length; i++) {
      final node = _line(
        _onGround(points[i])..y += 1.5,
        _onGround(points[i + 1])..y += 1.5,
        material,
        1.6,
      );
      if (node == null) continue;
      scene.add(node);
      _pathNodes.add(node);
    }
  }

  @override
  void showAim(AimOverlay? aim) {
    if (_aim == aim) return;
    _aim = aim;
    _aimNodes
      ..forEach(scene.remove)
      ..clear();
    _targetRings.values.forEach(scene.remove);
    _targetRings.clear();
    if (aim == null) return;
    // The range in blue, how far the AP reach in white, the valid targets in
    // amber, where a pound lands in red.
    final centre = aim.center;
    if (aim.rangeM case final range?) {
      _ring(centre, range, _lineMaterial(Vector4(0.5, 0.7, 1, 0.8)), 0.5);
    }
    if (aim.reachM case final reach?) {
      _ring(centre, reach, _lineMaterial(Vector4(1, 1, 1, 0.8)), 0.5);
    }
    final targetMaterial = _lineMaterial(Vector4(0.96, 0.76, 0.27, 0.95));
    for (final target in aim.targets) {
      final ring = Node(
        mesh: Mesh(
          // Just outside the target mark, which then shows inside it.
          RingGeometry(innerRadius: targetRing.innerM, outerRadius: 4.9),
          targetMaterial,
        ),
      );
      scene.add(ring);
      _targetRings[target] = ring;
      _placeTargetRing(ring, target);
    }
    if (aim.impact case final impact? when aim.impactRadiusM != null) {
      _ring(
        impact,
        aim.impactRadiusM!,
        _lineMaterial(Vector4(1, 0.35, 0.25, 0.9)),
        0.5,
      );
    }
  }

  /// A ring of [radiusM] metres round [centre], on the ground, drawn in
  /// segments like the path.
  void _ring(
    Position centre,
    double radiusM,
    UnlitMaterial material,
    double width,
  ) {
    // The longer the ring, the more segments, up to a smooth circle.
    final steps = math.min(96, math.max(24, (radiusM / 2).round()));
    Vector3 at(int step) {
      final angle = 2 * math.pi * step / steps;
      return _onGround(
        Position.metres(
          centre.x + radiusM * math.cos(angle),
          centre.y + radiusM * math.sin(angle),
          0,
        ),
      )..y += 1.5;
    }

    var from = at(0);
    for (var step = 1; step <= steps; step++) {
      final to = at(step);
      final node = _line(from, to, material, width);
      if (node != null) {
        scene.add(node);
        _aimNodes.add(node);
      }
      from = to;
    }
  }

  UnlitMaterial _lineMaterial(Vector4 colour) => UnlitMaterial()
    ..alphaMode = AlphaMode.blend
    ..doubleSided = true
    ..baseColorFactor = colour;

  /// A thin cuboid from [start] to [end], [width] metres wide; null when they
  /// are the same point.
  Node? _line(Vector3 start, Vector3 end, Material material, double width) {
    final along = end - start;
    if (along.length == 0) return null;
    final z = along.normalized();
    final x = (z.y.abs() > 0.99 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)).cross(z)
      ..normalize();
    final y = z.cross(x);
    final mid = (start + end) / 2;
    return Node(
      mesh: Mesh(CuboidGeometry(Vector3(width, 0.6, along.length)), material),
      localTransform: Matrix4(
        x.x,
        x.y,
        x.z,
        0, //
        y.x,
        y.y,
        y.z,
        0,
        z.x,
        z.y,
        z.z,
        0,
        mid.x,
        mid.y,
        mid.z,
        1,
      ),
    );
  }

  /// The fog on the ground: a texture of each page the fog changes is
  /// uploaded when it changes, never per frame (stack decision 4).
  @override
  void showFog(FogModel fog) => _streamer.showFog(fog);

  @override
  void showDestroyed(List<Cell> cells) =>
      _streamer.showDestroyed([for (final cell in cells) (cell.x, cell.y)]);

  @override
  void tick(double seconds) {
    _clock += seconds;
    if (_camera case final camera?) _streamer.update(camera);
    final eye = _camera?.position;
    for (final MapEntry(key: id, value: unit) in _units.entries) {
      final at = _drawnAt(unit);
      // The one level of the unit, which both its instance and its near
      // drawing follow.
      final level = eye == null
          ? UnitLevel.far
          : unitLevelAt(at.distanceTo(eye), now: unit.level, nearM: nearM);
      unit.level = level;
      if (unit.building case final building?) {
        building.localTransform = Matrix4.translation(at);
        continue;
      }
      _instances.place(
        id,
        model: unit.model,
        team: unit.team,
        color: unit.color,
        at: at,
        yaw: unit.glide.yawAt(_clock),
        scale: unit.scale,
        level: level,
        moving: unit.glide.isMovingAt(_clock),
        weapon: unit.weapon,
        // The body the eye is inside would fill the view: it is not drawn.
        insideEye: id == _insideUnit,
      );
    }
    if (eye != null) {
      for (final relic in _relics.values) {
        relic.level = unitLevelAt(
          relic.node.localTransform.getTranslation().distanceTo(eye),
          now: relic.level,
          nearM: statueNearM,
        );
      }
    }
    _placeMark(_selectedMark, _selected);
    _placeMark(_targetMark, _target);
    for (final MapEntry(key: target, value: ring) in _targetRings.entries) {
      _placeTargetRing(ring, target);
    }
    for (final shot in _shots.advance(seconds)) {
      scene.remove(_shotNodes.remove(shot)!.node);
    }
    _fadeShots();
  }

  /// Puts [mark] under the unit [id], round its hit volume, or hides it
  /// when that unit is not drawn.
  void _placeMark(Node mark, String? id) {
    final unit = id == _insideUnit ? null : _units[id];
    mark.visible = unit != null;
    if (unit == null) return;
    mark.localTransform = _ringAt(
      _drawnAt(unit)..y += 0.35,
      selectionRing.scaleFor(unit.reachM),
    );
  }

  /// Puts [ring] under [target]: under the unit where it is drawn, which
  /// may be off its position when units share a spot (`fanOut`), round its
  /// hit volume, or on the position of a relic.
  void _placeTargetRing(Node ring, AimTarget target) {
    final unit = _units[target.id];
    final at = unit == null ? _onGround(target.position) : _drawnAt(unit);
    ring.localTransform = _ringAt(
      at..y += 0.4,
      targetRing.scaleFor(unit?.reachM ?? 0),
    );
  }

  /// A ring placed at [at], widened [scale] times across.
  static Matrix4 _ringAt(Vector3 at, double scale) =>
      Matrix4.translation(at)..scaleByDouble(scale, 1, scale, 1);

  /// Fades each shot on screen with its age, and swells its hit mark.
  void _fadeShots() {
    for (final MapEntry(key: shot, value: drawn) in _shotNodes.entries) {
      drawn.material.baseColorFactor = drawn.color.clone()..w = shot.opacity;
      if (shot.effect is HitMark) {
        drawn.node.localTransform = drawn.base.clone()
          ..scaleByDouble(
            1 + shot.progress,
            1 + shot.progress,
            1 + shot.progress,
            1,
          );
      }
    }
  }

  /// The muzzle of a unit drawn at [position].
  Vector3 _muzzle(Position position) => _onGround(position)..y += 1.6;

  _ShotNode _shotNode(ShotEffect effect) {
    final material = UnlitMaterial()
      ..alphaMode = AlphaMode.blend
      ..doubleSided = true;
    final (geometry, color, base) = switch (effect) {
      Tracer(:final from, :final to) => () {
        final start = _muzzle(from);
        final end = _muzzle(to);
        final along = end - start;
        final z = along.normalized();
        final x =
            (z.y.abs() > 0.99 ? Vector3(1, 0, 0) : Vector3(0, 1, 0)).cross(z)
              ..normalize();
        final y = z.cross(x);
        final mid = (start + end) / 2;
        return (
          CuboidGeometry(Vector3(1.2, 1.2, along.length)) as Geometry,
          Vector4(1, 0.95, 0.5, 1),
          Matrix4(
            x.x,
            x.y,
            x.z,
            0, //
            y.x,
            y.y,
            y.z,
            0,
            z.x,
            z.y,
            z.z,
            0,
            mid.x,
            mid.y,
            mid.z,
            1,
          ),
        );
      }(),
      MuzzleFlash(:final at) => (
        SphereGeometry(radius: 3, segments: 12, rings: 6) as Geometry,
        Vector4(1, 0.85, 0.3, 1),
        Matrix4.translation(_muzzle(at)),
      ),
      HitMark(:final at, :final result, :final liftM) => (
        SphereGeometry(radius: 2.4, segments: 12, rings: 6) as Geometry,
        result == ImpactResult.damaged
            ? Vector4(1, 0.35, 0.1, 1)
            : Vector4(0.7, 0, 0, 1),
        Matrix4.translation(_onGround(at)..y += liftM),
      ),
    };
    material.baseColorFactor = color.clone();
    return _ShotNode(
      Node(mesh: Mesh(geometry, material), localTransform: base.clone()),
      material,
      color,
      base,
    );
  }

  Vector3 _onGround(Position position) {
    final world = worldOf(position);
    return world..y = surface.heightAt(world.x, world.z);
  }

  /// Puts [relics] on the ground, each its statue (`relicStatueOf`) on a
  /// plinth of its owner's colour (`teamColor`), made again with the same
  /// statue when the owner changes, a relic taken.
  void _placeRelics(Iterable<RelicView> relics) {
    final wanted = {for (final relic in relics) relic.relicId: relic};
    for (final id in _relics.keys.toList()) {
      if (!wanted.containsKey(id)) scene.remove(_relics.remove(id)!.node);
    }
    for (final MapEntry(key: id, value: relic) in wanted.entries) {
      var drawn = _relics[id];
      if (drawn == null || drawn.owner != relic.owner) {
        if (drawn != null) scene.remove(drawn.node);
        drawn = _relic(id, relic.owner, level: drawn?.level ?? .far);
        scene.add(drawn.node);
        _relics[id] = drawn;
      }
      drawn.node.localTransform = Matrix4.translation(
        _onGround(relic.position),
      );
    }
  }

  /// The relic [id] of [owner], drawn at [level]: its plinth, and its
  /// statue on it at both levels, one shown.
  _Relic _relic(String id, String? owner, {required UnitLevel level}) {
    final node = Node()
      ..add(
        Node(
          mesh: Mesh(
            CylinderGeometry(
              bottomRadius: plinthRadiusM,
              topRadius: plinthRadiusM,
              height: plinthHeightM,
            ),
            _paint(teamColor(owner)),
          ),
          localTransform: Matrix4.translation(Vector3(0, plinthHeightM / 2, 0)),
        ),
      );
    final statue =
        unitModels.statues[relicStatueOf(battleId: battleId, relicId: id)];
    Node standing(List<TreePart> parts) {
      final level = Node(
        localTransform: Matrix4.translation(Vector3(0, plinthHeightM, 0)),
      );
      for (final part in parts) {
        level.add(
          Node(
            mesh: Mesh(part.geometry, part.material),
            localTransform: part.transform,
          ),
        );
      }
      node.add(level);
      return level;
    }

    return _Relic(
      node,
      owner,
      near: standing(statue?.near ?? const []),
      far: standing(statue?.far ?? const []),
    )..level = level;
  }

  /// A ring around a unit's disc, for the selected unit and for the target.
  static Node _mark(Vector4 color) => Node(
    mesh: Mesh(
      RingGeometry(innerRadius: selectionRing.innerM, outerRadius: 3.8),
      UnlitMaterial()
        ..baseColorFactor = color
        ..doubleSided = true,
    ),
  )..visible = false;

  /// A building (the HQ): in the model's own colours, and what shows its
  /// team: a ring on the ground around it and a flag on a pole.
  Node _building(Vector4 color) {
    final node = _flag(color);
    for (final part in unitModels.hq ?? const <TreePart>[]) {
      node.add(
        Node(
          mesh: Mesh(part.geometry, part.material),
          localTransform: part.transform,
        ),
      );
    }
    return node;
  }

  static Node _flag(Vector4 color) => Node()
    ..add(
      Node(
        mesh: Mesh(
          RingGeometry(innerRadius: 10, outerRadius: 10.5, segments: 48),
          UnlitMaterial()
            ..baseColorFactor = color
            ..doubleSided = true,
        ),
        localTransform: Matrix4.translation(Vector3(0, 0.4, 0)),
      ),
    )
    ..add(
      Node(
        mesh: Mesh(
          CylinderGeometry(bottomRadius: 0.4, topRadius: 0.4, height: 24),
          _paint(Vector4(0.85, 0.85, 0.85, 1)),
        ),
        localTransform: Matrix4.translation(Vector3(-11, 12, 0)),
      ),
    )
    ..add(
      Node(
        mesh: Mesh(CuboidGeometry(Vector3(8, 5, 0.4)), _paint(color)),
        localTransform: Matrix4.translation(Vector3(-7, 21, 0)),
      ),
    );

  static PhysicallyBasedMaterial _paint(Vector4 color) =>
      PhysicallyBasedMaterial()
        ..baseColorFactor = color
        ..roughnessFactor = 0.6;
}

/// A relic drawn: its node, its owner when it was made, and its statue's
/// near and far drawings, of which [level] shows one.
class _Relic {
  new(this.node, this.owner, {required this.near, required this.far});

  final Node node;
  final String? owner;
  final Node near;
  final Node far;
  UnitLevel _level = .far;

  UnitLevel get level => _level;

  set level(UnitLevel value) {
    _level = value;
    near.visible = value == .near;
    far.visible = value == .far;
  }
}

/// A shot effect's node, its material, and the colour and transform it
/// started with.
class _ShotNode {
  new(this.node, this.material, this.color, this.base);

  final Node node;
  final UnlitMaterial material;
  final Vector4 color;
  final Matrix4 base;
}

/// A unit drawn: its model and the scale it is drawn at, its team and its
/// team's colour, its glide, where the host had it last, the weapon in its
/// slot as last shown, its level, how far its hit volume reaches from its
/// centre, and the node of a building.
class _Unit {
  new(
    this.model,
    this.scale,
    this.team,
    this.color,
    this.glide,
    this.at, {
    required this.reachM,
    this.building,
  });

  final DrawnModel model;
  final double reachM;
  final Node? building;
  final double scale;
  final String team;
  final Vector4 color;
  final Glide glide;
  Position at;
  String? weapon;
  UnitLevel? level;
}

extension<T> on T {
  /// Calls [use] with this, then gives it back.
  T also(void Function(T) use) {
    use(this);
    return this;
  }
}
