import 'dart:math' as math;

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/widgets/transfer_hq_dialog.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/shop/widgets/shop_panel.dart';
import 'package:battle_team/storage/cubit/storage_cubit.dart';
import 'package:battle_team/storage/widgets/storage_panel.dart';
import 'package:battle_team/storage/widgets/store_button.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// The tabs of the side panel, in the order they show.
enum SideTab {
  /// The section's units on the field.
  units,

  /// The section's stored units.
  storage,

  /// What the section can buy.
  shop,
}

/// {@template side_panel}
/// The side panel of the battle view, one panel with a tab bar: **Units**
/// (the section's units on the field with their HP and AP, a button to centre
/// the view on each, which selects it, and one to store it; and the team's
/// HQ, with its own centre button and, for its manager only, the button that
/// moves it), **Storage** (its stored units, with the button that deploys each
/// while the section has room on the field) and **Shop**. The tabs say how
/// many units the section has on the field and in storage, and how many it
/// can. The bodies are the panels of the storage (M7 Issue 6) and of the
/// shop (M7 Issue 7); this holds no rule, and shows only the section's own
/// units (HQ-29, decision 237).
///
/// No taller than its `maxHeight`: the tab bar stays, the body scrolls. It
/// draws no background: the view puts it in its panel.
/// {@endtemplate}
class SidePanel extends StatefulWidget {
  /// {@macro side_panel}
  const new({
    required this.maxHeight,
    required this.onCentreAll,
    required this.onCentreUnit,
    super.key,
  });

  /// The most height the panel takes.
  final double maxHeight;

  /// Looks at the section's units again.
  final VoidCallback onCentreAll;

  /// Looks at the place where a unit on the field stands.
  final void Function(Position at) onCentreUnit;

  @override
  State<SidePanel> createState() => _SidePanelState();
}

class _SidePanelState extends State<SidePanel>
    with SingleTickerProviderStateMixin {
  late final TabController _controller = TabController(
    length: SideTab.values.length,
    vsync: this,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: math.max(120, widget.maxHeight)),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabBar(
              controller: _controller,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white60,
              labelPadding: const EdgeInsets.symmetric(horizontal: 4),
              dividerColor: Colors.transparent,
              tabs: [
                Tab(
                  child:
                      BlocSelector<
                        StorageCubit,
                        StorageState,
                        SectionCapacity?
                      >(
                        selector: (state) => state.capacity,
                        builder: (context, capacity) => Text(switch (capacity) {
                          final full? => l10n.sideUnitsCount(
                            full.active,
                            full.activeMax,
                          ),
                          null => l10n.sideUnits,
                        }),
                      ),
                ),
                Tab(
                  child:
                      BlocSelector<
                        StorageCubit,
                        StorageState,
                        SectionCapacity?
                      >(
                        selector: (state) => state.capacity,
                        builder: (context, capacity) => Text(switch (capacity) {
                          final full? => l10n.storageOpen(
                            full.stored,
                            full.storedMax,
                          ),
                          null => l10n.storageTab,
                        }),
                      ),
                ),
                Tab(text: l10n.shopOpen),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(top: 8),
                child: ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) =>
                      switch (SideTab.values[_controller.index]) {
                        SideTab.units => _UnitsTab(
                          onCentreAll: widget.onCentreAll,
                          onCentreUnit: widget.onCentreUnit,
                        ),
                        SideTab.storage =>
                          BlocSelector<BattleCubit, BattleState, String?>(
                            selector: (state) => state.selectedId,
                            builder: (context, selectedId) => StoragePanel(
                              selectedId: selectedId,
                              onSelect: context.read<BattleCubit>().select,
                            ),
                          ),
                        SideTab.shop =>
                          BlocSelector<BattleCubit, BattleState, UnitView?>(
                            selector: (state) => state.selected,
                            builder: (context, selected) =>
                                ShopPanel(selected: selected),
                          ),
                      },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The section's units on the field: a tap on the unit selects it, a button
/// centres the view on it, and selects it too, and another stores it
/// (`StoreButton`). Then the HQ of the team (`_HqRow`).
class _UnitsTab extends StatelessWidget {
  const new({required this.onCentreAll, required this.onCentreUnit});

  final VoidCallback onCentreAll;
  final void Function(Position at) onCentreUnit;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // The cubit looks at the AP again as time goes.
    return BlocBuilder<BattleCubit, BattleState>(
      builder: (context, state) {
        final active = [
          for (final unit in state.sectionUnits)
            if (unit.private?.place != UnitPlace.stored) unit,
        ];
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextButton(onPressed: onCentreAll, child: Text(l10n.battleCentre)),
            if (state.ownHq case final hq?)
              _HqRow(
                hq: hq,
                ap: state.hqAp,
                managed: state.managesHq,
                moving: state.hqMove,
                healing: state.hqHeal,
                onCentre: () => onCentreUnit(hq.position),
                onMove: () => context.read<BattleCubit>().toggleHqMove(),
                onHeal: () => context.read<BattleCubit>().toggleHqHeal(),
                onTransfer: () => _transferHq(context, state.allySections),
              ),
            if (active.isEmpty) Text(l10n.unitsEmpty),
            for (final unit in active)
              _UnitRow(
                unit: unit,
                ap: state.ap[unit.unitId],
                selected: unit.unitId == state.selectedId,
                onSelect: () => context.read<BattleCubit>().select(unit.unitId),
                onCentre: switch (unit.position) {
                  final at? => () {
                    context.read<BattleCubit>().select(unit.unitId);
                    onCentreUnit(at);
                  },
                  null => null,
                },
              ),
          ],
        );
      },
    );
  }
}

