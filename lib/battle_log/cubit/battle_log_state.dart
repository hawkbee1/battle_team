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

/// The [log] of the section, and how the player asks to see it (M7.19).
final class BattleLogLoaded extends BattleLogState {
  /// The [log] read, seen by [query], ordered by [column].
  const new(
    this.log, {
    this.query = '',
    this.column = LogColumn.time,
    this.ascending = true,
  });

  /// The section and its lines.
  final SectionLog log;

  /// The words the lines shown must hold; empty shows every line.
  final String query;

  /// What the lines are ordered by.
  final LogColumn column;

  /// Whether the order goes up.
  final bool ascending;

  @override
  List<Object?> get props => [log, query, column, ascending];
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
