import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

const _rowHeight = 20.0;

void main() {
  group(CopyableBlock, () {
    /// A list of 200 rows, each a block.
    Future<void> pumpList(WidgetTester tester) => tester.pumpStill(
      CopyableArea.lazy(
        child: ListView.builder(
          itemCount: 200,
          itemExtent: _rowHeight,
          itemBuilder: (context, index) => CopyableBlock(
            child: Row(
              children: [
                Expanded(child: Text('$index')),
                Expanded(child: Text('line $index')),
              ],
            ),
          ),
        ),
      ),
    );

    testWidgets('copies each row of a list on its own line', (tester) async {
      final copied = captureClipboard(tester);
      await pumpList(tester);

      await tester.dragSelect(find.text('1'), find.text('line 3'));
      await tester.sendShortcut(LogicalKeyboardKey.keyC);

      expect(copied(), equals('1 · line 1\n2 · line 2\n3 · line 3'));
    });

    testWidgets('copies the selected rows scrolled out of the screen', (
      tester,
    ) async {
      final copied = captureClipboard(tester);
      await pumpList(tester);

      await tester.dragSelect(find.text('1'), find.text('line 3'));
      tester
          .state<ScrollableState>(find.byType(Scrollable))
          .position
          .jumpTo(150 * _rowHeight);
      await tester.pumpAndSettle();
      expect(find.text('line 3'), findsNothing);
      await tester.sendShortcut(LogicalKeyboardKey.keyC);

      expect(copied(), equals('1 · line 1\n2 · line 2\n3 · line 3'));
    });

    testWidgets('copies every row a drag that scrolls the list goes over', (
      tester,
    ) async {
      final copied = captureClipboard(tester);
      await pumpList(tester);

      final gesture = await tester.startGesture(
        tester.getTopLeft(find.text('1')) + const Offset(1, 4),
        kind: PointerDeviceKind.mouse,
      );
      await tester.pump();
      await gesture.moveTo(const Offset(790, 620));
      for (var i = 0; i < 200; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      await tester.sendShortcut(LogicalKeyboardKey.keyC);

      final lines = copied()!.split('\n');
      // The screen holds 30 rows.
      expect(lines, hasLength(greaterThan(60)));
      // The last one may be cut where the drag ended.
      expect(
        lines.take(lines.length - 1),
        equals([for (var i = 1; i < lines.length; i++) '$i · line $i']),
      );
    });
  });
}
