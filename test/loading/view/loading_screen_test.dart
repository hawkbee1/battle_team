import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/loading/loading.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(LoadingScreen, () {
    Future<void> pumpScreen(
      WidgetTester tester, {
      Size size = const Size(412, 915),
      double? progress,
      Locale? locale,
    }) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpApp(
        Scaffold(
          body: LoadingScreen(label: 'Loading', progress: progress),
        ),
        locale: locale,
      );
    }

    testWidgets('shows the picture with the game title, the label on its bar '
        'and the motto', (tester) async {
      await pumpScreen(tester, progress: 0.25);

      expect(
        tester.widget<LoadingPicture>(find.byType(LoadingPicture)).title,
        equals(tester.l10n.battleTitle),
      );
      final bar = tester.widget<LoadingBar>(find.byType(LoadingBar));
      expect(bar.label, equals('Loading'));
      expect(bar.progress, equals(0.25));
      expect(find.text(tester.l10n.loadingTagline), findsOneWidget);
    });

    testWidgets('says its motto in French', (tester) async {
      await pumpScreen(tester, locale: const Locale('fr'));

      expect(find.text(tester.l10n.loadingTagline), findsOneWidget);
      expect(
        tester.l10n.loadingTagline,
        isNot(
          equals(lookupAppLocalizations(const Locale('en')).loadingTagline),
        ),
      );
    });

    for (final (name, size) in [
      ('a phone held upright', const Size(412, 915)),
      ('a phone held sideways', const Size(915, 412)),
      ('a tablet', const Size(800, 1280)),
      ('a desktop', const Size(1920, 1080)),
    ]) {
      testWidgets('fits $name: the picture fills it, the bar and the motto '
          'at its bottom', (tester) async {
        await pumpScreen(tester, size: size, progress: 0.5);

        expect(tester.takeException(), isNull);
        expect(tester.getSize(find.byType(LoadingPicture)), equals(size));
        final motto = tester.getRect(find.text(tester.l10n.loadingTagline));
        expect(motto.bottom, equals(size.height - 16));
        expect(
          tester.getRect(find.byType(LoadingBar)).bottom,
          lessThan(motto.top),
        );
      });
    }
  });
}
