import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:battle_team/unit_stats/model/unit_type_stats.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Below this shorter side the stats open as a bottom sheet, as the battle
/// view lays out a phone; above it, as a dialog.
const _phoneShortestSide = 600.0;

/// Opens the stats of [unit], named [name] (M7 Issue 33): a modal bottom
/// sheet on a phone, a dialog on a larger screen. Its type's values come from
/// the `UnitStatsBook` above [context]; the close button, a tap outside or
/// Escape closes it.
Future<void> showUnitStats(
  BuildContext context, {
  required UnitView unit,
  required String name,
}) {
  final sheet = UnitStatsSheet(
    unit: unit,
    name: name,
    type: context.read<UnitStatsBook>().of(unit.unitType),
  );
  if (MediaQuery.sizeOf(context).shortestSide < _phoneShortestSide) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => sheet,
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: sheet,
      ),
    ),
  );
}

/// {@template unit_stats_sheet}
/// The stats of a unit (M7 Issue 33): its name, type and level, then its
/// values and, for each weapon its type may hold, its range, damage, AP a
/// shot and magazine.
///
/// Only what the section knows shows (decision 237): an own unit, whose
/// private state the host sent, has its HP, AP maximum and recovery, sight,
/// XP and the weapon in its slot with its rounds; beside each, in a second
/// column, its type's value when the unit's differs (skills, level). A
/// teammate's unit shows its level and its type's values only. Holds no
/// rule: it lays out the view and the plan's values.
/// {@endtemplate}
class UnitStatsSheet extends StatelessWidget {
  /// {@macro unit_stats_sheet}
  const new({
    required this.unit,
    required this.name,
    required this.type,
    super.key,
  });

  /// The unit.
  final UnitView unit;

  /// Its name, as the section's names give it.
  final String name;

  /// Its type's values; null for a type the plan does not have.
  final UnitTypeStats? type;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final private = unit.private;
    final rows = _rows(l10n, private);
    final twoColumns = rows.any((row) => row.differs);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 8, 20),
        // The close button over the texts, not among them: a click on it is
        // never the start of a selection.
        child: Stack(
          children: [
            CopyableArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Level with the close button, and clear of it.
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(
                      0,
                      10,
                      48,
                      10,
                    ),
                    child: Text(name, style: theme.textTheme.titleLarge),
                  ),
                  Text(l10n.unitTypeName(unit.unitType)),
                  if (unit.level case final level?)
                    Text(l10n.activeUnitLevel(level)),
                  if (private != null)
                    Text(l10n.activeUnitXp(_number(private.xpEarned))),
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Table(
                      columnWidths: const {0: FlexColumnWidth(3)},
                      defaultColumnWidth: const FlexColumnWidth(2),
                      children: [
                        if (twoColumns)
                          TableRow(
                            children: [
                              const SizedBox.shrink(),
                              _Head(l10n.unitStatsThisUnit),
                              _Head(l10n.unitStatsItsType),
                            ],
                          ),
                        for (final row in rows)
                          TableRow(
                            children: [
                              _Cell(row.label),
                              if (twoColumns) ...[
                                _Cell(row.unit ?? ''),
                                _Cell(row.type ?? ''),
                              ] else
                                _Cell(row.unit ?? row.type ?? ''),
                            ],
                          ),
                      ],
                    ),
                  ),
                  if (type == null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(l10n.unitStatsUnknownType),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    l10n.unitStatsWeapons,
                    style: theme.textTheme.titleSmall,
                  ),
                  ..._weapons(l10n, private),
                ],
              ),
            ),
            const PositionedDirectional(top: 0, end: 0, child: CloseButton()),
          ],
        ),
      ),
    );
  }

  /// The values, each with the unit's when the host sent it and its
  /// type's when the plan has it.
  List<_Row> _rows(AppLocalizations l10n, UnitPrivate? private) {
    final type = this.type;
    return [
      if (private != null || type != null)
        _Row(
          label: l10n.unitStatsHp,
          unit: private == null
              ? null
              : l10n.unitStatsOutOf(_number(unit.hp), _number(unit.maxHp)),
          type: type == null ? null : _number(type.hp),
          differs: private != null && type != null && unit.maxHp != type.hp,
        ),
      if (private != null || type != null)
        _Row(
          label: l10n.unitStatsApMax,
          unit: private == null ? null : _number(private.ap.max),
          type: type == null ? null : _number(type.apMax),
          differs:
              private != null && type != null && private.ap.max != type.apMax,
        ),
      if (private != null)
        _Row(
          label: l10n.unitStatsApRecovery,
          unit: l10n.unitStatsApPerHour(_number(private.ap.perHour)),
        ),
      if (type != null) ...[
        _Row(
          label: l10n.unitStatsSpeed,
          type: l10n.unitStatsMetresPerSecond(_number(type.moveSpeedMps)),
        ),
        _Row(
          label: l10n.unitStatsApPerMetre,
          type: l10n.unitStatsApPerMetreValue(_number(type.apPerM)),
        ),
      ],
      if (private != null || type != null)
        _Row(
          label: l10n.unitStatsSight,
          unit: private == null
              ? null
              : l10n.unitStatsMetres(_number(private.sightRangeM)),
          type: type == null
              ? null
              : l10n.unitStatsMetres(_number(type.sightM)),
          differs:
              private != null &&
              type != null &&
              private.sightRangeM != type.sightM,
        ),
      if (type != null) ...[
        _Row(
          label: l10n.unitStatsCamouflage,
          type: l10n.unitStatsMetres(_number(type.camouflageM)),
        ),
        if (type.buyLevel case final level?)
          _Row(label: l10n.unitStatsBuyLevel, type: '$level'),
      ],
    ];
  }

  /// Each weapon the type may hold, the one in the unit's slot and the one
  /// it comes with marked; for an own unit, the rounds in its magazine.
  List<Widget> _weapons(AppLocalizations l10n, UnitPrivate? private) {
    final weapons = type?.weapons ?? const <WeaponStats>[];
    if (weapons.isEmpty) return [Text(l10n.battleNoWeapon)];
    return [
      for (final weapon in weapons)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                [
                  l10n.battleWeapon(weapon.id),
                  if (private != null && unit.weapon == weapon.id)
                    l10n.unitStatsInSlot,
                  if (type?.defaultWeapon == weapon.id) l10n.unitStatsDefault,
                ].join(' · '),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                l10n.unitStatsWeapon(
                  _number(weapon.rangeM),
                  _number(weapon.damage),
                  _number(weapon.apPerShot),
                  weapon.magazine,
                ),
              ),
              if (private != null && unit.weapon == weapon.id)
                Text(
                  l10n.battleRounds('${private.rounds}', '${weapon.magazine}'),
                ),
            ],
          ),
        ),
    ];
  }
}

/// One line of the table: what it is, the unit's value, its type's, and
/// whether they differ.
final class _Row {
  const new({required this.label, this.unit, this.type, this.differs = false});

  final String label;

  final String? unit;

  final String? type;

  final bool differs;
}

class _Head extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Text(
      text,
      style: const TextStyle(fontSize: 12, color: Colors.white70),
    ),
  );
}

class _Cell extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Text(text),
  );
}

/// [value] with one decimal, or none when whole.
String _number(double value) => value.toStringAsFixed(value % 1 == 0 ? 0 : 1);
