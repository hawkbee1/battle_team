import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Asks the HQ manager which of [sections], the other sections of his team he
/// sees, the HQ is handed to (HQ-51); `null` when he closes the dialog
/// without choosing. A section shows by its [names] (decision 261), in the
/// order of those names.
Future<String?> pickHqSection(
  BuildContext context, {
  required List<String> sections,
  required BattleNames names,
}) => showDialog<String>(
  context: context,
  builder: (context) {
    final l10n = context.l10n;
    final byName = [...sections]
      ..sort((a, b) => names.sectionName(a).compareTo(names.sectionName(b)));
    return SimpleDialog(
      title: Text(l10n.transferHqTitle),
      children: [
        if (sections.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(l10n.transferHqNone),
          ),
        for (final id in byName)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(id),
            child: Text(names.sectionName(id)),
          ),
      ],
    );
  },
);

/// Asks which of the team's other sections the HQ goes to, then hands it
/// over (HQ-51): the HQ bar's Hand over.
Future<void> transferHq(BuildContext context) async {
  final battle = context.read<BattleBloc>();
  final section = await pickHqSection(
    context,
    sections: battle.state.allySections,
    names: context.read<NamesCubit>().state.names,
  );
  if (section == null || battle.isClosed) return;
  battle.add(BattleHqTransferred(section));
}
