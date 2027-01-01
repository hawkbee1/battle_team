import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

/// {@template joined_selection_delegate}
/// Joins the selected texts of a `SelectionContainer` the way they read on the
/// screen: the ones beside each other on one line, with [cellSeparator]
/// between them, the ones below each other on lines of their own. Flutter
/// joins them with nothing between, which glues the cells of a row and the
/// rows of a list together.
/// {@endtemplate}
class JoinedSelectionDelegate extends StaticSelectionContainerDelegate {
  /// {@macro joined_selection_delegate}
  new({this.endsLine = false});

  /// What stands between two texts of the same line.
  static const cellSeparator = ' · ';

  /// Whether what comes after this container starts a new line. A scroll view
  /// joins its children itself, with nothing between: each ends its own line.
  final bool endsLine;

  /// Flutter takes [selectable] in after the next frame, and asks for none: in
  /// containers inside each other, as the rows of a list are, the texts of a
  /// still screen would not be selectable until something moved.
  @override
  void add(Selectable selectable) {
    super.add(selectable);
    SchedulerBinding.instance.ensureVisualUpdate();
  }

  @override
  SelectedContent? getSelectedContent() {
    final joined = StringBuffer();
    Rect? before;
    for (final selectable in selectables) {
      // The line break a container inside this one ends with is this one's to
      // place.
      final text = _withoutLastBreak(
        selectable.getSelectedContent()?.plainText ?? '',
      );
      if (text.isEmpty) continue;
      final box = _boxOf(selectable);
      if (before != null) {
        joined.write(_onOneLine(before, box) ? cellSeparator : '\n');
      }
      joined.write(text);
      before = box;
    }
    if (joined.isEmpty) return null;
    if (endsLine) joined.write('\n');
    return SelectedContent(plainText: joined.toString());
  }

  static String _withoutLastBreak(String text) =>
      text.endsWith('\n') ? text.substring(0, text.length - 1) : text;

  /// The box of [selectable] in this container's coordinates: a list gives no
  /// place on the screen to a selected row scrolled out of it.
  Rect _boxOf(Selectable selectable) => MatrixUtils.transformRect(
    getTransformFrom(selectable),
    selectable.boundingBoxes.reduce((a, b) => a.expandToInclude(b)),
  );

  static bool _onOneLine(Rect a, Rect b) =>
      a.top < b.bottom && b.top < a.bottom;
}
