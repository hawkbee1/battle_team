part of 'battle_view.dart';

/// What the battle's view lays over the 3D area: the panels of a wide
/// screen, or a phone's buttons and sheets.
extension _Overlays on _BattleViewState {
  bool _shows(_Overlay overlay) => !_hidden.contains(overlay);

  Widget _panel(Widget child) => _Panel(child: child);

  /// The banner of the aiming mode, with the key that gives it up; nothing
  /// while no action is aimed.
  Widget _aimBanner(String help) => BlocBuilder<BattleBloc, BattleState>(
    buildWhen: (before, after) =>
        (before.aiming == null) != (after.aiming == null),
    builder: (context, state) => state.aiming == null
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 8),
            child: _Panel(
              child: AimBanner(
                cancelKey: keyLabel(
                  context.read<SettingsCubit>().state.keys.keyOf(
                    BattleCommand.back,
                  ),
                ),
              ),
            ),
          ),
  );

  /// The side panel of the units, the storage and the shop, no taller than
  /// [maxHeight].
  Widget _sidePanel(double maxHeight) => _Panel(
    child: SidePanel(
      maxHeight: maxHeight,
      onCentreAll: _centreNow,
      onCentreUnit: _centreOn,
    ),
  );

  Widget _selectedUnit() => ValueListenableBuilder(
    valueListenable: _frame,
    builder: (context, _, _) => SelectedUnitPanel(
      panel: _panel,
      onCentre: _centreOn,
      onSurroundings: _openSurroundings,
      aim: switch (_firstPerson) {
        final inside? => () => directionOf(inside.forward),
        null => null,
      },
    ),
  );

  /// A desktop's or a browser's overlays: each floats where there is room.
  Widget _wideOverlays(BuildContext context, String help) {
    // The side panel stops short of the bottom of the screen.
    final height = MediaQuery.sizeOf(context).height;
    return Stack(
      children: [
        if (_shows(_Overlay.status))
          Positioned(left: 12, top: 12, right: 12, child: _Header(help: help)),
        if (_shows(_Overlay.units))
          Positioned(
            right: 12,
            top: 96,
            width: 300,
            child: _sidePanel(height - 96 - 12),
          ),
        Positioned(
          top: 60,
          left: 0,
          right: 0,
          child: Center(child: _aimBanner(help)),
        ),
        if (_shows(_Overlay.alerts))
          Positioned(
            top: 96,
            left: 0,
            right: 0,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: AlertBanners(builder: _panel),
              ),
            ),
          ),
        // Under the status, not at the bottom: the card and the bar of the
        // selected unit take the bottom (M7 Issue 17).
        if (_shows(_Overlay.alerts))
          Positioned(
            top: 76,
            left: 12,
            child: IgnorePointer(child: StatusStrip(builder: _panel)),
          ),
        if (_shows(_Overlay.unit))
          Positioned(left: 12, bottom: 12, child: _selectedUnit()),
      ],
    );
  }

  /// A phone's overlays: the active unit display at the top left, the settings
  /// button at the top right, the action button at the bottom right, and,
  /// while they last, the aiming, the alerts, the order to confirm and what
  /// the buttons opened.
  Widget _compactOverlays(BuildContext context, String help) {
    final l10n = context.l10n;
    final size = MediaQuery.sizeOf(context);
    // The units and actions sheets take the whole width of a phone held
    // upright, and no more than the wide screen's side panel and a bit when
    // it is held sideways, on the right: the active unit display keeps its
    // corner.
    final sheetWidth = math.min(
      _BattleViewState._phoneSheetWidth,
      size.width - 24,
    );
    // What a sheet under the top row may take down to the action button:
    // on a phone held sideways, less than its share of the screen.
    final room = math.max<double>(
      0,
      size.height -
          MediaQuery.paddingOf(context).vertical -
          2 * (12 + PhoneButton.size + 8),
    );
    final sheet = _sheet;
    final aim = switch (_firstPerson) {
      final inside? => () => directionOf(inside.forward),
      null => null,
    };
    return Stack(
      children: [
        Positioned(
          left: 12,
          top: 12,
          right: 12,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: ActiveUnitDisplay(
                          battleName: widget.battleName,
                          playerName: widget.playerName,
                          guildName: widget.guildName,
                          onCentre: _centreOn,
                          onSurroundings: _openSurroundings,
                          panel: _panel,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  PhoneButton.icon(
                    label: l10n.settingsOpen,
                    icon: Icons.settings,
                    pressed: sheet == _PhoneSheet.menu,
                    onPressed: () => _toggleSheet(_PhoneSheet.menu),
                  ),
                ],
              ),
              _aimBanner(help),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: AlertBanners(builder: _panel),
              ),
              IgnorePointer(child: StatusStrip(builder: _panel)),
            ],
          ),
        ),
        if (sheet == _PhoneSheet.menu)
          Positioned(
            top: 12 + PhoneButton.size + 8,
            right: 12,
            width: math.min(300, size.width - 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: math.min(size.height * 0.6, room),
              ),
              child: PhoneMenu(
                help: help,
                credits: widget.map.spec.attribution,
                panel: _panel,
                onUnits: () => _openSheet(_PhoneSheet.units),
                onSettings: () => unawaited(_openSettings()),
                onClose: () {
                  // Taking the units entry opens its own sheet.
                  if (_sheet == _PhoneSheet.menu) _closeSheet();
                },
              ),
            ),
          ),
        // Under the settings button it came from.
        if (sheet == _PhoneSheet.units)
          Positioned(
            top: 12 + PhoneButton.size + 8,
            right: 12,
            width: sheetWidth,
            child: _sidePanel(math.min(size.height * 0.5, room)),
          ),
        Positioned(
          right: 12,
          bottom: 12,
          width: sheetWidth,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: PhoneOrderStatus(panel: _panel),
              ),
              if (sheet == _PhoneSheet.actions)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _panel(
                    BlocBuilder<BattleBloc, BattleState>(
                      builder: (context, state) => switch (state.selected) {
                        null => Text(l10n.battleActionsNoUnit),
                        final unit => Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            UnitActionBar(
                              unit: unit,
                              aim: aim,
                              wrap: true,
                              onChosen: _closeSheet,
                            ),
                            Text(
                              l10n.battlePhoneHint,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      },
                    ),
                  ),
                ),
              PhoneButton.picture(
                label: sheet == _PhoneSheet.actions
                    ? l10n.battleActionsClose
                    : l10n.battleActionsOpen,
                asset: 'assets/icons/action.png',
                pressed: sheet == _PhoneSheet.actions,
                onPressed: () => _toggleSheet(_PhoneSheet.actions),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
