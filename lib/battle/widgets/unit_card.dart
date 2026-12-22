import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/order_notice_text.dart';
import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/battle/widgets/weapon_panel.dart';
import 'package:battle_team/clock/cubit/battle_clock_cubit.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/unit_stats/view/unit_name_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template unit_card}
/// The short card of the selected own unit (M7 Issue 17): its name, which
/// the player renames there (decision 260) and presses for its stats (M7
/// Issue 33, `UnitNameButton`), its type, its hit
/// points and its AP as bars, its sight with its camouflage beside it
/// (MAP-51, decision 267), its weapon with its rounds (`WeaponPanel`), the
/// orders of it that wait for its weapon and until when (`UnitPrivate.waiting`,
/// Q-CBT-41: no order waits for AP, decision 245), and the host's answer to its
/// last order. Holds no rule: it shows what the section's view and the host
/// say, and only of the section's own unit (decision 237).
/// {@endtemplate}
class UnitCard extends StatelessWidget {
  /// {@macro unit_card}
  const new({required this.unit, required this.sectionId, super.key});

  /// The selected unit, one of the section's.
  final UnitView unit;

  /// The section it belongs to, which names it.
  final String sectionId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleCubit>().state;
    final name = context.watch<NamesCubit>().state.names.unitName(
      sectionId,
      unit.unitId,
    );
    final ap = state.ap[unit.unitId];
    final max = unit.private?.ap.max;
    final notice = state.notice;
    final answers = [
      // The answer to an order of the selected unit, not to another unit's.
      if (notice != null && notice.unitId == unit.unitId)
        orderNoticeText(l10n, notice),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: UnitNameButton(
                unit: unit,
                name: name,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            RenameButton(
              sectionId: sectionId,
              unitId: unit.unitId,
              current: name,
            ),
          ],
        ),
        Text(l10n.unitTypeName(unit.unitType)),
        if (unit.level case final level?) Text(l10n.activeUnitLevel(level)),
        UnitMeter(
          label: l10n.unitCardHp(
            unit.hp.toStringAsFixed(0),
            unit.maxHp.toStringAsFixed(0),
          ),
          value: unit.maxHp > 0 ? unit.hp / unit.maxHp : 0,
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
        if (unit.private case final private?)
          _Sight(sightM: private.sightRangeM, camouflageM: state.camouflage),
        WeaponPanel(unit: unit),
        _Waiting(unit: unit),
        for (final line in answers) Text(line),
      ],
    );
  }
}

/// The unit's sight and, when it has some, its camouflage, in metres: one
/// line, read whole by a screen reader.
class _Sight extends StatelessWidget {
  const new({required this.sightM, required this.camouflageM});

  final double sightM;

  final double? camouflageM;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sight = _metres(sightM);
    final camouflage = switch (camouflageM) {
      final metres? when metres > 0 => _metres(metres),
      _ => null,
    };
    return Semantics(
      label: camouflage == null
          ? l10n.unitCardSightLabel(sight)
          : l10n.unitCardSightCamouflageLabel(sight, camouflage),
      excludeSemantics: true,
      child: Text(
        camouflage == null
            ? l10n.unitCardSight(sight)
            : l10n.unitCardSightCamouflage(sight, camouflage),
      ),
    );
  }
}

/// [metres] with one decimal, or none when whole.
String _metres(double metres) =>
    metres.toStringAsFixed(metres % 1 == 0 ? 0 : 1);

/// The orders of the unit that wait for its weapon, each with when it runs.
class _Waiting extends StatelessWidget {
  const new({required this.unit});

  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final waiting = unit.private?.waiting ?? const <WaitingOrder>[];
    if (waiting.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final state = context.read<BattleCubit>().state;
    final names = context.watch<NamesCubit>().state.names;
    return BlocBuilder<BattleClockCubit, Duration?>(
      builder: (context, time) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.unitCardWaiting,
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
            for (final order in waiting)
              Row(
                children: [
                  Expanded(child: Text(_name(l10n, order.order, state, names))),
                  Text(
                    l10n.unitCardWaitingIn(
                      formatWait(remainingOf(order.until, time)),
                    ),
                    style: const TextStyle(color: Color(0xFFF0965A)),
                  ),
                ],
              ),
            Text(
              l10n.unitCardWaitingNote,
              style: const TextStyle(fontSize: 12, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  /// The waiting order: what it does, and to which unit, by its name and
  /// type, when the section sees the target.
  static String _name(
    AppLocalizations l10n,
    UnitOrder order,
    BattleState state,
    BattleNames names,
  ) => switch (order) {
    Fire(:final targetId) => switch (state.units[targetId]) {
      final target? => l10n.orderPreviewTitle(
        'fire',
        unitLabel(l10n, names, target),
      ),
      null => l10n.battleActionName('fire'),
    },
    FireAtPosition() => l10n.battleActionName('pound'),
    _ => l10n.battleOrderName('other'),
  };
}
