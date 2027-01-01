import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_rules/battle_rules.dart' show SectionLevel;
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/connection_status.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/battle/data/stop_reason.dart';
import 'package:battle_team/battle/data/storage_place.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/orders/battle_pick.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_event.dart';
part 'battle_state.dart';

/// Emits a state with what it gives at the battle time now.
typedef _Emit = void Function(BattleState state);

/// {@template battle_bloc}
/// Plays one battle as one player through its repository, whose account is
/// signed in already: it keeps the section's view and sends the player's
/// orders. The host checks every order (stack decision 8); the client's
/// pre-check tells the buttons what it will refuse, for display only, and an
/// order it expects refused is not sent. The 3D view listens to it
/// (Observer); the shots and sounds are `BattleEffectsBloc`'s.
///
/// Each order is an event: the battle starts with
/// [BattleSubscriptionRequested].
///
/// Orders are the unit, then the action, then the place (M7 Issue 17): a tap
/// on the ground sends nothing. [BattleActionChosen] puts the map in aiming
/// mode, [BattleAimed] prepares the order with its cost, [BattleConfirmed]
/// sends it and [BattleEscaped] gives up one step at a time; the state's
/// action bar says which actions the unit can do and why not, and
/// [BattlePlaceMenuOpened] what it can do at a place. Everything is the
/// pre-check's, for display (decision 3), and [BattleConfirmed] plans again
/// at the moment it sends.
///
/// The AP, the timers and what they allow run on between the host's
/// messages, so the bloc looks at the battle time again every second, and
/// with each state it emits, and puts what they give in the state.
///
/// A move is previewed before it is sent (M7 Issue 8): the move previewer plans
/// its path and AP cost on the map, for display only, and a refusal it expects
/// is shown and not sent; the player confirms, and the order goes with the
/// path it planned, which the host checks cell by cell. The host's answer
/// wins: a refusal shows as the host's, and an arrival that differs from the
/// preview's is said, never argued. Without a previewer a move goes straight
/// to the host, which searches the path.
///
/// It logs on `battle_team.BattleBloc`: each change of the
/// connection, each order and the answer, with its refusal code. Never a
/// unit, a position or any part of the state (decision 237).
/// {@endtemplate}
class BattleBloc extends Bloc<BattleBlocEvent, BattleState> {
  /// {@macro battle_bloc}
  new({required this._repository, required this._preCheck, this._movePreviewer})
    : _planner = OrderPlanner(_preCheck),
      // The battle is known from the start, so its log can be opened while it
      // runs (M7.18, decision 249).
      super(BattleState(battleId: _repository.battleId)) {
    on<BattleSubscriptionRequested>(_onStarted);
    on<BattleTicked>((event, emit) => _put(emit)(state));
    on<BattleUnitSelected>((event, emit) => _select(_put(emit), event.unitId));
    on<BattleFirstPersonEntered>(
      (event, emit) => _enterFirstPerson(_put(emit)),
    );
    on<BattleFirstPersonLeft>((event, emit) => _leaveFirstPerson(_put(emit)));
    on<BattleMovePreviewRequested>(
      (event, emit) => _previewMoveTo(_put(emit), event.to),
    );
    on<BattleMoveConfirmed>((event, emit) => _confirmMove(_put(emit)));
    on<BattleMoveCancelled>((event, emit) => _cancelMove(_put(emit)));
    on<BattleActionChosen>(
      (event, emit) => _chooseAction(_put(emit), event.action),
    );
    on<BattleAimed>((event, emit) => _aimAt(_put(emit), event.point));
    on<BattleHovered>((event, emit) => _hover(_put(emit), event.point));
    on<BattlePointed>((event, emit) => _pointed(_put(emit), event.pick));
    on<BattleTapped>(
      (event, emit) =>
          _tapped(_put(emit), event.pick, firstPerson: event.firstPerson),
    );
    on<BattlePressed>((event, emit) => _pressed(_put(emit), event.pick));
    on<BattleConfirmed>((event, emit) => _confirm(_put(emit)));
    on<BattleEscaped>((event, emit) => _escape(_put(emit)));
    on<BattlePlaceMenuOpened>(
      (event, emit) => _openPlaceMenu(
        _put(emit),
        event.place,
        unitAt: event.unitAt,
        enemyAt: event.enemyAt,
        relicAt: event.relicAt,
        towards: true,
      ),
    );
    on<BattlePlaceMenuClosed>((event, emit) => _closePlaceMenu(_put(emit)));
    on<BattlePlaceOptionChosen>(
      (event, emit) => _choosePlaceOption(_put(emit), event.option),
    );
    on<BattleMoveOrdered>(
      (event, emit) => _moveSelectedTo(_put(emit), event.to),
    );
    on<BattleHqTransferred>(
      (event, emit) => _transferHq(_put(emit), event.sectionId),
    );
    on<BattleFiredAimed>((event, emit) => _fireAimed(_put(emit), event.aim));
    on<BattleReloaded>((event, emit) => _reload(_put(emit)));
    on<BattleWeaponSwapped>((event, emit) => _swap(_put(emit), event.weapon));
  }

