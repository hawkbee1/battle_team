import 'dart:async';

import 'package:battle_team/authentication/widgets/log_out_button.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/cubit/battle_entry_cubit.dart';
import 'package:battle_team/battle/widgets/battle_dialogs.dart';
import 'package:battle_team/battle/widgets/open_battle_log.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template phone_menu}
/// The menu the phone's settings button opens: where the battle stands, then
/// what a wide screen's toolbar holds: the units, the storage and the shop,
/// the battle's log, the settings, the help, the map's credits, the switch to
/// another battle and the log-out. It opens each one; it holds no rule.
/// [onClose] closes the menu once an entry was taken. [panel] puts a child in
/// the view's panel look.
/// {@endtemplate}
class PhoneMenu extends StatelessWidget {
  /// {@macro phone_menu}
  const new({
    required this.help,
    required this.credits,
    required this.onUnits,
    required this.onSettings,
    required this.onClose,
    required this.panel,
    super.key,
  });

  /// The help of the battle screen.
  final String help;

  /// The map's credits.
  final List<String> credits;

  /// Opens the units, the storage and the shop.
  final VoidCallback onUnits;

  /// Opens the settings screen.
  final VoidCallback onSettings;

  /// Closes the menu.
  final VoidCallback onClose;

  /// Wraps a child in the view's panel look.
  final Widget Function(Widget child) panel;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final status = [
      l10n.battleStatus(state.status.name),
      if (state.stopReason case final reason?)
        l10n.battleStopReason(reason.name),
      if (state.ended) l10n.battleLogEnded,
    ].join('\n');
    Widget entry(IconData icon, String label, VoidCallback onTap) => ListTile(
      dense: true,
      leading: Icon(icon, color: Colors.white),
      title: Text(label),
      textColor: Colors.white,
      onTap: () {
        onTap();
        onClose();
      },
    );
    return panel(
      Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: CopyableArea(child: Text(status)),
              ),
              entry(Icons.groups, l10n.battleMenuUnits, onUnits),
              if (state.battleId != null)
                entry(
                  Icons.receipt_long,
                  l10n.battleLogOpen,
                  () => openBattleLog(context, state),
                ),
              entry(Icons.settings, l10n.settingsOpen, onSettings),
              entry(
                Icons.help_outline,
                l10n.battleHelpShow,
                () => showHelpDialog(context, help),
              ),
              entry(
                Icons.info_outline,
                l10n.battleCredits,
                () => showCreditsDialog(context, credits),
              ),
              entry(
                Icons.swap_horiz,
                l10n.battleEntrySwitch,
                () => unawaited(context.read<BattleEntryCubit>().choose()),
              ),
              TextButtonTheme(
                data: TextButtonThemeData(
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                ),
                child: const Align(
                  alignment: Alignment.centerLeft,
                  child: LogOutButton(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
