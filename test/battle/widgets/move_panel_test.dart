import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/battle.dart';
import 'package:battle_team/battle/widgets/move_panel.dart';
import 'package:flutter/widgets.dart' show Locale, Text;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

const _from = Position(500, 500, 0);

PendingMove _pending({
  double cost = 12.5,
  Duration arrives = const Duration(hours: 1, minutes: 6),
}) => PendingMove(
  unitId: 'u-1',
  from: _from,
  plan: MovePreview(
    destination: const Position(1500, 500, 0),
    cells: const [Cell(0, 0), Cell(1, 0)],
    points: const [Position(500, 500, 0), Position(1500, 500, 0)],
    costAp: cost,
    lengthM: 10,
    arrivesAt: arrives,
  ),
);

void main() {
  var confirmed = 0;
  var cancelled = 0;

  Future<void> pump(
    WidgetTester tester, {
    PendingMove? pending,
    ArrivalNote? note,
    double? ap = 30,
    Duration? time = const Duration(hours: 1),
    Locale? locale,
  }) async {
    await tester.pumpApp(
      MovePanel(
        pending: pending,
        note: note,
        ap: ap,
        time: time,
        onConfirm: () => confirmed++,
        onCancel: () => cancelled++,
      ),
      locale: locale,
    );
  }

  setUp(() {
    confirmed = 0;
    cancelled = 0;
  });

  group(MovePanel, () {
    testWidgets('COMBAT-03 shows the AP cost against the unit AP and when it '
        'arrives, and confirms or cancels', (tester) async {
      await pump(tester, pending: _pending());

      expect(
        find.text('Move: 12.5 AP of 30 · arrives in 6 min'),
        findsOneWidget,
      );

      await tester.tap(find.text(tester.l10n.moveConfirm));
      await tester.tap(find.text(tester.l10n.moveCancel));

      expect((confirmed, cancelled), (1, 1));
    });

    testWidgets('a screen reader says the cost as the preview comes, and '
        'does not say again the AP and the time, which run on', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, pending: _pending());
      final l10n = tester.l10n;

      Matcher said(String ap, String time) => isSemantics(
        label: l10n.moveReady('12.5'),
        value: l10n.moveReadyNow(ap, time),
        isLiveRegion: true,
      );
      final cost = find.bySemanticsLabel(l10n.moveReady('12.5'));
      expect(tester.getSemantics(cost), said('30', '6 min'));

      await pump(
        tester,
        pending: _pending(),
        ap: 28.5,
        time: const Duration(hours: 1, minutes: 2),
      );
      expect(tester.getSemantics(cost), said('28.5', '4 min'));
      handle.dispose();
    });

    testWidgets('a screen reader says why a move is refused', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(
        tester,
        pending: const PendingMove(
          unitId: 'u-1',
          from: _from,
          plan: MoveRefused(PreCheckRefusal.notEnoughAp, costAp: 40),
        ),
      );
      final l10n = tester.l10n;
      final why = l10n.moveRefused(
        l10n.battleRefusal(PreCheckRefusal.notEnoughAp.code),
      );

      expect(
        tester.getSemantics(find.bySemanticsLabel(why)),
        isSemantics(
          label: why,
          value: l10n.moveCostOver('40', '30'),
          isLiveRegion: true,
        ),
      );
      handle.dispose();
    });

    testWidgets("COMBAT-06 a move beyond the unit's AP shows its cost, is "
        'refused and has nothing to confirm', (tester) async {
      await pump(
        tester,
        pending: const PendingMove(
          unitId: 'u-1',
          from: _from,
          plan: MoveRefused(PreCheckRefusal.notEnoughAp, costAp: 40),
        ),
        ap: 5.25,
      );

      expect(find.text('Move: 40 AP, the unit has 5.3'), findsOneWidget);
      expect(find.text('Cannot move there: Not enough AP'), findsOneWidget);
      expect(find.text(tester.l10n.moveConfirm), findsNothing);
    });

    testWidgets("COMBAT-06 a refused move's cost reads in French", (
      tester,
    ) async {
      await pump(
        tester,
        pending: const PendingMove(
          unitId: 'u-1',
          from: _from,
          plan: MoveRefused(PreCheckRefusal.notEnoughAp, costAp: 40),
        ),
        ap: null,
        locale: const Locale('fr'),
      );

      expect(find.text('Déplacement : 40 PA, l’unité en a –'), findsOneWidget);
      expect(
        find.text('Déplacement impossible : Pas assez de PA'),
        findsOneWidget,
      );
    });

    testWidgets('the unit AP or the battle time not known yet show dashes '
        'and no time', (tester) async {
      await pump(tester, pending: _pending(), ap: null, time: null);

      expect(find.textContaining('AP of –'), findsOneWidget);
    });

    testWidgets('MAP-50 a refused preview says why and has nothing to '
        'confirm', (tester) async {
      await pump(
        tester,
        pending: const PendingMove(
          unitId: 'u-1',
          from: _from,
          plan: MoveRefused(PreCheckRefusal.occupied),
        ),
      );

      expect(
        find.text('Cannot move there: The place is taken'),
        findsOneWidget,
      );
      expect(find.text(tester.l10n.moveConfirm), findsNothing);

      await tester.tap(find.text(tester.l10n.moveCancel));
      expect(cancelled, 1);
    });

    testWidgets('stack decision 8 the host arrival, when it differs, is '
        'shown: later or sooner', (tester) async {
      await pump(
        tester,
        note: const ArrivalNote(
          unitId: 'u-1',
          expected: Duration(hours: 1),
          host: Duration(hours: 1, minutes: 5),
        ),
      );
      expect(
        find.text('The host has the unit arrive 5 min later than previewed'),
        findsOneWidget,
      );

      await pump(
        tester,
        note: const ArrivalNote(
          unitId: 'u-1',
          expected: Duration(hours: 1, minutes: 5),
          host: Duration(hours: 1),
        ),
      );
      expect(
        find.text('The host has the unit arrive 5 min sooner than previewed'),
        findsOneWidget,
      );
    });

    testWidgets('shows nothing without a preview or a note, or for a note '
        'of no difference', (tester) async {
      await pump(tester);
      expect(find.byType(Text), findsNothing);

      await pump(
        tester,
        note: const ArrivalNote(
          unitId: 'u-1',
          expected: Duration(hours: 1),
          host: Duration(hours: 1),
        ),
      );
      expect(find.byType(Text), findsNothing);
    });

    testWidgets('is in French', (tester) async {
      await pump(tester, pending: _pending(), locale: const Locale('fr'));

      expect(
        find.text('Déplacement : 12.5 PA sur 30 · arrivée dans 6 min'),
        findsOneWidget,
      );
      expect(find.text('Confirmer le déplacement'), findsOneWidget);
      expect(find.text('Annuler'), findsOneWidget);
    });

    testWidgets('is read by a screen reader: labelled buttons', (tester) async {
      final handle = tester.ensureSemantics();
      await pump(tester, pending: _pending());

      expect(find.bySemanticsLabel('Confirm move'), findsOneWidget);
      expect(find.bySemanticsLabel('Cancel'), findsOneWidget);
      handle.dispose();
    });
  });
}
