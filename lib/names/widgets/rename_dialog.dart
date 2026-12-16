import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/cubit/names_cubit.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:hawkbee_schema/hawkbee_schema.dart';
import 'package:material_ui/material_ui.dart';

/// Asks for a new name in a dialog titled [title], starting from
/// [current]: the name typed, an empty one for the random name back
/// (decisions 260, 261), or null when cancelled.
Future<String?> showRenameDialog(
  BuildContext context, {
  required String title,
  required String current,
}) => showDialog<String>(
  context: context,
  builder: (context) => RenameDialog(title: title, current: current),
);

/// {@template rename_dialog}
/// A name to type, [maxNameLength] characters at most, with no control
/// character (Q-UNIT-34); it pops the name, an empty one for the random
/// name back, or nothing when cancelled.
/// {@endtemplate}
class RenameDialog extends StatefulWidget {
  /// {@macro rename_dialog}
  const new({required this.title, required this.current, super.key});

  /// What is renamed.
  final String title;

  /// The name it has now.
  final String current;

  @override
  State<RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<RenameDialog> {
  late final _controller = TextEditingController(text: widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _valid {
    try {
      return checkedName(_controller.text) != null;
    } on FormatException {
      return false;
    }
  }

  void _save() {
    if (_valid) Navigator.of(context).pop(_controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: maxNameLength,
        decoration: InputDecoration(labelText: l10n.namesField),
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(''),
          child: Text(l10n.namesRandom),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.namesCancel),
        ),
        FilledButton(
          onPressed: _valid ? _save : null,
          child: Text(l10n.namesSave),
        ),
      ],
    );
  }
}

/// {@template rename_button}
/// The pencil that renames the player's section [sectionId], or its unit
/// [unitId] when given, now called [current], through the [NamesCubit].
/// {@endtemplate}
class RenameButton extends StatelessWidget {
  /// {@macro rename_button}
  const new({
    required this.sectionId,
    required this.current,
    this.unitId,
    super.key,
  });

  /// The player's section.
  final String sectionId;

  /// The unit renamed; null for the section.
  final String? unitId;

  /// The name it has now.
  final String current;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final title = unitId == null
        ? l10n.namesRenameSection
        : l10n.namesRenameUnit(current);
    return IconButton(
      tooltip: title,
      icon: const Icon(Icons.edit, size: 18),
      color: Colors.white70,
      visualDensity: VisualDensity.compact,
      onPressed: () async {
        final cubit = context.read<NamesCubit>();
        final name = await showRenameDialog(
          context,
          title: title,
          current: current,
        );
        if (name == null) return;
        await cubit.rename(sectionId: sectionId, name: name, unitId: unitId);
      },
    );
  }
}
