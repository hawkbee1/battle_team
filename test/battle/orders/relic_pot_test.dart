import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  late OrderPreCheck preCheck;

  setUpAll(() => preCheck = testPreCheck());

  RelicPot? potOf(RelicView relic, Iterable<UnitView> units) =>
      RelicPot.of(relic: relic, team: 'blue', units: units, preCheck: preCheck);

  group(RelicPot, () {
    test('decision 237 the capture pot shows to its team only: a relic the '
        'host sent no pot of gives nothing', () {
      // Another team may be capturing it: the host tells this team nothing.
      expect(potOf(relicAt(100, 100), [ownUnit('u-1')]), isNull);
    });

    test('RELIC-05 how full the pot is, and the orders that fill it', () {
      final contribution = preCheck.capture.contributionAp;
      final pot = potOf(
        relicAt(
          100,
          100,
          capture: CaptureView(ap: contribution * 3, potAp: contribution * 10),
        ),
        const [],
      )!;

      expect(pot.relicId, 'relic-1');
      expect(pot.filled, closeTo(0.3, 1e-9));
      expect(pot.ordersLeft, 7);
      expect(pot.radiusM, preCheck.capture.radiusM);
      expect(pot.capturedAt, isNull);
    });

    test('RELIC-08 a full pot says when the relic changes hands', () {
      final pot = potOf(
        relicAt(
          100,
          100,
          capture: const CaptureView(
            ap: 50,
            potAp: 50,
            capturedAt: Duration(hours: 2),
          ),
        ),
        const [],
      )!;

      expect(pot.ordersLeft, 0);
      expect(pot.filled, 1);
      expect(pot.capturedAt, const Duration(hours: 2));
    });

    test('RELIC-08 counts the own units and the seen enemies within the '
        'radius, and no others', () {
      final inside = preCheck.capture.radiusM - 1;
      final outside = preCheck.capture.radiusM + 1;
      final pot = potOf(
        relicAt(100, 100, capture: const CaptureView(ap: 5, potAp: 50)),
        [
          ownUnit('u-1', x: 100 + inside),
          ownUnit('u-2', x: 100 + outside),
          ownUnit('u-3', place: UnitPlace.stored),
          redUnit('r-1', x: 100, y: 100 + inside),
          redUnit('r-2', x: 100 + outside),
        ],
      )!;

      expect(pot.ownUnitsNear, 1);
      expect(pot.enemiesNear, 1);
    });

    test('a pot with nothing to fill is full', () {
      final pot = potOf(
        relicAt(100, 100, capture: const CaptureView(ap: 0, potAp: 0)),
        const [],
      )!;

      expect(pot.filled, 1);
    });
  });
}
