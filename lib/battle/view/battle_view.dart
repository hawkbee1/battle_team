import 'dart:async';
import 'dart:math' as math;

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/widgets/alert_banners.dart';
import 'package:battle_team/alerts/widgets/status_strip.dart';
import 'package:battle_team/authentication/widgets/log_out_button.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/cubit/battle_entry_cubit.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/view/browser_context_menu.dart';
import 'package:battle_team/battle/view/immersive_mode.dart';
import 'package:battle_team/battle/widgets/active_unit_display.dart';
import 'package:battle_team/battle/widgets/aim_hint_label.dart';
import 'package:battle_team/battle/widgets/battle_dialogs.dart';
import 'package:battle_team/battle/widgets/open_battle_log.dart';
import 'package:battle_team/battle/widgets/order_preview.dart';
import 'package:battle_team/battle/widgets/phone_button.dart';
import 'package:battle_team/battle/widgets/phone_menu.dart';
import 'package:battle_team/battle/widgets/phone_order_status.dart';
import 'package:battle_team/battle/widgets/place_menu_sheet.dart';
import 'package:battle_team/battle/widgets/relic_pots.dart';
import 'package:battle_team/battle/widgets/selected_unit_panel.dart';
import 'package:battle_team/battle/widgets/side_panel.dart';
import 'package:battle_team/battle/widgets/unit_action_bar.dart';
import 'package:battle_team/battle/widgets/weapon_panel.dart';
import 'package:battle_team/battle/world/battle_camera.dart';
import 'package:battle_team/battle/world/battle_space.dart';
import 'package:battle_team/battle/world/battle_world.dart';
import 'package:battle_team/battle/world/first_person_camera.dart';
import 'package:battle_team/battle/world/top_down_camera.dart';
import 'package:battle_team/battle/world/unit_armies.dart';
import 'package:battle_team/fog/cubit/fog_cubit.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/settings/data/key_bindings.dart';
import 'package:battle_team/settings/data/player_settings.dart';
import 'package:battle_team/settings/view/settings_page.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' show Vector3, degrees2Radians;

/// Builds the 3D area of [world] seen from [camera]; [onTick] is called on
/// each frame with the seconds since the last one.
typedef BattleSceneBuilder = Widget Function(
  BuildContext context,
  BattleWorld world,
  BattleCamera camera,
  void Function(double seconds) onTick,
);

/// {@template battle_view}
/// The battle seen from above, or through the eyes of one of the section's
/// units (decision 5): the map of [map] in [world], the units the section
/// sees, and the orders of the player. From above, drag to pan, scroll or
/// pinch to zoom, the turn keys (Q/E at first) or two fingers to turn; tap one
/// of your units, choose an action in its bar, then the place or the target:
/// a tap on the ground alone gives no order (M7 Issue 17), a preview is
/// confirmed. A right-click or a long press opens the actions the unit can do
/// at that place. From a unit, drag to look, choose Move to tap the ground to
/// move there, and fire where the reticle points.
///
/// It draws the shots the cubit announces (Observer): the world shows each
/// for a moment, and nothing of them is kept in the state.
///
/// The cubit's view mode picks the camera (Strategy, `BattleCamera`): the
/// view keeps one of each, so that coming back from a unit finds the overview
/// where it was. The world draws the same units from either.
///
/// On a wide screen the panels float where there is room, with the toolbar
/// along the right. On a phone the map has the screen, and three things on it:
/// the active unit display at the top left (`ActiveUnitDisplay`), the settings
/// button at the top right, which opens the menu (the units, the storage and
/// the shop, the log, the settings, the help, the credits...), and the action
/// button at the bottom right, which opens the selected unit's actions. What
/// has to be read or confirmed, the aiming, an order to confirm, an alert,
/// shows only while it lasts.
/// {@endtemplate}
class BattleView extends StatefulWidget {
  /// {@macro battle_view}
  const new({
    required this.map,
    required this.world,
    required this.sceneBuilder,
    required this.bodies,
    required this.battleName,
    this.playerName,
    this.guildName,
    super.key,
  });

