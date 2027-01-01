part of 'battle_view.dart';

/// The keys of the battle's view: Enter confirms, the others move the
/// camera, from above or from a unit's eyes, as the player's bindings say.
extension _Keys on _BattleViewState {
  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Ctrl or Cmd with a key is a shortcut, such as the copy of a selected
    // text: never a command of the view.
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed || keyboard.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    // Enter confirms the preview of an order, when there is one: a new press,
    // not the one still held that chose the order in a menu. On a button the
    // keyboard reached, Cancel for one, it presses the button.
    final battle = context.read<BattleBloc>();
    final focused = FocusManager.instance.primaryFocus?.context;
    final onButton =
        focused != null && Actions.maybeFind<ActivateIntent>(focused) != null;
    if (event is KeyDownEvent &&
        !onButton &&
        (event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        battle.state.awaitsConfirm) {
      battle.add(const BattleConfirmed());
      return KeyEventResult.handled;
    }
    final command = context.read<SettingsCubit>().state.keys.commandOf(
      event.logicalKey,
    );
    if (command == BattleCommand.back) _releaseFocus();
    final done = switch (_firstPerson) {
      final inside? => _keyFirstPerson(inside, command),
      null => _keyTopDown(command),
    };
    return done ? KeyEventResult.handled : KeyEventResult.ignored;
  }

  bool _keyTopDown(BattleCommand? command) {
    const step = 60.0;
    return switch (command) {
      BattleCommand.panLeft => _do(
        () => _topDown.pan(const Offset(step, 0), _size),
      ),
      BattleCommand.panRight => _do(
        () => _topDown.pan(const Offset(-step, 0), _size),
      ),
      BattleCommand.panUp => _do(
        () => _topDown.pan(const Offset(0, step), _size),
      ),
      BattleCommand.panDown => _do(
        () => _topDown.pan(const Offset(0, -step), _size),
      ),
      BattleCommand.turnLeft => _do(() => _topDown.turn(-15 * degrees2Radians)),
      BattleCommand.turnRight => _do(() => _topDown.turn(15 * degrees2Radians)),
      BattleCommand.zoomIn => _do(() => _topDown.zoom(1.25)),
      BattleCommand.zoomOut => _do(() => _topDown.zoom(0.8)),
      BattleCommand.back => _do(_escape),
      null => false,
    };
  }

  /// Gives up what is under way, one step at a time: the preview, the
  /// aiming, the armed HQ move, then the selection.
  void _escape() => context.read<BattleBloc>().add(const BattleEscaped());

  /// From a unit's eyes: the pan keys look around a little, the turn keys
  /// turn, back goes back above and keeps the unit selected.
  bool _keyFirstPerson(FirstPersonCamera inside, BattleCommand? command) {
    const step = 30.0;
    return switch (command) {
      BattleCommand.panLeft => _do(() => inside.look(const Offset(-step, 0))),
      BattleCommand.panRight => _do(() => inside.look(const Offset(step, 0))),
      BattleCommand.panUp => _do(() => inside.look(const Offset(0, -step))),
      BattleCommand.panDown => _do(() => inside.look(const Offset(0, step))),
      BattleCommand.turnLeft => _do(() => inside.turn(-15 * degrees2Radians)),
      BattleCommand.turnRight => _do(() => inside.turn(15 * degrees2Radians)),
      BattleCommand.back => _do(_backFromEyes),
      BattleCommand.zoomIn || BattleCommand.zoomOut || null => false,
    };
  }

  /// Back from a unit's eyes: first what is under way (an aiming, a preview),
  /// then the view above.
  void _backFromEyes() {
    final battle = context.read<BattleBloc>();
    final state = battle.state;
    battle.add(
      state.aiming != null ||
              state.pendingMove != null ||
              state.pendingAction != null
          ? const BattleEscaped()
          : const BattleFirstPersonLeft(),
    );
  }
}
