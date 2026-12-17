import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/transfer_hq_dialog.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/widgets/storage_confirm_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template unit_action_bar}
/// The bar of the selected own unit's actions (M7 Issue 17), or of the team's
/// HQ when it is the selection ([unit] null; HQ-09, decision 263, its
/// manager's only): its own actions only (`ActionBar`), each one icon with
/// its name as a tooltip and as an accessibility label. An action the AP or
/// the state cannot pay for is off, greyed, and its tooltip and label say why
/// (decision 245, the host's own refusal codes). The one being aimed is
/// pressed. Every icon is a button: reachable by keyboard and by screen
/// reader.
///
/// From a unit's eyes ([aim] is given) Fire shoots along the reticle
/// (COMBAT-14); otherwise choosing an action puts the map in its aiming mode
/// (`BattleCubit.chooseAction`). Storing is `StorageCubit`'s, once confirmed
/// (`confirmStorageOrder`); handing the HQ over picks a section first
/// (`transferHq`). Holds no rule: the cubits and `battle_client` answer.
/// [wrap] lays the icons out in rows, for a phone's menu, which [onChosen]
/// closes.
/// {@endtemplate}
class UnitActionBar extends StatelessWidget {
  /// {@macro unit_action_bar}
  const new({this.unit, this.aim, this.wrap = false, this.onChosen, super.key});

  /// The selected unit, one of the section's; null for the team's HQ.
  final UnitView? unit;

  /// The direction the eyes look along, from first person; null from above.
  final Direction Function()? aim;

  /// Whether the icons wrap into rows instead of one line.
  final bool wrap;

  /// Called once an action is chosen: a menu that holds the bar closes, to
  /// leave the map free for the aim.
  final VoidCallback? onChosen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The cubit looks at the bar again as time goes: the AP recover, an
    // action may come on.
    return BlocBuilder<BattleCubit, BattleState>(
      builder: (context, state) {
        final buttons = [
          for (final slot in state.actionBar)
            _ActionButton(
              slot: slot,
              label: _label(l10n, slot, state.storePlan),
              pressed: switch (slot.action) {
                UnitAction.view => state.viewMode is FirstPersonMode,
                final action => state.aiming == action,
              },
              onPressed: () {
                _press(context, slot.action);
                onChosen?.call();
              },
            ),
        ];
        return Semantics(
          container: true,
          label: l10n.battleActionBar(switch (unit) {
            final unit? => unitLabel(
              l10n,
              context.watch<NamesCubit>().state.names,
              unit,
            ),
            null => l10n.unitTypeName('hq'),
          }),
          child: wrap
              ? Wrap(alignment: WrapAlignment.center, children: buttons)
              : Row(mainAxisSize: MainAxisSize.min, children: buttons),
        );
      },
    );
  }

  void _press(BuildContext context, UnitAction action) {
    switch (action) {
      case UnitAction.store:
        unawaited(
          confirmStorageOrder(context, order: StorageOrder.store, unit: unit!),
        );
      case UnitAction.transfer:
        unawaited(transferHq(context));
      case UnitAction.fire when aim != null:
        unawaited(context.read<BattleCubit>().fireAimed(aim!()));
      case _:
        unawaited(context.read<BattleCubit>().chooseAction(action));
    }
  }

  /// The name of the action, with, for storing, what it would do, and, when it
  /// is off, why.
  String _label(AppLocalizations l10n, ActionSlot slot, StorePlan? plan) {
    final name = switch ((slot.action, plan)) {
      (UnitAction.store, RecalledAfter(:final takes)) => l10n.storageRecallIn(
        formatWait(takes),
      ),
      (UnitAction.store, _) => l10n.storageStoreNow,
      (final action, _) => l10n.battleActionName(action.name),
    };
    return switch (slot.refusal) {
      final reason? => l10n.battleActionOff(name, l10n.battleRefusal(reason)),
      null => name,
    };
  }
}

class _ActionButton extends StatelessWidget {
  const new({
    required this.slot,
    required this.label,
    required this.pressed,
    required this.onPressed,
  });

  final ActionSlot slot;
  final String label;
  final bool pressed;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    enabled: slot.isOn,
    selected: pressed,
    excludeSemantics: true,
    onTap: slot.isOn ? onPressed : null,
    child: IconButton(
      tooltip: label,
      onPressed: slot.isOn ? onPressed : null,
      isSelected: pressed,
      icon: Icon(actionIcon(slot.action)),
      selectedIcon: Icon(actionIcon(slot.action)),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(48),
        foregroundColor: Colors.white,
        disabledForegroundColor: Colors.white30,
        backgroundColor: pressed ? const Color(0xFF4A4220) : Colors.white10,
        side: BorderSide(
          color: pressed ? const Color(0xFFF6C344) : Colors.white24,
          width: pressed ? 2 : 1,
        ),
      ),
    ),
  );
}
