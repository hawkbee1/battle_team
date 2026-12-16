part of 'names_cubit.dart';

/// {@template names_state}
/// The names of the battle's sections and units, and the failure of the
/// last load or rename, if any. Until loaded, and after a failed load,
/// [names] gives the drawn names.
/// {@endtemplate}
final class NamesState extends Equatable {
  /// {@macro names_state}
  const new({this.names = const BattleNames(), this.failure});

  /// The names: those given, the drawn ones otherwise.
  final BattleNames names;

  /// Why the last load or rename failed; null when it did not.
  final NamesFailureReason? failure;

  @override
  List<Object?> get props => [names, failure];
}
