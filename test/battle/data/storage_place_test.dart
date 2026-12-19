import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/storage_place.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/units.dart';

void main() {
  group(storagePlaceOf, () {
    final units = {
      for (final unit in [
        hqUnit('blue', x: 10, y: 20),
        ownUnit('camp-1', type: 'encampment', x: 30, y: 40),
        hqUnit('red', x: 500, y: 600),
      ])
        unit.unitId: unit,
    };

    test("HQ-03 is the team's HQ the host names", () {
      expect(
        storagePlaceOf('hq-blue', units),
        equals(Position.metres(10, 20, 0)),
      );
    });

    test("HQ-27 is the guild's camp the host names", () {
      expect(
        storagePlaceOf('camp-1', units),
        equals(Position.metres(30, 40, 0)),
      );
    });

    test('is none while the host names none', () {
      expect(storagePlaceOf(null, units), isNull);
    });

    test('is none while the section does not see it', () {
      expect(storagePlaceOf('camp-2', units), isNull);
    });
  });
}