  /// The battle's name, which a phone shows in its first line.
  final String battleName;

  /// The player's name; null while the account's is not known.
  final String? playerName;

  /// The name of the player's guild; null when the player has none.
  final String? guildName;

  /// The battle's map.
  final MapData map;

  /// The 3D world.
  final BattleWorld world;

  /// Builds the 3D area.
  final BattleSceneBuilder sceneBuilder;

  /// The unit types' bodies, which the eyes of a unit are placed by.
  final UnitBodies bodies;

  @override
  State<BattleView> createState() => _BattleViewState();
}

class _BattleViewState extends State<BattleView> {
  /// Under this shorter side, a screen is a phone's, held either way
  /// (Material's compact width): a phone turned sideways keeps the phone's
  /// layout, which a tablet or a desktop window, wider both ways, does not
  /// take.
  static const _phoneShortestSide = 600.0;

  /// The widest a phone's units sheet and actions sheet are.
  static const _phoneSheetWidth = 420.0;
  static const _toolbarExtent = 56.0;
  static final _log = Logger('battle_team.BattleView');

  late final TopDownCamera _topDown;
  FirstPersonCamera? _firstPerson;
  late final StreamSubscription<Object?> _shots;
  final _frame = ValueNotifier<int>(0);
  final _focus = FocusNode();
  final _hidden = <_Overlay>{};
  // What the phone's buttons have open: one at a time.
  _PhoneSheet? _sheet;
  // Where the pointer is over the map: the cost of the aimed action there,
  // the state's hint, shows next to it.
  final _pointer = ValueNotifier<Offset?>(null);
  Offset _lastHover = Offset.zero;
  double _lastScale = 1;
  double _lastRotation = 0;
  Size _size = Size.zero;

  @override
  void initState() {
    super.initState();
    final surface = widget.world.surface;
    final centre = Vector3(surface.widthM / 2, 0, surface.depthM / 2);
    centre.y = surface.heightAt(centre.x, centre.z);
    _topDown = TopDownCamera(
      target: centre,
      distance: 700,
      pitch: context.read<SettingsCubit>().state.topDownAngle * degrees2Radians,
    );
    widget.world.useCamera(_topDown);
    final cubit = context.read<BattleCubit>();
    widget.world.showFog(context.read<FogCubit>().state.model);
    _shots = cubit.shots.listen(widget.world.showShots);
    // A right-click opens the place menu, not the browser's.
    disableBrowserContextMenu();
    // The battle takes the whole screen: no bar around it.
    unawaited(enterImmersiveMode());
    _show(cubit.state, centreOnUnits: true);
  }

  /// The camera of the view mode now.
  BattleCamera get _camera => _firstPerson ?? _topDown;

  @override
  void dispose() {
    enableBrowserContextMenu();
    unawaited(leaveImmersiveMode());
    unawaited(_shots.cancel());
    _pointer.dispose();
    _frame.dispose();
    _focus.dispose();
    super.dispose();
  }

  // The weather last shown: the world is told only when it changes.
  String? _weather;
  bool _weatherShown = false;

  // The destroyed cells last shown: the world is told only when the delta
  // layer changed.
  List<Cell>? _destroyed;

  void _show(BattleState state, {bool centreOnUnits = false}) {
    widget.world.show(
      units: state.units.values,
      relics: state.relics,
      selected: state.selectedId,
      target: state.target?.unitId,
      battleTime: state.viewAt,
    );
    widget.world.showPath(state.pendingMove?.points);
    widget.world.showAim(state.aimOverlay);
    if (state.weather != _weather || !_weatherShown) {
      _weatherShown = true;
      _weather = state.weather;
      widget.world.showWeather(_weather);
    }
    if (!identical(state.destroyed, _destroyed)) {
      _destroyed = state.destroyed;
      widget.world.showDestroyed(state.destroyed);
    }
    if (centreOnUnits) _centreOnSection(state);
  }

