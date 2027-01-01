import 'dart:math' as math;

import 'package:battle_protocol/battle_protocol.dart';
import 'package:equatable/equatable.dart';

/// The eight directions of the compass, clockwise from the north. On a battle
/// map x grows to the east and y to the south.
enum CompassPoint {
  /// Up the map.
  north,

  /// Between north and east.
  northEast,

  /// Right on the map.
  east,

  /// Between south and east.
  southEast,

  /// Down the map.
  south,

  /// Between south and west.
  southWest,

  /// Left on the map.
  west,

  /// Between north and west.
  northWest;

  /// The one nearest to the way from [from] to [to].
  factory between(Position from, Position to) {
    final turn = math.atan2(to.x - from.x, from.y - to.y);
    return values[(turn / (math.pi / 4)).round() % values.length];
  }
}

/// The metres between [a] and [b] on the ground.
double _metresBetween(Position a, Position b) =>
    math.Point(a.x, a.y).distanceTo(math.Point(b.x, b.y));

/// {@template nearby}
/// Something the section sees, as it stands from the selected unit: where it
/// is ([at]), how far ([distanceM]) and in which [direction].
/// {@endtemplate}
sealed class Nearby extends Equatable {
  /// {@macro nearby}
  new({required this.at, required Position from})
    : distanceM = _metresBetween(from, at),
      direction = CompassPoint.between(from, at);

  /// Its place on the map.
  final Position at;

  /// How far it is, in metres on the ground: what a weapon's range counts.
  final double distanceM;

  /// The way to it.
  final CompassPoint direction;

  /// Whether it stands where the selected unit does, to the metre: no
  /// direction leads to it.
  bool get isHere => distanceM < 0.5;

  @override
  List<Object?> get props => [at, distanceM, direction];
}

/// {@template nearby_unit}
/// A [unit] the section sees.
/// {@endtemplate}
final class NearbyUnit extends Nearby {
  /// {@macro nearby_unit}
  new(this.unit, {required super.at, required super.from});

  /// The unit.
  final UnitView unit;

  @override
  List<Object?> get props => [...super.props, unit];
}

/// {@template nearby_relic}
/// A [relic] the section sees.
/// {@endtemplate}
final class NearbyRelic extends Nearby {
  /// {@macro nearby_relic}
  new(this.relic, {required super.from}) : super(at: relic.position);

  /// The relic.
  final RelicView relic;

  @override
  List<Object?> get props => [...super.props, relic];
}

/// {@template surroundings}
/// What the section sees around one of its units, the nearest first: what a
/// sighted player reads off the map, for a list in words. Pure, and no more
/// than the section's view (decision 237): what hides in the fog is not in it.
/// {@endtemplate}
final class Surroundings extends Equatable {
  /// {@macro surroundings}
  const new({
    this.enemies = const [],
    this.relics = const [],
    this.friends = const [],
  });

  /// Those of [units] and [relics] around [unit], which stands at [from]: the
  /// units alive and on the field, [unit] itself left out.
  factory of(
    UnitView unit, {
    required Position from,
    required Iterable<UnitView> units,
    required Iterable<RelicView> relics,
  }) {
    final others = _nearestFirst([
      for (final other in units)
        if (other.position case final at?
            when other.unitId != unit.unitId && other.hp > 0)
          NearbyUnit(other, at: at, from: from),
    ]);
    return Surroundings(
      enemies: [
        for (final other in others)
          if (other.unit.team != unit.team) other,
      ],
      relics: _nearestFirst([
        for (final relic in relics) NearbyRelic(relic, from: from),
      ]),
      friends: [
        for (final other in others)
          if (other.unit.team == unit.team) other,
      ],
    );
  }

  /// The units of the other teams, their HQs among them.
  final List<NearbyUnit> enemies;

  /// The relics in sight.
  final List<NearbyRelic> relics;

  /// The other units of the team, its HQ among them.
  final List<NearbyUnit> friends;

  /// What stands at [place], to the metre its coordinates are told in: a
  /// player who types them means it.
  ({UnitView? enemy, UnitView? friend, RelicView? relic}) at(Position place) {
    bool there(Nearby near) => _metresBetween(near.at, place) < 1;
    return (
      enemy: enemies.where(there).firstOrNull?.unit,
      friend: friends.where(there).firstOrNull?.unit,
      relic: relics.where(there).firstOrNull?.relic,
    );
  }

  static List<T> _nearestFirst<T extends Nearby>(List<T> things) =>
      things..sort((a, b) => a.distanceM.compareTo(b.distanceM));

  @override
  List<Object?> get props => [enemies, relics, friends];
}
