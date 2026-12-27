part of 'battle_effects_bloc.dart';

/// {@template battle_effects_state}
/// The effects of the last update that brought some: the [shots] to draw and
/// the [sounds] to play, once. [sequence] grows with each such update, so
/// that the same effects twice are two states.
/// {@endtemplate}
final class BattleEffectsState extends Equatable {
  /// {@macro battle_effects_state}
  const new({this.shots = const [], this.sounds = const [], this.sequence = 0});

  /// The shots to draw for a moment.
  final List<ShotEffect> shots;

  /// The sounds to play once.
  final List<SoundCue> sounds;

  /// Grows with each update that brought effects.
  final int sequence;

  @override
  List<Object?> get props => [shots, sounds, sequence];
}
