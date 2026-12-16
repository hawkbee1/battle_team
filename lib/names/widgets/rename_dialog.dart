import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/cubit/names_cubit.dart';
import 'package:battle_team/names/model/name_input.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template rename_dialog}
/// A name to type, [maxNameLength] characters at most, checked as a
/// [NameInput] (Q-UNIT-34); it pops the name given, trimmed, an empty one
/// for the random name back, or nothing when cancelled.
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
  late NameInput _name = NameInput.pure(widget.current);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (_name.isValid) Navigator.of(context).pop(_name.name);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final error = _name.displayError;
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: maxNameLength,
        decoration: InputDecoration(
          labelText: l10n.namesField,
          errorText: error == null ? null : l10n.namesInvalid(error.name),
        ),
        onChanged: (value) => setState(() => _name = NameInput.dirty(value)),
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
          onPressed: _name.isValid ? _save : null,
          child: Text(l10n.namesSave),
        ),
      ],
    );
  }
}

/// {@template rename_button}
/// The pencil that renames the player's section [sectionId], or its unit
/// [unitId] when given, now called [current], through the [NamesCubit]; a
/// screen reader hears when the name is saved.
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
      onPressed: () async {
        final cubit = context.read<NamesCubit>();
        final view = View.of(context);
        final direction = Directionality.of(context);
        final name = await showDialog<String>(
          context: context,
          builder: (context) => RenameDialog(title: title, current: current),
        );
        if (name == null) return;
        await cubit.rename(sectionId: sectionId, name: name, unitId: unitId);
        if (cubit.state.failure != null) return;
        await SemanticsService.sendAnnouncement(
          view,
          l10n.namesSaved,
          direction,
        );
      },
    );
  }
}
