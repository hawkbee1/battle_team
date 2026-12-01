import 'dart:math' as math;

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:equatable/equatable.dart';

/// {@template relic_pot}
/// How full the capture pot of the section's team is on one relic, and what is
/// near it (M7 Issue 17, RELIC-05, RELIC-08): the AP in the pot ([ap] of
/// [potAp]), the capture orders that fill it ([ordersLeft]), when the relic
/// becomes the team's once it is full ([capturedAt]), and how many of the
/// section's own units and of the enemies it sees are within the capture
/// radius ([radiusM]).
///
/// Only the team that captures knows its pot: the host sends
/// `RelicView.capture` to it alone (Q-REL-17), so a relic with no pot gives
/// nothing here, and nothing tells another team's capture (decision 237). The
/// enemies counted are those the section sees.
/// {@endtemplate}
final class RelicPot extends Equatable {
  /// {@macro relic_pot}
  const new({
    required this.relicId,
    required this.position,
    required this.ap,
    required this.potAp,
    required this.ordersLeft,
    required this.radiusM,
    required this.ownUnitsNear,
    required this.enemiesNear,
    this.capturedAt,
  });

  /// The pot of [relic] for the section's [team], or null when the host sent
  /// none (nothing is being captured by the section's team).
  static RelicPot? of({
    required RelicView relic,
    required String? team,
    required Iterable<UnitView> units,
    required OrderPreCheck preCheck,
  }) {
    final capture = relic.capture;
    if (capture == null) return null;
    final radius = preCheck.capture.radiusM;
    bool near(UnitView unit) {
      final at = unit.position;
      return at != null && preCheck.distanceM(at, relic.position) <= radius;
    }

    final nearby = units.where(near);
    final contribution = preCheck.capture.contributionAp;
    return RelicPot(
      relicId: relic.relicId,
      position: relic.position,
      ap: capture.ap,
      potAp: capture.potAp,
      ordersLeft: contribution <= 0
          ? 0
          : math.max(0, ((capture.potAp - capture.ap) / contribution).ceil()),
      radiusM: radius,
      ownUnitsNear: nearby.where((unit) => unit.team == team).length,
      enemiesNear: nearby.where((unit) => unit.team != team).length,
      capturedAt: capture.capturedAt,
    );
  }

  /// The relic.
  final String relicId;

  /// Where it lies.
  final Position position;

  /// The AP in the pot.
  final double ap;

  /// The AP that fill it.
  final double potAp;

  /// The capture orders still needed to fill it; 0 when it is full.
  final int ordersLeft;

  /// The capture radius, in metres.
  final double radiusM;

  /// How many of the team's units the section sees within the radius.
  final int ownUnitsNear;

  /// How many enemies the section sees within the radius.
  final int enemiesNear;

  /// When the relic becomes the team's, once the pot is full.
  final Duration? capturedAt;

  /// How full the pot is, from 0 to 1.
  double get filled => potAp <= 0 ? 1 : (ap / potAp).clamp(0, 1);

  @override
  List<Object?> get props => [
    relicId,
    position,
    ap,
    potAp,
    ordersLeft,
    radiusM,
    ownUnitsNear,
    enemiesNear,
    capturedAt,
  ];
}
