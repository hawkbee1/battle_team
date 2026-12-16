import 'package:battle_rules/battle_rules.dart'
    show drawnSectionName, drawnUnitName;
import 'package:equatable/equatable.dart';

/// {@template section_names}
/// The names a player gave his section and its units; null and absent ones
/// are drawn (decisions 260, 261).
/// {@endtemplate}
final class SectionNames extends Equatable {
  /// {@macro section_names}
  const new({this.name, this.units = const {}});

  /// The section's name; null for the drawn one.
  final String? name;

  /// Its units' names, by unit ID.
  final Map<String, String> units;

  @override
  List<Object?> get props => [name, units];
}

/// {@template battle_names}
/// The names of a battle's sections and units, both teams (decisions 260,
/// 261): those the players gave, by section ID; every other is drawn from
/// its ID, the same on every device. Empty, it gives only drawn names.
/// {@endtemplate}
final class BattleNames extends Equatable {
  /// {@macro battle_names}
  const new([this.sections = const {}]);

  /// The names given, by section ID.
  final Map<String, SectionNames> sections;

  /// The name of the section [sectionId].
  String sectionName(String sectionId) =>
      sections[sectionId]?.name ?? drawnSectionName(sectionId);

  /// The name of the unit [unitId] of the section [sectionId].
  String unitName(String sectionId, String unitId) =>
      sections[sectionId]?.units[unitId] ?? drawnUnitName(unitId);

  /// These names with those of the section [sectionId] replaced by [names].
  BattleNames withSection(String sectionId, SectionNames names) =>
      BattleNames({...sections, sectionId: names});

  @override
  List<Object?> get props => [sections];
}
