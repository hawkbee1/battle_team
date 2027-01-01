import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/surroundings/model/surroundings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/helpers.dart';

void main() {
  /// Where `ownUnit` stands.
  final here = Position.metres(100, 100, 0);

  group(CompassPoint, () {
    test('x grows to the east and y to the south', () {
      for (final (x, y, point) in [
        (100.0, 50.0, CompassPoint.north),
        (150.0, 50.0, CompassPoint.northEast),
        (150.0, 100.0, CompassPoint.east),
        (150.0, 150.0, CompassPoint.southEast),
        (100.0, 150.0, CompassPoint.south),
        (50.0, 150.0, CompassPoint.southWest),
        (50.0, 100.0, CompassPoint.west),
        (50.0, 50.0, CompassPoint.northWest),
      ]) {
        expect(
          CompassPoint.between(here, Position.metres(x, y, 0)),
          equals(point),
          reason: '$x, $y',
        );
      }
    });

    test('a way between two points is the nearest of them', () {
      // 20° east of the north, then 25°, and as much west of it.
      for (final (x, point) in [
        (136.4, CompassPoint.north),
        (146.6, CompassPoint.northEast),
        (63.6, CompassPoint.north),
        (53.4, CompassPoint.northWest),
      ]) {
        expect(
          CompassPoint.between(here, Position.metres(x, 0, 0)),
          equals(point),
          reason: '$x',
        );
      }
    });
  });

  group(Surroundings, () {
    Surroundings around(
      UnitView unit, {
      List<UnitView> units = const [],
      List<RelicView> relics = const [],
    }) => Surroundings.of(unit, from: here, units: units, relics: relics);

    List<String> ids(List<NearbyUnit> units) => [
      for (final near in units) near.unit.unitId,
    ];

    test('lists enemies, relics and friends apart, the nearest first', () {
      final own = ownUnit('u-1');

      final seen = around(
        own,
        units: [
          redUnit('r-far', x: 400),
          own,
          ownUnit('u-3', x: 130),
          hqUnit('red', x: 300),
          redUnit('r-near', x: 110),
          hqUnit('blue', x: 115),
        ],
        relics: [
          relicAt(500, 100, id: 'far'),
          relicAt(100, 90, id: 'near'),
        ],
      );

      expect(ids(seen.enemies), equals(['r-near', 'hq-red', 'r-far']));
      expect(ids(seen.friends), equals(['hq-blue', 'u-3']));
      expect(
        seen.relics.map((near) => near.relic.relicId),
        equals(['near', 'far']),
      );
    });

    test('says how far each is on the ground, whatever its height', () {
      final high = relicAt(130, 140);
      final seen = around(
        ownUnit('u-1'),
        relics: [
          RelicView(
            relicId: high.relicId,
            position: Position.metres(130, 140, 80),
          ),
        ],
      );

      expect(seen.relics.single.distanceM, closeTo(50, 1e-9));
      expect(seen.relics.single.direction, equals(CompassPoint.southEast));
      expect(seen.relics.single.isHere, isFalse);
    });

    test('what stands where the unit does is here', () {
      final seen = around(ownUnit('u-1'), units: [ownUnit('u-2', x: 100.4)]);

      expect(seen.friends.single.isHere, isTrue);
    });

    test('leaves out the dead and who is not on the field', () {
      final red = redUnit('r-1');
      final seen = around(
        ownUnit('u-1'),
        units: [
          ownUnit('u-2', place: UnitPlace.stored),
          UnitView(
            unitId: 'r-dead',
            unitType: red.unitType,
            sectionId: red.sectionId,
            team: red.team,
            hp: 0,
            maxHp: red.maxHp,
            position: red.position,
          ),
        ],
      );

      expect(seen, equals(const Surroundings()));
    });

    test('knows what stands at a place, its coordinates told in whole '
        'metres', () {
      final red = redUnit('r-1', x: 120.5, y: 99.5);
      final mate = ownUnit('u-2', x: 120.4);
      final relic = relicAt(120, 100);
      final seen = around(ownUnit('u-1'), units: [red, mate], relics: [relic]);

      expect(
        seen.at(Position.metres(121, 100, 5)),
        equals((enemy: red, friend: mate, relic: null)),
      );
      expect(
        seen.at(Position.metres(120, 100, 0)),
        equals((enemy: red, friend: mate, relic: relic)),
      );
      expect(
        seen.at(Position.metres(122, 100, 0)),
        equals((enemy: null, friend: null, relic: null)),
      );
    });

    test('compares by what it holds', () {
      Surroundings build(double x) => around(
        ownUnit('u-1'),
        units: [redUnit('r-1', x: x)],
        relics: [relicAt(x, 100)],
      );

      expect(build(120), equals(build(120)));
      expect(build(120), isNot(equals(build(121))));
    });
  });
}
