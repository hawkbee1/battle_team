import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/battle/widgets/pending_order.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template phone_order_status}
/// What a phone shows of the orders next to the action button, only while
/// there is something: the move or the order to confirm (`PendingOrder`), and
/// the host's answer to the last order of the selection, a unit or the
/// team's HQ (or, with nothing selected, to the last order). Nothing
/// otherwise. [panel] puts a child in the view's panel look.
/// {@endtemplate}
class PhoneOrderStatus extends StatelessWidget {
  /// {@macro phone_order_status}
  const new({required this.panel, super.key});

  /// Wraps a child in the view's panel look.
  final Widget Function(Widget child) panel;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BattleBloc>().state;
    final selected = state.selected?.unitId;
    final notice = state.notice;
    final answered =
        notice != null && (selected == null || notice.unitId == selected);
    if (!answered && !state.hasPendingOrder) return const SizedBox.shrink();
    return panel(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (selected != null && state.hasPendingOrder)
            PendingOrder(id: selected),
          if (answered)
            Semantics(
              liveRegion: true,
              child: Text(orderNoticeText(context.l10n, notice)),
            ),
        ],
      ),
    );
  }
}
