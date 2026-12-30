import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/bar_icon_button.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/bloc/storage_bloc.dart';
import 'package:battle_team/storage/widgets/storage_confirm_dialog.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template deploy_icon_button}
/// The icon that deploys the selected stored unit [unit] next to its portal
/// (HQ-33): the storage tab's Deploy, as an icon of the selected unit panel's
/// bar, or, [compact], beside the unit's name on a phone's unit display. The
/// order is sent once confirmed (`confirmStorageOrder`, which
/// says what deploying costs). Off, greyed, while the client's pre-check
/// expects the host to refuse it, and its tooltip and label say why. Holds no
/// rule: `StorageBloc` and `battle_client` answer.
/// {@endtemplate}
class DeployIconButton extends StatelessWidget {
  /// {@macro deploy_icon_button}
  const new({required this.unit, this.compact = false, super.key});

  /// The selected unit, one of the section's, stored.
  final UnitView unit;

  /// Whether it is the small icon of a phone's unit display instead of an
  /// icon of the bar.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final name = l10n.storageDeployUnit(
      unitLabel(l10n, context.watch<NamesCubit>().state.names, unit),
    );
    return BlocSelector<StorageBloc, StorageState, PreChecked>(
      selector: (state) => state.deployChecks[unit.unitId] ?? _notYet,
      builder: (context, check) {
        final label = switch (check) {
          PreCheckRefused(:final reason) => l10n.battleActionOff(
            name,
            l10n.battleRefusal(reason.code),
          ),
          PreCheckPassed() => name,
        };
        final onPressed = check is PreCheckPassed
            ? () => unawaited(
                confirmStorageOrder(
                  context,
                  order: StorageOrder.deploy,
                  unit: unit,
                ),
              )
            : null;
        return compact
            ? IconButton(
                tooltip: label,
                icon: const Icon(deployIcon, size: 20),
                color: Colors.white70,
                disabledColor: Colors.white30,
                visualDensity: VisualDensity.compact,
                onPressed: onPressed,
              )
            : BarIconButton(
                icon: deployIcon,
                label: label,
                onPressed: onPressed,
              );
      },
    );
  }
}

/// A stored unit the bloc has not looked at yet: not deployable.
const _notYet = PreCheckRefused(PreCheckRefusal.notStored);
