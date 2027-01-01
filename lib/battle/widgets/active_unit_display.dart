import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/teammate_card.dart';
import 'package:battle_team/battle/widgets/unit_card.dart';
import 'package:battle_team/battle/widgets/unit_meter.dart';
import 'package:battle_team/battle/widgets/unit_vitals.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/storage/widgets/deploy_icon_button.dart';
import 'package:battle_team/unit_stats/view/unit_name_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// {@template active_unit_display}
/// What a phone shows of the player and of the selected unit, in the top left
/// corner, and can fold: the battle and the team, the player and the section,
/// the section's level (UNIT-15), the guild when the player has one, then
/// the selected unit by its name and type (decisions 260, 261, each with a
/// rename button; the name opens its stats, M7 Issue 33) with its place on
/// the map (or whether it is stored, carried or a prisoner), its HP, its AP,
/// its morale, its level (UNIT-47) and the XP it has earned, or the team's
/// HQ when it is the selection (`UnitCard`, HQ-09, decision 263). Beside the
/// unit's name, a button centres the view on it while it is on the field, and
/// a stored unit of the section has the one that deploys it
/// (`DeployIconButton`); one that can act has the button that lists what is
/// around it. Folded, it keeps the first line and the unit's type.
///
/// Holds no rule: it shows what the section's view says, and only of the
/// section's own unit (decision 237). [panel] puts a child in the view's panel
/// look.
/// {@endtemplate}
class ActiveUnitDisplay extends StatefulWidget {
  /// {@macro active_unit_display}
  const new({
    required this.battleName,
    required this.panel,
    this.playerName,
    this.guildName,
    this.onCentre,
    this.onSurroundings,
    super.key,
  });

  /// The battle's name.
  final String battleName;

  /// The player's name; null when the account's is not known.
  final String? playerName;

  /// The name of the player's guild; null when the player has none.
  final String? guildName;

  /// Wraps a child in the view's panel look.
  final Widget Function(Widget child) panel;

  /// Looks at a place from above; the display offers its centre button, for
  /// the selected unit's position, only for a unit on the field, and none
  /// when this is null.
  final void Function(Position at)? onCentre;

  /// Lists what is around the selected unit; no button for it when this is
  /// null.
  final VoidCallback? onSurroundings;

  @override
  State<ActiveUnitDisplay> createState() => _ActiveUnitDisplayState();
}

class _ActiveUnitDisplayState extends State<ActiveUnitDisplay> {
  static const _bold = TextStyle(fontWeight: FontWeight.bold);

  bool _open = true;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final names = context.watch<NamesCubit>().state.names;
    final unit = state.selected;
    final team = state.team;
    final section = state.sectionId;
    final player = widget.playerName;
    final guild = widget.guildName;
    final heading = Text(
      team == null
          ? widget.battleName
          : l10n.activeUnitBattleTeam(widget.battleName, team),
      style: const TextStyle(fontWeight: FontWeight.bold),
    );
    final label = unit == null
        ? l10n.activeUnitNone
        : unitLabel(l10n, names, unit);
    // A unit its team owns (the HQ) has its own card, and no name.
    final teamOwned = unit?.isTeamOwned ?? false;
    // A teammate's unit is seen, never ordered nor renamed (decision 270).
    final teammate = unit != null && state.isTeammate(unit);
    return widget.panel(
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            button: true,
            label: _open ? l10n.activeUnitCollapse : l10n.activeUnitExpand,
            excludeSemantics: true,
            onTap: _toggle,
            // Focusable, so that a keyboard and a switch reach it, and as
            // tall as a finger.
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                onTap: _toggle,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(child: heading),
                      const SizedBox(width: 4),
                      Icon(
                        _open ? Icons.expand_less : Icons.expand_more,
                        size: 20,
                        color: Colors.white70,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (!_open) Text(label),
          if (_open) ...[
            if (section case final section?)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: Text(
                      player == null
                          ? names.sectionName(section)
                          : l10n.activeUnitPlayerSection(
                              player,
                              names.sectionName(section),
                            ),
                    ),
                  ),
                  RenameButton(
                    sectionId: section,
                    current: names.sectionName(section),
                  ),
                ],
              ),
            if (state.sectionLevel case final level?)
              Text(l10n.activeUnitSectionLevel(level)),
            if (guild != null) Text(l10n.activeUnitGuild(guild)),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: unit == null
                      ? Text(label, style: _bold)
                      : Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: UnitNameButton(
                            unit: unit,
                            name: unitName(l10n, names, unit),
                            label: label,
                            style: _bold,
                          ),
                        ),
                ),
                if (unit != null && !teamOwned && !teammate && section != null)
                  RenameButton(
                    sectionId: section,
                    unitId: unit.unitId,
                    current: names.unitName(section, unit.unitId),
                  ),
                if (_centreAt(unit) case final at?)
                  IconButton(
                    tooltip: l10n.unitsCentreOn(label),
                    icon: const Icon(Icons.my_location, size: 20),
                    color: Colors.white70,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => widget.onCentre!(at),
                  ),
                if (widget.onSurroundings case final open?
                    when state.canAct(unit))
                  IconButton(
                    tooltip: l10n.surroundingsTitle(label),
                    icon: const Icon(surroundingsIcon, size: 20),
                    color: Colors.white70,
                    visualDensity: VisualDensity.compact,
                    onPressed: open,
                  ),
                if (unit != null &&
                    state.orders(unit) &&
                    unit.private?.place == UnitPlace.stored)
                  DeployIconButton(unit: unit, compact: true),
              ],
            ),
            if (unit != null)
              if (teamOwned)
                UnitCard(unit: unit, titled: false)
              else if (teammate)
                TeammateCard(unit: unit, titled: false)
              else
                ..._unit(l10n, state, unit),
          ],
        ],
      ),
    );
  }

  /// Where the centre button looks: the unit's position when it is on the
  /// field, null when it has none or there is nothing to call.
  Position? _centreAt(UnitView? unit) {
    if (widget.onCentre == null || unit == null) return null;
    final place = unit.private?.place;
    return place == null || place == UnitPlace.deployed ? unit.position : null;
  }

  void _toggle() => setState(() => _open = !_open);

  List<Widget> _unit(AppLocalizations l10n, BattleState state, UnitView unit) {
    final ap = state.ap[unit.unitId];
    final morale = unit.private?.morale;
    final xp = unit.private?.xpEarned;
    return [
      Text(_where(l10n, unit)),
      UnitVitals(unit: unit, ap: ap),
      if (morale != null)
        UnitMeter(
          label: l10n.activeUnitMorale(morale.toStringAsFixed(0)),
          value: morale / 100,
          color: const Color(0xFFE0B25A),
        ),
      if (unit.level case final level?) Text(l10n.activeUnitLevel(level)),
      if (xp != null)
        Text(l10n.activeUnitXp(formatAp(double.parse(xp.toStringAsFixed(1))))),
    ];
  }

  /// Where the unit is: its coordinates on the map, or why it has none.
  String _where(AppLocalizations l10n, UnitView unit) {
    final place = unit.private?.place;
    final at = unit.position;
    if (at != null && (place == null || place == UnitPlace.deployed)) {
      return l10n.activeUnitPosition('${at.x.round()} m', '${at.y.round()} m');
    }
    return l10n.activeUnitPlace(place?.name ?? 'other');
  }
}
