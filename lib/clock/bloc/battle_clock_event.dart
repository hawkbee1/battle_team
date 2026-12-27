part of 'battle_clock_bloc.dart';

/// What moves the battle clock.
sealed class BattleClockEvent extends Equatable {
  const new();

  @override
  List<Object?> get props => [];
}

/// Start to tick, and to follow the connection.
final class BattleClockStarted extends BattleClockEvent {
  /// Start.
  const new();
}

/// A second went by.
final class BattleClockTicked extends BattleClockEvent {
  /// A second went by.
  const new();
}
