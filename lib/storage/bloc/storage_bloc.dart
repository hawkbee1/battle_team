import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/bloc/battle_bloc.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/battle/data/storage_place.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'storage_event.dart';
part 'storage_state.dart';

/// {@template storage_bloc}
/// The section's storage (M7 Issue 6): its stored units, the lock, the
/// recalls, the prisoners, and the orders `Store`, `Recall` and `Deploy`.
///
/// A bloc of its own, on the same repository as the `BattleBloc`, so that
/// the battle cubit stays about the field: the two read the same snapshots
/// and share nothing else. It reads the section's own view only (HQ-29) and
/// computes no rule (decision 3): the client's pre-check tells the buttons
/// what the host will refuse, for display only, and an order it expects
/// refused is not sent; a refusal it missed shows as the host's.
///
/// The lock, the recalls and the AP run on between the host's messages, so
/// the bloc looks at the battle time again every second, and with each state
/// it emits, and puts what they give in the state: the time left, what
/// storing or deploying each unit would do, the AP.
///
/// It logs on `battle_team.StorageBloc`: each order and its answer. Never a
/// unit or a position (decision 237).
/// {@endtemplate}
class StorageBloc extends Bloc<StorageEvent, StorageState> {
  /// {@macro storage_bloc}
  new({required this._repository, required this._preCheck})
    : super(StorageState(blockRadiusM: _preCheck.storage.deployBlockRadiusM)) {
    on<StorageSubscriptionRequested>(_onSubscriptionRequested);
    on<StorageTicked>((event, emit) => emit(_derived(state)));
    on<StorageStoreRequested>(_onStoreRequested);
    on<StorageDeployRequested>(_onDeployRequested);
  }

  /// Where the battle's data comes from, the battle cubit's own.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  static final _log = Logger('battle_team.StorageBloc');

  Timer? _ticker;

  /// Follows the section's view, and the battle time every second.
  Future<void> _onSubscriptionRequested(
    StorageSubscriptionRequested event,
    Emitter<StorageState> emit,
  ) {
    _ticker ??= Timer.periodic(
      const Duration(seconds: 1),
      (_) => add(const StorageTicked()),
    );
    return emit.onEach(
      _repository.snapshots,
      onData: (snapshot) => emit(_derived(_seen(snapshot))),
    );
  }

  /// The state once the section saw [snapshot].
  StorageState _seen(BattleSnapshot snapshot) {
    final section = snapshot.section;
    return state.copyWith(
      units: snapshot.units,
      sectionId: snapshot.sectionId,
      portal: () =>
          storagePlaceOf(snapshot.section?.storagePlaceId, snapshot.units),
      section: () => section,
      lockedUntil: () => section?.lockedUntil,
      capacity: () => switch (section) {
        final own? => _preCheck.capacity(
          owned: [
            for (final unit in snapshot.units.values)
              if (unit.sectionId == snapshot.sectionId) unit,
          ],
          section: own,
        ),
        null => null,
      },
      prisoners: section?.prisoners ?? const [],
      recalls: snapshot.recalls,
      revision: state.revision + 1,
    );
  }

  /// [state] with what it gives at the battle time now.
  StorageState _derived(StorageState state) {
    final time = _repository.battleTime;
    final own = state.sectionUnits;
    return state.copyWith(
      lockRemaining: () => _left(state.lockedUntil, time),
      recallsLeft: {
        for (final MapEntry(key: unitId, value: until) in state.recalls.entries)
          unitId: ?_left(until, time),
      },
      storePlans: {
        for (final unit in own) unit.unitId: _planStore(state, unit, time),
      },
      deployChecks: {
        for (final unit in state.stored)
          unit.unitId: _checkDeploy(state, unit, time),
      },
      deployCosts: {
        for (final unit in state.stored)
          unit.unitId: _preCheck.deployCost(unit.unitType),
      },
      ap: {
        for (final unit in own)
          if (unit.private case final private?)
            unit.unitId: ?_repository.apNow(private.ap),
      },
    );
  }

  /// The time from [time] to [until]; null when it is past or unknown.
  static Duration? _left(Duration? until, Duration? time) =>
      until != null && time != null && until > time ? until - time : null;

  /// What a store order for the field unit [unit] does: stored at once next
  /// to the portal, or a recall from afar (HQ-31, HQ-32).
  StorePlan _planStore(StorageState from, UnitView unit, Duration? time) {
    if (time == null) return const StoreNotPossible(PreCheckRefusal.notOnField);
    return _preCheck.store(
      unit: unit,
      portal: from.portal,
      units: from.sectionUnits,
      time: time,
      recalledUntil: from.recalls[unit.unitId],
    );
  }

  /// What the client expects of deploying the stored unit [unit] (HQ-33 to
  /// HQ-36). The enemies it knows are the ones the section sees: an unseen
  /// one blocks all the same, and only the host says so (decision 237).
  PreChecked _checkDeploy(StorageState from, UnitView unit, Duration? time) {
    if (time == null) return const PreCheckRefused(PreCheckRefusal.notStored);
    return _preCheck.deploy(
      unit: unit,
      portal: from.portal,
      seen: from.units.values,
      time: time,
      lockedUntil: from.lockedUntil,
      section: from.section,
      owned: from.sectionUnits,
    );
  }

  /// Stores a unit at once, next to the portal (HQ-31), or recalls it from
  /// afar (HQ-32), as the pre-check says at the battle time now.
  Future<void> _onStoreRequested(
    StorageStoreRequested event,
    Emitter<StorageState> emit,
  ) async {
    final unitId = event.unitId;
    final unit = _own(unitId);
    if (unit == null) return;
    switch (_planStore(state, unit, _repository.battleTime)) {
      case StoredNow():
        await _order(unitId, 'store', Store(unitId: unitId), emit);
      case RecalledAfter():
        await _order(unitId, 'recall', Recall(unitId: unitId), emit);
      case StoreNotPossible(:final reason):
        _refuse(unitId, 'store', reason, emit);
    }
  }

  /// Brings a stored unit out next to the portal (HQ-33).
  Future<void> _onDeployRequested(
    StorageDeployRequested event,
    Emitter<StorageState> emit,
  ) async {
    final unitId = event.unitId;
    final unit = _own(unitId);
    if (unit == null) return;
    final check = _checkDeploy(state, unit, _repository.battleTime);
    if (check case PreCheckRefused(:final reason)) {
      _refuse(unitId, 'deploy', reason, emit);
      return;
    }
    await _order(unitId, 'deploy', Deploy(unitId: unitId), emit);
  }

  UnitView? _own(String unitId) {
    final unit = state.units[unitId];
    return unit != null && unit.sectionId == state.sectionId ? unit : null;
  }

  void _refuse(
    String unitId,
    String name,
    PreCheckRefusal reason,
    Emitter<StorageState> emit,
  ) {
    _log.warning('order $name not sent: ${reason.code}');
    emit(
      _derived(
        state.copyWith(
          notice: () =>
              OrderNotice(order: name, unitId: unitId, refusal: reason.code),
        ),
      ),
    );
  }

  Future<void> _order(
    String unitId,
    String name,
    Order order,
    Emitter<StorageState> emit,
  ) async {
    final refusal = await sendOrder(_log, _repository, name, order);
    emit(
      _derived(
        state.copyWith(
          notice: () =>
              OrderNotice(order: name, unitId: unitId, refusal: refusal),
        ),
      ),
    );
  }

  @override
  Future<void> close() {
    _ticker?.cancel();
    return super.close();
  }
}
