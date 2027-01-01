import 'package:battle_protocol/battle_protocol.dart' show Position, UnitView;
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/widgets/action_icons.dart';
import 'package:battle_team/battle/widgets/wait_format.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the place menu at [at] of the screen (M7 Issue 17): the actions of
/// [unit] possible at the place the player pressed, each with its AP cost, and
/// what it cannot do there off, with the reason. Completes with the line taken,
/// or null when it was closed (Escape, a tap beside it, Close). The menu is a
/// Material menu, so it is reachable by keyboard and by screen reader.
Future<PlaceOption?> showPlaceMenu({
  required BuildContext context,
  required Offset at,
  required UnitView unit,
  required double? ap,
  required List<PlaceOption> options,
  Position? place,
  String? terrain,
}) {
  final l10n = context.l10n;
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  return showMenu<PlaceOption>(
    context: context,
    semanticLabel: l10n.placeMenuLabel,
    // Grows to the right and down from the point pressed, and the menu keeps
    // itself inside the screen.
    position: RelativeRect.fromLTRB(
      at.dx,
      at.dy,
      overlay.size.width,
      overlay.size.height - at.dy,
    ),
    items: [
      PopupMenuItem<PlaceOption>(
        enabled: false,
        height: 32,
        child: Text(
          l10n.placeMenuTitle(
            unitLabel(l10n, context.read<NamesCubit>().state.names, unit),
            ap == null ? '–' : formatAp(double.parse(ap.toStringAsFixed(1))),
          ),
        ),
      ),
      if (place != null)
        PopupMenuItem<PlaceOption>(
          enabled: false,
          height: 32,
          child: Text(
            l10n.activeUnitPosition(
              '${place.x.round()} m',
              '${place.y.round()} m',
            ),
          ),
        ),
      if (terrain != null)
        PopupMenuItem<PlaceOption>(
          enabled: false,
          height: 32,
          child: Text(l10n.terrainName(terrain)),
        ),
      for (final option in options)
        PopupMenuItem<PlaceOption>(
          value: option,
          enabled: option.isOn,
          child: Row(
            children: [
              Icon(actionIcon(option.action), size: 20),
              const SizedBox(width: 12),
              // The cost at the far end, or under the action when a phone or
              // a large text leaves no room beside it.
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 12),
                      child: Text(switch (option.towardsM) {
                        final metres? => l10n.placeMenuTowards(
                          metres.round().toString(),
                        ),
                        null => l10n.placeMenuItem(
                          option.action.name,
                          option.targetType == null
                              ? ''
                              : l10n.unitTypeName(option.targetType!),
                        ),
                      }),
                    ),
                    Text(switch ((option.refusal, option.costAp)) {
                      (final reason?, _) => l10n.battleRefusal(reason),
                      (_, final cost?) => l10n.placeMenuCost(
                        formatAp(double.parse(cost.toStringAsFixed(1))),
                      ),
                      _ => '',
                    }),
                  ],
                ),
              ),
            ],
          ),
        ),
      PopupMenuItem<PlaceOption>(child: Text(l10n.placeMenuClose)),
    ],
  );
}
