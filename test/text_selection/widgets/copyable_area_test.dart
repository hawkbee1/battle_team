import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(CopyableArea, () {
    Future<void> longPress(WidgetTester tester, String text) async {
      await tester.longPressAt(
        tester.getTopLeft(find.text(text)) + const Offset(4, 8),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('a long press selects a word, which the menu copies', (
      tester,
    ) async {
      final copied = captureClipboard(tester);
      await tester.pumpStill(
        const CopyableArea(child: Text('hit by a mortar')),
      );

      await longPress(tester, 'hit by a mortar');
      await tester.tap(find.text(tester.materialL10n.copyButtonLabel));
      await tester.pumpAndSettle();

      expect(copied(), equals('hit'));
    });

    testWidgets('Ctrl+A selects all its texts', (tester) async {
      final copied = captureClipboard(tester);
      await tester.pumpStill(
        const CopyableArea(child: Column(children: [Text('a'), Text('b')])),
      );

      await tester.tap(find.text('a'), kind: PointerDeviceKind.mouse);
      await tester.sendShortcut(LogicalKeyboardKey.keyA);
      await tester.sendShortcut(LogicalKeyboardKey.keyC);

      expect(copied(), equals('a\nb'));
    });

    testWidgets('copies nothing while nothing is selected', (tester) async {
      final copied = captureClipboard(tester);
      await tester.pumpStill(const CopyableArea(child: Text('a text')));

      await tester.tap(find.text('a text'), kind: PointerDeviceKind.mouse);
      await tester.sendShortcut(LogicalKeyboardKey.keyC);

      expect(copied(), isNull);
    });

    testWidgets('the Tab key passes it by', (tester) async {
      final before = FocusNode();
      final after = FocusNode();
      addTearDown(before.dispose);
      addTearDown(after.dispose);
      await tester.pumpStill(
        Column(
          children: [
            TextButton(
              focusNode: before,
              onPressed: () {},
              child: const Text('before'),
            ),
            const CopyableArea(child: Text('a text')),
            TextButton(
              focusNode: after,
              onPressed: () {},
              child: const Text('after'),
            ),
          ],
        ),
      );
      before.requestFocus();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();

      expect(after.hasPrimaryFocus, isTrue);
    });

    group('lazy', () {
      Future<void> pumpList(WidgetTester tester) => tester.pumpStill(
        CopyableArea.lazy(
          child: ListView.builder(
            itemCount: 200,
            itemExtent: 20,
            itemBuilder: (context, index) =>
                CopyableBlock(child: Text('line $index')),
          ),
        ),
      );

      testWidgets('the texts of a still screen are selectable, with no frame '
          'drawn but the ones it asks for', (tester) async {
        await pumpList(tester);

        await longPress(tester, 'line 3');

        expect(find.text(tester.materialL10n.copyButtonLabel), findsOneWidget);
      });

      testWidgets('its menu has no Select all, which would copy only the rows '
          'built so far', (tester) async {
        await pumpList(tester);

        await longPress(tester, 'line 3');

        expect(
          find.text(tester.materialL10n.selectAllButtonLabel),
          findsNothing,
        );
      });

      testWidgets('Ctrl+A selects nothing', (tester) async {
        final copied = captureClipboard(tester);
        await pumpList(tester);

        await tester.tap(find.text('line 3'), kind: PointerDeviceKind.mouse);
        await tester.sendShortcut(LogicalKeyboardKey.keyA);
        await tester.sendShortcut(LogicalKeyboardKey.keyC);

        expect(copied(), isNull);
      });

      for (final (platform, modifiers, key) in [
        (
          TargetPlatform.linux,
          [LogicalKeyboardKey.controlLeft, LogicalKeyboardKey.shiftLeft],
          LogicalKeyboardKey.end,
        ),
        (
          TargetPlatform.macOS,
          [LogicalKeyboardKey.metaLeft, LogicalKeyboardKey.shiftLeft],
          LogicalKeyboardKey.arrowDown,
        ),
        (
          TargetPlatform.macOS,
          [LogicalKeyboardKey.shiftLeft],
          LogicalKeyboardKey.end,
        ),
      ]) {
        testWidgets(
          '${[...modifiers, key].map((key) => key.keyLabel).join('+')} does '
          'not take the selection to the last row built',
          (tester) async {
            final copied = captureClipboard(tester);
            await pumpList(tester);

            await tester.dragSelect(find.text('line 1'), find.text('line 3'));
            await tester.sendShortcut(key, modifiers: modifiers);
            await tester.sendShortcut(
              LogicalKeyboardKey.keyC,
              modifiers: [
                if (platform == TargetPlatform.macOS)
                  LogicalKeyboardKey.metaLeft
                else
                  LogicalKeyboardKey.controlLeft,
              ],
            );

            expect(copied(), equals('line 1\nline 2\nline 3'));
          },
          variant: TargetPlatformVariant.only(platform),
        );
      }
    });
  });
}
