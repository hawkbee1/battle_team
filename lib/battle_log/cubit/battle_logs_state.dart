part of 'battle_logs_cubit.dart';

/// {@template battle_logs_state}
/// Where the list of the account's ended battles stands.
/// {@endtemplate}
sealed class BattleLogsState extends Equatable {
  /// {@macro battle_logs_state}
  const new();

  @override
  List<Object?> get props => [];
}

/// Looking for the ended battles.
final class BattleLogsLoading extends BattleLogsState {
  /// Looking.
  const new();
}

/// The ended battles the account had a section in.
final class BattleLogsListed extends BattleLogsState {
  /// The [battles] found.
  const new(this.battles);

  /// The ended battles.
  final List<EndedBattle> battles;

  @override
  List<Object?> get props => [battles];
}

/// The list could not be had, for [reason].
final class BattleLogsFailed extends BattleLogsState {
  /// Failed for [reason].
  const new(this.reason);

  /// Why.
  final BattleLogFailureReason reason;

  @override
  List<Object?> get props => [reason];
}
