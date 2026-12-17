import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/connection_status.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/battle/orders/action_bar.dart';
import 'package:battle_team/battle/orders/aim_hint.dart';
import 'package:battle_team/battle/orders/aim_overlay.dart';
import 'package:battle_team/battle/orders/order_planner.dart';
import 'package:battle_team/battle/orders/place_menu.dart';
import 'package:battle_team/battle/orders/relic_pot.dart';
import 'package:battle_team/battle/orders/unit_action.dart';
import 'package:battle_team/battle/shots/shot_effect.dart';
import 'package:battle_team/battle/sounds/sound_cue.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'battle_state.dart';

/// {@template battle_cubit}
/// Plays one battle as one player through its repository, whose account is
/// signed in already: it keeps the section's view and sends the player's
/// orders. The host checks every order (stack decision 8); the client's
/// pre-check tells the buttons what it will refuse, for display only, and an
/// order it expects refused is not sent. The 3D view listens to it
/// (Observer), and to [shots], the shots the section sees.
///
/// Orders are the unit, then the action, then the place (M7 Issue 17): a tap
/// on the ground sends nothing. [chooseAction] puts the map in aiming mode,
/// [aimAt] prepares the order with its cost, [confirm] sends it and [escape]
/// gives up one step at a time; the state's action bar says which actions the
/// unit can do and why not, and [openPlaceMenu] what it can do at a place.
/// Everything is the pre-check's, for display (decision 3), and [confirm]
/// plans again at the moment it sends.
///
/// The AP, the timers and what they allow run on between the host's
/// messages, so the cubit looks at the battle time again every second, and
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
/// It logs on `battle_team.BattleCubit`: each change of the
/// connection, each order and the answer, with its refusal code. Never a
/// unit, a position or any part of the state (decision 237).
/// {@endtemplate}
class BattleCubit extends Cubit<BattleState> {
  /// {@macro battle_cubit}
  new({required this._repository, required this._preCheck, this._movePreviewer})
    : _planner = OrderPlanner(_preCheck),
      super(const BattleState());

  /// Where the battle's data comes from.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  /// What the client expects of a move: its path and cost (stack decision 8).
  final MovePreviewer? _movePreviewer;

  final OrderPlanner _planner;

  static final _log = Logger('battle_team.BattleCubit');

  /// A confirmed move whose arrival the host has not told yet: the unit, the
  /// arrival the preview showed and the end of its move before the order.
  ({String unitId, Duration expected, Duration? before})? _awaiting;

  final _subscriptions = <StreamSubscription<Object?>>[];
  Timer? _timer;

  // The section's units when a purchase went out and none has come since;
  // null with no purchase waiting.
  Set<String>? _unitsBeforeBuy;

  // Whether the first view of the section's units has come: the commander is
  // selected by default then, once, never again.
  bool _firstViewSeen = false;

