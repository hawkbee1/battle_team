import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The storage orders the player confirms before they are sent.
enum StorageOrder {
  /// Store the unit at once next to its portal, or recall it from afar
  /// (HQ-31, HQ-32): which one, the pre-check says.
  store,

  /// Bring a stored unit out next to its portal (HQ-33).
  deploy,
}

/// Asks the player to confirm [order] for [unit] (designer, 2026-12-16), and
/// sends it through the `StorageBloc` above [context] only once confirmed.
/// Cancel, a tap outside or the back button send nothing.
Future<void> confirmStorageOrder(
  BuildContext context, {
  required StorageOrder order,
  required UnitView unit,
}) async {
  final storage = context.read<StorageBloc>();
  final label = unitLabel(
    context.l10n,
    context.read<NamesCubit>().state.names,
    unit,
  );
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => BlocProvider.value(
      value: storage,
      child: StorageConfirmDialog(order: order, unit: unit, label: label),
    ),
  );
  if (confirmed != true || storage.isClosed) return;
  storage.add(switch (order) {
    StorageOrder.store => StorageStoreRequested(unit.unitId),
    StorageOrder.deploy => StorageDeployRequested(unit.unitId),
  });
}

/// {@template storage_confirm_dialog}
/// The dialog that confirms a storage order for [unit]: what it is (store,
/// recall or deploy), what it does (at once, the time a recall takes, what
/// deploying costs), or why the client expects the host to refuse it, and
/// then there is nothing to confirm. It follows the storage state while it is
/// open: a unit that walks off from its portal turns a store into a recall
/// before the player's eyes. Pops `true` on Confirm, `false` on Cancel.
/// Holds no rule: `StorageBloc` and `battle_client` answer.
/// {@endtemplate}
class StorageConfirmDialog extends StatelessWidget {
  /// {@macro storage_confirm_dialog}
  const new({
    required this.order,
    required this.unit,
    required this.label,
    super.key,
  });

  /// The order to confirm.
  final StorageOrder order;

  /// The unit it is for, one of the section's.
  final UnitView unit;

  /// The unit in words: its name and its type (decision 260).
  final String label;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return BlocBuilder<StorageBloc, StorageState>(
      builder: (context, state) {
        final (title, lines, allowed) = switch (order) {
          StorageOrder.store => switch (state.storePlans[unit.unitId] ??
              _storeNotYet) {
            StoredNow() => (
              l10n.storageConfirmStore(label),
              [l10n.storageConfirmStoreBody],
              true,
            ),
            RecalledAfter(:final takes) => (
              l10n.storageConfirmRecall(label),
              [l10n.storageConfirmRecallBody(formatWait(takes))],
              true,
            ),
            StoreNotPossible(:final reason) => (
              l10n.storageConfirmStore(label),
              [l10n.battleRefusal(reason.code)],
              false,
            ),
          },
          StorageOrder.deploy => (
            l10n.storageConfirmDeploy(label),
            [
              l10n.storageConfirmDeployBody,
              ?switch (state.deployCosts[unit.unitId]) {
                null => null,
                0 => l10n.storageDeployFree,
                final ap => l10n.storageDeployCost(formatAp(ap)),
              },
              if (state.deployChecks[unit.unitId] ?? _deployNotYet
                  case PreCheckRefused(:final reason))
                l10n.battleRefusal(reason.code),
            ],
            state.deployChecks[unit.unitId] is PreCheckPassed,
          ),
        };
        return AlertDialog(
          title: Text(title),
          content: Semantics(
            liveRegion: true,
            child: CopyableArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [for (final line in lines) Text(line)],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(l10n.orderPreviewCancel),
            ),
            FilledButton(
              onPressed: allowed ? () => Navigator.of(context).pop(true) : null,
              child: Text(l10n.orderPreviewConfirm),
            ),
          ],
        );
      },
    );
  }
}

/// A unit the cubit has not looked at yet: not on the field for it.
const _storeNotYet = StoreNotPossible(PreCheckRefusal.notOnField);

/// A stored unit the cubit has not looked at yet: not deployable.
const _deployNotYet = PreCheckRefused(PreCheckRefusal.notStored);
