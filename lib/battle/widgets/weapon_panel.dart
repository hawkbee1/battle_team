import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template weapon_panel}
/// The weapon of the selected own unit [unit], in its card: its name, its
/// rounds, whether it is busy reloading or swapping, and one Swap button for
/// each spare weapon the unit may take (COMBAT-26, COMBAT-28). Firing and
/// reloading are actions of the bar (M7 Issue 17, `UnitActionBar`).
///
/// A Swap button is off when the client's pre-check expects the host to
/// refuse the order (the state's swaps: display only, the host decides)
/// and the line below says why in the section's language. Holds no rule: the
/// cubit and `battle_client` answer.
/// {@endtemplate}
class WeaponPanel extends StatelessWidget {
  /// {@macro weapon_panel}
  const new({required this.unit, super.key});

  /// The selected unit, one of the section's.
  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final weapon = unit.weapon;
    final private = unit.private!;
    final time = context.watch<BattleClockBloc>().state;
    final busyUntil = private.busyUntil;
    final busy = time != null && busyUntil != null && busyUntil > time
        ? busyUntil - time
        : null;
    final swaps = state.swaps;
    final swapHint = switch (swaps.values.firstOrNull) {
      PreCheckRefused(:final reason) => l10n.battleRefusal(reason.code),
      PreCheckPassed() || null => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            [
              if (weapon == null) ...[
                l10n.battleNoWeapon,
              ] else ...[
                l10n.battleWeapon(weapon),
                l10n.battleRounds(
                  '${private.rounds}',
                  '${state.magazine ?? '?'}',
                ),
              ],
              if (busy != null)
                l10n.battleWeaponBusy(busy.inSeconds.toString()),
            ].join(' · '),
          ),
        ),
        if (swaps.isNotEmpty)
          Wrap(
            children: [
              for (final MapEntry(key: spare, value: check) in swaps.entries)
                TextButton(
                  onPressed: check is PreCheckPassed
                      ? () => context.read<BattleBloc>().add(
                          BattleWeaponSwapped(spare),
                        )
                      : null,
                  child: Text(l10n.battleSwapTo(l10n.battleWeapon(spare))),
                ),
            ],
          ),
        if (swapHint != null) Text(swapHint),
      ],
    );
  }
}

/// {@template aim_reticle}
/// The cross in the middle of the screen from first person: where
/// `FireAimed` goes (COMBAT-14). The shot's spread is the host's (decision
/// 183), so the reticle shows the aim and promises no hit.
/// {@endtemplate}
class AimReticle extends StatelessWidget {
  /// {@macro aim_reticle}
  const new({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: Center(
      child: SizedBox.square(
        dimension: 28,
        child: Stack(
          children: [
            Center(child: _Bar(width: 28, height: 2)),
            Center(child: _Bar(width: 2, height: 28)),
          ],
        ),
      ),
    ),
  );
}

class _Bar extends StatelessWidget {
  const new({required this.width, required this.height});

  final double width;
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: const DecoratedBox(
      decoration: BoxDecoration(color: Color(0xCCFFFFFF)),
    ),
  );
}