  /// Looks at the selected unit, the commander by default, the first time it
  /// sees one, else at the section's units, or at its HQ while none is out;
  /// `force` looks again at the section's units (the Centre button).
  bool _centred = false;
  void _centreOnSection(BattleState state, {bool force = false}) {
    if (_centred && !force) return;
    final selected = force ? null : state.selected?.position;
    final mine = [
      if (selected != null)
        worldOf(selected)
      else
        for (final unit in state.sectionUnits)
          if (unit.position != null) worldOf(unit.position!),
    ];
    final home = [
      for (final unit in state.teamUnits)
        if (unit.position != null) worldOf(unit.position!),
    ];
    final points = mine.isNotEmpty ? mine : home;
    if (points.isEmpty) return;
    if (mine.isNotEmpty) _centred = true;
    final sum =
        points.fold(Vector3.zero(), (a, b) => a + b) / points.length.toDouble();
    sum.y = widget.world.surface.heightAt(sum.x, sum.z);
    _topDown
      ..target = sum
      ..distance = 120;
    _frame.value++;
  }

  /// Follows the cubit's view mode: sees through the eyes of its unit, or
  /// goes back to the overview.
  void _syncCamera(BattleState state) {
    final mode = state.viewMode;
    if (mode is FirstPersonMode && _firstPerson?.unitId != mode.unitId) {
      _enterFirstPerson(state, mode.unitId);
    } else if (mode is TopDownMode && _firstPerson != null) {
      setState(() => _firstPerson = null);
      widget.world.useCamera(_topDown);
    }
  }

  void _enterFirstPerson(BattleState state, String unitId) {
    final unit = state.units[unitId]!;
    final eye = widget.bodies.eyeHeightOf(unit.unitType);
    if (eye == null) {
      // Data the app does not know (an older client): stay above.
      _log.warning('first person unavailable: no body for the unit type');
      context.read<BattleCubit>().leaveFirstPerson();
      return;
    }
    final camera = FirstPersonCamera(
      unitId: unitId,
      eyeHeightM: eye,
      feet: widget.world.drawn[unitId]!,
      yaw: _topDown.heading,
    );
    setState(() => _firstPerson = camera);
    widget.world.useCamera(camera);
  }

  /// Opens the settings screen; the keys go back to the view after it.
  Future<void> _openSettings() async {
    await SettingsPage.open(context);
    if (mounted) _focus.requestFocus();
  }

  /// Looks at the place [at] from above: the overview moves there and keeps
  /// its zoom.
  void _centreOn(Position at) {
    final point = worldOf(at);
    point.y = widget.world.surface.heightAt(point.x, point.z);
    _topDown.target = point;
    _frame.value++;
  }

  void _centreNow() =>
      _centreOnSection(context.read<BattleCubit>().state, force: true);

  void _tick(double seconds) {
    widget.world.tick(seconds);
    // The eyes go where the unit is drawn: gliding to its destination
    // (decision 236).
    final inside = _firstPerson;
    if (inside != null) {
      final feet = widget.world.drawn[inside.unitId];
      if (feet != null) inside.standAt(feet);
    }
    _frame.value++;
  }

