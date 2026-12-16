import 'package:equatable/equatable.dart';

/// {@template aim_hint}
/// What the chosen action would cost at what the pointer is over while it is
/// aimed (M7 Issue 17, "the cost under the pointer"): the [costAp] of the move
/// or of the order, the [distanceM] to it, the unit under it and its type,
/// and,
/// when the pre-check expects the host to refuse it, the [refusal] that says
/// why. It sends and changes nothing; it holds only what the section sees
/// (decision 237).
/// {@endtemplate}
final class AimHint extends Equatable {
  /// {@macro aim_hint}
  const new({
    this.costAp,
    this.distanceM,
    this.targetId,
    this.targetType,
    this.refusal,
  });

  /// The AP it would cost.
  final double? costAp;

  /// How far it is, in metres.
  final double? distanceM;

  /// The unit or the HQ under the pointer, when there is one.
  final String? targetId;

  /// The type of the unit under the pointer, when there is one.
  final String? targetType;

  /// The refusal code the pre-check expects; null when it sees nothing
  /// against it.
  final String? refusal;

  @override
  List<Object?> get props => [costAp, distanceM, targetId, targetType, refusal];
}
