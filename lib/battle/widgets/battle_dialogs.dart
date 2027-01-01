import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:material_ui/material_ui.dart';

/// Shows the [help] of the battle screen in a dialog.
Future<void> showHelpDialog(BuildContext context, String help) {
  final l10n = context.l10n;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.battleHelpShow),
      content: CopyableArea(child: Text(help)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.battleHelpClose),
        ),
      ],
    ),
  );
}

/// Shows the map's [credits] in a dialog: its data is under licences that ask
/// for an attribution (Q-MAP-22).
Future<void> showCreditsDialog(BuildContext context, List<String> credits) {
  final l10n = context.l10n;
  return showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.battleCredits),
      content: SingleChildScrollView(
        child: CopyableArea(child: Text(credits.join('\n\n'))),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.battleCreditsClose),
        ),
      ],
    ),
  );
}
