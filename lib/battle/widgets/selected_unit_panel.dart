import 'dart:async';

import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/move_panel.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/widgets/unit_card.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template selected_unit_panel}
/// The selected own unit, as the approved mockups of M7 Issue 17 draw it: a
/// short card (HP, AP, weapon, the orders that wait for the weapon), the bar of
/// its own actions as icons, and, above them, the preview to confirm of the
/// move or the order the player prepared. On a phone one sheet holds them all
/// and scrolls inside the height it is given, with a reminder of the long
/// press. With no unit selected it holds only the host's answer to the last
/// order that was not a unit's (the HQ's move).
///
/// [panel] puts a child in the view's panel look; [aim] is the direction the
/// eyes look along, from first person. Holds no rule: the cubits and
/// `battle_client` answer (decision 3), and only the section's own unit and its
/// view show (decision 237).
/// {@endtemplate}
class SelectedUnitPanel extends StatelessWidget {
  /// {@macro selected_unit_panel}
  const new({
    required this.compact,
    required this.aim,
    required this.panel,
    super.key,
  });

  /// Whether it is a phone's sheet.
  final bool compact;

  /// The direction the eyes look along, from first person; null from above.
  final Direction Function()? aim;

  /// Wraps a child in the view's panel look.
  final Widget Function(Widget child) panel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleCubit>().state;
    final unit = state.selected;
    final notice = state.notice;
    if (unit == null) {
      // The answer to an order that was not a unit's: the HQ's move.
      return notice == null
          ? const SizedBox.shrink()
          : panel(
              Text(switch (notice.refusal) {
                null => l10n.battleOrderAccepted(
                  l10n.battleOrderName(notice.order),
                ),
                final reason => l10n.battleOrderRefused(
                  l10n.battleOrderName(notice.order),
                  l10n.battleRefusal(reason),
                ),
              }),
            );
    }
    final move = switch (state.pendingMove) {
      final pending? when pending.unitId == unit.unitId => pending,
      _ => null,
    };
    final arrival = switch (state.arrivalNote) {
      final note? when note.unitId == unit.unitId => note,
      _ => null,
    };
    final preview = Column(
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
    final showsPreview =
        move != null ||
        arrival != null ||
        state.pendingAction?.unitId == unit.unitId;
    final card = UnitCard(unit: unit);
    final bar = UnitActionBar(unit: unit, aim: aim, wrap: compact);
    if (compact) {
      return panel(
        SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              card,
              const SizedBox(height: 8),
              bar,
              if (showsPreview) preview,
              Text(
                l10n.battlePhoneHint,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showsPreview)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: panel(preview),
            ),
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 300),
              child: panel(card),
            ),
            const SizedBox(width: 8),
            panel(bar),
          ],
        ),
      ],
    );
  }
}
