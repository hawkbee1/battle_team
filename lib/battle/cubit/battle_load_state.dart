part of 'battle_load_cubit.dart';

/// Where the load of a battle is.
sealed class BattleLoadState extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// {@template battle_loading}
/// Loading: [progress] of the loads are done, from 0 to 1.
/// {@endtemplate}
final class BattleLoading extends BattleLoadState {
  /// {@macro battle_loading}
  const new(this.progress);

  /// The share of the loads done.
  final double progress;

  @override
  List<Object?> get props => [progress];
}

/// {@template battle_loaded}
/// Loaded: the battle plays on [data].
/// {@endtemplate}
final class BattleLoaded extends BattleLoadState {
  /// {@macro battle_loaded}
  const new(this.data);

  /// What the battle plays on.
  final BattleData data;

  @override
  List<Object?> get props => [data];
}

/// A load failed; the error went to the logs.
final class BattleLoadFailed extends BattleLoadState {
  /// A load failed.
  const new();
}
