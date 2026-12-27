import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/battle/widgets/unit_vitals.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';

void main() {
  group(UnitVitals, () {
    testWidgets('shows the hit points and the AP now as bars', (tester) async {
      await tester.pumpApp(
        const Scaffold(body: UnitVitals(unit: blueRifleman, ap: 12.5)),
      );

      final hp = blueRifleman.hp.toStringAsFixed(0);
      final maxHp = blueRifleman.maxHp.toStringAsFixed(0);
      expect(find.text(tester.l10n.unitCardHp(hp, maxHp)), findsOneWidget);
      expect(find.text(tester.l10n.unitCardAp('12.5', '30')), findsOneWidget);
      expect(find.byType(UnitMeter), findsNWidgets(2));
    });

    testWidgets('shows a dash for AP not known, and an empty bar', (
      tester,
    ) async {
      await tester.pumpApp(
        const Scaffold(body: UnitVitals(unit: blueRifleman, ap: null)),
      );

      expect(find.textContaining('–'), findsOneWidget);
      expect(
        tester.widgetList<UnitMeter>(find.byType(UnitMeter)).last.value,
        0,
      );
    });
  });
}
