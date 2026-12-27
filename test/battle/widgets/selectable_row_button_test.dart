import 'package:battle_team/battle/widgets/selectable_row_button.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(SelectableRowButton, () {
    Future<void> pump(
      WidgetTester tester, {
      required bool selected,
      VoidCallback? onPressed,
    }) => tester.pumpApp(
      Scaffold(
        body: SelectableRowButton(
          label: 'Soldier',
          selected: selected,
          onPressed: onPressed ?? () {},
        ),
      ),
    );

    testWidgets('says to a screen reader that its row is selected', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, selected: true);

      expect(
        tester.getSemantics(find.byType(SelectableRowButton)),
        isSemantics(isSelected: true, label: 'Soldier', isButton: true),
      );
      expect(find.byIcon(Icons.check), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('says nothing of a row not selected, and has no check', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pump(tester, selected: false);

      expect(
        tester.getSemantics(find.byType(SelectableRowButton)),
        isSemantics(isSelected: false, label: 'Soldier'),
      );
      expect(find.byIcon(Icons.check), findsNothing);
      semantics.dispose();
    });

    testWidgets('selects its row', (tester) async {
      var pressed = 0;
      await pump(tester, selected: false, onPressed: () => pressed++);

      await tester.tap(find.text('Soldier'));

      expect(pressed, equals(1));
    });
  });
}
