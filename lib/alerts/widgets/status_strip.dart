import 'package:battle_team/alerts/bloc/alerts_bloc.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/clock/battle_time.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

/// {@template status_strip}
/// Shown all the time: of the relics in sight (RELIC-30, decision 274), how
/// many each team owns and how many are free; and the victory countdown of
/// the team that holds the relics (RELIC-16), which every section knows
/// whatever it sees (MAP-49, decision 232), counting down between the host's
/// messages by the battle time of the client. Nothing of any unit (decision
/// 237). Empty until the host's view came.
/// {@endtemplate}
class StatusStrip extends StatelessWidget {
  /// {@macro status_strip}
  const new({required this.builder, super.key});

  /// Wraps the strip's content in the screen's panel, which is not shown
  /// while the strip is empty.
  final Widget Function(Widget child) builder;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<AlertsBloc, AlertsState>(
      builder: (context, state) {
        if (state.relics.isEmpty && state.hold == null) {
          return const SizedBox.shrink();
        }
        final free = state.owned(null);
        final hold = state.hold;
        return builder(
          Wrap(
            spacing: 12,
            runSpacing: 2,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (state.relics.isNotEmpty) Text('${l10n.alertsRelics}:'),
              for (final team in state.owners)
                Text(l10n.alertsRelicsOwned(team, '${state.owned(team)}')),
              if (free > 0) Text(l10n.alertsRelicsFree('$free')),
              if (hold != null)
                BlocBuilder<BattleClockBloc, Duration?>(
                  builder: (context, time) => Text(
                    l10n.alertsCountdown(
                      hold.team,
                      formatWait(remainingOf(hold.winsAt, time)),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
