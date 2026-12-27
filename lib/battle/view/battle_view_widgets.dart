part of 'battle_view.dart';

/// Where the player stands and the help, beside each other.
class _Header extends StatelessWidget {
  const new({required this.help});

  final String help;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final team = state.team;
    final section = state.sectionId;
    // Announced as it changes: the connection lost, back, stopped, the
    // battle over.
    final text = Semantics(
      liveRegion: true,
      child: Text(
        [
          l10n.battleStatus(state.status.name),
          if (team != null && section != null)
            l10n.battlePlayingAs(team, section),
          if (state.stopReason case final reason?)
            l10n.battleStopReason(reason.name),
          if (state.ended) l10n.battleLogEnded,
        ].join('\n'),
      ),
    );
    // The battle's log (M7.18, decision 249): the whole log once it has
    // ended, the section's so far, cut to what it learned, while it runs.
    final status = state.battleId == null
        ? text
        : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              text,
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                onPressed: () => openBattleLog(context, state),
                icon: const Icon(Icons.receipt_long),
                label: Text(l10n.battleLogOpen),
              ),
            ],
          );
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Panel(child: status),
        const SizedBox(width: 12),
        Flexible(
          child: _Panel(
            child: Text(help, style: const TextStyle(fontSize: 12)),
          ),
        ),
      ],
    );
  }
}

/// The name over the head of the unit the player picked: the selected one and
/// the one it would fire at, which says it is the target. The others go
/// unnamed, close up as from afar.
class _UnitLabels extends StatelessWidget {
  const new({required this.world, required this.view, required this.hide});

  final BattleWorld world;
  final ViewProjection view;

  /// The unit whose eyes the view is, which has no name over its head.
  final String? hide;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleBloc>().state;
    final names = context.watch<NamesCubit>().state.names;
    return Stack(
      children: [
        for (final MapEntry(key: id, value: at) in world.drawn.entries)
          if ((state.units[id], view.project(at + Vector3(0, 7.5, 0)))
              case (final unit?, final onScreen?)
              when id != hide &&
                  (id == state.selectedId || id == state.targetId))
            Positioned(
              left: onScreen.dx - 70,
              top: onScreen.dy - 16,
              width: 140,
              child: Text(
                key: ValueKey('unit-label-$id'),
                id == state.targetId
                    ? l10n.battleTarget(unitLabel(l10n, names, unit))
                    : unitLabel(l10n, names, unit),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  // The target says so, and is in orange too.
                  color: id == state.targetId
                      ? Colors.deepOrangeAccent
                      : Colors.white,
                  shadows: const [Shadow(blurRadius: 3)],
                ),
              ),
            ),
      ],
    );
  }
}

/// The capture pots of the section's team over the map: only the pots the host
/// sent, which are the team's own (Q-REL-17).
class _RelicPots extends StatelessWidget {
  const new({required this.view, required this.anchor});

  final ViewProjection view;
  final Vector3 Function(Position at) anchor;

  @override
  Widget build(BuildContext context) {
    final pots = context.select<BattleBloc, Map<String, RelicPot>>(
      (cubit) => cubit.state.pots,
    );
    return RelicPotLabels(
      pots: pots.values.toList(),
      view: view,
      anchor: anchor,
    );
  }
}

/// What a phone's buttons open, one at a time: the menu of the settings
/// button, the units panel the menu leads to, the actions of the action
/// button.
enum _PhoneSheet { menu, units, actions }

/// The overlays the toolbar masks, one button each.
enum _Overlay {
  status(Icons.info),
  units(Icons.groups),
  unit(Icons.person),
  alerts(Icons.notifications);

  new(this.icon);

  final IconData icon;

  String label(AppLocalizations l10n) => switch (this) {
    status => l10n.battleOverlayStatus,
    units => l10n.battleOverlayUnits,
    unit => l10n.battleOverlayUnit,
    alerts => l10n.battleOverlayAlerts,
  };
}

/// The toolbar: masks or shows each overlay, the map's credits (its data is
/// under licences that ask for an attribution, Q-MAP-22), the switch to
/// another battle and the log-out (M7 Issue 12). Along the right of a desktop
/// or a browser; a phone's menu holds the same.
class _Toolbar extends StatelessWidget {
  const new({
    required this.hidden,
    required this.onToggleOverlay,
    required this.credits,
    required this.onSettings,
  });

  /// The overlays masked now.
  final Set<_Overlay> hidden;
  final void Function(_Overlay overlay) onToggleOverlay;
  final List<String> credits;

  /// Opens the settings screen.
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final buttons = [
      for (final overlay in _Overlay.values)
        IconButton(
          tooltip: hidden.contains(overlay)
              ? l10n.battleOverlayShow(overlay.label(l10n))
              : l10n.battleOverlayHide(overlay.label(l10n)),
          onPressed: () => onToggleOverlay(overlay),
          isSelected: !hidden.contains(overlay),
          icon: Icon(overlay.icon),
          selectedIcon: Icon(overlay.icon),
          style: IconButton.styleFrom(
            foregroundColor: hidden.contains(overlay)
                ? Colors.white38
                : Colors.white,
          ),
        ),
      IconButton(
        tooltip: l10n.battleCredits,
        onPressed: () => unawaited(showCreditsDialog(context, credits)),
        icon: const Icon(Icons.info_outline),
      ),
      IconButton(
        tooltip: l10n.settingsOpen,
        onPressed: onSettings,
        icon: const Icon(Icons.settings),
      ),
      IconButton(
        tooltip: l10n.battleEntrySwitch,
        onPressed: () => unawaited(context.read<BattleEntryCubit>().choose()),
        icon: const Icon(Icons.swap_horiz),
      ),
      const LogOutButton(icon: true),
    ];
    return DecoratedBox(
      decoration: const BoxDecoration(color: Color(0xCC1E2228)),
      child: SafeArea(
        child: IconTheme.merge(
          data: const IconThemeData(color: Colors.white),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: buttons),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xCC1E2228),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: DefaultTextStyle.merge(
        style: const TextStyle(color: Colors.white, fontSize: 13),
        child: child,
      ),
    ),
  );
}
