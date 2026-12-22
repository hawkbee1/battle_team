import 'package:battle_rules/battle_rules.dart';
import 'package:equatable/equatable.dart';

/// {@template weapon_stats}
/// What a weapon a unit type may hold does (M7 Issue 33), from the plan's
/// `combat.yaml` `weapon_types`: its [rangeM], the [damage] of a hit before
/// the armour multiplier, the [apPerShot] a shot costs and its [magazine].
/// {@endtemplate}
final class WeaponStats extends Equatable {
  /// {@macro weapon_stats}
  const new({
    required this.id,
    required this.rangeM,
    required this.damage,
    required this.apPerShot,
    required this.magazine,
  });

  /// The values of [weapon].
  factory of(WeaponType weapon) => WeaponStats(
    id: weapon.id,
    rangeM: weapon.rangeM,
    damage: weapon.baseDamage,
    apPerShot: weapon.apPerShot,
    magazine: weapon.magazineCapacity,
  );

  /// The weapon type's key, for example `rifle`.
  final String id;

  /// How far it reaches, in metres.
  final double rangeM;

  /// The damage of a hit before the armour multiplier.
  final double damage;

  /// The AP a shot costs.
  final double apPerShot;

  /// The shots before a reload.
  final int magazine;

  @override
  List<Object?> get props => [id, rangeM, damage, apPerShot, magazine];
}

/// {@template unit_type_stats}
/// The values of a unit type before skills and levels (M7 Issue 33), as the
/// plan's `units.yaml` and `combat.yaml` give them: what the stats sheet
/// shows of a unit beside what the host sent of it. Any player knows them,
/// since they are the type's, not the unit's (decision 237). The app reads
/// them and computes no rule with them (decision 3).
/// {@endtemplate}
final class UnitTypeStats extends Equatable {
  /// {@macro unit_type_stats}
  const new({
    required this.unitType,
    required this.hp,
    required this.apMax,
    required this.apPerM,
    required this.moveSpeedMps,
    required this.sightM,
    required this.camouflageM,
    required this.attack,
    required this.defense,
    required this.buyLevel,
    required this.defaultWeapon,
    required this.weapons,
  });

  /// The values of [type], its weapons read from [combat].
  factory of(UnitType type, CombatData combat) => UnitTypeStats(
    unitType: type.id,
    hp: type.stats.hp,
    apMax: type.stats.apMax,
    apPerM: type.stats.apPerM,
    moveSpeedMps: type.stats.moveSpeed,
    sightM: type.stats.visionRange,
    camouflageM: type.camouflageM,
    attack: type.stats.attack,
    defense: type.stats.defense,
    buyLevel: type.buyLevel,
    defaultWeapon: type.weapons.defaultWeapon,
    weapons: [
      for (final id in type.weapons.allowed)
        if (combat.weaponTypes[id] case final weapon?) WeaponStats.of(weapon),
    ],
  );

  /// The unit type's key, for example `soldier`.
  final String unitType;

  /// Its hit points.
  final double hp;

  /// Its AP maximum.
  final double apMax;

  /// The AP a metre on flat grass costs it.
  final double apPerM;

  /// Its speed, in metres per second.
  final double moveSpeedMps;

  /// How far it sees before weather, terrain and height, in metres.
  final double sightM;

  /// What it takes off an enemy's sight, in metres (MAP-51).
  final double camouflageM;

  /// Its accuracy.
  final double attack;

  /// Its evasion.
  final double defense;

  /// The section level it is bought at (decision 268); null for a type
  /// that is never bought (the HQ).
  final int? buyLevel;

  /// The weapon it comes with; null for a type with none.
  final String? defaultWeapon;

  /// Every weapon it may hold, in the plan's order.
  final List<WeaponStats> weapons;

  @override
  List<Object?> get props => [
    unitType,
    hp,
    apMax,
    apPerM,
    moveSpeedMps,
    sightM,
    camouflageM,
    attack,
    defense,
    buyLevel,
    defaultWeapon,
    weapons,
  ];
}

/// {@template unit_stats_book}
/// The values of every unit type of the plan (M7 Issue 33), by type.
/// {@endtemplate}
final class UnitStatsBook {
  /// {@macro unit_stats_book}
  const new(this._types);

  /// The values of every type of [units], their weapons read from [combat].
  factory fromData({required UnitsData units, required CombatData combat}) =>
      UnitStatsBook({
        for (final MapEntry(:key, :value) in units.unitTypes.entries)
          key: UnitTypeStats.of(value, combat),
      });

  final Map<String, UnitTypeStats> _types;

  /// The values of [unitType]; null for a type the plan does not have.
  UnitTypeStats? of(String unitType) => _types[unitType];
}
