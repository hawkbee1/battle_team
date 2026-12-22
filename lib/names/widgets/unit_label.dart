import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/model/battle_names.dart';

/// The [unit] in words: its name and its type's (decision 260), for any
/// unit the screen shows, an enemy's included. A unit its team owns, which
/// no section names (the HQ), is its type's name alone (Q-HQ-19).
String unitLabel(AppLocalizations l10n, BattleNames names, UnitView unit) =>
    switch (unit.sectionId) {
      final section? => l10n.unitNamed(
        names.unitName(section, unit.unitId),
        l10n.unitTypeName(unit.unitType),
      ),
      null => l10n.unitTypeName(unit.unitType),
    };

/// The [unit]'s name alone (decision 260); a unit its team owns, which no
/// section names (the HQ), has its type's name (Q-HQ-19).
String unitName(AppLocalizations l10n, BattleNames names, UnitView unit) =>
    switch (unit.sectionId) {
      final section? => names.unitName(section, unit.unitId),
      null => l10n.unitTypeName(unit.unitType),
    };
