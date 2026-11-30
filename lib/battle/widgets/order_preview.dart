import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/relic_pots.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template order_preview}
/// The preview of an order other than a move that the player prepared and has
/// not confirmed (M7 Issue 17): what it is, how far, what it costs against the
/// unit's AP and, for a pound, the radius it hits; for a capture or a push,
/// how full the pot is. Or why the client expects the host to refuse it, and
/// then there is nothing to confirm. Confirm sends it, Cancel (or Escape, the
/// back button) drops it: a tap on the ground never sends anything (decision
/// 3: the host decides, and its answer wins).
///
/// It shows only what the section sees (decision 237): the target is a unit or
/// a relic of its view.
/// {@endtemplate}
class OrderPreview extends StatelessWidget {
  /// {@macro order_preview}
  const new({required this.unit, super.key});

  /// The selected unit, one of the section's.
  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<BattleCubit>();
    return BlocBuilder<BattleCubit, BattleState>(
      builder: (context, state) {
        final pending = state.pendingAction;
        if (pending == null || pending.unitId != unit.unitId) {
          return const SizedBox.shrink();
        }
        final l10n = context.l10n;
        final ap = cubit.apNow(unit);
        final relic = state.relics
            .where((relic) => relic.relicId == pending.targetId)
            .firstOrNull;
        final pot = relic == null
            ? null
            : RelicPot.of(
                relic: relic,
                team: state.team,
                units: state.units.values,
                preCheck: cubit.preCheck,
              );
        final target = switch (pending.action) {
          UnitAction.capture || UnitAction.push => pending.targetId ?? '',
          _ => switch (state.units[pending.targetId]) {
            final other? => l10n.unitTypeName(other.unitType),
            null => '',
          },
        };
        final impact = pending.impactRadiusM;
        final refusal = pending.refusal;
        return Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.orderPreviewTitle(pending.action.name, target),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                if (pending.distanceM case final distance?)
                  Text(l10n.orderPreviewDistance(distance.round().toString())),
                if (pending.costAp case final cost?)
                  Text(
                    l10n.orderPreviewCost(
                      formatAp(double.parse(cost.toStringAsFixed(1))),
                      ap == null
                          ? '–'
                          : formatAp(double.parse(ap.toStringAsFixed(1))),
                    ),
                  ),
                if (impact != null)
                  Text(l10n.orderPreviewImpact(impact.toStringAsFixed(0))),
                if (pot != null)
                  RelicPotLines(pot: pot, time: cubit.battleTime, near: true),
                if (refusal != null) Text(l10n.battleRefusal(refusal)),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    FilledButton(
                      onPressed: pending.isAllowed ? cubit.confirm : null,
                      child: Text(l10n.orderPreviewConfirm),
                    ),
                    TextButton(
                      onPressed: cubit.escape,
                      child: Text(l10n.orderPreviewCancel),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// {@template aim_banner}
/// The banner of the aiming mode (M7 Issue 17): which action the unit is
/// aiming and what to choose, with the key that gives up. It is a live region,
/// so a screen reader says it when the mode starts.
/// {@endtemplate}
class AimBanner extends StatelessWidget {
  /// {@macro aim_banner}
  const new({required this.cancelKey, super.key});

  /// The name of the key that gives up the aiming.
  final String cancelKey;

  @override
  Widget build(BuildContext context) => BlocBuilder<BattleCubit, BattleState>(
    buildWhen: (before, after) =>
        before.aiming != after.aiming || before.selectedId != after.selectedId,
    builder: (context, state) {
      final action = state.aiming;
      final unit = state.selected;
      if (action == null || unit == null) return const SizedBox.shrink();
      final l10n = context.l10n;
      return Semantics(
        liveRegion: true,
        container: true,
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          children: [
            Text(
              l10n.battleAim(
                switch (action.aim) {
                  ActionAim.place => 'place',
                  ActionAim.unit => 'unit',
                  ActionAim.relic => 'relic',
                  _ => 'other',
                },
                l10n.battleActionName(action.name),
                l10n.unitTypeName(unit.unitType),
              ),
            ),
            Text(
              l10n.battleAimCancel(cancelKey),
              style: const TextStyle(color: Colors.white70),
            ),
          ],
        ),
      );
    },
  );
}
