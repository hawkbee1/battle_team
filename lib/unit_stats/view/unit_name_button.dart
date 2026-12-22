import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/unit_stats/view/unit_stats_sheet.dart';
import 'package:material_ui/material_ui.dart';

/// {@template unit_name_button}
/// A unit's [label], in its card's title [style], as a button that opens the
/// stats of the unit named [name] (`showUnitStats`, M7 Issue 33).
/// {@endtemplate}
class UnitNameButton extends StatelessWidget {
  /// {@macro unit_name_button}
  const new({
    required this.unit,
    required this.name,
    this.label,
    this.style,
    super.key,
  });

  /// The unit.
  final UnitView unit;

  /// Its name, as the card writes it.
  final String name;

  /// What the button reads, when the card writes more than the name (its
  /// type beside it); the name when null.
  final String? label;

  /// The title style of the card.
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => TextButton(
    style: TextButton.styleFrom(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: AlignmentDirectional.centerStart,
    ),
    onPressed: () => showUnitStats(context, unit: unit, name: name),
    child: Tooltip(
      message: context.l10n.unitStatsOpen(name),
      child: Text(label ?? name, style: style),
    ),
  );
}