  /// What is under [at] on the screen: the unit and the relic nearest to it
  /// within 28 px, the unit drawn as a building (the HQ) it points at when
  /// no other unit is that near, and the ground it points at. A unit is as
  /// near as its body, from its feet to the top of its hit volume: close up
  /// it is taller than the margin, and a tap on it must not miss it. With
  /// [enemiesOnly] the unit is of another team than the selected unit's: a
  /// fire order aims at enemies only (decision 247), so a friend beside the
  /// enemy does not take the tap.
  ({String? unitId, String? relicId, Vector3? ground}) _pick(
    Offset at, {
    bool enemiesOnly = false,
  }) {
    final state = context.read<BattleCubit>().state;
    final friends = enemiesOnly ? state.selected?.team : null;
    final view = _camera.view(_size);
    String? unitId;
    var best = 28.0;
    final buildings =
        <(String, Vector3, ({String asset, double heightM, double widthM}))>[];
    for (final MapEntry(key: id, value: drawn) in widget.world.drawn.entries) {
      if (id == _camera.insideUnit) continue;
      final unit = state.units[id];
      if (friends != null && unit?.team == friends) continue;
      final type = unit?.unitType;
      if (buildingKinds[type] case final block?) {
        buildings.add((id, drawn, block));
        continue;
      }
      final height = type == null ? null : widget.bodies.eyeHeightOf(type);
      final feet = view.project(drawn);
      final top = view.project(drawn + Vector3(0, height ?? 2, 0));
      if (feet == null || top == null) continue;
      final distance = _toSegment(at, feet, top);
      if (distance < best) {
        best = distance;
        unitId = id;
      }
    }
    if (unitId == null) {
      final direction = view.directionAt(at);
      var nearest = double.infinity;
      for (final (id, base, block) in buildings) {
        final half = block.widthM / 2;
        final distance = rayEntersBox(
          view.position,
          direction,
          base + Vector3(-half, 0, -half),
          base + Vector3(half, block.heightM, half),
        );
        if (distance != null && distance < nearest) {
          nearest = distance;
          unitId = id;
        }
      }
    }
    String? relicId;
    best = 28.0;
    for (final relic in state.relics) {
      final onScreen = view.project(
        _groundOf(relic.position) + Vector3(0, 3, 0),
      );
      if (onScreen == null) continue;
      final distance = (onScreen - at).distance;
      if (distance < best) {
        best = distance;
        relicId = relic.relicId;
      }
    }
    return (
      unitId: unitId,
      relicId: relicId,
      ground: widget.world.surface.hit(view.position, view.directionAt(at)),
    );
  }

  /// Where in the world the place [at] of the battle stands, on the ground.
  Vector3 _groundOf(Position at) {
    final world = worldOf(at);
    return world..y = widget.world.surface.heightAt(world.x, world.z);
  }

  /// The pointer is over [at]: while an action is aimed, shows what it would
  /// cost there (M7 Issue 17); nothing while a preview waits for its
  /// confirmation.
  void _hover(Offset at) {
    final cubit = context.read<BattleCubit>();
    final state = cubit.state;
    final action = state.aiming;
    _pointer.value = at;
    if (action == null ||
        state.pendingMove != null ||
        state.pendingAction != null) {
      return;
    }
    // A path search costs a few milliseconds: not for every pixel.
    if (state.hint != null && (at - _lastHover).distance < 6) return;
    _lastHover = at;
    final hit = _pick(at, enemiesOnly: action == UnitAction.fire);
    final point = switch (action.aim) {
      ActionAim.place when hit.ground != null => AimPoint(
        place: positionOf(hit.ground!),
      ),
      ActionAim.unit when hit.unitId != null => AimPoint(unitId: hit.unitId),
      ActionAim.relic when hit.relicId != null => AimPoint(
        relicId: hit.relicId,
      ),
      _ => null,
    };
    cubit.hover(point);
  }

