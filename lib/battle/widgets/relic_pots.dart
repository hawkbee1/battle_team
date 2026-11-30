import 'package:battle_protocol/battle_protocol.dart' show Position;
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/storage/widgets/every_second.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' show Vector3;

/// {@template relic_pot_lines}
/// The lines that say how full a relic's capture pot is: the AP in it, the
/// orders that fill it and, once it is full, when the relic becomes the team's
/// (M7 Issue 17, RELIC-05, RELIC-08). With [near], also the units of the team
/// and the enemies the section sees within the capture radius, which decide
/// whether the capture holds (decision 237: only enemies it sees).
/// {@endtemplate}
class RelicPotLines extends StatelessWidget {
  /// {@macro relic_pot_lines}
  const new({
    required this.pot,
    required this.time,
    this.near = false,
    super.key,
  });

  /// The pot of the section's team.
  final RelicPot pot;

  /// The battle time now, as the client shows it.
  final Duration? time;

  /// Whether the units and enemies near the relic show too.
  final bool near;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final radius = pot.radiusM.toStringAsFixed(0);
    final ends = pot.capturedAt;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.relicPot(formatAp(pot.ap), formatAp(pot.potAp))),
        LinearProgressIndicator(
          value: pot.filled,
          color: const Color(0xFF82AEE8),
          backgroundColor: Colors.white12,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
        Text(l10n.relicPotOrders(pot.ordersLeft)),
        if (ends != null)
          EverySecond(
            builder: (context) => Text(
              l10n.relicPotEnds(formatWait(remainingOf(ends, time)), radius),
              style: const TextStyle(color: Color(0xFF9CBC7E)),
            ),
          ),
        if (near) ...[
          Text(l10n.relicPotUnits(radius, pot.ownUnitsNear)),
          Text(l10n.relicPotEnemies(radius, pot.enemiesNear)),
        ],
      ],
    );
  }
}

/// {@template relic_pot_labels}
/// The capture pots of the section's team over the map (M7 Issue 17): beside
/// each relic with a pot, a ring filled as the pot is, with its AP, drawn at
/// the relic's place seen through [view]. Only the pots the host sent, which
/// are the team's own (Q-REL-17): a relic with no pot shows nothing, whoever
/// else may be capturing it.
/// {@endtemplate}
class RelicPotLabels extends StatelessWidget {
  /// {@macro relic_pot_labels}
  const new({
    required this.pots,
    required this.view,
    required this.anchor,
    super.key,
  });

  /// The pots to show.
  final List<RelicPot> pots;

  /// The camera the map is seen through.
  final ViewProjection view;

  /// Where in the world a place of the battle stands, on the ground.
  final Vector3 Function(Position at) anchor;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Stack(
      children: [
        for (final pot in pots)
          if (view.project(anchor(pot.position)) case final at?)
            Positioned(
              left: at.dx - 24,
              top: at.dy - 64,
              width: 48,
              height: 48,
              child: Semantics(
                container: true,
                label: l10n.relicPotLabel(pot.relicId),
                value: l10n.relicPot(formatAp(pot.ap), formatAp(pot.potAp)),
                child: ExcludeSemantics(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.square(
                        dimension: 48,
                        child: CircularProgressIndicator(
                          value: pot.filled,
                          strokeWidth: 6,
                          color: const Color(0xFF82AEE8),
                          backgroundColor: const Color(0xFF3A2A1C),
                        ),
                      ),
                      Text(
                        formatAp(pot.ap),
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
    );
  }
}
