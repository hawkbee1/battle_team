import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template hq_card}
/// The card of the team's HQ while it is the selection, where a unit's card
/// shows (HQ-09, decision 263): its hit points and its AP as bars, whether
/// the player manages it, and the host's answer to its last order. Any
/// player of the team sees it; only its manager has its actions. Holds no
/// rule: it shows what the section's view says (decision 237).
/// {@endtemplate}
class HqCard extends StatelessWidget {
  /// {@macro hq_card}
  const new({required this.hq, this.titled = true, super.key});

  /// The team's HQ.
  final HqView hq;

  /// Whether it starts with the HQ's name: a phone's display names the
  /// selection itself.
  final bool titled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleCubit>().state;
    final ap = state.hqAp;
    final max = hq.ap?.max;
    final notice = state.notice;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titled)
          Text(
            l10n.unitTypeName('hq'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        Text(state.managesHq ? l10n.hqCardYouManage : l10n.hqCardOtherManages),
        UnitMeter(
          label: l10n.unitCardHp(
            hq.hp.toStringAsFixed(0),
            hq.maxHp.toStringAsFixed(0),
          ),
          value: hq.maxHp > 0 ? hq.hp / hq.maxHp : 0,
          color: const Color(0xFF9CBC7E),
        ),
        UnitMeter(
          label: l10n.unitCardAp(
            ap == null ? '–' : formatAp(double.parse(ap.toStringAsFixed(1))),
            formatAp(max ?? 0),
          ),
          value: ap == null || max == null || max <= 0 ? 0 : ap / max,
          color: const Color(0xFF82AEE8),
        ),
        if (notice != null && notice.unitId == state.ownHqId)
          Text(orderNoticeText(l10n, notice)),
      ],
    );
  }
}
