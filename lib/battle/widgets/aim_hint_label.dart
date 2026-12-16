import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template aim_hint_label}
/// The cost under the pointer while an action is aimed (M7 Issue 17): the type
/// of the unit it is over, how far it is, what the action would cost, or why
/// the client expects the host to refuse it. It follows the pointer on a
/// desktop or a browser and takes no tap; a phone has no pointer, and its
/// preview comes with the tap. Display only: the host decides (decision 3).
/// {@endtemplate}
class AimHintLabel extends StatelessWidget {
  /// {@macro aim_hint_label}
  const new({required this.hint, super.key});

  /// What the action would cost where the pointer is.
  final AimHint hint;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final target = context.select<BattleCubit, UnitView?>(
      (cubit) => cubit.state.units[hint.targetId],
    );
    final names = context.watch<NamesCubit>().state.names;
    final distance = hint.distanceM;
    final cost = hint.costAp;
    final type = hint.targetType;
    final refusal = hint.refusal;
    final text = [
      if (target != null)
        unitLabel(l10n, names, target)
      else if (type != null)
        l10n.unitTypeName(type),
      if (distance != null)
        l10n.orderPreviewDistance(distance.round().toString()),
      if (cost != null)
        l10n.placeMenuCost(formatAp(double.parse(cost.toStringAsFixed(1)))),
      if (refusal != null) l10n.battleRefusal(refusal),
    ].join(' · ');
    return DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xE61E2228),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: refusal == null
              ? const Color(0xFFF6C344)
              : const Color(0xFFE0715E),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Text(
          text,
          style: const TextStyle(color: Colors.white, fontSize: 12),
        ),
      ),
    );
  }
}
