import 'package:battle_rules/battle_rules.dart' show drawnUnitName;
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/fake_host.dart';
import '../../helpers/helpers.dart';

void main() {
  group('unitLabel', () {
    late AppLocalizations l10n;

    setUp(() async {
      l10n = await AppLocalizations.delegate.load(const Locale('en'));
    });

    const names = BattleNames({
      's-blue': SectionNames(units: {'u-1': 'Big Joe'}),
      's-teal': SectionNames(units: {'t-1': 'Mate'}),
      's-red': SectionNames(units: {'r-1': 'Red Baron'}),
    });

    test("UNIT-45 names the player's own unit", () {
      expect(
        unitLabel(l10n, names, ownUnit('u-1')),
        equals('Big Joe (Soldier)'),
      );
    });

    test("UNIT-45 names a teammate's unit by its section's names", () {
      expect(
        unitLabel(l10n, names, ownUnit('t-1', sectionId: 's-teal')),
        equals('Mate (Soldier)'),
      );
    });

    test("UNIT-45 names an enemy's unit (designer, 2026-12-16)", () {
      expect(unitLabel(l10n, names, redSoldier), equals('Red Baron (Soldier)'));
    });

    test('UNIT-45 a unit with no name given shows its drawn one', () {
      expect(
        unitLabel(l10n, const BattleNames(), ownUnit('u-2')),
        equals('${drawnUnitName('u-2')} (Soldier)'),
      );
    });

    test('Q-HQ-19 a unit no section owns, the HQ, is its type alone', () {
      expect(unitLabel(l10n, names, hqUnit('blue')), equals('HQ'));
    });

    test('Q-HQ-19 is its type alone in French', () async {
      final fr = await AppLocalizations.delegate.load(const Locale('fr'));

      expect(unitLabel(fr, names, hqUnit('red')), equals('QG'));
    });
  });
}
