import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/bar_icon_button.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/battle/widgets/pending_order.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/widgets/unit_card.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/widgets/deploy_icon_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template selected_unit_panel}
/// The selected own unit on a wide screen, as the approved mockups of M7
/// Issue 17 draw it: a short card (HP, AP, weapon, the orders that wait for
/// the weapon), the bar of its own actions as icons, and, above them, the
/// preview to confirm of the move or the order the player prepared. (A phone
/// shows them apart: `ActiveUnitDisplay`, the action menu, `PendingOrder`.)
/// The team's HQ, selected like a unit (HQ-09, decision 263), shows the
/// same way: its card (`UnitCard`), and, for its manager, its bar and its
/// preview. Before the bar, an icon centres the view on the unit while it is
/// on the field and seen from above (`onCentre`), and a stored unit of the
/// section has the icon that deploys it (`DeployIconButton`) instead of a
/// bar. A unit that can act also has the icon that lists what is around it
/// (`onSurroundings`). With nothing selected it holds only the host's answer
/// to the last order.
///
/// [panel] puts a child in the view's panel look; [aim] is the direction the
/// eyes look along, from first person. Holds no rule: the cubits and
/// `battle_client` answer (decision 3), and only the section's own unit and its
/// view show (decision 237).
/// {@endtemplate}
class SelectedUnitPanel extends StatelessWidget {
  /// {@macro selected_unit_panel}
  const new({
    required this.aim,
    required this.panel,
    this.onCentre,
    this.onSurroundings,
    super.key,
  });

  /// The direction the eyes look along, from first person; null from above.
  final Direction Function()? aim;

  /// Wraps a child in the view's panel look.
  final Widget Function(Widget child) panel;

  /// Looks at a place from above; no centre icon when this is null.
  final void Function(Position at)? onCentre;

  /// Lists what is around the unit; no icon for it when this is null.
  final VoidCallback? onSurroundings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final unit = state.selected;
    final notice = state.notice;
    if (unit == null) {
      return notice == null
          ? const SizedBox.shrink()
          : panel(Text(orderNoticeText(l10n, notice)));
    }
    final preview = PendingOrder(id: unit.unitId);
    final showsPreview = state.hasPendingOrder;
    // A teammate's unit is seen, never ordered (decision 270); the others
    // have the card of the units the player orders, the HQ's included
    // (decision 265).
    final card = state.isTeammate(unit)
        ? TeammateCard(unit: unit)
        : UnitCard(unit: unit);
    final orders = state.orders(unit);
    final centreAt = _centreAt(state, unit);
    final label = unitLabel(
      l10n,
      context.watch<NamesCubit>().state.names,
      unit,
    );
    final icons = [
      if (centreAt != null)
        BarIconButton(
          icon: centreIcon,
          label: l10n.unitsCentreOn(label),
          onPressed: () => onCentre!(centreAt),
        ),
      if (onSurroundings case final open? when state.canAct(unit))
        BarIconButton(
          icon: surroundingsIcon,
          label: l10n.surroundingsTitle(label),
          onPressed: open,
        ),
      if (orders && unit.private?.place == UnitPlace.stored)
        DeployIconButton(unit: unit),
      // The bar is for a unit the player orders: the HQ's is its manager's
      // only (HQ-09).
      if (orders && state.actionBar.isNotEmpty)
        UnitActionBar(unit: unit, aim: aim),
    ];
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
            if (icons.isNotEmpty) ...[
              const SizedBox(width: 8),
              panel(Row(mainAxisSize: MainAxisSize.min, children: icons)),
            ],
          ],
        ),
      ],
    );
  }

  /// Where the centre icon looks: the unit's position while it is on the
  /// field, null when it has none, when the battle is seen from its eyes
  /// (the overview would move out of sight) or when there is nothing to call.
  Position? _centreAt(BattleState state, UnitView unit) {
    if (onCentre == null || state.seenFrom?.unitId == unit.unitId) return null;
    final place = unit.private?.place;
    return place == null || place == UnitPlace.deployed ? unit.position : null;
  }
}
