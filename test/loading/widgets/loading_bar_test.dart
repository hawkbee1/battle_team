import 'package:battle_team/loading/loading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(LoadingBar, () {
    Future<void> pumpBar(
      WidgetTester tester, {
      double? progress,
      Locale? locale,
    }) => tester.pumpApp(
      Scaffold(
        body: Center(
          child: SizedBox(
            width: 400,
            child: LoadingBar(label: 'Loading the map', progress: progress),
          ),
        ),
      ),
      locale: locale,
    );

    double? valueOf(WidgetTester tester) => tester
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value;

    testWidgets('fills its bar with the share loaded, and says it on its '
        'right', (tester) async {
      await pumpBar(tester, progress: 0.67);

      expect(find.text('Loading the map'), findsOneWidget);
      expect(valueOf(tester), equals(0.67));
      final percent = tester.getRect(find.text('67%'));
      expect(
        percent.left,
        greaterThan(tester.getRect(find.byType(LinearProgressIndicator)).right),
      );
    });

    testWidgets('writes the share as the language of the app does', (
      tester,
    ) async {
      await pumpBar(tester, progress: 0.67, locale: const Locale('fr'));

      expect(find.text('67\u00a0%'), findsOneWidget);
    });

    testWidgets('keeps the share between none and all', (tester) async {
      await pumpBar(tester, progress: 1.4);

      expect(valueOf(tester), equals(1));
      expect(find.text('100%'), findsOneWidget);
    });

    testWidgets('sweeps without a share, and says none', (tester) async {
      await pumpBar(tester);

      expect(valueOf(tester), isNull);
      expect(find.textContaining('%'), findsNothing);
    });

    testWidgets('keeps the bar in the same place with or without a share', (
      tester,
    ) async {
      await pumpBar(tester);
      final sweeping = tester.getRect(find.byType(LinearProgressIndicator));

      await pumpBar(tester, progress: 0.5);

      expect(
        tester.getRect(find.byType(LinearProgressIndicator)),
        equals(sweeping),
      );
    });

    testWidgets('is read once, by its bar', (tester) async {
      final semantics = tester.ensureSemantics();
      await pumpBar(tester, progress: 0.5);

      expect(find.bySemanticsLabel('Loading the map'), findsOneWidget);
      semantics.dispose();
    });
  });
}