  /// A tap. With an action chosen it aims it: a place of the ground, a unit or
  /// a relic, as the action asks. With none, a tap on one of the section's
  /// units selects it and a tap on the ground gives no order (M7 Issue 17).
  void _tap(Offset at) {
    // A tap on the map shuts what a phone's button opened, and does no more.
    if (_sheet != null) {
      setState(() => _sheet = null);
      return;
    }
    final cubit = context.read<BattleCubit>();
    final state = cubit.state;
    final hit = _pick(at);
    final unit = state.units[hit.unitId];
    final ground = hit.ground;
    final action = state.aiming;
    if (action != null && state.selected != null) {
      switch (action.aim) {
        case ActionAim.place when ground != null:
          final there = AimPoint(place: positionOf(ground));
          // From a unit's eyes a move is a step of a stream (stack decision
          // 3) and goes at once; the rest is previewed and confirmed.
          unawaited(
            action == UnitAction.move && _firstPerson != null
                ? cubit.moveSelectedTo(there.place!)
                : cubit.aimAt(there),
          );
          return;
        // A fire order aims at enemies only (decision 247): a tap with no
        // enemy under it goes on to the selection below.
        case ActionAim.unit when action == UnitAction.fire:
          final enemy = _pick(at, enemiesOnly: true);
          if (enemy.unitId case final id?) {
            unawaited(cubit.aimAt(AimPoint(unitId: id)));
            return;
          }
        case ActionAim.unit when unit != null:
          unawaited(cubit.aimAt(AimPoint(unitId: unit.unitId)));
          return;
        case ActionAim.relic when hit.relicId != null:
          unawaited(cubit.aimAt(AimPoint(relicId: hit.relicId)));
          return;
        case _:
          break;
      }
    }
    // The team's own HQ is selected like a unit (HQ-09, decision 263).
    final selectable = unit != null && state.selects(unit) ? unit.unitId : null;
    if (selectable != null) {
      cubit.select(selectable == state.selectedId ? null : selectable);
    }
  }

  /// A right-click or a long press: on a teammate's unit, selects it to see
  /// it (decision 270); elsewhere, the actions the selected unit can do at
  /// the place [at] (M7 Issue 17), at [global] on the screen. Taking one
  /// aims it there, ready to confirm.
  Future<void> _openMenu(Offset at, Offset global) async {
    final cubit = context.read<BattleCubit>();
    final hit = _pick(at);
    if (cubit.state.units[hit.unitId] case final pressed?
        when cubit.state.isTeammate(pressed)) {
      cubit.select(pressed.unitId);
      return;
    }
    final unit = cubit.state.selected;
    final ground = hit.ground;
    if (unit == null || ground == null || !cubit.state.orders(unit)) return;
    // Fire aims at enemies only: a friend beside one must not hide it.
    final enemy = _pick(at, enemiesOnly: true);
    cubit.openPlaceMenu(
      positionOf(ground),
      unitAt: cubit.state.units[hit.unitId],
      enemyAt: cubit.state.units[enemy.unitId],
      relicAt: cubit.state.relics
          .where((relic) => relic.relicId == hit.relicId)
          .firstOrNull,
    );
    final options = cubit.state.placeOptions;
    if (options.isEmpty) return;
    final chosen = await showPlaceMenu(
      context: context,
      at: global,
      unit: unit,
      ap: cubit.state.ap[unit.unitId],
      options: options,
      place: cubit.state.placeAt,
      terrain: cubit.state.placeTerrain,
    );
    if (!mounted) return;
    if (chosen == null) {
      cubit.closePlaceMenu();
    } else {
      unawaited(cubit.choosePlaceOption(chosen));
    }
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    // Enter confirms the preview of an order, when there is one.
    final cubit = context.read<BattleCubit>();
    if ((event.logicalKey == LogicalKeyboardKey.enter ||
            event.logicalKey == LogicalKeyboardKey.numpadEnter) &&
        (cubit.state.pendingMove != null ||
            cubit.state.pendingAction != null)) {
      unawaited(cubit.confirm());
      return KeyEventResult.handled;
    }
    final command = context.read<SettingsCubit>().state.keys.commandOf(
      event.logicalKey,
    );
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
  void _escape() => context.read<BattleCubit>().escape();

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
    final cubit = context.read<BattleCubit>();
    final state = cubit.state;
    if (state.aiming != null ||
        state.pendingMove != null ||
        state.pendingAction != null) {
      cubit.escape();
    } else {
      cubit.leaveFirstPerson();
    }
  }

  bool _do(void Function() action) {
    action();
    _frame.value++;
    return true;
  }

  bool _shows(_Overlay overlay) => !_hidden.contains(overlay);

  Widget _panel(Widget child) => _Panel(child: child);