  /// Emits through [emit] a state with what it gives at the battle time now.
  _Emit _put(Emitter<BattleState> emit) =>
      (next) => emit(_derived(next));

  /// Where the battle's data comes from.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  /// What the client expects of a move: its path and cost (stack decision 8).
  final MovePreviewer? _movePreviewer;

  final OrderPlanner _planner;

  static final _log = Logger('battle_team.BattleBloc');

  /// A confirmed move whose arrival the host has not told yet: the unit, the
  /// arrival the preview showed and the end of its move before the order.
  ({String unitId, Duration expected, Duration? before})? _awaiting;

  Timer? _ticker;

  // The section's units when a purchase went out and none has come since;
  // null with no purchase waiting.
  Set<String>? _unitsBeforeBuy;

  // Whether the first view of the section's units has come: the commander is
  // selected by default then, once, never again.
  bool _firstViewSeen = false;

  // The version of the delta layer `BattleState.destroyed` was read from.
  int? _worldVersion;

  /// Connects to the battle, and follows the battle time every second.
  Future<void> _onStarted(
    BattleSubscriptionRequested event,
    Emitter<BattleState> emitter,
  ) {
    final emit = _put(emitter);
    _ticker ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => add(const BattleTicked()),
    );
    final following = Future.wait([
      emitter.onEach(
        _repository.connection,
        onData: (connection) => _onConnection(emit, connection),
      ),
      emitter.onEach(
        _repository.snapshots,
        onData: (snapshot) => _onSnapshot(emit, snapshot),
      ),
      emitter.onEach(
        _repository.sentOrders,
        onData: (order) => _onOrderSent(emit, order),
      ),
      emitter.onEach(_repository.refusedOrders, onData: _onOrderRefused),
      emitter.onEach(
        _repository.ended,
        onData: (_) {
          _log.info('the battle has ended');
          emit(state.copyWith(ended: true));
        },
      ),
    ]);
    _repository.start();
    return following;
  }

  void _onConnection(_Emit emit, ConnectionStatus connection) {
    _log.info('connection ${connection.name}');
    final next = switch (connection) {
      ConnectionStatus.connecting => BattleStatus.connecting,
      ConnectionStatus.connected => BattleStatus.playing,
      ConnectionStatus.lost => BattleStatus.lost,
      ConnectionStatus.stopped => BattleStatus.stopped,
    };
    emit(
      state.copyWith(
        status: next,
        stopReason: connection == ConnectionStatus.stopped
            ? _repository.stopReason
            : null,
      ),
    );
  }

  void _onSnapshot(_Emit emit, BattleSnapshot snapshot) {
    final worldChanged = snapshot.worldVersion != _worldVersion;
    _worldVersion = snapshot.worldVersion;
    final next = state.copyWith(
      units: snapshot.units,
      relics: snapshot.relics,
      storedWeapons: snapshot.section?.storedWeapons,
      storagePlaceId: () => snapshot.section?.storagePlaceId,
      sharing: () => snapshot.roster?.sharing ?? state.sharing,
      sectionLevel: () => switch (snapshot.section) {
        final section? => SectionLevel(
          _preCheck.units.progression,
        ).levelFor(section.xp),
        null => null,
      },
      team: snapshot.team,
      sectionId: snapshot.sectionId,
      weather: snapshot.weather,
      destroyed: worldChanged
          ? [
              for (final event in snapshot.world)
                if (event is ObjectDestroyed) ...event.cells,
            ]
          : null,
      managesHq: snapshot.managesHq,
      recalls: snapshot.recalls,
      revision: state.revision + 1,
      viewAt: snapshot.at,
    );
    // The unit whose eyes the player looks through died, was stored or left
    // the section's sight: back to the overview.
    final lost =
        next.viewMode is FirstPersonMode && !next.canSeeFrom(next.seenFrom);
    if (lost) _log.info('first person ended: the unit is gone');
    // A target the section stops seeing is no target any more.
    final targetGone = next.targetId != null && next.target == null;
    // The selected unit the player no longer orders (the HQ, whose manager
    // changed, HQ-09) has no action under way any more.
    final selected = next.selected;
    final ordersLost = selected != null && !next.orders(selected);
    // A preview of a unit that moved, left or is no longer selected is stale.
    final pending = next.pendingMove;
    final stale =
        pending != null &&
        (ordersLost ||
            next.selectedId != pending.unitId ||
            next.positionOf(pending.unitId) != pending.from);
    // An order prepared for a unit that is gone, or for a target the section
    // stopped seeing, is stale too.
    final prepared = next.pendingAction;
    final preparedStale =
        prepared != null &&
        (next.selectedId != prepared.unitId ||
            !next.canAct(next.units[prepared.unitId]) ||
            _gone(next, prepared));
    // What stays prepared is planned again on the new view: the AP and the
    // rounds a shot left, a target that walks.
    final time = _repository.battleTime;
    final replanned = prepared == null || preparedStale || time == null
        ? null
        : _replan(prepared, next, time);
    final note = _arrivalNote(next);
    final commander = _defaultSelection(next);
    final bought = _boughtUnit(next);
    emit(
      next.copyWith(
        selectedId: commander == null ? null : () => commander,
        viewMode: lost ? const TopDownMode() : null,
        targetId: targetGone ? () => null : null,
        aiming: ordersLost ? () => null : null,
        pendingMove: stale ? () => null : null,
        pendingAction: preparedStale
            ? () => null
            : replanned == null
            ? null
            : () => replanned,
        arrivalNote: note == null ? null : () => note,
      ),
    );
    if (bought != null) _select(emit, bought);
  }

  /// The commander the player gets selected on the first view of the
  /// section's units, on the field or not (stored, carried); null when it has
  /// none, and ever after.
  String? _defaultSelection(BattleState next) {
    if (_firstViewSeen || next.sectionUnits.isEmpty) return null;
    _firstViewSeen = true;
    return next.sectionUnits
        .where((unit) => unit.unitType == 'commander')
        .firstOrNull
        ?.unitId;
  }

  /// The unit bought since the order went out: the first of the section's
  /// units that [_unitsBeforeBuy] did not hold. Null while none came, or
  /// when no purchase waits.
  String? _boughtUnit(BattleState next) {
    final before = _unitsBeforeBuy;
    if (before == null) return null;
    final bought = next.sectionUnits
        .where((unit) => !before.contains(unit.unitId))
        .firstOrNull;
    if (bought != null) _unitsBeforeBuy = null;
    return bought?.unitId;
  }

  /// A purchase or a deployment the player ordered: the unit it brings is
  /// selected, stored or on the field. A deployment names its unit; a
  /// purchase waits for the unit to come in the view.
  void _onOrderSent(_Emit emit, Order order) {
    switch (order) {
      case Deploy(:final unitId):
        _select(emit, unitId);
      case BuyUnit():
        _unitsBeforeBuy = {for (final unit in state.sectionUnits) unit.unitId};
      case _:
        break;
    }
  }

  void _onOrderRefused(Order order) {
    if (order is BuyUnit) _unitsBeforeBuy = null;
  }

  /// Whether the unit or the relic [pending] was aimed at has left the view
  /// of the section.
  bool _gone(BattleState next, PendingAction pending) {
    final id = pending.targetId;
    if (id == null) return false;
    return switch (pending.action) {
      UnitAction.capture ||
      UnitAction.push => !next.relics.any((relic) => relic.relicId == id),
      _ => next.units[id]?.position == null,
    };
  }

  /// The arrival the host gave a confirmed move, when it differs from the
  /// preview's by more than a second (stack decision 8).
  ArrivalNote? _arrivalNote(BattleState next) {
    final awaiting = _awaiting;
    if (awaiting == null) return null;
    final unit = next.units[awaiting.unitId];
    if (unit == null) {
      _awaiting = null;
      return null;
    }
    final host = unit.movingUntil;
    // Not told yet: the view still holds the end of the previous move.
    if (host == null || host == awaiting.before) return null;
    _awaiting = null;
    if ((host - awaiting.expected).abs() <= const Duration(seconds: 1)) {
      return null;
    }
    _log.warning('move arrival differs from the preview');
    return ArrivalNote(
      unitId: awaiting.unitId,
      expected: awaiting.expected,
      host: host,
    );
  }

  /// [state] with what it gives at the battle time now: the AP, the action
  /// bar, the aim overlay, the weapon swaps, the selected unit's camouflage
  /// and level, and the capture pots.
  BattleState _derived(BattleState state) {
    final time = _repository.battleTime;
    final unit = state.selected;
    final store = unit == null || time == null
        ? null
        : _planStore(state, unit, time);
    return state.copyWith(
      ap: {
        for (final own in [...state.sectionUnits, ...state.teamUnits])
          if (own.private case final private?)
            own.unitId: ?_repository.apNow(private.ap),
      },
      storePlan: () => store,
      // The cost under the pointer gives way to the preview that waits for
      // its confirmation, and to the end of the aiming.
      hint: () =>
          state.aiming == null ||
              state.pendingMove != null ||
              state.pendingAction != null
          ? null
          : state.hint,
      actionBar: unit == null || time == null || store == null
          ? const []
          : _actionBar(state, unit, time, store),
      aimOverlay: () => _aimOverlay(state, time),
      swaps: {
        if (unit != null)
          for (final weapon in _preCheck.swappable(unit, state.storedWeapons))
            weapon: time == null
                ? const PreCheckRefused(PreCheckRefusal.notOnField)
                : _swapCheck(state, unit, weapon),
      },
      magazine: () => _preCheck.weaponType(unit?.weapon)?.magazineCapacity,
      camouflage: () => switch (unit) {
        final unit? => _preCheck.units.unitTypes[unit.unitType]?.camouflageM,
        null => null,
      },
      shareWith: () => _shareWith(state),
      pots: {
        for (final relic in state.relics)
          relic.relicId: ?RelicPot.of(
            relic: relic,
            team: state.team,
            units: state.units.values,
            preCheck: _preCheck,
          ),
      },
    );
  }

  /// The AP of [unit] now, when the section owns it.
  double? _apOf(UnitView unit) => switch (unit.private) {
    final private? => _repository.apNow(private.ap),
    null => null,
  };

  /// The selected teammate commander when the section's own commander
  /// stands within reach of him on the field: the player may share with him
  /// (decision 270).
  String? _shareWith(BattleState from) {
    final other = from.selected;
    final sharing = from.sharing;
    if (other == null ||
        sharing == null ||
        !from.isTeammate(other) ||
        !_leads(other)) {
      return null;
    }
    final own = from.sectionUnits.where(_leads).firstOrNull;
    return _preCheck.withinReach(own, other, sharing) ? other.unitId : null;
  }

  /// Whether [unit]'s type leads its section: a commander (decision 250).
  bool _leads(UnitView unit) =>
      _preCheck.units.unitTypes[unit.unitType]?.life.leadsSection ?? false;

  /// What a store order for the field unit [unit] of [from] would do at
  /// [time]: stored at once next to the portal, or a recall from afar (HQ-31,
  /// HQ-32). Sending it is `StorageBloc`'s.
  StorePlan _planStore(BattleState from, UnitView unit, Duration time) =>
      _preCheck.store(
        unit: unit,
        portal: _storageOf(from),
        units: from.sectionUnits,
        time: time,
        recalledUntil: from.recalls[unit.unitId],
      );

  /// Selects [unitId] when it is one of the section's units, one its team
  /// owns (the HQ, HQ-09, decision 263) or a teammate's, to see it
  /// (decision 270); anything else clears the selection. Selecting another
  /// unit than the one the battle is seen from goes back to the overview.
  void _select(_Emit emit, String? unitId) {
    final unit = state.units[unitId];
    final selected =
        unit != null && (state.selects(unit) || state.isTeammate(unit))
        ? unitId
        : null;
    final mode = state.viewMode;
    final leaves = mode is FirstPersonMode && mode.unitId != selected;
    if (leaves) _log.info('first person ended: the selection changed');
    emit(
      state.copyWith(
        selectedId: () => selected,
        targetId: () => null,
        aiming: () => null,
        pendingMove: () => null,
        pendingAction: () => null,
        arrivalNote: () => null,
        viewMode: leaves ? const TopDownMode() : null,
      ),
    );
  }

  /// Sees the battle through the eyes of the selected unit (decision 5),
  /// when it is one of the section's, alive and on the field.
  void _enterFirstPerson(_Emit emit) {
    final unit = state.selected;
    if (unit == null || !state.canSeeFrom(unit)) return;
    _log.info('first person entered');
    emit(state.copyWith(viewMode: FirstPersonMode(unit.unitId)));
  }

  /// Back to the overview from a unit's eyes.
  void _leaveFirstPerson(_Emit emit) {
    if (state.viewMode is! FirstPersonMode) return;
    _log.info('first person left');
    emit(state.copyWith(viewMode: const TopDownMode()));
  }

  /// Plans the move of the selected unit to [to] and shows it, sending
  /// nothing: the path and its AP cost, or why the client expects the host to
  /// refuse it (COMBAT-03, COMBAT-06, MAP-47, MAP-50). [BattleMoveConfirmed]
  /// sends it. A move the client cannot plan goes straight to the host.
  Future<void> _previewMoveTo(_Emit emit, Position to) async {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing || unit == null || time == null) {
      return;
    }
    final plan = _plan(unit, to, time);
    if (plan is MoveUnplanned) {
      await _sendMove(emit, unit, to);
      return;
    }
    _log.info(
      plan is MoveRefused
          ? 'move not previewable: ${plan.reason.code}'
          : 'move previewed',
    );
    emit(
      state.copyWith(
        pendingMove: () => PendingMove(
          unitId: unit.unitId,
          from: unit.position ?? const Position(0, 0, 0),
          plan: plan,
        ),
        arrivalNote: () => null,
      ),
    );
  }

  /// Sends the previewed move, with the path it planned (stack decision 8).
  Future<void> _confirmMove(_Emit emit) async {
    final pending = state.pendingMove;
    final unit = state.units[pending?.unitId];
    final plan = pending?.plan;
    emit(state.copyWith(pendingMove: () => null, aiming: () => null));
    if (unit == null || !state.orders(unit) || plan is! MovePreview) return;
    await _sendMove(emit, unit, plan.destination, plan: plan);
  }

  /// Drops the previewed move.
  void _cancelMove(_Emit emit) {
    if (state.pendingMove == null) return;
    emit(state.copyWith(pendingMove: () => null));
  }

  // The unit, then the action, then the place (M7 Issue 17): nothing is sent
  // by a tap on the ground; an action is chosen first, its place or target
  // aimed at, the preview confirmed.

  /// The bar of [unit], selected in [from]: its own actions only, each on or
  /// off with the refusal the pre-check expects at [time] (decision 245);
  /// none for a unit the player does not order (the HQ another player
  /// manages, HQ-09). [store] is what storing the unit would do.
  List<ActionSlot> _actionBar(
    BattleState from,
    UnitView unit,
    Duration time,
    StorePlan store,
  ) => from.orders(unit)
      ? ActionBar.of(
          unit: unit,
          preCheck: _preCheck,
          time: time,
          canView: from.canSeeFrom(unit),
          store: store,
        )
      : const [];

  /// Chooses [action] for the selected unit. An action that needs a place, a
  /// unit or a relic puts the map in aiming mode (choosing it again leaves
  /// it); one that only wants confirming prepares its order; one that happens
  /// at once (reload, the unit's view) does. An action the bar shows off is
  /// not chosen: the notice says why. Storing is `StorageBloc`'s.
  Future<void> _chooseAction(_Emit emit, UnitAction action) async {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing || unit == null || time == null) {
      return;
    }
    final slot = _actionBar(
      state,
      unit,
      time,
      const StoredNow(),
    ).where((slot) => slot.action == action).firstOrNull;
    if (slot == null) return;
    if (slot.refusal case final refusal?) {
      _log.warning('action ${action.name} not chosen: $refusal');
      emit(
        state.copyWith(
          notice: () => OrderNotice(
            order: action.orderName,
            unitId: unit.unitId,
            refusal: refusal,
          ),
        ),
      );
      return;
    }
    switch (action.aim) {
      case ActionAim.atOnce:
        if (action == UnitAction.reload) {
          await _reload(emit);
        } else if (action == UnitAction.view) {
          state.viewMode is FirstPersonMode
              ? _leaveFirstPerson(emit)
              : _enterFirstPerson(emit);
        }
      case ActionAim.itself:
        _aim(
          emit,
          action,
          pending: _planner.plan(unit: unit, action: action, time: time),
        );
      case ActionAim.place || ActionAim.unit || ActionAim.relic:
        // Choosing it again gives it up.
        _aim(emit, state.aiming == action ? null : action);
    }
  }

  /// Puts the map in aiming mode for [action], or out of it when null; what
  /// was aimed or previewed before is dropped.
  void _aim(_Emit emit, UnitAction? action, {PendingAction? pending}) {
    _log.info(action == null ? 'aiming left' : 'aiming ${action.name}');
    emit(
      state.copyWith(
        aiming: () => action,
        pendingMove: () => null,
        pendingAction: () => pending,
        targetId: () => null,
        arrivalNote: () => null,
      ),
    );
  }

  /// Aims the action the player chose at [point]: a place, a unit of the
  /// section's view or a relic. It prepares the order and its cost, and sends
  /// nothing; [BattleConfirmed] does. What [point] names that the action
  /// cannot be aimed at (a friend to fire at, a place to repair) is ignored.
  Future<void> _aimAt(_Emit emit, AimPoint point) async {
    final unit = state.selected;
    final action = state.aiming;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing ||
        unit == null ||
        action == null ||
        time == null) {
      return;
    }
    if (action == UnitAction.move) {
      if (point.place case final to?) await _previewMoveTo(emit, to);
      return;
    }
    final prepared = _prepare(unit, action, time, point);
    if (prepared == null) return;
    _log.info('order ${action.orderName} prepared');
    emit(
      state.copyWith(
        pendingAction: () => prepared,
        targetId: () => action == UnitAction.fire ? prepared.targetId : null,
      ),
    );
  }

  /// The order [action] of [unit] makes at [point], or null when [point] is
  /// not what the action can be aimed at: a friend to fire at, a place to
  /// repair.
  PendingAction? _prepare(
    UnitView unit,
    UnitAction action,
    Duration time,
    AimPoint point,
  ) {
    final other = state.units[point.unitId];
    final relic = state.relics
        .where((relic) => relic.relicId == point.relicId)
        .firstOrNull;
    return switch (action) {
      UnitAction.pound => _planner.plan(
        unit: unit,
        action: action,
        time: time,
        place: point.place,
      ),
      // A fire order aims at enemies only (decision 247).
      UnitAction.fire when other != null && other.team != unit.team =>
        _planner.plan(unit: unit, action: action, time: time, target: other),
      UnitAction.repair || UnitAction.heal when other != null => _planner.plan(
        unit: unit,
        action: action,
        time: time,
        target: other,
      ),
      UnitAction.capture || UnitAction.push => _planner.plan(
        unit: unit,
        action: action,
        time: time,
        relic: relic,
      ),
      _ => null,
    };
  }

  /// The pointer is over [point] (none: it left): what the chosen action
  /// would cost there goes in the state's hint, to show under the pointer
  /// while it is aimed. Sends nothing.
  void _hover(_Emit emit, AimPoint? point) =>
      emit(state.copyWith(hint: () => point == null ? null : _hintAt(point)));

  /// The pointer is over [pick]: what the chosen action would cost at what
  /// it aims at there goes in the hint; nothing while a preview waits for its
  /// confirmation.
  void _pointed(_Emit emit, BattlePick pick) {
    final action = state.aiming;
    if (action == null ||
        state.pendingMove != null ||
        state.pendingAction != null) {
      return;
    }
    _hover(emit, _aimOf(action, pick));
  }

  /// What [action] aims at in [pick]: a place, a unit (an enemy for a shot,
  /// decision 247) or a relic, as it asks; null when [pick] holds none.
  AimPoint? _aimOf(UnitAction action, BattlePick pick) {
    final unitId = action == UnitAction.fire ? pick.enemyId : pick.unitId;
    return switch (action.aim) {
      ActionAim.place when pick.place != null => AimPoint(place: pick.place),
      ActionAim.unit when unitId != null => AimPoint(unitId: unitId),
      ActionAim.relic when pick.relicId != null => AimPoint(
        relicId: pick.relicId,
      ),
      _ => null,
    };
  }

  /// A tap on [pick]. With an action chosen it aims it: a place of the
  /// ground, a unit or a relic, as the action asks. With none, a tap on a
  /// unit the player selects (one of the section's, its team's HQ: HQ-09,
  /// decision 263) selects it, or lets it go, and a tap on the ground gives
  /// no order (M7 Issue 17).
  Future<void> _tapped(
    _Emit emit,
    BattlePick pick, {
    required bool firstPerson,
  }) async {
    final action = state.aiming;
    if (action != null && state.selected != null) {
      final point = _aimOf(action, pick);
      // From a unit's eyes a move is a step of a stream (stack decision 3)
      // and goes at once; the rest is previewed and confirmed.
      if (action == UnitAction.move && firstPerson && pick.place != null) {
        await _moveSelectedTo(emit, pick.place!);
        return;
      }
      // A fire order aims at enemies only (decision 247): a tap with no
      // enemy under it goes on to the selection below.
      if (point != null) {
        await _aimAt(emit, point);
        return;
      }
    }
    final unit = state.units[pick.unitId];
    final selectable = unit != null && state.selects(unit) ? unit.unitId : null;
    if (selectable != null) {
      _select(emit, selectable == state.selectedId ? null : selectable);
    }
  }

  /// A press on [pick] (a right-click, a long press): on a teammate's unit,
  /// selects it to see it (decision 270); elsewhere, the actions the selected
  /// unit can do at the place (M7 Issue 17) go in the place menu.
  void _pressed(_Emit emit, BattlePick pick) {
    if (state.units[pick.unitId] case final pressed?
        when state.isTeammate(pressed)) {
      _select(emit, pressed.unitId);
      return;
    }
    final unit = state.selected;
    final place = pick.place;
    if (unit == null || place == null || !state.orders(unit)) return;
    _openPlaceMenu(
      emit,
      place,
      unitAt: state.units[pick.unitId],
      enemyAt: state.units[pick.enemyId],
      relicAt: state.relics
          .where((relic) => relic.relicId == pick.relicId)
          .firstOrNull,
    );
  }

  /// What the chosen action would cost at [point]. Null while nothing is
  /// aimed, or when [point] is nothing the action can be aimed at.
  AimHint? _hintAt(AimPoint point) {
    final unit = state.selected;
    final action = state.aiming;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing ||
        unit == null ||
        action == null ||
        time == null) {
      return null;
    }
    if (action == UnitAction.move) {
      final to = point.place;
      return to == null
          ? null
          : switch (_plan(unit, to, time)) {
              MovePreview(:final costAp, :final lengthM) => AimHint(
                costAp: costAp,
                distanceM: lengthM,
              ),
              MoveRefused(:final reason, :final costAp) => AimHint(
                costAp: costAp,
                refusal: reason.code,
              ),
              MoveUnplanned() => null,
            };
    }
    final prepared = _prepare(unit, action, time, point);
    return prepared == null
        ? null
        : AimHint(
            costAp: prepared.costAp,
            distanceM: prepared.distanceM,
            targetId: prepared.targetId,
            targetType: state.targetTypeOf(prepared.targetId),
            refusal: prepared.refusal,
          );
  }

  /// Sends what the player prepared: the previewed move, or the other order,
  /// planned again now (the AP and the view have moved on since the preview).
  /// A shot keeps its target in focus and the aiming on, with the next shot
  /// prepared: Confirm fires again, a tap picks another target.
  Future<void> _confirm(_Emit emit) async {
    if (state.pendingMove != null) {
      await _confirmMove(emit);
      return;
    }
    final pending = state.pendingAction;
    final time = _repository.battleTime;
    if (pending == null || time == null) return;
    if (state.units[pending.unitId] == null) return;
    // A shot keeps its target and the aiming: the next one is a Confirm away.
    final keeps = pending.action == UnitAction.fire;
    emit(
      state.copyWith(
        pendingAction: () => null,
        aiming: keeps ? null : () => null,
        targetId: keeps ? null : () => null,
      ),
    );
    final fresh = _replan(pending, state, time);
    final refusal = fresh?.refusal ?? (fresh == null ? 'unknown_target' : null);
    final name = pending.action.orderName;
    if (refusal != null) {
      _log.warning('order $name not sent: $refusal');
      emit(
        state.copyWith(
          notice: () => OrderNotice(
            order: name,
            unitId: pending.unitId,
            refusal: refusal,
          ),
        ),
      );
    } else {
      await _order(emit, pending.unitId, name, fresh!.order);
    }
    if (keeps) _aimAgain(emit, pending);
  }

  /// After [shot], prepares the next shot at the same target, unless the
  /// player moved on while it went (another target, unit or action).
  void _aimAgain(_Emit emit, PendingAction shot) {
    final time = _repository.battleTime;
    if (isClosed ||
        time == null ||
        state.pendingAction != null ||
        state.aiming != shot.action ||
        state.selectedId != shot.unitId ||
        state.targetId != shot.targetId) {
      return;
    }
    final next = _replan(shot, state, time);
    if (next != null) emit(state.copyWith(pendingAction: () => next));
  }

  /// [pending] planned again on [from] at battle time [time]: the AP, the
  /// rounds and where its target stands have moved on since it was prepared.
  /// Null when its unit is gone or it aims at nothing any more.
  PendingAction? _replan(
    PendingAction pending,
    BattleState from,
    Duration time,
  ) {
    final unit = from.units[pending.unitId];
    if (unit == null) return null;
    return _planner.plan(
      unit: unit,
      action: pending.action,
      time: time,
      target: from.units[pending.targetId],
      relic: from.relics
          .where((relic) => relic.relicId == pending.targetId)
          .firstOrNull,
      place: pending.place,
    );
  }

  /// Escape and the back button: gives up what is under way, one step at a
  /// time: the preview, then the aiming, then the selection.
  void _escape(_Emit emit) {
    if (state.pendingMove != null) {
      _cancelMove(emit);
    } else if (state.pendingAction != null) {
      emit(state.copyWith(pendingAction: () => null, targetId: () => null));
    } else if (state.aiming != null) {
      _aim(emit, null);
    } else {
      _select(emit, null);
    }
  }

  /// What the map shows while the chosen action is aimed: its range, how far
  /// the AP reach, the valid targets of the section's view and where a pound
  /// lands; null while nothing is aimed.
  AimOverlay? _aimOverlay(BattleState from, Duration? time) {
    final unit = from.selected;
    final action = from.aiming;
    if (unit == null || action == null || time == null) return null;
    return AimOverlay.of(
      unit: unit,
      action: action,
      preCheck: _preCheck,
      planner: _planner,
      time: time,
      ap: _apOf(unit),
      units: from.units.values,
      relics: from.relics,
      previewer: _movePreviewer,
      pending: from.pendingAction,
    );
  }

  /// The player pressed [place] (a right-click, a long press) or chose it in
  /// the list of what is around the selected unit: what the unit can do
  /// there, with the cost of each, goes in the state's place options; [unitAt]
  /// and [relicAt] are what stands there in the section's view ([enemyAt] the
  /// enemy unit, its HQ included, which Fire aims at). What it cannot do
  /// stays, off, with the reason; with [towards], a place it cannot go to also
  /// has the move that takes it nearer. With nothing to offer there is no
  /// menu, and the same place may be asked for again.
  void _openPlaceMenu(
    _Emit emit,
    Position place, {
    UnitView? unitAt,
    UnitView? enemyAt,
    RelicView? relicAt,
    bool towards = false,
  }) {
    final options = _placeOptions(
      place,
      unitAt: unitAt,
      enemyAt: enemyAt,
      relicAt: relicAt,
      towards: towards,
    );
    if (options.isEmpty) return _closePlaceMenu(emit);
    emit(
      state.copyWith(
        placeOptions: options,
        placeAt: () => place,
        placeTerrain: () => _movePreviewer?.terrainAt(place),
      ),
    );
  }

  /// The place menu closed with nothing taken.
  void _closePlaceMenu(_Emit emit) => emit(
    state.copyWith(
      placeOptions: const [],
      placeAt: () => null,
      placeTerrain: () => null,
    ),
  );

  List<PlaceOption> _placeOptions(
    Position place, {
    UnitView? unitAt,
    UnitView? enemyAt,
    RelicView? relicAt,
    bool towards = false,
  }) {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing || unit == null || time == null) {
      return const [];
    }
    return PlaceMenu(planner: _planner, previewer: _movePreviewer).options(
      unit: unit,
      place: place,
      time: time,
      seen: state.units.values,
      unitAt: unitAt,
      enemyAt: enemyAt,
      relicAt: relicAt,
      actions: [
        for (final slot in _actionBar(state, unit, time, const StoredNow()))
          slot.action,
      ],
      towards: towards,
    );
  }

  /// Takes the line [option] of the place menu: its action, aimed at the place
  /// it names, ready to confirm. A line that is off does nothing.
  Future<void> _choosePlaceOption(_Emit emit, PlaceOption option) async {
    _closePlaceMenu(emit);
    if (!option.isOn) return;
    _aim(emit, option.action);
    await _aimAt(emit, option.point);
  }

  /// Orders the selected unit to move to [to] at once, without a preview:
  /// from first person, where a move is a step of a stream (stack decision
  /// 3). An order the client expects refused is not sent.
  Future<void> _moveSelectedTo(_Emit emit, Position to) async {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (unit == null) return;
    final plan = time == null ? const MoveUnplanned() : _plan(unit, to, time);
    if (plan is MoveRefused) {
      _log.warning('order move not sent: ${plan.reason.code}');
      emit(
        state.copyWith(
          notice: () => OrderNotice(
            order: 'move',
            unitId: unit.unitId,
            refusal: plan.reason.code,
          ),
        ),
      );
      return;
    }
    await _sendMove(emit, unit, to, plan: plan is MovePreview ? plan : null);
  }

  MovePlan _plan(UnitView unit, Position to, Duration time) =>
      _movePreviewer?.preview(
        unit: unit,
        destination: to,
        seen: state.units.values,
        time: time,
      ) ??
      const MoveUnplanned();

  /// Sends the move of [unit] to [to], along the path of [plan] when there is
  /// one, and waits for the host to say when it arrives.
  Future<void> _sendMove(
    _Emit emit,
    UnitView unit,
    Position to, {
    MovePreview? plan,
  }) async {
    if (state.status != BattleStatus.playing) return;
    final before = unit.movingUntil;
    final refusal = await _order(
      emit,
      unit.unitId,
      'move',
      Move(unitId: unit.unitId, to: to, path: plan?.cells),
    );
    if (refusal == null && plan != null && !isClosed) {
      _awaiting = (
        unitId: unit.unitId,
        expected: plan.arrivesAt,
        before: before,
      );
    }
  }

  // The weapon: what the buttons show (stack decision 8, display only) ...

  /// What the client expects of [unit] of [from] swapping for [weapon].
  PreChecked _swapCheck(BattleState from, UnitView unit, String weapon) =>
      _preCheck.swap(
        unit: unit,
        weapon: weapon,
        stored: from.storedWeapons,
        storage: _storageOf(from),
      );

  /// The position of the section's storage place in [from] (HQ-03, HQ-27).
  Position? _storageOf(BattleState from) =>
      storagePlaceOf(from.storagePlaceId, from.units);

  Position? get _storage => _storageOf(state);

  // ... and the orders (COMBAT-11 to COMBAT-14, COMBAT-26 to COMBAT-33).

  /// Hands the HQ to the player of the section [sectionId] (HQ-51).
  Future<void> _transferHq(_Emit emit, String sectionId) async {
    final hq = state.teamUnits.firstOrNull;
    if (!state.managesHq || hq == null) return;
    await _order(
      emit,
      hq.unitId,
      'transfer_hq',
      TransferHq(sectionId: sectionId),
    );
  }

  /// Orders the selected unit to fire toward [aim], from first person
  /// (COMBAT-14, decision 183).
  Future<void> _fireAimed(_Emit emit, Direction aim) {
    final time = _repository.battleTime;
    if (state.viewMode is! FirstPersonMode || time == null) {
      return Future.value();
    }
    return _weapon(
      emit,
      'fireAimed',
      (unit, now) => _preCheck.fireAimed(shooter: unit, time: now),
      (unit) => FireAimed(unitId: unit.unitId, aim: aim, fireTime: time),
    );
  }

  /// Orders the selected unit to reload (COMBAT-33).
  Future<void> _reload(_Emit emit) => _weapon(
    emit,
    'reload',
    (unit, _) => _preCheck.reload(unit),
    (unit) => Reload(unitId: unit.unitId),
  );

  /// Orders the selected unit to take [weapon] from the section's storage
  /// (COMBAT-28).
  Future<void> _swap(_Emit emit, String weapon) => _weapon(
    emit,
    'swap',
    (unit, _) => _preCheck.swap(
      unit: unit,
      weapon: weapon,
      stored: state.storedWeapons,
      storage: _storage,
    ),
    (unit) => SwapWeapon(unitId: unit.unitId, weapon: weapon),
  );

  /// Sends the weapon order [build] makes for the selected unit when [check]
  /// sees nothing against it; else shows what the client expects the host to
  /// say, and sends nothing.
  Future<void> _weapon(
    _Emit emit,
    String name,
    PreChecked Function(UnitView unit, Duration time) check,
    Order Function(UnitView unit) build,
  ) async {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing || unit == null || time == null) {
      return;
    }
    if (check(unit, time) case PreCheckRefused(:final reason)) {
      _log.warning('order $name not sent: ${reason.code}');
      emit(
        state.copyWith(
          notice: () => OrderNotice(
            order: name,
            unitId: unit.unitId,
            refusal: reason.code,
          ),
        ),
      );
      return;
    }
    await _order(emit, unit.unitId, name, build(unit));
  }

  /// Sends [order] for [unitId] while playing, and shows the host's answer;
  /// completes with the host's refusal code, or null when it accepted it (and
  /// when nothing was sent).
  Future<String?> _order(
    _Emit emit,
    String unitId,
    String name,
    Order order,
  ) async {
    if (state.status != BattleStatus.playing) return null;
    final refusal = await sendOrder(_log, _repository, name, order);
    if (isClosed) return refusal;
    emit(
      state.copyWith(
        notice: () =>
            OrderNotice(order: name, unitId: unitId, refusal: refusal),
      ),
    );
    return refusal;
  }

  /// Closes; the repository is its provider's to close (an order it cuts
  /// off then shows nothing).
  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
