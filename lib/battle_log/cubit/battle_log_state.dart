part of 'battle_log_cubit.dart';

/// {@template battle_log_state}
/// Where the reading of a section's battle log stands.
/// {@endtemplate}
sealed class BattleLogState extends Equatable {
  /// {@macro battle_log_state}
  const new();

  @override
  List<Object?> get props => [];
}

/// Reading the log.
final class BattleLogLoading extends BattleLogState {
  /// Reading.
  const new();
}

/// The [log] of the section.
final class BattleLogLoaded extends BattleLogState {
  /// The [log] read.
  const new(this.log);

  /// The section and its lines.
  final SectionLog log;

  @override
  List<Object?> get props => [log];
}

/// The log could not be read, for [reason].
final class BattleLogFailed extends BattleLogState {
  /// Failed for [reason].
  const new(this.reason);

  /// Why.
  final BattleLogFailureReason reason;

  @override
  List<Object?> get props => [reason];
}
