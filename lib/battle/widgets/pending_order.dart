import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/move_panel.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template pending_order}
/// What the selected own unit's player has to confirm or read about its
/// order (M7 Issue 17): the move prepared and its arrival note (`MovePanel`)
/// and the order prepared (`OrderPreview`). Empty while there is nothing of
/// the unit's to confirm: [BattleState.hasPendingOrder] says so, for the one
/// who places it. Holds no rule: the cubits answer.
/// {@endtemplate}
class PendingOrder extends StatelessWidget {
  /// {@macro pending_order}
  const new({required this.unit, super.key});

  /// The selected unit, one of the section's.
  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BattleCubit>().state;
    final move = switch (state.pendingMove) {
      final pending? when pending.unitId == unit.unitId => pending,
      _ => null,
    };
    final arrival = switch (state.arrivalNote) {
      final note? when note.unitId == unit.unitId => note,
      _ => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BlocBuilder<BattleClockCubit, Duration?>(
          builder: (context, time) => MovePanel(
            pending: move,
            note: arrival,
            ap: state.ap[unit.unitId],
            time: time,
            onConfirm: () =>
                unawaited(context.read<BattleCubit>().confirmMove()),
            onCancel: () => context.read<BattleCubit>().cancelMove(),
          ),
        ),
        OrderPreview(unit: unit),
      ],
    );
  }
}
