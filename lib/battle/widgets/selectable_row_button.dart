import 'package:material_ui/material_ui.dart';

/// {@template selectable_row_button}
/// A list's text button that selects its row: the selected one is bold, has a
/// check, and says it is selected to a screen reader.
/// {@endtemplate}
class SelectableRowButton extends StatelessWidget {
  /// {@macro selectable_row_button}
  const new({
    required this.label,
    required this.selected,
    required this.onPressed,
    super.key,
  });

  /// What the row is.
  final String label;

  /// Whether the row is the selected one.
  final bool selected;

  /// Selects the row.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      selected: selected,
      child: TextButton(
        onPressed: onPressed,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check, size: 16),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
