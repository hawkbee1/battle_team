import 'package:battle_team/text_selection/widgets/copyable_block.dart';
import 'package:material_ui/material_ui.dart';

/// {@template copyable_area}
/// Texts the player selects and copies, to paste them in another app: with a
/// long press on a phone, by dragging the mouse elsewhere. They copy as they
/// read (`CopyableBlock`).
///
/// It is for texts to read, never around a button, a field or the map: a mouse
/// that moves more than two pixels during a click selects, and the button
/// under it misses the click. Inside a scroll view of the area, a
/// `CopyableBlock` goes around what scrolls. The Tab key passes the area by,
/// as it does any text.
/// {@endtemplate}
class CopyableArea extends StatelessWidget {
  /// {@macro copyable_area}
  const new({required this.child, super.key}) : _lazy = false;

  /// An area around a list that builds its rows as they scroll into view. It
  /// has no "Select all", nor the keys that select to the start or the end:
  /// they would copy the rows built so far, and leave the others out without a
  /// word.
  const new lazy({required this.child, super.key}) : _lazy = true;

  /// The texts.
  final Widget child;

  final bool _lazy;

  static Widget _menuWithoutSelectAll(
    BuildContext context,
    SelectableRegionState region,
  ) => AdaptiveTextSelectionToolbar.buttonItems(
    anchors: region.contextMenuAnchors,
    buttonItems: [
      for (final item in region.contextMenuButtonItems)
        if (item.kind != ContextMenuButtonKind.selectAll) item,
    ],
  );

  static final _noSelectionToTheEnds = <Type, Action<Intent>>{
    for (final intent in [
      SelectAllTextIntent,
      ExtendSelectionToDocumentBoundaryIntent,
      ExpandSelectionToDocumentBoundaryIntent,
    ])
      intent: DoNothingAction(consumesKey: false),
  };

  @override
  Widget build(BuildContext context) {
    final texts = CopyableBlock(endsLine: false, child: child);
    return Focus(
      canRequestFocus: false,
      descendantsAreTraversable: false,
      includeSemantics: false,
      child: _lazy
          ? Actions(
              actions: _noSelectionToTheEnds,
              child: SelectionArea(
                contextMenuBuilder: _menuWithoutSelectAll,
                child: texts,
              ),
            )
          : SelectionArea(child: texts),
    );
  }
}