/// Asks which section the HQ goes to, then hands it over (HQ-51).
Future<void> _transferHq(BuildContext context, List<String> sections) async {
  final cubit = context.read<BattleCubit>();
  final section = await pickHqSection(
    context,
    sections: sections,
    names: context.read<NamesCubit>().state.names,
  );
  if (section == null || cubit.isClosed) return;
  await cubit.transferHq(section);
}

/// The HQ of the player's team: its hit points and AP, a button to centre the
/// view on it and, for the player who manages it, the ones that arm the next
/// tap on the ground to move it there (HQ-10) and the next tap on a unit to
/// heal it (HQ-50), and the one that hands it to another section (HQ-51).
class _HqRow extends StatelessWidget {
  const new({
    required this.hq,
    required this.ap,
    required this.managed,
    required this.moving,
    required this.healing,
    required this.onCentre,
    required this.onMove,
    required this.onHeal,
    required this.onTransfer,
  });

  final HqView hq;
  final double? ap;
  final bool managed;
  final bool moving;
  final bool healing;
  final VoidCallback onCentre;
  final VoidCallback onMove;
  final VoidCallback onHeal;
  final VoidCallback onTransfer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          l10n.unitsHq(
            hq.hp.toStringAsFixed(0),
            hq.maxHp.toStringAsFixed(0),
            ap?.toStringAsFixed(1) ?? '–',
          ),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: l10n.unitsCentreOnHq,
              onPressed: onCentre,
              icon: const Icon(Icons.my_location, size: 20),
            ),
            if (managed)
              TextButton(
                onPressed: onMove,
                child: Text(
                  l10n.unitsMoveHq,
                  style: TextStyle(
                    fontWeight: moving ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            if (managed)
              TextButton(
                onPressed: onHeal,
                child: Text(
                  l10n.unitsHealHq,
                  style: TextStyle(
                    fontWeight: healing ? FontWeight.bold : FontWeight.normal,
                  ),
                ),
              ),
            if (managed)
              TextButton(
                onPressed: onTransfer,
                child: Text(l10n.unitsTransferHq),
              ),
          ],
        ),
        if (moving) Text(l10n.unitsMoveHqHelp),
        if (healing) Text(l10n.unitsHealHqHelp),
      ],
    );
  }
}

class _UnitRow extends StatelessWidget {
  const new({
    required this.unit,
    required this.ap,
    required this.selected,
    required this.onSelect,
    required this.onCentre,
  });

  final UnitView unit;
  final double? ap;
  final bool selected;
  final VoidCallback onSelect;

  /// Null for a unit that is not on the field: nowhere to look at.
  final VoidCallback? onCentre;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextButton(
          onPressed: onSelect,
          child: Text(
            l10n.storageUnit(
              unit.unitType,
              unit.hp.toStringAsFixed(0),
              unit.maxHp.toStringAsFixed(0),
              ap?.toStringAsFixed(1) ?? '–',
            ),
            style: TextStyle(
              fontWeight: selected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        ),
        // A wrap: the store button's label and hint are longer in some
        // languages than the panel is wide.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            IconButton(
              tooltip: l10n.unitsCentreOn(unit.unitType),
              onPressed: onCentre,
              icon: const Icon(Icons.my_location, size: 20),
            ),
            StoreButton(unit: unit),
          ],
        ),
      ],
    );
  }
}
