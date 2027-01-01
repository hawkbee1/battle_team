import 'dart:async';
import 'dart:math' as math;

import 'package:battle_map/battle_map.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/alerts/widgets/alert_banners.dart';
import 'package:battle_team/alerts/widgets/status_strip.dart';
import 'package:battle_team/authentication/widgets/log_out_button.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/cubit/battle_entry_cubit.dart';
import 'package:battle_team/battle/data/unit_bodies.dart';
import 'package:battle_team/battle/effects/bloc/battle_effects_bloc.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/battle_pick.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/view/battle_picker.dart';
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
import 'package:battle_team/fog/bloc/fog_bloc.dart';
import 'package:battle_team/l10n/l10n.dart';
import 'package:battle_team/names/names.dart';
import 'package:battle_team/settings/cubit/settings_cubit.dart';
import 'package:battle_team/settings/data/key_bindings.dart';
import 'package:battle_team/settings/data/player_settings.dart';
import 'package:battle_team/settings/view/settings_page.dart';
import 'package:battle_team/surroundings/view/surroundings_dialog.dart';
import 'package:battle_team/text_selection/text_selection.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vector_math/vector_math.dart' show Vector3, degrees2Radians;

part 'battle_view_keys.dart';
part 'battle_view_overlays.dart';
part 'battle_view_widgets.dart';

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
/// at that place, and so does a line of the list of what is around the unit,
/// for a player who does not see the map. From a unit, drag to look, choose
/// Move to tap the ground to move there, and fire where the reticle points.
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
  final _frame = ValueNotifier<int>(0);
  // A scope: the keys reach the view while a selected text in it has the
  // focus, and after the text loses it.
  final _focus = FocusScopeNode();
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
    final battle = context.read<BattleBloc>();
    widget.world.showFog(context.read<FogBloc>().state.model);
    // A right-click opens the place menu, not the browser's.
    disableBrowserContextMenu();
    // The battle takes the whole screen: no bar around it.
    unawaited(enterImmersiveMode());
    _show(battle.state, centreOnUnits: true);
  }

  /// The camera of the view mode now.
  BattleCamera get _camera => _firstPerson ?? _topDown;

  @override
  void dispose() {
    enableBrowserContextMenu();
    unawaited(leaveImmersiveMode());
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
      context.read<BattleBloc>().add(const BattleFirstPersonLeft());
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

  /// Gives the keys back to the view. A press on the map, or the back key, so
  /// ends the selection of a text and closes its menu.
  void _releaseFocus() => _focus.focusedChild?.unfocus();

  /// Looks at the place [at] from above: the overview moves there and keeps
  /// its zoom.
  void _centreOn(Position at) {
    final point = worldOf(at);
    point.y = widget.world.surface.heightAt(point.x, point.z);
    _topDown.target = point;
    _frame.value++;
  }

  void _centreNow() =>
      _centreOnSection(context.read<BattleBloc>().state, force: true);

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

  BattlePicker get _picker =>
      BattlePicker(world: widget.world, bodies: widget.bodies);

  /// What is under [at] on the screen, for the bloc.
  BattlePick _pickAt(Offset at) => _picker.pickAt(
    context.read<BattleBloc>().state,
    _camera.view(_size),
    at,
    inside: _camera.insideUnit,
  );

  /// The pointer is over [at]: while an action is aimed, the bloc shows what
  /// it would cost there (M7 Issue 17).
  void _hover(Offset at) {
    final battle = context.read<BattleBloc>();
    final state = battle.state;
    _pointer.value = at;
    if (state.aiming == null ||
        state.pendingMove != null ||
        state.pendingAction != null) {
      return;
    }
    // A path search costs a few milliseconds: not for every pixel.
    if (state.hint != null && (at - _lastHover).distance < 6) return;
    _lastHover = at;
    battle.add(BattlePointed(_pickAt(at)));
  }

  /// A tap: the bloc aims the chosen action at what is under it, or selects
  /// the unit there (M7 Issue 17).
  void _tap(Offset at) {
    // A tap on the map shuts what a phone's button opened, and does no more.
    if (_sheet != null) {
      setState(() => _sheet = null);
      return;
    }
    context.read<BattleBloc>().add(
      BattleTapped(_pickAt(at), firstPerson: _firstPerson != null),
    );
  }

  /// Where on the screen the place menu opens: where it was last asked for.
  Offset _menuAt = Offset.zero;

  /// A right-click or a long press at [at], at [global] on the screen: the
  /// bloc selects the teammate's unit there, or puts in its state what the
  /// selected unit can do at the place, which [_showPlaceMenu] then shows.
  void _openMenu(Offset at, Offset global) {
    _menuAt = global;
    context.read<BattleBloc>().add(BattlePressed(_pickAt(at)));
  }

  /// Lists what is around the selected unit; the place menu of what the player
  /// chooses there opens in the middle of the screen.
  void _openSurroundings() {
    _menuAt = MediaQuery.sizeOf(context).center(Offset.zero);
    unawaited(showSurroundings(context, surface: widget.world.surface));
  }

  /// Shows the place menu of [state] at the place last pressed. Taking a line
  /// aims it there, ready to confirm.
  Future<void> _showPlaceMenu(BattleState state) async {
    final battle = context.read<BattleBloc>();
    final unit = state.selected!;
    final chosen = await showPlaceMenu(
      context: context,
      at: _menuAt,
      unit: unit,
      ap: state.ap[unit.unitId],
      options: state.placeOptions,
      place: state.placeAt,
      terrain: state.placeTerrain,
    );
    if (!mounted) return;
    battle.add(
      chosen == null
          ? const BattlePlaceMenuClosed()
          : BattlePlaceOptionChosen(chosen),
    );
  }

  /// Opens [sheet] on a phone, or shuts it when it is the one open.
  void _toggleSheet(_PhoneSheet sheet) =>
      setState(() => _sheet = _sheet == sheet ? null : sheet);

  void _closeSheet() => setState(() => _sheet = null);

  void _openSheet(_PhoneSheet sheet) => setState(() => _sheet = sheet);

  bool _do(void Function() action) {
    action();
    _frame.value++;
    return true;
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
        // The world draws again when what it draws changed: not for a hover,
        // nor for the AP that grow each second.
        BlocListener<BattleBloc, BattleState>(
          listenWhen: (before, after) =>
              !identical(before.units, after.units) ||
              !identical(before.relics, after.relics) ||
              before.selectedId != after.selectedId ||
              before.targetId != after.targetId ||
              before.viewAt != after.viewAt ||
              before.pendingMove != after.pendingMove ||
              before.aimOverlay != after.aimOverlay ||
              before.weather != after.weather ||
              !identical(before.destroyed, after.destroyed) ||
              before.viewMode != after.viewMode,
          listener: (context, state) {
            _show(state, centreOnUnits: true);
            _syncCamera(state);
          },
        ),
        // A preview comes: Enter confirms it, rather than pressing again the
        // button the keyboard came from.
        BlocListener<BattleBloc, BattleState>(
          listenWhen: (before, after) =>
              !before.awaitsConfirm && after.awaitsConfirm,
          listener: (context, state) => _releaseFocus(),
        ),
        // A press put a place menu in the state: it opens, when the selected
        // unit can do something there.
        BlocListener<BattleBloc, BattleState>(
          listenWhen: (before, after) =>
              after.placeAt != null &&
              after.placeAt != before.placeAt &&
              after.selected != null &&
              after.placeOptions.isNotEmpty,
          listener: (context, state) => unawaited(_showPlaceMenu(state)),
        ),
        // The shots the section sees, drawn for a moment, once each.
        BlocListener<BattleEffectsBloc, BattleEffectsState>(
          listenWhen: (before, after) =>
              after.sequence != before.sequence && after.shots.isNotEmpty,
          listener: (context, effects) => widget.world.showShots(effects.shots),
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
        BlocListener<FogBloc, FogState>(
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
      child: FocusScope(
        node: _focus,
        autofocus: true,
        onKeyEvent: _key,
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _size = constraints.biggest;
                  return Listener(
                    onPointerDown: (_) => _releaseFocus(),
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
                        context.read<BattleBloc>().add(
                          const BattleHovered(null),
                        );
                      },
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTapUp: (details) => _tap(details.localPosition),
                        // A right-click, or a long press on a phone: the
                        // actions possible at that place. A drag and a long
                        // press share the map: the long press wins only while
                        // the finger stays still.
                        onSecondaryTapUp: (details) => _openMenu(
                          details.localPosition,
                          details.globalPosition,
                        ),
                        onLongPressStart: (details) => _openMenu(
                          details.localPosition,
                          details.globalPosition,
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
                  builder: (context, _, _) => _RelicPots(
                    view: _camera.view(_size),
                    anchor: _picker.groundOf,
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: ValueListenableBuilder(
                  valueListenable: _pointer,
                  builder: (context, at, _) =>
                      BlocSelector<BattleBloc, BattleState, AimHint?>(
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
