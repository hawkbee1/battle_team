import 'package:battle_rules/battle_rules.dart'
    show drawnSectionName, drawnUnitName;
import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(BattleNames, () {
    const names = BattleNames({
      's-1': SectionNames(name: 'Blue One', units: {'u-1': 'Big Joe'}),
      's-2': SectionNames(),
    });

    test('UNIT-46 a section shows the name its player gave it', () {
      expect(names.sectionName('s-1'), equals('Blue One'));
    });

    test('UNIT-46 a section with no name given shows its drawn one', () {
      expect(names.sectionName('s-2'), equals(drawnSectionName('s-2')));
      expect(names.sectionName('s-9'), equals(drawnSectionName('s-9')));
    });

    test('UNIT-45 a unit shows the name its player gave it', () {
      expect(names.unitName('s-1', 'u-1'), equals('Big Joe'));
    });

    test('UNIT-45 a unit with no name given shows its drawn one', () {
      expect(names.unitName('s-1', 'u-2'), equals(drawnUnitName('u-2')));
      expect(names.unitName('s-9', 'u-1'), equals(drawnUnitName('u-1')));
    });

    test('withSection replaces the names of one section only', () {
      final renamed = names.withSection(
        's-1',
        const SectionNames(name: 'Blue Two'),
      );

      expect(renamed.sectionName('s-1'), equals('Blue Two'));
      expect(renamed.unitName('s-1', 'u-1'), equals(drawnUnitName('u-1')));
      expect(renamed.sections['s-2'], equals(names.sections['s-2']));
    });

    test('compares by value', () {
      expect(
        const BattleNames({'s-1': SectionNames(name: 'A')}),
        equals(const BattleNames({'s-1': SectionNames(name: 'A')})),
      );
    });
  });
}
