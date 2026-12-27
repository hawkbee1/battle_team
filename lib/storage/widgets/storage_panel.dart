import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/widgets/selectable_row_button.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/storage/widgets/storage_confirm_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template storage_panel}
/// The section's storage (M7 Issue 6), the body of the Storage tab of the side
/// panel: the portal, the units on the field against the section's cap
/// (UNIT-39, decision 252), the 24-hour lock with the time it has left
/// (HQ-35), the recalls on their way (HQ-32), the stored units with their
/// type, HP and AP, what deploying each costs (none for the commander,
/// decision 257) and a Deploy button each (HQ-33), which sends the order once
/// confirmed (`confirmStorageOrder`), the
/// prisoners the section holds (HQ-37) and the answer to the last deployment.
///
/// It lists the section's own units only (HQ-29) and draws nothing of what
/// the section does not see (decision 237): an enemy near the portal blocks a
/// deployment in the list only when the section sees it; one it does not see
/// is the host's refusal, shown like the pre-check's. A button is off when
/// the client's pre-check expects the host to refuse the order, and says why;
/// a deployment that only waits for AP stays on and says how long (COMBAT-06).
/// A tap on a stored unit selects it (`onSelect`); `selectedId` is the
/// selected unit, shown in bold.
/// Holds no rule: `StorageBloc` and `battle_client` answer.
/// {@endtemplate}
class StoragePanel extends StatelessWidget {
  /// {@macro storage_panel}
  const new({required this.selectedId, required this.onSelect, super.key});

  /// The selected unit's ID, or null.
  final String? selectedId;

  /// Selects the stored unit of this ID.
  final void Function(String unitId) onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<StorageBloc, StorageState>(
      builder: (context, state) {
        final names = context.watch<NamesCubit>().state.names;
        final stored = state.stored;
        final lock = state.lockRemaining;
        final blocked = state.deployChecks.values.any(
          (check) =>
              check is PreCheckRefused &&
              check.reason == PreCheckRefusal.blockedByEnemy,
        );
        final recalls = [
          for (final unit in state.sectionUnits)
            if (state.recallsLeft[unit.unitId] case final left?)
              l10n.storageRecall(
                unitLabel(l10n, names, unit),
                formatWait(left),
              ),
        ];
        final notice = state.notice;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              state.portal == null
                  ? l10n.storageNotInSight
                  : l10n.storagePortal,
            ),
            if (state.capacity case final capacity?)
              Text(l10n.storageOnField(capacity.active, capacity.activeMax)),
            if (lock != null) Text(l10n.storageLocked(formatWait(lock))),
            if (blocked)
              Text(l10n.storageBlocked(formatAp(state.blockRadiusM))),
            if (recalls.isNotEmpty) ...[
              Semantics(header: true, child: Text(l10n.storageRecalls)),
              for (final line in recalls) Text(line),
            ],
            if (stored.isEmpty) Text(l10n.storageEmpty),
            for (final unit in stored)
              _StoredRow(
                unit: unit,
                label: unitLabel(l10n, names, unit),
                ap: state.ap[unit.unitId],
                cost: state.deployCosts[unit.unitId],
                check: state.deployChecks[unit.unitId] ?? _notYet,
                selected: unit.unitId == selectedId,
                onSelect: () => onSelect(unit.unitId),
                onDeploy: () => confirmStorageOrder(
                  context,
                  order: StorageOrder.deploy,
                  unit: unit,
                ),
              ),
            if (state.prisoners.isNotEmpty) ...[
              Semantics(
                header: true,
                child: Text(l10n.storagePrisoners('${state.prisoners.length}')),
              ),
              for (final prisoner in state.prisoners) Text(prisoner.unitType),
            ],
            if (notice != null && notice.order == 'deploy')
              Semantics(
                liveRegion: true,
                child: Text(switch (notice.refusal) {
                  null => l10n.battleOrderAccepted(
                    l10n.battleOrderName(notice.order),
                  ),
                  final reason => l10n.battleOrderRefused(
                    l10n.battleOrderName(notice.order),
                    l10n.battleRefusal(reason),
                  ),
                }),
              ),
          ],
        );
      },
    );
  }
}

/// A stored unit the cubit has not looked at yet: not deployable.
const _notYet = PreCheckRefused(PreCheckRefusal.notStored);

class _StoredRow extends StatelessWidget {
  const new({
    required this.unit,
    required this.label,
    required this.ap,
    required this.cost,
    required this.check,
    required this.selected,
    required this.onSelect,
    required this.onDeploy,
  });

  final UnitView unit;
  final String label;
  final double? ap;
  final double? cost;
  final PreChecked check;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onDeploy;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final hint = switch (check) {
      PreCheckRefused(:final reason) => l10n.battleRefusal(reason.code),
      PreCheckPassed() => null,
    };
    final enabled = check is PreCheckPassed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SelectableRowButton(
                selected: selected,
                onPressed: onSelect,
                label: l10n.storageUnit(
                  label,
                  unit.hp.toStringAsFixed(0),
                  unit.maxHp.toStringAsFixed(0),
                  ap?.toStringAsFixed(1) ?? '–',
                ),
              ),
            ),
            Semantics(
              label: l10n.storageDeployUnit(label),
              button: true,
              enabled: enabled,
              excludeSemantics: true,
              onTap: enabled ? onDeploy : null,
              child: TextButton(
                onPressed: enabled ? onDeploy : null,
                child: Text(l10n.storageDeploy),
              ),
            ),
          ],
        ),
        ?switch (cost) {
          null => null,
          0 => Text(
            l10n.storageDeployFree,
            style: const TextStyle(fontSize: 12),
          ),
          final ap => Text(
            l10n.storageDeployCost(formatAp(ap)),
            style: const TextStyle(fontSize: 12),
          ),
        },
        ?switch (hint) {
          final text? => Text(text, style: const TextStyle(fontSize: 12)),
          null => null,
        },
      ],
    );
  }
}
