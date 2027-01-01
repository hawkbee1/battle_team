import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/clock/bloc/battle_clock_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/surroundings/model/surroundings.dart';
import 'package:battle_team/surroundings/widgets/place_form.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

/// Opens the list of what is around the selected unit, on the map of
/// [surface]; the place the player chooses there opens its place menu.
Future<void> showSurroundings(
  BuildContext context, {
  required TerrainSurface surface,
}) async {
  final battle = context.read<BattleBloc>();
  final clock = context.read<BattleClockBloc>();
  final names = context.read<NamesCubit>();
  final chosen = await showDialog<BattlePlaceMenuOpened>(
    context: context,
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: battle),
        BlocProvider.value(value: clock),
        BlocProvider.value(value: names),
      ],
      child: SurroundingsDialog(surface: surface),
    ),
  );
  if (chosen == null || battle.isClosed) return;
  battle.add(chosen);
}

/// {@template surroundings_dialog}
/// What is around the selected unit, in words: for a player who does not see
/// the map, or cannot point at it. The enemies, the relics and the friends the
/// section sees (decision 237), the nearest first, each with its distance, its
/// direction and its coordinates, and two fields for the coordinates of any
/// other place. Each line is a button, which pops the [BattlePlaceMenuOpened]
/// of its place.
///
/// It follows the battle while it is open, and says so when the unit can no
/// longer act or the host is lost: nothing it lists could then be chosen. A
/// unit that moves is listed at the place it goes to, where it stands for the
/// host from the start of its move (decision 236), and the line says it is on
/// its way.
/// {@endtemplate}
class SurroundingsDialog extends StatelessWidget {
  /// {@macro surroundings_dialog}
  const new({required this.surface, super.key});

  /// The ground of the map.
  final TerrainSurface surface;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final unit = state.selected;
    final from = unit?.position;
    final names = context.watch<NamesCubit>().state.names;
    return AlertDialog(
      scrollable: true,
      constraints: const BoxConstraints(maxWidth: 480),
      title: Text(
        unit == null
            ? l10n.activeUnitNone
            : l10n.surroundingsTitle(unitLabel(l10n, names, unit)),
      ),
      content: switch (from) {
        _ when state.status != BattleStatus.playing => _Instead(
          l10n.battleStatus(state.status.name),
        ),
        final from? when unit != null && state.canAct(unit) => _Around(
          unit: unit,
          from: from,
          around: Surroundings.of(
            unit,
            from: from,
            units: state.units.values,
            relics: state.relics,
          ),
          surface: surface,
        ),
        _ => _Instead(l10n.surroundingsGone),
      },
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.surroundingsClose),
        ),
      ],
    );
  }
}

/// Why there is no list, said as it goes.
class _Instead extends StatelessWidget {
  const new(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, liveRegion: true, child: Text(text));
}

/// The list. Its parts have keys: a part that changes takes neither the
/// coordinates being typed nor the place of a screen reader from the others.
class _Around extends StatelessWidget {
  const new({
    required this.unit,
    required this.from,
    required this.around,
    required this.surface,
  });

  final UnitView unit;
  final Position from;
  final Surroundings around;
  final TerrainSurface surface;

  /// Closes the list and opens the actions at [place], on what stands there:
  /// [enemy] or [friend] when the player chose one among others.
  void _open(
    BuildContext context,
    Position place, {
    UnitView? enemy,
    UnitView? friend,
  }) {
    final there = around.at(place);
    Navigator.of(context).pop(
      BattlePlaceMenuOpened(
        place,
        unitAt: friend ?? there.friend,
        enemyAt: enemy ?? there.enemy,
        relicAt: there.relic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final names = context.watch<NamesCubit>().state.names;
    final time = context.watch<BattleClockBloc>().state;
    Widget line(NearbyUnit near, String title, VoidCallback onTap) => _Line(
      key: ValueKey(near.unit.unitId),
      title: title,
      details: [
        _where(l10n, near),
        l10n.surroundingsHp(
          near.unit.hp.toStringAsFixed(0),
          near.unit.maxHp.toStringAsFixed(0),
        ),
        if ((near.unit.movingUntil, time) case (final until?, final now?)
            when until > now)
          l10n.surroundingsMoving,
      ],
      onTap: onTap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.surroundingsHere('${from.x.round()}', '${from.y.round()}')),
        _Heading(
          key: const ValueKey('enemies'),
          l10n.surroundingsEnemies(around.enemies.length),
        ),
        for (final near in around.enemies)
          line(
            near,
            l10n.surroundingsEnemy(
              unitLabel(l10n, names, near.unit),
              near.unit.team,
            ),
            () => _open(context, near.at, enemy: near.unit),
          ),
        _Heading(
          key: const ValueKey('relics'),
          l10n.surroundingsRelics(around.relics.length),
        ),
        for (final near in around.relics)
          _Line(
            key: ValueKey(near.relic.relicId),
            // `relic-2` is said "Relic 2".
            title: l10n.surroundingsRelic(
              near.relic.relicId.replaceFirst('relic-', ''),
            ),
            details: [
              _where(l10n, near),
              l10n.surroundingsHeld(switch (near.relic.owner) {
                null => 'nobody',
                final owner when owner == unit.team => 'own',
                _ => 'other',
              }, near.relic.owner ?? ''),
            ],
            onTap: () => _open(context, near.at),
          ),
        _Heading(key: const ValueKey('place'), l10n.surroundingsPlace),
        PlaceForm(
          key: const ValueKey('coordinates'),
          widthM: surface.widthM,
          depthM: surface.depthM,
          onPlace: (x, y) =>
              _open(context, Position.metres(x, y, surface.heightAt(x, y))),
        ),
        // The last: the longest, and the least pressing.
        _Heading(
          key: const ValueKey('friends'),
          l10n.surroundingsFriends(around.friends.length),
        ),
        for (final near in around.friends)
          line(
            near,
            unitLabel(l10n, names, near.unit),
            () => _open(context, near.at, friend: near.unit),
          ),
      ],
    );
  }

  /// The distance, the direction and the coordinates of [near].
  String _where(AppLocalizations l10n, Nearby near) => l10n.surroundingsWhere(
    near.isHere ? 'here' : near.direction.name,
    '${near.distanceM.round()}',
    '${near.at.x.round()}',
    '${near.at.y.round()}',
  );
}

/// The title of a part of the list, which a screen reader jumps to.
class _Heading extends StatelessWidget {
  const new(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

/// One thing of the list: a button, read as one text.
class _Line extends StatelessWidget {
  const new({
    required this.title,
    required this.details,
    required this.onTap,
    super.key,
  });

  final String title;
  final List<String> details;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(details.join(', ')),
    onTap: onTap,
  );
}
