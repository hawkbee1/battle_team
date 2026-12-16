import 'package:battle_team/settings/data/key_bindings.dart';
import 'package:equatable/equatable.dart';

/// {@template player_settings}
/// What the player chose for this device: whether the battle's sound effects
/// play, whether its ambience music plays, the keys of the battle view and
/// the angle the overview looks down at the map from. Both sounds are on
/// until the player turns them off.
/// {@endtemplate}
class PlayerSettings extends Equatable {
  /// {@macro player_settings}
  const new({
    this.soundEffects = true,
    this.ambience = true,
    this.keys = KeyBindings.defaults,
    this.topDownAngle = defaultTopDownAngle,
  });

  /// The angle below the horizon the overview looks from until the player
  /// chooses another, in degrees.
  static const double defaultTopDownAngle = 55;

  /// The flattest angle the player can choose, in degrees.
  static const double minTopDownAngle = 15;

  /// The steepest angle the player can choose, in degrees: straight down
  /// (90) has no ground direction to put at the top of the screen.
  static const double maxTopDownAngle = 85;

  /// Whether the shots, the moves, the hits, the deaths and the end of the
  /// battle are heard.
  final bool soundEffects;

  /// Whether the ambience music plays during the battle.
  final bool ambience;

  /// The keys of the battle view.
  final KeyBindings keys;

  /// How far below the horizon the overview looks at the map, in degrees,
  /// from [minTopDownAngle] (a low, oblique view) to [maxTopDownAngle] (almost
  /// straight down).
  final double topDownAngle;

  /// These settings with the values given.
  PlayerSettings copyWith({
    bool? soundEffects,
    bool? ambience,
    KeyBindings? keys,
    double? topDownAngle,
  }) => PlayerSettings(
    soundEffects: soundEffects ?? this.soundEffects,
    ambience: ambience ?? this.ambience,
    keys: keys ?? this.keys,
    topDownAngle: topDownAngle ?? this.topDownAngle,
  );

  @override
  List<Object?> get props => [soundEffects, ambience, keys, topDownAngle];
}
