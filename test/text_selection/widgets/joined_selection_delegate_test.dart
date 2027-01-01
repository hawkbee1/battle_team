import 'package:battle_team/text_selection/text_selection.dart';
import 'package:battle_team/text_selection/widgets/joined_selection_delegate.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  group(JoinedSelectionDelegate, () {
    /// What copying all of [texts], from [first] to [last], gives.
    Future<String?> copy(
      WidgetTester tester,
      Widget texts, {
      required String first,
      required String last,
    }) async {
      final copied = captureClipboard(tester);
      await tester.pumpStill(CopyableArea(child: texts));
      await tester.dragSelect(find.text(first), find.text(last));
      await tester.sendShortcut(LogicalKeyboardKey.keyC);
      return copied();
    }

    Widget row(List<String> cells) => Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [for (final cell in cells) Expanded(child: Text(cell))],
    );

    testWidgets('puts a separator between the texts of a row', (tester) async {
      expect(
        await copy(tester, row(['a', 'b', 'c']), first: 'a', last: 'c'),
        equals('a · b · c'),
      );
    });

    testWidgets('keeps a row whose cells differ in height on one line', (
      tester,
    ) async {
      expect(
        await copy(
          tester,
          row(['a', 'one\ntwo']),
          first: 'a',
          last: 'one\ntwo',
        ),
        equals('a · one\ntwo'),
      );
    });

    testWidgets('puts the texts below each other on lines of their own', (
      tester,
    ) async {
      expect(
        await copy(
          tester,
          const Column(children: [Text('a'), Text('b')]),
          first: 'a',
          last: 'b',
        ),
        equals('a\nb'),
      );
    });

    testWidgets('leaves the empty texts out', (tester) async {
      expect(
        await copy(tester, row(['a', '', 'c']), first: 'a', last: 'c'),
        equals('a · c'),
      );
    });
  });
}
