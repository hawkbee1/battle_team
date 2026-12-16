import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/model/battle_names.dart';

/// The [unit] in words: its name and its type's (decision 260), for any
/// unit the screen shows, an enemy's included.
String unitLabel(AppLocalizations l10n, BattleNames names, UnitView unit) =>
    l10n.unitNamed(
      names.unitName(unit.sectionId, unit.unitId),
      l10n.unitTypeName(unit.unitType),
    );
