import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/battle/widgets/weapon_panel.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/storage/widgets/every_second.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template unit_card}
/// The short card of the selected own unit (M7 Issue 17): its type, its hit
/// points and its AP as bars, its weapon with its rounds (`WeaponPanel`), the
/// orders of it that wait for its weapon and until when (`UnitPrivate.waiting`,
/// Q-CBT-41: no order waits for AP, decision 245), and the host's answer to its
/// last order. Holds no rule: it shows what the section's view and the host
/// say, and only of the section's own unit (decision 237).
/// {@endtemplate}
class UnitCard extends StatelessWidget {
  /// {@macro unit_card}
  const new({required this.unit, super.key});

  /// The selected unit, one of the section's.
  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final cubit = context.watch<BattleCubit>();
    final state = cubit.state;
    final ap = cubit.apNow(unit);
    final max = unit.private?.ap.max;
    final notice = state.notice;
    final answers = [
      // The answer to an order of the selected unit, not to another unit's.
      if (notice != null && notice.unitId == unit.unitId)
        switch (notice.refusal) {
          null => l10n.battleOrderAccepted(l10n.battleOrderName(notice.order)),
          final reason => l10n.battleOrderRefused(
            l10n.battleOrderName(notice.order),
            l10n.battleRefusal(reason),
          ),
        },
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.unitTypeName(unit.unitType),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        _Meter(
          label: l10n.unitCardHp(
            unit.hp.toStringAsFixed(0),
            unit.maxHp.toStringAsFixed(0),
          ),
          value: unit.maxHp > 0 ? unit.hp / unit.maxHp : 0,
          color: const Color(0xFF9CBC7E),
        ),
        _Meter(
          label: l10n.unitCardAp(
            ap == null ? '–' : formatAp(double.parse(ap.toStringAsFixed(1))),
            formatAp(max ?? 0),
          ),
          value: ap == null || max == null || max <= 0 ? 0 : ap / max,
          color: const Color(0xFF82AEE8),
        ),
        WeaponPanel(unit: unit),
        _Waiting(unit: unit),
        for (final line in answers) Text(line),
      ],
    );
  }
}

/// A label and a bar filled to [value], from 0 to 1.
class _Meter extends StatelessWidget {
  const new({required this.label, required this.value, required this.color});

  final String label;
  final double value;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label),
        LinearProgressIndicator(
          value: value.clamp(0, 1),
          color: color,
          backgroundColor: Colors.white12,
          minHeight: 6,
          borderRadius: BorderRadius.circular(3),
        ),
      ],
    ),
  );
}

/// The orders of the unit that wait for its weapon, each with when it runs.
class _Waiting extends StatelessWidget {
  const new({required this.unit});

  final UnitView unit;

  @override
  Widget build(BuildContext context) {
    final waiting = unit.private?.waiting ?? const <WaitingOrder>[];
    if (waiting.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n;
    final cubit = context.read<BattleCubit>();
    final state = cubit.state;
    return EverySecond(
      builder: (context) => Padding(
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
                  Expanded(child: Text(_name(l10n, order.order, state))),
                  Text(
                    l10n.unitCardWaitingIn(
                      formatWait(remainingOf(order.until, cubit.battleTime)),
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

  /// The waiting order: what it does, and to which type when the section
  /// sees the target.
  static String _name(
    AppLocalizations l10n,
    UnitOrder order,
    BattleState state,
  ) => switch (order) {
    Fire(:final targetId) => switch (state.units[targetId]) {
      final target? => l10n.orderPreviewTitle(
        'fire',
        l10n.unitTypeName(target.unitType),
      ),
      null => l10n.battleActionName('fire'),
    },
    FireAtPosition() => l10n.battleActionName('pound'),
    _ => l10n.battleOrderName('other'),
  };
}