  /// Connects to the battle, and follows the battle time every second.
  void start() {
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => emit(state));
    _subscriptions
      ..add(_repository.connection.listen(_onConnection))
      ..add(_repository.snapshots.listen(_onSnapshot))
      ..add(_repository.sentOrders.listen(_onOrderSent))
      ..add(_repository.refusedOrders.listen(_onOrderRefused))
      ..add(
        _repository.ended.listen((_) {
          _log.info('the battle has ended');
          emit(
            state.copyWith(ended: true, battleId: () => _repository.battleId),
          );
        }),
      );
    _repository.start();
  }

  void _onConnection(ConnectionStatus connection) {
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
        problem: connection == ConnectionStatus.stopped
            ? _repository.stopReason
            : null,
      ),
    );
  }

  void _onSnapshot(BattleSnapshot snapshot) {
    final next = state.copyWith(
      units: snapshot.units,
      hqs: snapshot.hqs,
      relics: snapshot.relics,
      storedWeapons: snapshot.section?.storedWeapons,
      team: snapshot.team,
      sectionId: snapshot.sectionId,
      weather: snapshot.weather,
      managesHq: snapshot.managesHq,
      recalls: snapshot.recalls,
      hqArrivals: snapshot.hqArrivals,
      revision: state.revision + 1,
      viewAt: snapshot.at,
    );
    // The unit whose eyes the player looks through died, was stored or left
    // the section's sight: back to the overview.
    final lost =
        next.viewMode is FirstPersonMode && !next.canSeeFrom(next.seenFrom);
    if (lost) _log.info('first person ended: the unit is gone');
    // A target the section stops seeing is no target any more.
    final targetGone =
        next.targetId != null &&
        next.target == null &&
        next.hqOf(next.targetId) == null;
    // The role went to someone else: the HQ, still selected, has no action
    // under way any more (HQ-09).
    final hqLost = next.selectedHq != null && !next.managesHq;
    // A preview of a unit or the HQ that moved, left or is no longer
    // selected is stale.
    final pending = next.pendingMove;
    final stale =
        pending != null &&
        (hqLost ||
            next.selectedId != pending.unitId ||
            next.positionOf(pending.unitId) != pending.from);
    // An order prepared for a unit that is gone, or for a target the section
    // stopped seeing, is stale too.
    final prepared = next.pendingAction;
    final preparedStale =
        prepared != null &&
        (hqLost ||
            next.selectedId != prepared.unitId ||
            (prepared.unitId != next.ownHqId &&
                !next.canSeeFrom(next.units[prepared.unitId])) ||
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
        aiming: hqLost ? () => null : null,
        pendingMove: stale ? () => null : null,
        pendingAction: preparedStale
            ? () => null
            : replanned == null
            ? null
            : () => replanned,
        arrivalNote: note == null ? null : () => note,
      ),
    );
    if (bought != null) select(bought);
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
  void _onOrderSent(Order order) {
    switch (order) {
      case Deploy(:final unitId):
        select(unitId);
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
      _ => next.units[id]?.position == null && next.hqOf(id) == null,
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

  /// The shots the section sees, to draw for a moment: transient, so not part
  /// of the state (decisions 234 and 237).
  Stream<List<ShotEffect>> get shots => _repository.shots;

  /// The sounds the section hears, to play once: transient like [shots].
  Stream<List<SoundCue>> get sounds => _repository.sounds;

  /// Emits [state] with what it gives at the battle time now: the AP, the
  /// action bar, the aim overlay, the weapon swaps and the capture pots;
  /// nothing when that is the state already.
  @override
  void emit(BattleState state) {
    final time = _repository.battleTime;
    final unit = state.selected;
    final store = unit == null || time == null
        ? null
        : _planStore(state, unit, time);
    final hqAp = switch (state.ownHq?.ap) {
      final ap? => _repository.apNow(ap),
      null => null,
    };
    super.emit(
      state.copyWith(
        ap: {
          for (final own in state.sectionUnits)
            if (own.private case final private?)
              own.unitId: ?_repository.apNow(private.ap),
        },
        hqAp: () => hqAp,
        storePlan: () => store,
        // The cost under the pointer gives way to the preview that waits for
        // its confirmation, and to the end of the aiming.
        hint: () =>
            state.aiming == null ||
                state.pendingMove != null ||
                state.pendingAction != null
            ? null
            : state.hint,
        actionBar: state.selectedHq != null
            ? ActionBar.ofHq(
                manages: state.managesHq,
                ap: hqAp,
                preCheck: _preCheck,
              )
            : unit == null || time == null || store == null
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
        pots: {
          for (final relic in state.relics)
            relic.relicId: ?RelicPot.of(
              relic: relic,
              team: state.team,
              units: state.units.values,
              preCheck: _preCheck,
            ),
        },
      ),
    );
  }

  /// The AP of [unit] now, when the section owns it.
  double? _apOf(UnitView unit) => switch (unit.private) {
    final private? => _repository.apNow(private.ap),
    null => null,
  };

  /// What a store order for the field unit [unit] of [from] would do at
  /// [time]: stored at once next to the portal, or a recall from afar (HQ-31,
  /// HQ-32). Sending it is `StorageCubit`'s.
  StorePlan _planStore(BattleState from, UnitView unit, Duration time) =>
      _preCheck.store(
        unit: unit,
        portal: _storageOf(from),
        units: from.sectionUnits,
        time: time,
        recalledUntil: from.recalls[unit.unitId],
      );

  /// Selects [unitId] when it is one of the section's units or the team's
  /// own HQ ([BattleState.ownHqId], HQ-09, decision 263); anything else
  /// clears the selection. Selecting another unit than the one the battle is
  /// seen from goes back to the overview.
  void select(String? unitId) {
    final mine =
        state.sectionUnits.any((unit) => unit.unitId == unitId) ||
        (unitId != null && unitId == state.ownHqId && state.ownHq != null);
    final selected = mine ? unitId : null;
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
  void enterFirstPerson() {
    final unit = state.selected;
    if (unit == null || !state.canSeeFrom(unit)) return;
    _log.info('first person entered');
    emit(state.copyWith(viewMode: FirstPersonMode(unit.unitId)));
  }

  /// Back to the overview from a unit's eyes.
  void leaveFirstPerson() {
    if (state.viewMode is! FirstPersonMode) return;
    _log.info('first person left');
    emit(state.copyWith(viewMode: const TopDownMode()));
  }

  /// Plans the move of the selected unit to [to] and shows it, sending
  /// nothing: the path and its AP cost, or why the client expects the host to
  /// refuse it (COMBAT-03, COMBAT-06, MAP-47, MAP-50). [confirmMove] sends
  /// it. A move the client cannot plan goes straight to the host.
  Future<void> previewMoveTo(Position to) async {
    final unit = state.selected;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing || unit == null || time == null) {
      return;
    }
    final plan = _plan(unit, to, time);
    if (plan is MoveUnplanned) {
      await _sendMove(unit, to);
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
  Future<void> confirmMove() async {
    final pending = state.pendingMove;
    final unit = state.units[pending?.unitId];
    final plan = pending?.plan;
    emit(state.copyWith(pendingMove: () => null, aiming: () => null));
    if (pending != null && pending.unitId == state.ownHqId) {
      if (plan is! MovePreview || !state.managesHq) return;
      await _order(
        pending.unitId,
        'move_hq',
        MoveHq(to: plan.destination, path: plan.cells),
      );
      return;
    }
    if (unit == null || plan is! MovePreview) return;
    await _sendMove(unit, plan.destination, plan: plan);
  }

  /// Drops the previewed move.
  void cancelMove() {
    if (state.pendingMove == null) return;
    emit(state.copyWith(pendingMove: () => null));
  }

  // The unit, then the action, then the place (M7 Issue 17): nothing is sent
  // by a tap on the ground; an action is chosen first, its place or target
  // aimed at, the preview confirmed.

  /// The bar of [unit], selected in [from]: its own actions only, each on or
  /// off with the refusal the pre-check expects at [time] (decision 245).
  /// [store] is what storing the unit would do.
  List<ActionSlot> _actionBar(
    BattleState from,
    UnitView unit,
    Duration time,
    StorePlan store,
  ) => ActionBar.of(
    unit: unit,
    preCheck: _preCheck,
    time: time,
    canView: from.canSeeFrom(unit),
    store: store,
  );

  /// Chooses [action] for the selected unit. An action that needs a place, a
  /// unit or a relic puts the map in aiming mode (choosing it again leaves
  /// it); one that only wants confirming prepares its order; one that happens
  /// at once (reload, the unit's view) does. An action the bar shows off is
  /// not chosen: the notice says why. Storing is `StorageCubit`'s.
  Future<void> chooseAction(UnitAction action) async {
    if (state.selectedHq != null) {
      _chooseHqAction(action);
      return;
    }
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
          await reload();
        } else if (action == UnitAction.view) {
          state.viewMode is FirstPersonMode
              ? leaveFirstPerson()
              : enterFirstPerson();
        }
      case ActionAim.itself:
        _aim(
          action,
          pending: _planner.plan(unit: unit, action: action, time: time),
        );
      case ActionAim.place || ActionAim.unit || ActionAim.relic:
        // Choosing it again gives it up.
        _aim(state.aiming == action ? null : action);
    }
  }

  /// Chooses [action] for the selected HQ (HQ-09): Move aims at a place,
  /// Heal at a unit of the team (choosing either again leaves it); handing
  /// it over is the view's dialog, then [transferHq]. Only its manager has
  /// a bar; an action the bar shows off (only Heal can be) is not chosen and
  /// says why.
  void _chooseHqAction(UnitAction action) {
    if (state.status != BattleStatus.playing) return;
    final slot = state.actionBar
        .where((slot) => slot.action == action)
        .firstOrNull;
    if (slot == null || action == UnitAction.transfer) return;
    if (slot.refusal case final refusal?) {
      _log.warning('HQ action ${action.name} not chosen: $refusal');
      emit(
        state.copyWith(
          notice: () => OrderNotice(
            order: 'hq_heal',
            unitId: state.ownHqId!,
            refusal: refusal,
          ),
        ),
      );
      return;
    }
    _aim(state.aiming == action ? null : action);
  }

  /// Puts the map in aiming mode for [action], or out of it when null; what
  /// was aimed or previewed before is dropped.
  void _aim(UnitAction? action, {PendingAction? pending}) {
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
  /// nothing; [confirm] does. What [point] names that the action cannot be
  /// aimed at (a friend to fire at, a place to repair) is ignored.
  Future<void> aimAt(AimPoint point) async {
    if (state.selectedHq case final hq?) {
      await _aimHqAt(hq, point);
      return;
    }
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
      if (point.place case final to?) await previewMoveTo(to);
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

  /// Aims the HQ's chosen action at [point] (HQ-10, HQ-50): Move previews
  /// the path to a place, Heal prepares the heal of a unit; nothing is sent
  /// until [confirm].
  Future<void> _aimHqAt(HqView hq, AimPoint point) async {
    final action = state.aiming;
    final time = _repository.battleTime;
    if (state.status != BattleStatus.playing ||
        !state.managesHq ||
        action == null ||
        time == null) {
      return;
    }
    if (action == UnitAction.move) {
      if (point.place case final to?) await _previewHqMove(hq, to, time);
      return;
    }
    final target = state.units[point.unitId];
    if (action != UnitAction.heal || target == null) return;
    _log.info('order hq_heal prepared');
    emit(state.copyWith(pendingAction: () => _hqHeal(hq, target, time)));
  }

  /// The HQ's move to [to], previewed on its own movement (decision 177);
  /// one the client cannot plan goes straight to the host, which searches
  /// the path.
  Future<void> _previewHqMove(HqView hq, Position to, Duration time) async {
    final plan =
        _movePreviewer?.previewHq(
          hq: hq,
          settings: _preCheck.hq,
          destination: to,
          time: time,
        ) ??
        const MoveUnplanned();
    final id = hqTargetId(hq.team);
    if (plan is MoveUnplanned) {
      emit(state.copyWith(aiming: () => null));
      await _order(id, 'move_hq', MoveHq(to: to));
      return;
    }
    _log.info(
      plan is MoveRefused
          ? 'HQ move not previewable: ${plan.reason.code}'
          : 'HQ move previewed',
    );
    emit(
      state.copyWith(
        pendingMove: () =>
            PendingMove(unitId: id, from: hq.position, plan: plan),
        arrivalNote: () => null,
      ),
    );
  }

  /// The heal of [target] by [hq] at [time] (HQ-50), with its cost and what
  /// the pre-check expects of it.
  PendingAction _hqHeal(HqView hq, UnitView target, Duration time) {
    final at = target.position;
    return PendingAction(
      action: UnitAction.heal,
      unitId: hqTargetId(hq.team),
      order: HqHeal(targetId: target.unitId),
      targetId: target.unitId,
      place: at,
      distanceM: at == null ? null : _preCheck.distanceM(hq.position, at),
      costAp: _preCheck.hq.healAp,
      refusal: switch (_preCheck.hqHeal(
        hqView: hq,
        target: target,
        time: time,
      )) {
        PreCheckRefused(:final reason) => reason.code,
        PreCheckPassed() => null,
      },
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
    final hq = state.hqs.where((hq) => hq.team == point.hqTeam).firstOrNull;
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
      UnitAction.fire when hq != null && hq.team != unit.team => _planner.plan(
        unit: unit,
        action: action,
        time: time,
        hq: hq,
      ),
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
  void hover(AimPoint? point) =>
      emit(state.copyWith(hint: () => point == null ? null : _hintAt(point)));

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
  Future<void> confirm() async {
    if (state.pendingMove != null) {
      await confirmMove();
      return;
    }
    final pending = state.pendingAction;
    final time = _repository.battleTime;
    if (pending == null || time == null) return;
    final byHq = pending.unitId == state.ownHqId;
    if (!byHq && state.units[pending.unitId] == null) return;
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
    // The HQ prepares only its heal: its move is a preview (HQ-50).
    final name = byHq ? 'hq_heal' : pending.action.orderName;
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
      await _order(pending.unitId, name, fresh!.order);
    }
    if (keeps) _aimAgain(pending);
  }

  /// After [shot], prepares the next shot at the same target, unless the
  /// player moved on while it went (another target, unit or action).
  void _aimAgain(PendingAction shot) {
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
    if (pending.unitId == from.ownHqId) {
      final hq = from.ownHq;
      final target = from.units[pending.targetId];
      return hq == null || target == null ? null : _hqHeal(hq, target, time);
    }
    final unit = from.units[pending.unitId];
    if (unit == null) return null;
    return _planner.plan(
      unit: unit,
      action: pending.action,
      time: time,
      target: from.units[pending.targetId],
      hq: from.hqOf(pending.targetId),
      relic: from.relics
          .where((relic) => relic.relicId == pending.targetId)
          .firstOrNull,
      place: pending.place,
    );
  }

  /// Escape and the back button: gives up what is under way, one step at a
  /// time: the preview, then the aiming, then the selection.
  void escape() {
    if (state.pendingMove != null) {
      cancelMove();
    } else if (state.pendingAction != null) {
      emit(state.copyWith(pendingAction: () => null, targetId: () => null));
    } else if (state.aiming != null) {
      _aim(null);
    } else {
      select(null);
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

  /// The player pressed [place] (a right-click, a long press): what the
  /// selected unit can do there, with the cost of each, goes in the state's
  /// place options; [unitAt] and [relicAt] are what stands there in the
  /// section's view ([enemyAt] the enemy unit and [hqTeam] the enemy HQ, which
  /// Fire aims at). What it cannot do stays, off, with the reason.
  void openPlaceMenu(
    Position place, {
    UnitView? unitAt,
    UnitView? enemyAt,
    String? hqTeam,
    RelicView? relicAt,
  }) => emit(
    state.copyWith(
      placeOptions: _placeOptions(
        place,
        unitAt: unitAt,
        enemyAt: enemyAt,
        hqAt: state.hqs.where((hq) => hq.team == hqTeam).firstOrNull,
        relicAt: relicAt,
      ),
    ),
  );

  /// The place menu closed with nothing taken.
  void closePlaceMenu() => emit(state.copyWith(placeOptions: const []));

  List<PlaceOption> _placeOptions(
    Position place, {
    UnitView? unitAt,
    UnitView? enemyAt,
    HqView? hqAt,
    RelicView? relicAt,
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
      hqAt: hqAt,
      relicAt: relicAt,
      actions: [
        for (final slot in _actionBar(state, unit, time, const StoredNow()))
          slot.action,
      ],
    );
  }

  /// Takes the line [option] of the place menu: its action, aimed at the place
  /// it names, ready to confirm. A line that is off does nothing.
  Future<void> choosePlaceOption(PlaceOption option) async {
    closePlaceMenu();
    if (!option.isOn) return;
    _aim(option.action);
    await aimAt(option.point);
  }

  /// Orders the selected unit to move to [to] at once, without a preview:
  /// from first person, where a move is a step of a stream (stack decision
  /// 3). An order the client expects refused is not sent.
  Future<void> moveSelectedTo(Position to) async {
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
    await _sendMove(unit, to, plan: plan is MovePreview ? plan : null);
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
    UnitView unit,
    Position to, {
    MovePreview? plan,
  }) async {
    if (state.status != BattleStatus.playing) return;
    final before = unit.movingUntil;
    final refusal = await _order(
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

  /// The position of the section's storage place in [from], its team's HQ.
  static Position? _storageOf(BattleState from) => from.hqs
      .where((hq) => hq.team == from.team)
      .map((hq) => hq.position)
      .firstOrNull;

  Position? get _storage => _storageOf(state);

  // ... and the orders (COMBAT-11 to COMBAT-14, COMBAT-26 to COMBAT-33).

  /// Hands the HQ to the player of the section [sectionId] (HQ-51).
  Future<void> transferHq(String sectionId) async {
    if (!state.managesHq) return;
    await _order(
      state.ownHqId!,
      'transfer_hq',
      TransferHq(sectionId: sectionId),
    );
  }

  /// Orders the selected unit to fire toward [aim], from first person
  /// (COMBAT-14, decision 183).
  Future<void> fireAimed(Direction aim) {
    final time = _repository.battleTime;
    if (state.viewMode is! FirstPersonMode || time == null) {
      return Future.value();
    }
    return _weapon(
      'fireAimed',
      (unit, now) => _preCheck.fireAimed(shooter: unit, time: now),
      (unit) => FireAimed(unitId: unit.unitId, aim: aim, fireTime: time),
    );
  }

  /// Orders the selected unit to reload (COMBAT-33).
  Future<void> reload() => _weapon(
    'reload',
    (unit, _) => _preCheck.reload(unit),
    (unit) => Reload(unitId: unit.unitId),
  );

  /// Orders the selected unit to take [weapon] from the section's storage
  /// (COMBAT-28).
  Future<void> swap(String weapon) => _weapon(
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
    await _order(unit.unitId, name, build(unit));
  }

  /// Sends [order] for [unitId] while playing, and shows the host's answer;
  /// completes with the host's refusal code, or null when it accepted it (and
  /// when nothing was sent).
  Future<String?> _order(String unitId, String name, Order order) async {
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

  /// Closes, then the repository: an order it cuts off shows nothing.
  @override
  Future<void> close() async {
    _timer?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await super.close();
    await _repository.close();
  }
}
