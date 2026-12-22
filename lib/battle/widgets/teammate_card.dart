import 'package:battle_protocol/battle_protocol.dart' show UnitView;
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/share/widgets/share_dialog.dart';
import 'package:battle_team/unit_stats/view/unit_name_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template teammate_card}
/// A teammate's unit the player selected by a long press (decision 270): its
/// name, pressed for its type's stats (M7 Issue 33), its section and its
/// level, and no order. When it is a commander within reach of the
/// player's own, a Share button opens the share menu. Holds no rule: the
/// battle cubit says whether he is within reach.
/// {@endtemplate}
class TeammateCard extends StatelessWidget {
  /// {@macro teammate_card}
  const new({required this.unit, this.titled = true, super.key});

  /// The teammate's unit.
  final UnitView unit;

  /// Whether it starts with the unit's name: a phone's display names the
  /// selection itself.
  final bool titled;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleCubit>().state;
    final names = context.watch<NamesCubit>().state.names;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (titled)
          UnitNameButton(
            unit: unit,
            name: unitName(l10n, names, unit),
            label: unitLabel(l10n, names, unit),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        if (unit.sectionId case final section?)
          Text(l10n.teammateSection(names.sectionName(section))),
        if (unit.level case final level?) Text(l10n.activeUnitLevel(level)),
        if (state.shareWith == unit.unitId)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: FilledButton.icon(
              icon: const Icon(Icons.handshake_outlined),
              label: Text(l10n.shareOpen),
              onPressed: () => showShareDialog(context, unit.unitId),
            ),
          ),
      ],
    );
  }
}
