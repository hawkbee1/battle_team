import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/hq_card.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/battle/widgets/pending_order.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/widgets/unit_card.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template selected_unit_panel}
/// The selected own unit on a wide screen, as the approved mockups of M7
/// Issue 17 draw it: a short card (HP, AP, weapon, the orders that wait for
/// the weapon), the bar of its own actions as icons, and, above them, the
/// preview to confirm of the move or the order the player prepared. (A phone
/// shows them apart: `ActiveUnitDisplay`, the action menu, `PendingOrder`.)
/// The team's HQ, selected like a unit (HQ-09, decision 263), shows the
/// same way: its card (`HqCard`), and, for its manager, its bar and its
/// preview. With nothing selected it holds only the host's answer to the
/// last order.
///
/// [panel] puts a child in the view's panel look; [aim] is the direction the
/// eyes look along, from first person. Holds no rule: the cubits and
/// `battle_client` answer (decision 3), and only the section's own unit and its
/// view show (decision 237).
/// {@endtemplate}
class SelectedUnitPanel extends StatelessWidget {
  /// {@macro selected_unit_panel}
  const new({required this.aim, required this.panel, super.key});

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
      return notice == null
          ? const SizedBox.shrink()
          : panel(Text(orderNoticeText(l10n, notice)));
    }
    final preview = PendingOrder(id: unit.unitId);
    final showsPreview = state.hasPendingOrder;
    // A unit its team owns (the HQ) has a card of its own (decision 265).
    final card = switch (unit.sectionId) {
      // A teammate's unit is seen, never ordered (decision 270).
      _ when state.isTeammate(unit) => TeammateCard(unit: unit),
      final section? => UnitCard(unit: unit, sectionId: section),
      null => HqCard(unit: unit),
    };
    final bar = UnitActionBar(unit: unit, aim: aim);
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
            // The bar is for a unit the player orders: the HQ's is its
            // manager's only (HQ-09).
            if (state.orders(unit)) panel(bar),
          ],
        ),
      ],
    );
  }
}
