import 'package:battle_team/surroundings/widgets/place_form.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(PlaceForm, () {
    late List<(double, double)> places;

    setUp(() => places = []);

    Future<void> pump(WidgetTester tester) => tester.pumpApp(
      Scaffold(
        body: PlaceForm(
          widthM: 500,
          depthM: 300,
          onPlace: (x, y) => places.add((x, y)),
        ),
      ),
    );

    Future<void> type(WidgetTester tester, {String x = '', String y = ''}) =>
        tester
            .enterText(
              find.widgetWithText(TextFormField, tester.l10n.surroundingsX),
              x,
            )
            .then(
              (_) => tester.enterText(
                find.widgetWithText(TextFormField, tester.l10n.surroundingsY),
                y,
              ),
            );

    testWidgets('gives the coordinates typed', (tester) async {
      await pump(tester);
      await type(tester, x: '0', y: '299');

      await tester.tap(find.text(tester.l10n.placeMenuLabel));
      await tester.pumpAndSettle();

      expect(places, equals([(0.0, 299.0)]));
    });

    testWidgets('gives them from the keyboard, when the last is typed', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, x: '499', y: '12');

      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      expect(places, equals([(499.0, 12.0)]));
    });

    testWidgets('says what it takes when a field is empty or off the map', (
      tester,
    ) async {
      await pump(tester);
      await type(tester, y: '300');

      await tester.tap(find.text(tester.l10n.placeMenuLabel));
      await tester.pumpAndSettle();

      final l10n = tester.l10n;
      expect(find.text(l10n.surroundingsOutside('x', 499)), findsOneWidget);
      expect(find.text(l10n.surroundingsOutside('y', 299)), findsOneWidget);
      expect(places, isEmpty);
    });

    testWidgets('gives the focus to the first field that is wrong', (
      tester,
    ) async {
      await pump(tester);
      bool focused(String label) => tester
          .widget<EditableText>(
            find.descendant(
              of: find.widgetWithText(TextFormField, label),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus;

      await type(tester, x: '12', y: '900');
      await tester.tap(find.text(tester.l10n.placeMenuLabel));
      await tester.pumpAndSettle();
      expect(focused(tester.l10n.surroundingsY), isTrue);

      await type(tester, x: '900', y: '900');
      await tester.tap(find.text(tester.l10n.placeMenuLabel));
      await tester.pumpAndSettle();
      expect(focused(tester.l10n.surroundingsX), isTrue);
    });

    testWidgets('takes digits only', (tester) async {
      await pump(tester);
      await type(tester, x: '-1a2', y: '3.4');

      expect(find.text('12'), findsOneWidget);
      expect(find.text('34'), findsOneWidget);
    });
  });
}
