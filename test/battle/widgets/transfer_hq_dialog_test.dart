import 'package:battle_team/battle/widgets/transfer_hq_dialog.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/helpers.dart';

void main() {
  group(pickHqSection, () {
    const names = BattleNames({
      's-1': SectionNames(name: 'Zebra'),
      's-2': SectionNames(name: 'Alpha'),
    });
    late List<String?> answers;

    setUp(() => answers = []);

    Future<void> open(WidgetTester tester, List<String> sections) async {
      await tester.pumpApp(
        Builder(
          builder: (context) => TextButton(
            onPressed: () async => answers.add(
              await pickHqSection(context, sections: sections, names: names),
            ),
            child: const Text('open'),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('HQ-51 lists the sections by their names, in name order', (
      tester,
    ) async {
      await open(tester, const ['s-1', 's-2']);

      expect(find.text(tester.l10n.transferHqTitle), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Alpha')).dy,
        lessThan(tester.getTopLeft(find.text('Zebra')).dy),
      );
    });

    testWidgets('HQ-51 answers the ID of the section picked', (tester) async {
      await open(tester, const ['s-1', 's-2']);

      await tester.tap(find.text('Zebra'));
      await tester.pumpAndSettle();

      expect(answers, equals(['s-1']));
    });

    testWidgets('HQ-51 says so when no section is in sight, and answers '
        'nothing when closed', (tester) async {
      await open(tester, const []);

      expect(find.text(tester.l10n.transferHqNone), findsOneWidget);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      expect(answers, equals([null]));
    });
  });
}
