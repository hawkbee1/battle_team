import 'dart:async';

import 'package:battle_client/battle_client.dart';
import 'package:battle_protocol/battle_protocol.dart';
import 'package:battle_team/battle/cubit/battle_cubit.dart';
import 'package:battle_team/battle/data/battle_repository.dart';
import 'package:battle_team/battle/data/battle_snapshot.dart';
import 'package:battle_team/battle/data/order_sender.dart';
import 'package:battle_team/battle/data/storage_place.dart';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';

part 'storage_state.dart';

/// {@template storage_cubit}
/// The section's storage (M7 Issue 6): its stored units, the lock, the
/// recalls, the prisoners, and the orders `Store`, `Recall` and `Deploy`.
///
/// A cubit of its own, on the same repository as the `BattleCubit`, so that
/// the battle cubit stays about the field: the two read the same snapshots
/// and share nothing else. It reads the section's own view only (HQ-29) and
/// computes no rule (decision 3): the client's pre-check tells the buttons
/// what the host will refuse, for display only, and an order it expects
/// refused is not sent; a refusal it missed shows as the host's.
///
/// The lock, the recalls and the AP run on between the host's messages, so
/// the cubit looks at the battle time again every second, and with each state
/// it emits, and puts what they give in the state: the time left, what
/// storing or deploying each unit would do, the AP.
///
/// It logs on `battle_team.StorageCubit`: each order and its answer. Never a
/// unit or a position (decision 237).
/// {@endtemplate}
class StorageCubit extends Cubit<StorageState> {
  /// {@macro storage_cubit}
  new({required this._repository, required this._preCheck})
    : super(StorageState(blockRadiusM: _preCheck.storage.deployBlockRadiusM));

  /// Where the battle's data comes from, the battle cubit's own.
  final BattleRepository _repository;

  /// What the client expects the host to refuse (stack decision 8).
  final OrderPreCheck _preCheck;

  static final _log = Logger('battle_team.StorageCubit');

  StreamSubscription<BattleSnapshot>? _subscription;
  Timer? _timer;

  /// Starts to follow the section's view, and the battle time every second.
  /// Call it before the battle cubit connects, so that no snapshot is missed.
  void start() {
    _subscription = _repository.snapshots.listen(_onSnapshot);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => emit(state));
  }

  void _onSnapshot(BattleSnapshot snapshot) {
    final section = snapshot.section;
    emit(
      state.copyWith(
        units: snapshot.units,
        sectionId: snapshot.sectionId,
        portal: () => storagePlaceOf(
          snapshot.units.values,
          snapshot.team,
          _preCheck.units,
        ),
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
      ),
    );
  }

  /// Emits [state] with what it gives at the battle time now; nothing when
  /// that is the state already.
  @override
  void emit(StorageState state) {
    final time = _repository.battleTime;
    final own = state.sectionUnits;
    super.emit(
      state.copyWith(
        lockRemaining: () => _left(state.lockedUntil, time),
        recallsLeft: {
          for (final MapEntry(key: unitId, value: until)
              in state.recalls.entries)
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
      ),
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

  /// Stores [unitId] at once, next to the portal (HQ-31), or recalls it from
  /// afar (HQ-32), as the pre-check says at the battle time now.
  Future<void> storeOrRecall(String unitId) async {
    final unit = _own(unitId);
    if (unit == null) return;
    switch (_planStore(state, unit, _repository.battleTime)) {
      case StoredNow():
        await _order(unitId, 'store', Store(unitId: unitId));
      case RecalledAfter():
        await _order(unitId, 'recall', Recall(unitId: unitId));
      case StoreNotPossible(:final reason):
        _refuse(unitId, 'store', reason);
    }
  }

  /// Brings the stored unit [unitId] out next to the portal (HQ-33).
  Future<void> deploy(String unitId) async {
    final unit = _own(unitId);
    if (unit == null) return;
    final check = _checkDeploy(state, unit, _repository.battleTime);
    if (check case PreCheckRefused(:final reason)) {
      _refuse(unitId, 'deploy', reason);
      return;
    }
    await _order(unitId, 'deploy', Deploy(unitId: unitId));
  }

  UnitView? _own(String unitId) {
    final unit = state.units[unitId];
    return unit != null && unit.sectionId == state.sectionId ? unit : null;
  }

  void _refuse(String unitId, String name, PreCheckRefusal reason) {
    _log.warning('order $name not sent: ${reason.code}');
    emit(
      state.copyWith(
        notice: () =>
            OrderNotice(order: name, unitId: unitId, refusal: reason.code),
      ),
    );
  }

  Future<void> _order(String unitId, String name, Order order) async {
    final refusal = await sendOrder(_log, _repository, name, order);
    if (isClosed) return;
    emit(
      state.copyWith(
        notice: () =>
            OrderNotice(order: name, unitId: unitId, refusal: refusal),
      ),
    );
  }

  @override
  Future<void> close() async {
    _timer?.cancel();
    await _subscription?.cancel();
    await super.close();
  }
}
