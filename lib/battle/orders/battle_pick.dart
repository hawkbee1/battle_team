import 'package:battle_protocol/battle_protocol.dart';
import 'package:equatable/equatable.dart';

/// {@template battle_pick}
/// What a tap, a press or the pointer is on in the section's view: the unit
/// there, the nearest enemy there (which a shot aims at, decision 247: a
/// friend beside it does not hide it), the relic and the place of the ground.
/// Each is null when there is none.
/// {@endtemplate}
final class BattlePick extends Equatable {
  /// {@macro battle_pick}
  const new({this.unitId, this.enemyId, this.relicId, this.place});

  /// The unit there.
  final String? unitId;

  /// The enemy unit there, its HQ included.
  final String? enemyId;

  /// The relic there.
  final String? relicId;

  /// The place of the ground there.
  final Position? place;

  @override
  List<Object?> get props => [unitId, enemyId, relicId, place];
}
