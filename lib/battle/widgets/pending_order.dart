import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/widgets/move_panel.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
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
  const new({required this.id, super.key});

  /// The selection: one of the section's units, or the team's HQ.
  final String id;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BattleBloc>().state;
    final move = switch (state.pendingMove) {
      final pending? when pending.unitId == id => pending,
      _ => null,
    };
    final arrival = switch (state.arrivalNote) {
      final note? when note.unitId == id => note,
      _ => null,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        BlocBuilder<BattleClockBloc, Duration?>(
          builder: (context, time) => MovePanel(
            pending: move,
            note: arrival,
            ap: state.apOf(id),
            time: time,
            onConfirm: () =>
                context.read<BattleBloc>().add(const BattleMoveConfirmed()),
            onCancel: () =>
                context.read<BattleBloc>().add(const BattleMoveCancelled()),
          ),
        ),
        OrderPreview(id: id),
      ],
    );
  }
}