  /// The banner of the aiming mode, with the key that gives it up; nothing
  /// while no action is aimed.
  Widget _aimBanner(String help) => BlocBuilder<BattleCubit, BattleState>(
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

  /// Opens [sheet] on a phone, or shuts it when it is the one open.
  void _toggleSheet(_PhoneSheet sheet) =>
      setState(() => _sheet = _sheet == sheet ? null : sheet);

  void _closeSheet() => setState(() => _sheet = null);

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
    final sheetWidth = math.min(_phoneSheetWidth, size.width - 24);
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
                onUnits: () => setState(() => _sheet = _PhoneSheet.units),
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
                    BlocBuilder<BattleCubit, BattleState>(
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

  @override
  Widget build(BuildContext context) {
    // A phone has two buttons in its corners, held either way; a tablet, a
    // desktop or a browser has the toolbar along the right.
    final media = MediaQuery.of(context);
    final compact = media.size.shortestSide < _phoneShortestSide;
    final keys = context.select<SettingsCubit, KeyBindings>(
      (settings) => settings.state.keys,
    );
    String keyName(BattleCommand command) => keyLabel(keys.keyOf(command));
    final help = _firstPerson == null
        ? context.l10n.battleHelp(
            keyName(BattleCommand.turnLeft),
            keyName(BattleCommand.turnRight),
          )
        : context.l10n.battleHelpFirstPerson(
            keyName(BattleCommand.turnLeft),
            keyName(BattleCommand.turnRight),
            keyName(BattleCommand.back),
          );
    return MultiBlocListener(
      listeners: [
        BlocListener<BattleCubit, BattleState>(
          listener: (context, state) {
            _show(state, centreOnUnits: true);
            _syncCamera(state);
          },
        ),
        // The settings screen opens over this view: the angle shows at once.
        BlocListener<SettingsCubit, PlayerSettings>(
          listenWhen: (before, after) =>
              before.topDownAngle != after.topDownAngle,
          listener: (context, settings) => _do(
            () => _topDown.pitch = settings.topDownAngle * degrees2Radians,
          ),
        ),
        // The ground is shaded when what the section sees changes, not every
        // frame (M7 Issue 9).
        BlocListener<FogCubit, FogState>(
          listener: (context, state) => widget.world.showFog(state.model),
        ),
        // A name not read or not given (decisions 260, 261).
        BlocListener<NamesCubit, NamesState>(
          // The cubit clears a failure before each rename: each one heard
          // here is new, the same one twice included.
          listenWhen: (_, after) => after.failure != null,
          listener: (context, state) => ScaffoldMessenger.of(context)
              .showSnackBar(
                SnackBar(
                  content: Text(context.l10n.namesFailed(state.failure!.name)),
                ),
              ),
        ),
      ],
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _size = constraints.biggest;
                  return Listener(
                    onPointerSignal: (signal) {
                      if (signal is PointerScrollEvent &&
                          _firstPerson == null) {
                        _do(
                          () => _topDown.zoom(
                            math.pow(1.0015, -signal.scrollDelta.dy).toDouble(),
                          ),
                        );
                      }
                    },
                    child: MouseRegion(
                      onHover: (event) => _hover(event.localPosition),
                      onExit: (_) {
                        _pointer.value = null;
                        context.read<BattleCubit>().hover(null);
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (details) => _tap(details.localPosition),
                        // A right-click, or a long press on a phone: the
                        // actions possible at that place. A drag and a long
                        // press share the map: the long press wins only while
                        // the finger stays still.
                        onSecondaryTapUp: (details) => unawaited(
                          _openMenu(
                            details.localPosition,
                            details.globalPosition,
                          ),
                        ),
                        onLongPressStart: (details) => unawaited(
                          _openMenu(
                            details.localPosition,
                            details.globalPosition,
                          ),
                        ),
                        onScaleStart: (_) {
                          _lastScale = 1;
                          _lastRotation = 0;
                        },
                        onScaleUpdate: (details) => _do(() {
                          // From a unit's eyes a drag, with one finger or
                          // two, looks around.
                          if (_firstPerson case final inside?) {
                            inside.look(details.focalPointDelta);
                            return;
                          }
                          _topDown
                            ..pan(details.focalPointDelta, _size)
                            ..zoom(details.scale / _lastScale)
                            ..turn(_lastRotation - details.rotation);
                          _lastScale = details.scale;
                          _lastRotation = details.rotation;
                        }),
                        child: widget.sceneBuilder(
                          context,
                          widget.world,
                          _camera,
                          _tick,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _frame,
                  builder: (context, _, _) => _UnitLabels(
                    world: widget.world,
                    view: _camera.view(_size),
                    hide: _camera.insideUnit,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _frame,
                  builder: (context, _, _) =>
                      _RelicPots(view: _camera.view(_size), anchor: _groundOf),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _pointer,
                  builder: (context, at, _) =>
                      BlocSelector<BattleCubit, BattleState, AimHint?>(
                        selector: (state) => state.hint,
                        builder: (context, hint) => Stack(
                          children: [
                            if (at != null && hint != null)
                              Positioned(
                                left: at.dx + 16,
                                top: at.dy + 16,
                                child: AimHintLabel(hint: hint),
                              ),
                          ],
                        ),
                      ),
                ),
              ),
            ),
            if (_firstPerson != null) const AimReticle(),
            // The overlays live in what the toolbar and the screen's edges
            // (the clock, the gesture bar) leave free, so that none can sit
            // under the status bar or the gesture bar.
            Positioned.fill(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: compact ? media.padding.bottom : 0,
                  right: compact ? 0 : _toolbarExtent,
                ),
                child: SafeArea(
                  bottom: false,
                  child: compact
                      ? _compactOverlays(context, help)
                      : _wideOverlays(context, help),
                ),
              ),
            ),
            if (!compact)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                child: _Toolbar(
                  hidden: _hidden,
                  onToggleOverlay: (overlay) => setState(
                    () => _hidden.contains(overlay)
                        ? _hidden.remove(overlay)
                        : _hidden.add(overlay),
                  ),
                  credits: widget.map.spec.attribution,
                  onSettings: _openSettings,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Where the player stands and the help, beside each other.
class _Header extends StatelessWidget {
  const new({required this.help});

  final String help;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = context.watch<BattleCubit>().state;
    final team = state.team;
    final section = state.sectionId;
    final text = Text(
      [
        l10n.battleStatus(state.status.name),
        if (team != null && section != null)
          l10n.battlePlayingAs(team, section),
        ?state.problem,
        if (state.ended) l10n.battleLogEnded,
      ].join('\n'),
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

/// The type over the head of the unit the player picked: the selected one and
/// the one it would fire at. The others go unnamed, close up as from afar.
class _UnitLabels extends StatelessWidget {
  const new({required this.world, required this.view, required this.hide});

  final BattleWorld world;
  final ViewProjection view;

  /// The unit whose eyes the view is, which has no name over its head.
  final String? hide;

  @override
  Widget build(BuildContext context) {
    final state = context.watch<BattleCubit>().state;
    return Stack(
      children: [
        for (final MapEntry(key: id, value: at) in world.drawn.entries)
          if ((state.units[id], view.project(at + Vector3(0, 7.5, 0)))
              case (final unit?, final onScreen?)
              when id != hide &&
                  (id == state.selectedId || id == state.targetId))
            Positioned(
              left: onScreen.dx - 40,
              top: onScreen.dy - 16,
              width: 80,
              child: Text(
                unit.unitType,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  // The target is named in orange, to tell it from the
                  // selected unit.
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
    final pots = context.select<BattleCubit, Map<String, RelicPot>>(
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

/// How far the screen point [at] is from the segment from [a] to [b], in
/// pixels: a unit's body on the screen, from its feet to its top.
double _toSegment(Offset at, Offset a, Offset b) {
  final along = b - a;
  final length = along.distanceSquared;
  final from = at - a;
  final t = length == 0
      ? 0.0
      : ((from.dx * along.dx + from.dy * along.dy) / length).clamp(0.0, 1.0);
  return (at - (a + along * t)).distance;
}
