import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart'
    show StoragePlaceRule, UnitsData;

/// Where the storage place of the sections of [team] stands among the
/// [units] the section sees: the unit of [team] whose type is the storage
/// place of the sections in no guild (`storage_place`, HQ-03, HQ-27), the
/// team's HQ; null while the section does not see it or [types] does not
/// know its type. Found by the type's component, never by its ID
/// (decision 265).
Position? storagePlaceOf(
  Iterable<UnitView> units,
  String? team,
  UnitsData types,
) {
  for (final unit in units) {
    if (unit.team == team &&
        types.unitTypes[unit.unitType]?.storagePlace ==
            StoragePlaceRule.sectionsWithoutGuild) {
      return unit.position;
    }
  }
  return null;
}
